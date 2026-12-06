
`timescale 1ns/1ps

module collision_warning_tb;

reg clk;
reg reset_n;

reg range_valid;
reg [9:0] range_value;

reg [9:0] warning_threshold;
reg [9:0] critical_threshold;

wire risk_warning;
wire critical_risk;
wire risk_valid;

// Instantiate DUT
collision_warning DUT (
    .clk(clk),
    .reset_n(reset_n),
    .range_valid(range_valid),
    .range_value(range_value),
    .warning_threshold(warning_threshold),
    .critical_threshold(critical_threshold),
    .risk_warning(risk_warning),
    .critical_risk(critical_risk),
    .risk_valid(risk_valid)
);

// Generate 50 MHz clock
initial begin
    $dumpfile("collision_warning_tb.vcd");
    $dumpvars(0, collision_warning_tb);

    clk = 0;
    forever #10 clk = ~clk;
end

// Task to test collision risk
task check_risk;

    input [9:0] test_range;
    input expected_warning;
    input expected_critical;

    begin

        @(negedge clk);

        range_value = test_range;
        range_valid = 1'b1;

        @(posedge clk);
        #1;

        if (risk_warning !== expected_warning ||
            critical_risk !== expected_critical ||
            risk_valid !== 1'b1) begin

            $display("FAIL: Range=%d", test_range);

            $display("Expected Warning=%b Critical=%b",
                     expected_warning, expected_critical);

            $display("Got Warning=%b Critical=%b Valid=%b",
                     risk_warning, critical_risk, risk_valid);

        end

        else begin

            $display("PASS: Range=%d Warning=%b Critical=%b",
                     test_range, risk_warning, critical_risk);

        end

    end

endtask

initial begin

    reset_n = 0;

    range_valid = 0;
    range_value = 0;

    warning_threshold = 10'd100;
    critical_threshold = 10'd30;

    // Reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // TEST 1: Safe distance
    check_risk(10'd150, 1'b0, 1'b0);

    // TEST 2: Just above warning threshold
    check_risk(10'd101, 1'b0, 1'b0);

    // TEST 3: Exact warning threshold
    check_risk(10'd100, 1'b1, 1'b0);

    // TEST 4: Warning region
    check_risk(10'd60, 1'b1, 1'b0);

    // TEST 5: Just above critical threshold
    check_risk(10'd31, 1'b1, 1'b0);

    // TEST 6: Exact critical threshold
    check_risk(10'd30, 1'b0, 1'b1);

    // TEST 7: Critical risk
    check_risk(10'd10, 1'b0, 1'b1);

    // TEST 8: Zero distance
    check_risk(10'd0, 1'b0, 1'b1);

    // TEST 9: Invalid range input
    @(negedge clk);

    range_valid = 0;
    range_value = 10'd200;

    @(posedge clk);
    #1;

    if (risk_valid !== 1'b0 ||
        critical_risk !== 1'b1 ||
        risk_warning !== 1'b0)

        $display("FAIL: Invalid input handling");

    else
        $display("PASS: Invalid input handling");

    // TEST 10: Reset behaviour
    @(negedge clk);
    reset_n = 0;

    #1;

    if (risk_warning !== 1'b0 ||
        critical_risk !== 1'b0 ||
        risk_valid !== 1'b0)

        $display("FAIL: Reset handling");

    else
        $display("PASS: Reset handling");

    @(negedge clk);
    reset_n = 1;

    $display("--------------------------------------");
    $display("COLLISION WARNING TEST COMPLETE");
    $display("--------------------------------------");

    $finish;

end

endmodule
