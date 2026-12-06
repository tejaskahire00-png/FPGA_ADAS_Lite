
`timescale 1ns/1ps

module pixel_threshold_tb;

reg clk;
reg reset_n;
reg [7:0] pixel_in;
reg pixel_valid;
reg [7:0] threshold;

wire binary_pixel;
wire pixel_out_valid;

pixel_threshold DUT (
    .clk(clk),
    .reset_n(reset_n),
    .pixel_in(pixel_in),
    .pixel_valid(pixel_valid),
    .threshold(threshold),
    .binary_pixel(binary_pixel),
    .pixel_out_valid(pixel_out_valid)
);

// Generate 50 MHz clock (20 ns period)
initial begin
	$dumpfile("pixel_threshold_tb.vcd");
	$dumpvars(0, pixel_threshold_tb);
    clk = 0;
    forever #10 clk = ~clk;
end

// Apply one test vector and verify the result
task check_pixel;
    input [7:0] test_pixel;
    input [7:0] test_threshold;
    input expected_output;
    begin
        @(negedge clk);
        pixel_in = test_pixel;
        threshold = test_threshold;
        pixel_valid = 1'b1;

        @(posedge clk);
        #1;

        if (binary_pixel !== expected_output ||
            pixel_out_valid !== 1'b1) begin

            $display("FAIL: Pixel=%d Threshold=%d Expected=%b Got=%b",
                     test_pixel, test_threshold,
                     expected_output, binary_pixel);
        end
        else begin
            $display("PASS: Pixel=%d Threshold=%d Output=%b",
                     test_pixel, test_threshold, binary_pixel);
        end
    end
endtask

initial begin
    reset_n = 0;
    pixel_in = 0;
    pixel_valid = 0;
    threshold = 128;

    // Reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // Test cases
    check_pixel(8'd50,  8'd128, 1'b0);
    check_pixel(8'd100, 8'd128, 1'b0);
    check_pixel(8'd127, 8'd128, 1'b0);
    check_pixel(8'd128, 8'd128, 1'b1);
    check_pixel(8'd200, 8'd128, 1'b1);
    check_pixel(8'd255, 8'd128, 1'b1);

    // Test configurable threshold
    check_pixel(8'd100, 8'd80,  1'b1);
    check_pixel(8'd50,  8'd80,  1'b0);

    // Check invalid pixel behaviour
@(negedge clk);
pixel_in = 8'd200;
threshold = 8'd128;
pixel_valid = 1'b1;

@(posedge clk);
#1;

@(negedge clk);
pixel_valid = 0;
pixel_in = 8'd0;

@(posedge clk);
#1;

if (pixel_out_valid !== 1'b0 ||
    binary_pixel !== 1'b1)
    $display("FAIL: Invalid pixel handling");
else
    $display("PASS: Invalid pixel handling");

    $display("--------------------------------");
    $display("PIXEL THRESHOLD TEST COMPLETE");
    $display("--------------------------------");

    $finish;
end

endmodule
