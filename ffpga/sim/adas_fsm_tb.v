
`timescale 1ns/1ps

module adas_fsm_tb;

reg clk;
reg reset_n;

reg init_done;
reg data_valid;

reg left_lane_flag;
reg right_lane_flag;

reg risk_warning;
reg critical_risk;

wire [2:0] current_state;

// State definitions
localparam INIT     = 3'b000;
localparam NORMAL   = 3'b001;
localparam LEFT     = 3'b010;
localparam RIGHT    = 3'b011;
localparam CAUTION  = 3'b100;
localparam CRITICAL = 3'b101;
localparam FAULT    = 3'b110;

// Instantiate DUT
adas_fsm DUT (
    .clk(clk),
    .reset_n(reset_n),
    .init_done(init_done),
    .data_valid(data_valid),
    .left_lane_flag(left_lane_flag),
    .right_lane_flag(right_lane_flag),
    .risk_warning(risk_warning),
    .critical_risk(critical_risk),
    .current_state(current_state)
);

// Generate 50 MHz clock
initial begin
    $dumpfile("adas_fsm_tb.vcd");
    $dumpvars(0, adas_fsm_tb);

    clk = 0;
    forever #10 clk = ~clk;
end

// State checking task
task check_state;

    input test_init_done;
    input test_data_valid;
    input test_left;
    input test_right;
    input test_warning;
    input test_critical;
    input [2:0] expected_state;

    begin

        @(negedge clk);

        init_done = test_init_done;
        data_valid = test_data_valid;

        left_lane_flag = test_left;
        right_lane_flag = test_right;

        risk_warning = test_warning;
        critical_risk = test_critical;

        @(posedge clk);
        #1;

        if (current_state !== expected_state) begin

            $display("FAIL: Expected State=%b Got State=%b",
                     expected_state, current_state);

        end

        else begin

            $display("PASS: State=%b", current_state);

        end

    end

endtask

initial begin

    // Initialize inputs
    reset_n = 0;

    init_done = 0;
    data_valid = 1;

    left_lane_flag = 0;
    right_lane_flag = 0;

    risk_warning = 0;
    critical_risk = 0;

    // Apply reset
    #2;

    if (current_state !== INIT)
        $display("FAIL: Reset state");
    else
        $display("PASS: Reset state INIT");

    repeat (2) @(posedge clk);

    @(negedge clk);
    reset_n = 1;

    // TEST 1: Initialization incomplete
    check_state(
        0, 1, 0, 0, 0, 0, INIT
    );

    // TEST 2: Initialization complete
    check_state(
        1, 1, 0, 0, 0, 0, NORMAL
    );

    // TEST 3: Left lane warning
    check_state(
        1, 1, 1, 0, 0, 0, LEFT
    );

    // TEST 4: Right lane warning
    check_state(
        1, 1, 0, 1, 0, 0, RIGHT
    );

    // TEST 5: Collision caution
    check_state(
        1, 1, 0, 0, 1, 0, CAUTION
    );

    // TEST 6: Critical collision
    check_state(
        1, 1, 0, 0, 0, 1, CRITICAL
    );

    // TEST 7: Invalid data
    check_state(
        1, 0, 0, 0, 0, 0, FAULT
    );

    // TEST 8: Recovery from FAULT
    check_state(
        1, 1, 0, 0, 0, 0, NORMAL
    );

    // TEST 9: Critical risk has highest warning priority
    check_state(
        1, 1, 1, 1, 1, 1, CRITICAL
    );

    // TEST 10: Caution has priority over lane warnings
    check_state(
        1, 1, 1, 1, 1, 0, CAUTION
    );

    // TEST 11: Left has priority over right
    check_state(
        1, 1, 1, 1, 0, 0, LEFT
    );

    // TEST 12: No warning conditions
    check_state(
        1, 1, 0, 0, 0, 0, NORMAL
    );

    // TEST 13: Invalid data overrides critical risk
    check_state(
        1, 0, 0, 0, 0, 1, FAULT
    );

    // TEST 14: Reset during operation
    @(negedge clk);
    reset_n = 0;

    #1;

    if (current_state !== INIT)
        $display("FAIL: Asynchronous reset");
    else
        $display("PASS: Asynchronous reset");

    @(negedge clk);
    reset_n = 1;

    $display("--------------------------------------");
    $display("ADAS FSM TEST COMPLETE");
    $display("--------------------------------------");

    $finish;

end

endmodule
