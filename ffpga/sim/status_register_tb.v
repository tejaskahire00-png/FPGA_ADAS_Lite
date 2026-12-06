
`timescale 1ns/1ps

module status_register_tb;

reg clk;
reg reset_n;

reg status_request;

reg frame_start;
reg frame_active;
reg frame_done;

reg lane_departure;
reg critical_risk;
reg risk_warning;

reg left_lane_flag;
reg right_lane_flag;
reg command_error;

wire [7:0] status_data;
wire status_valid;

status_register DUT (
    .clk(clk),
    .reset_n(reset_n),

    .status_request(status_request),

    .frame_start(frame_start),
    .frame_active(frame_active),
    .frame_done(frame_done),

    .lane_departure(lane_departure),
    .critical_risk(critical_risk),
    .risk_warning(risk_warning),

    .left_lane_flag(left_lane_flag),
    .right_lane_flag(right_lane_flag),
    .command_error(command_error),

    .status_data(status_data),
    .status_valid(status_valid)
);

// 50 MHz clock
initial begin
    $dumpfile("status_register_tb.vcd");
    $dumpvars(0, status_register_tb);

    clk = 0;
    forever #10 clk = ~clk;
end

// Request and check status
task check_status;
    input [7:0] expected_status;

    begin
        @(negedge clk);
        status_request = 1'b1;

        @(posedge clk);
        #1;

        if (status_valid !== 1'b1 ||
            status_data !== expected_status) begin

            $display("FAIL: Expected=%h Got=%h Valid=%b",
                     expected_status, status_data, status_valid);
        end
        else begin
            $display("PASS: Status=%h Valid=%b",
                     status_data, status_valid);
        end

        @(negedge clk);
        status_request = 1'b0;
    end
endtask

initial begin

    reset_n = 0;
    status_request = 0;

    frame_start = 0;
    frame_active = 0;
    frame_done = 0;

    lane_departure = 0;
    critical_risk = 0;
    risk_warning = 0;

    left_lane_flag = 0;
    right_lane_flag = 0;
    command_error = 0;

    // Apply reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // TEST 1: Lane departure and warning
    @(negedge clk);
    frame_active = 1;
    lane_departure = 1;
    critical_risk = 0;
    risk_warning = 1;
    left_lane_flag = 1;
    right_lane_flag = 0;
    command_error = 0;

    // Expected: 10101100 = AC
    check_status(8'hAC);

    // TEST 2: Frame completion and critical risk
    @(negedge clk);
    frame_active = 0;
    frame_done = 1;
    lane_departure = 0;
    critical_risk = 1;
    risk_warning = 0;
    left_lane_flag = 0;
    right_lane_flag = 1;
    command_error = 1;

    @(posedge clk);
    #1;
    frame_done = 0;

    // Expected: 01010011 = 53
    check_status(8'h53);

    // TEST 3: New frame clears previous completion
    @(negedge clk);
    frame_start = 1;
    frame_active = 1;
    lane_departure = 0;
    critical_risk = 0;
    risk_warning = 0;
    left_lane_flag = 0;
    right_lane_flag = 0;
    command_error = 0;

    @(posedge clk);
    #1;

    @(negedge clk);
    frame_start = 0;

    // Expected: 10000000 = 80
    check_status(8'h80);

    // TEST 4: No active frame or warning
    @(negedge clk);
    frame_active = 0;

    // Expected: 00000000 = 00
    check_status(8'h00);

    $display("----------------------------------");
    $display("STATUS REGISTER TEST COMPLETE");
    $display("----------------------------------");

    $finish;
end

endmodule

