
`timescale 1ns/1ps

module lane_boundary_detector_tb;

reg clk;
reg reset_n;
reg binary_pixel;
reg pixel_valid;
reg [9:0] pixel_x;
reg line_end;

wire [9:0] left_boundary;
wire [9:0] right_boundary;
wire boundary_valid;

lane_boundary_detector DUT (
    .clk(clk),
    .reset_n(reset_n),
    .binary_pixel(binary_pixel),
    .pixel_valid(pixel_valid),
    .pixel_x(pixel_x),
    .line_end(line_end),
    .left_boundary(left_boundary),
    .right_boundary(right_boundary),
    .boundary_valid(boundary_valid)
);

// Generate 50 MHz clock
initial begin
    $dumpfile("lane_boundary_detector_tb.vcd");
    $dumpvars(0, lane_boundary_detector_tb);

    clk = 0;
    forever #10 clk = ~clk;
end

// Send one pixel
task send_pixel;
    input [9:0] position;
    input pixel_value;

    begin
        @(negedge clk);

        pixel_x = position;
        binary_pixel = pixel_value;
        pixel_valid = 1'b1;
        line_end = 1'b0;
    end
endtask

// Check completed boundaries
task check_boundary;
    input [9:0] expected_left;
    input [9:0] expected_right;
    input expected_valid;

    begin
        @(negedge clk);

        pixel_valid = 1'b0;
        binary_pixel = 1'b0;
        line_end = 1'b1;

        @(posedge clk);
        #1;

        if (boundary_valid !== expected_valid ||
            (expected_valid &&
             (left_boundary !== expected_left ||
              right_boundary !== expected_right))) begin

            $display("FAIL: Expected Left=%d Right=%d Valid=%b",
                     expected_left, expected_right, expected_valid);

            $display("      Got Left=%d Right=%d Valid=%b",
                     left_boundary, right_boundary, boundary_valid);
        end
        else begin

            $display("PASS: Left=%d Right=%d Valid=%b",
                     left_boundary, right_boundary, boundary_valid);
        end

        @(negedge clk);
        line_end = 1'b0;
    end
endtask

initial begin

    reset_n = 0;
    binary_pixel = 0;
    pixel_valid = 0;
    pixel_x = 0;
    line_end = 0;

    // Reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // TEST 1: Multiple white pixel groups
    // White pixels at positions 12,13,16,17
    send_pixel(10, 0);
    send_pixel(11, 0);
    send_pixel(12, 1);
    send_pixel(13, 1);
    send_pixel(14, 0);
    send_pixel(15, 0);
    send_pixel(16, 1);
    send_pixel(17, 1);
    send_pixel(18, 0);

    check_boundary(10'd12, 10'd17, 1'b1);

    // TEST 2: No white pixels
    send_pixel(20, 0);
    send_pixel(21, 0);
    send_pixel(22, 0);
    send_pixel(23, 0);

    check_boundary(10'd0, 10'd0, 1'b0);

    // TEST 3: Only one white pixel
    send_pixel(40, 0);
    send_pixel(41, 0);
    send_pixel(42, 1);
    send_pixel(43, 0);

    check_boundary(10'd42, 10'd42, 1'b1);

    // TEST 4: White pixels at beginning and end
    send_pixel(50, 1);
    send_pixel(51, 0);
    send_pixel(52, 0);
    send_pixel(53, 1);
    send_pixel(54, 0);

    check_boundary(10'd50, 10'd53, 1'b1);

    // TEST 5: Final white pixel with line_end
    send_pixel(60, 0);
    send_pixel(61, 0);

    @(negedge clk);
    pixel_x = 62;
    binary_pixel = 1;
    pixel_valid = 1;
    line_end = 1;

    @(posedge clk);
    #1;

    if (boundary_valid !== 1'b1 ||
        left_boundary !== 10'd62 ||
        right_boundary !== 10'd62)
        $display("FAIL: Final pixel with line_end");
    else
        $display("PASS: Final pixel with line_end");

    @(negedge clk);
    line_end = 0;
    pixel_valid = 0;
    binary_pixel = 0;

    // Finish simulation
    $display("--------------------------------------");
    $display("LANE BOUNDARY DETECTOR TEST COMPLETE");
    $display("--------------------------------------");

    $finish;

end

endmodule
