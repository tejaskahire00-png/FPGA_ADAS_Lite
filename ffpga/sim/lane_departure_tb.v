
`timescale 1ns/1ps

module lane_departure_tb;

reg clk;
reg reset_n;

reg [9:0] left_boundary;
reg [9:0] right_boundary;
reg boundary_valid;

reg [9:0] image_center;
reg [9:0] departure_threshold;

wire [9:0] lane_center;
wire signed [10:0] center_offset;

wire lane_departure;
wire departure_valid;

// Instantiate DUT
lane_departure DUT (
    .clk(clk),
    .reset_n(reset_n),
    .left_boundary(left_boundary),
    .right_boundary(right_boundary),
    .boundary_valid(boundary_valid),
    .image_center(image_center),
    .departure_threshold(departure_threshold),
    .lane_center(lane_center),
    .center_offset(center_offset),
    .departure_detected(lane_departure),
    .departure_valid(departure_valid)
);

// Generate 50 MHz clock
initial begin
    $dumpfile("lane_departure_tb.vcd");
    $dumpvars(0, lane_departure_tb);

    clk = 0;
    forever #40 clk = ~clk;
end

// Apply inputs and verify outputs
task check_departure;

    input [9:0] test_left;
    input [9:0] test_right;
    input [9:0] test_image_center;
    input [9:0] test_threshold;

    input [9:0] expected_lane_center;
    input signed [10:0] expected_offset;
    input expected_departure;

    begin

        @(negedge clk);

        left_boundary = test_left;
        right_boundary = test_right;
        image_center = test_image_center;
        departure_threshold = test_threshold;
        boundary_valid = 1'b1;

        @(posedge clk);
        #1;

        if (lane_center !== expected_lane_center ||
            center_offset !== expected_offset ||
            lane_departure !== expected_departure ||
            departure_valid !== 1'b1) begin

            $display("FAIL: Left=%d Right=%d",
                     test_left, test_right);

            $display("Expected Center=%d Offset=%d Departure=%b",
                     expected_lane_center,
                     expected_offset,
                     expected_departure);

            $display("Got Center=%d Offset=%d Departure=%b Valid=%b",
                     lane_center,
                     center_offset,
                     lane_departure,
                     departure_valid);

        end

        else begin

            $display("PASS: Center=%d Offset=%d Departure=%b",
                     lane_center,
                     center_offset,
                     lane_departure);

        end

        @(negedge clk);
        boundary_valid = 1'b0;

    end

endtask

initial begin

    reset_n = 0;
    left_boundary = 0;
    right_boundary = 0;
    boundary_valid = 0;
    image_center = 0;
    departure_threshold = 0;

    // Reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // TEST 1: Lane perfectly centred
    check_departure(
        10'd50, 10'd150,
        10'd100, 10'd20,
        10'd100, 11'sd0, 1'b0
    );

    // TEST 2: Lane shifted right within threshold
    check_departure(
        10'd60, 10'd160,
        10'd100, 10'd20,
        10'd110, 11'sd10, 1'b0
    );

    // TEST 3: Lane shifted right beyond threshold
    check_departure(
        10'd80, 10'd180,
        10'd100, 10'd20,
        10'd130, 11'sd30, 1'b1
    );

    // TEST 4: Lane shifted left beyond threshold
    check_departure(
        10'd20, 10'd120,
        10'd100, 10'd20,
        10'd70, -11'sd30, 1'b1
    );

    // TEST 5: Lane shifted left within threshold
    check_departure(
        10'd40, 10'd140,
        10'd100, 10'd20,
        10'd90, -11'sd10, 1'b0
    );

    // TEST 6: Odd sum - verify integer division
    check_departure(
        10'd101, 10'd150,
        10'd125, 10'd20,
        10'd125, 11'sd0, 1'b0
    );

    // TEST 7: Invalid boundary input
    @(negedge clk);

    boundary_valid = 0;
    left_boundary = 10'd200;
    right_boundary = 10'd300;

    @(posedge clk);
    #1;

    if (departure_valid !== 1'b0 ||
        lane_center !== 10'd125 ||
        center_offset !== 11'sd0 ||
        lane_departure !== 1'b0)

        $display("FAIL: Invalid boundary handling");

    else
        $display("PASS: Invalid boundary handling");

    // TEST 8: Reset behaviour
    @(negedge clk);
    reset_n = 0;

    @(posedge clk);
    #1;

    if (lane_center !== 10'd0 ||
        center_offset !== 11'sd0 ||
        lane_departure !== 1'b0 ||
        departure_valid !== 1'b0)

        $display("FAIL: Reset handling");

    else
        $display("PASS: Reset handling");

    @(negedge clk);
    reset_n = 1;

    $display("--------------------------------------");
    $display("LANE DEPARTURE TEST COMPLETE");
    $display("--------------------------------------");

    $finish;

end

endmodule

