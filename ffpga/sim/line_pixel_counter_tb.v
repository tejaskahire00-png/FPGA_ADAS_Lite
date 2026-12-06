
`timescale 1ns/1ps

module line_pixel_counter_tb;

reg clk;
reg reset_n;
reg binary_pixel;
reg pixel_valid;
reg line_end;

wire [9:0] line_pixel_count;
wire count_valid;

line_pixel_counter DUT (
    .clk(clk),
    .reset_n(reset_n),
    .binary_pixel(binary_pixel),
    .pixel_valid(pixel_valid),
    .line_end(line_end),
    .line_pixel_count(line_pixel_count),
    .count_valid(count_valid)
);

// Generate 50 MHz clock (20 ns period)
initial begin
    $dumpfile("line_pixel_counter_tb.vcd");
    $dumpvars(0, line_pixel_counter_tb);
    clk = 0;
    forever #10 clk = ~clk;
end

// Apply one pixel
task send_pixel;
    input pixel_value;
    begin
        @(negedge clk);
        binary_pixel = pixel_value;
        pixel_valid = 1'b1;
        line_end = 1'b0;
    end
endtask

// Verify completed line count
task check_line;
    input [9:0] expected_count;
    begin
        @(negedge clk);
        pixel_valid = 1'b0;
        binary_pixel = 1'b0;
        line_end = 1'b1;

        @(posedge clk);
        #1;

        if (count_valid !== 1'b1 ||
            line_pixel_count !== expected_count)
            $display("FAIL: Expected=%d Got=%d Valid=%b",
                     expected_count, line_pixel_count, count_valid);
        else
            $display("PASS: Line Count=%d", line_pixel_count);

        @(negedge clk);
        line_end = 1'b0;
    end
endtask

initial begin
    reset_n = 0;
    binary_pixel = 0;
    pixel_valid = 0;
    line_end = 0;

    // Reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // Test 1: Mixed binary pixels
    // 0 1 1 0 1 0 1 1 = 5 white pixels
    send_pixel(0);
    send_pixel(1);
    send_pixel(1);
    send_pixel(0);
    send_pixel(1);
    send_pixel(0);
    send_pixel(1);
    send_pixel(1);

    check_line(10'd5);

    // Test 2: All black pixels
    send_pixel(0);
    send_pixel(0);
    send_pixel(0);
    send_pixel(0);

    check_line(10'd0);

    // Test 3: All white pixels
    send_pixel(1);
    send_pixel(1);
    send_pixel(1);
    send_pixel(1);
    send_pixel(1);

    check_line(10'd5);

    // Test 4: Invalid pixels must not be counted
    @(negedge clk);
    pixel_valid = 0;
    binary_pixel = 1;

    @(negedge clk);
    pixel_valid = 1;
    binary_pixel = 1;

    @(negedge clk);
    pixel_valid = 0;
    binary_pixel = 1;

    check_line(10'd1);

    // Test 5: Final pixel and line_end on same cycle
    @(negedge clk);
    binary_pixel = 1;
    pixel_valid = 1;
    line_end = 1;

    @(posedge clk);
    #1;

    if (count_valid !== 1'b1 ||
        line_pixel_count !== 10'd1)
        $display("FAIL: Final pixel counting");
    else
        $display("PASS: Final pixel counting");

    @(negedge clk);
    line_end = 0;
    pixel_valid = 0;
    binary_pixel = 0;

    $display("--------------------------------");
    $display("LINE PIXEL COUNTER TEST COMPLETE");
    $display("--------------------------------");

    $finish;
end

endmodule
