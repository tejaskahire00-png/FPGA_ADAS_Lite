
module spi_slave_rx #(
    parameter IMG_WIDTH  = 160,
    parameter IMG_HEIGHT = 120
)(
    input wire clk,
    input wire reset_n,

    // SPI inputs from RP2040
    input wire spi_sck,
    input wire spi_cs_n,
    input wire spi_mosi,

    // Received pixel interface
    output reg [7:0] pixel_data,
    output reg pixel_valid,

    // Image coordinates
    output reg [7:0] pixel_x,
    output reg [7:0] pixel_y,

    // Frame and line indicators
    output reg frame_start,
    output reg line_end,
    output reg frame_end
);

// Synchronizers for asynchronous SPI signals
reg [1:0] sck_sync;
reg [1:0] cs_sync;
reg [1:0] mosi_sync;

reg sck_prev;
reg cs_prev;

// SPI reception registers
reg [7:0] shift_reg;
reg [2:0] bit_count;

// Image position counters
reg [7:0] x_count;
reg [7:0] y_count;

// Detect synchronized SPI clock rising edge
wire sck_rising = sck_sync[1] & ~sck_prev;

// Detect chip-select falling edge
wire cs_falling = cs_prev & ~cs_sync[1];

// Synchronize incoming SPI signals
always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
        sck_sync  <= 2'b00;
        cs_sync   <= 2'b11;
        mosi_sync <= 2'b00;
        sck_prev  <= 1'b0;
        cs_prev   <= 1'b1;
    end
    else begin
        sck_sync  <= {sck_sync[0], spi_sck};
        cs_sync   <= {cs_sync[0], spi_cs_n};
        mosi_sync <= {mosi_sync[0], spi_mosi};

        sck_prev <= sck_sync[1];
        cs_prev  <= cs_sync[1];
    end
end

// SPI Mode 0 receiver and image coordinate generator
always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
        shift_reg   <= 8'd0;
        bit_count   <= 3'd0;

        pixel_data  <= 8'd0;
        pixel_valid <= 1'b0;

        x_count     <= 8'd0;
        y_count     <= 8'd0;
        pixel_x     <= 8'd0;
        pixel_y     <= 8'd0;

        frame_start <= 1'b0;
        line_end    <= 1'b0;
        frame_end   <= 1'b0;
    end
    else begin
        // Default: all event signals are one-clock pulses
        pixel_valid <= 1'b0;
        frame_start <= 1'b0;
        line_end    <= 1'b0;
        frame_end   <= 1'b0;

        // A new frame begins when CS goes low
        if (cs_falling) begin
            bit_count <= 3'd0;
            shift_reg <= 8'd0;
            x_count   <= 8'd0;
            y_count   <= 8'd0;
        end

        // Ignore SPI activity while chip select is inactive
        else if (cs_sync[1]) begin
            bit_count <= 3'd0;
        end

        // Mode 0: sample MOSI on SCK rising edge
        else if (sck_rising) begin
            shift_reg <= {shift_reg[6:0], mosi_sync[1]};

            if (bit_count == 3'd7) begin
                // Complete 8-bit pixel received
                pixel_data  <= {shift_reg[6:0], mosi_sync[1]};
                pixel_valid <= 1'b1;

                // Publish coordinates of this pixel
                pixel_x <= x_count;
                pixel_y <= y_count;

                // First pixel of the frame
                if ((x_count == 0) && (y_count == 0))
                    frame_start <= 1'b1;

                // Last pixel of a row
                if (x_count == IMG_WIDTH - 1)
                    line_end <= 1'b1;

                // Last pixel of the complete frame
                if ((x_count == IMG_WIDTH - 1) &&
                    (y_count == IMG_HEIGHT - 1)) begin
                    frame_end <= 1'b1;
                    x_count <= 8'd0;
                    y_count <= 8'd0;
                end
                else if (x_count == IMG_WIDTH - 1) begin
                    x_count <= 8'd0;
                    y_count <= y_count + 1'b1;
                end
                else begin
                    x_count <= x_count + 1'b1;
                end

                bit_count <= 3'd0;
            end
            else begin
                bit_count <= bit_count + 1'b1;
            end
        end
    end
end

endmodule
