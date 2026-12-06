
`timescale 1ns/1ps

module spi_slave_rx_tb;

reg clk;
reg reset_n;

reg spi_sck;
reg spi_cs_n;
reg spi_mosi;

wire [7:0] pixel_data;
wire pixel_valid;

wire [7:0] pixel_x;
wire [7:0] pixel_y;

wire frame_start;
wire line_end;
wire frame_end;

integer x;
integer y;
integer errors;
integer total_pixels;
reg [7:0] test_data;

// Device under test
spi_slave_rx #(
    .IMG_WIDTH(160),
    .IMG_HEIGHT(120)
) DUT (
    .clk(clk),
    .reset_n(reset_n),

    .spi_sck(spi_sck),
    .spi_cs_n(spi_cs_n),
    .spi_mosi(spi_mosi),

    .pixel_data(pixel_data),
    .pixel_valid(pixel_valid),

    .pixel_x(pixel_x),
    .pixel_y(pixel_y),

    .frame_start(frame_start),
    .line_end(line_end),
    .frame_end(frame_end)
);

// 50 MHz FPGA clock
initial begin
    clk = 0;
    forever #10 clk = ~clk;
end

// Send one byte using SPI Mode 0, MSB first
task spi_send_byte;
    input [7:0] data;
    integer i;

    begin
        for (i = 7; i >= 0; i = i - 1) begin

            // Set MOSI while SCK is low
            spi_mosi = data[i];
            #250;

            // Mode 0: receiver samples on rising edge
            spi_sck = 1'b1;
            #250;

            spi_sck = 1'b0;
        end

        // Wait for FPGA to publish the received pixel
        wait(pixel_valid == 1'b1);
        #1;
    end
endtask

// Main test sequence
initial begin

    $dumpfile("spi_slave_rx_tb.vcd");
    $dumpvars(0, spi_slave_rx_tb);

    reset_n = 0;
    spi_sck = 0;
    spi_cs_n = 1;
    spi_mosi = 0;

    errors = 0;
    total_pixels = 0;

    // Apply reset
    repeat (5) @(posedge clk);
    #1;
    reset_n = 1;

    // Allow synchronizers to settle
    repeat (5) @(posedge clk);

    // Start one complete image transfer
    spi_cs_n = 0;

    // Allow chip-select synchronization
    repeat (5) @(posedge clk);

    $display("----------------------------------");
    $display("SPI SLAVE RECEIVER TEST STARTED");
    $display("----------------------------------");

    // Send 120 rows, each containing 160 pixels
    for (y = 0; y < 120; y = y + 1) begin

        for (x = 0; x < 160; x = x + 1) begin

            // Test pattern: pixel value = X + Y
            test_data = (x + y) & 8'hFF;

            spi_send_byte(test_data);

            total_pixels = total_pixels + 1;

            // Check received pixel value
            if (pixel_data !== test_data) begin
                $display("FAIL DATA: X=%0d Y=%0d Expected=%h Got=%h",
                         x, y, test_data, pixel_data);
                errors = errors + 1;
            end

            // Check pixel coordinates
            if ((pixel_x !== x[7:0]) ||
                (pixel_y !== y[7:0])) begin

                $display("FAIL COORD: Expected X=%0d Y=%0d Got X=%0d Y=%0d",
                         x, y, pixel_x, pixel_y);
                errors = errors + 1;
            end

            // Check frame start
            if ((x == 0) && (y == 0)) begin
                if (frame_start !== 1'b1) begin
                    $display("FAIL: Frame start pulse missing");
                    errors = errors + 1;
                end
            end
            else begin
                if (frame_start !== 1'b0) begin
                    $display("FAIL: Unexpected frame start");
                    errors = errors + 1;
                end
            end

            // Check line end
            if (x == 159) begin
                if (line_end !== 1'b1) begin
                    $display("FAIL: Line end missing at row %0d", y);
                    errors = errors + 1;
                end
            end
            else begin
                if (line_end !== 1'b0) begin
                    $display("FAIL: Unexpected line end");
                    errors = errors + 1;
                end
            end

            // Check final frame pixel
            if ((x == 159) && (y == 119)) begin
                if (frame_end !== 1'b1) begin
                    $display("FAIL: Frame end missing");
                    errors = errors + 1;
                end
            end
            else begin
                if (frame_end !== 1'b0) begin
                    $display("FAIL: Unexpected frame end");
                    errors = errors + 1;
                end
            end

        end
    end

    // End SPI transfer
    spi_cs_n = 1'b1;
    spi_mosi = 0;

    repeat (10) @(posedge clk);

    $display("----------------------------------");
    $display("Total pixels received = %0d", total_pixels);

    if (errors == 0)
        $display("PASS: ALL SPI RECEIVER TESTS");
    else
        $display("FAIL: Total errors = %0d", errors);

    $display("----------------------------------");
    $display("SPI SLAVE RECEIVER TEST COMPLETE");

    $finish;
end

endmodule
