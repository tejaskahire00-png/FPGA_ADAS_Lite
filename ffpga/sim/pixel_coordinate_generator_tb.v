
`timescale 1ns/1ps

module pixel_coordinate_generator_tb;

reg clk;
reg reset_n;
reg pixel_valid;

wire [9:0] pixel_x;
wire [6:0] pixel_y;
wire line_end;
wire frame_end;

integer x;
integer y;
integer error_count;
integer pixel_count;

pixel_coordinate_generator DUT (
    .clk(clk),
    .reset_n(reset_n),
    .pixel_valid(pixel_valid),
    .pixel_x(pixel_x),
    .pixel_y(pixel_y),
    .line_end(line_end),
    .frame_end(frame_end)
);

// Generate 50 MHz clock
initial begin
    $dumpfile("pixel_coordinate_generator_tb.vcd");
    $dumpvars(0, pixel_coordinate_generator_tb);

    clk = 0;
    forever #10 clk = ~clk;
end

initial begin

    reset_n = 0;
    pixel_valid = 0;
    error_count = 0;
    pixel_count = 0;

    // Apply reset
    repeat (2) @(posedge clk);
    #1;
    reset_n = 1;

    // Check all 160 x 120 pixels
    for (y = 0; y < 120; y = y + 1) begin

        for (x = 0; x < 160; x = x + 1) begin

            @(negedge clk);
            pixel_valid = 1'b1;

            #1;

            // Check horizontal coordinate
            if (pixel_x !== x) begin
                $display("FAIL: X Expected=%d Got=%d",
                         x, pixel_x);
                error_count = error_count + 1;
            end

            // Check vertical coordinate
            if (pixel_y !== y) begin
                $display("FAIL: Y Expected=%d Got=%d",
                         y, pixel_y);
                error_count = error_count + 1;
            end

            // Check line_end
            if (line_end !== (x == 159)) begin
                $display("FAIL: line_end at X=%d Y=%d",
                         x, y);
                error_count = error_count + 1;
            end

            // Check frame_end
            if (frame_end !== ((x == 159) && (y == 119))) begin
                $display("FAIL: frame_end at X=%d Y=%d",
                         x, y);
                error_count = error_count + 1;
            end

            pixel_count = pixel_count + 1;

            @(posedge clk);
            #1;

        end
    end

    // Disable pixel input
    @(negedge clk);
    pixel_valid = 1'b0;

    #1;

    // Check frame counter rollover
    if (pixel_x !== 10'd0 || pixel_y !== 7'd0) begin
        $display("FAIL: Frame counter did not reset");
        error_count = error_count + 1;
    end
    else begin
        $display("PASS: Frame counter rollover");
    end

    // Check outputs when pixel_valid is low
    if (line_end !== 1'b0 || frame_end !== 1'b0) begin
        $display("FAIL: End signals active without valid pixel");
        error_count = error_count + 1;
    end
    else begin
        $display("PASS: Invalid pixel handling");
    end

    // Check counter hold
    @(posedge clk);
    #1;

    if (pixel_x !== 10'd0 || pixel_y !== 7'd0) begin
        $display("FAIL: Counters changed while pixel_valid=0");
        error_count = error_count + 1;
    end
    else begin
        $display("PASS: Counter hold");
    end

    // Final report
    $display("----------------------------------------");
    $display("PIXEL COORDINATE GENERATOR TEST COMPLETE");
    $display("Total pixels checked = %d", pixel_count);
    $display("Total errors = %d", error_count);
    $display("----------------------------------------");

    if (error_count == 0)
        $display("ALL TESTS PASSED");
    else
        $display("TEST FAILED");

    $finish;

end

endmodule
