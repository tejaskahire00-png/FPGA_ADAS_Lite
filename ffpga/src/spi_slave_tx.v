
`timescale 1ns/1ps

module spi_slave_tx (

    // FPGA system clock - 12.5 MHz
    input wire clk,
    input wire reset_n,

    // SPI interface
    input wire spi_sck,
    input wire spi_cs_n,

    output wire spi_miso,

    // Status byte from status register
    input wire [7:0] tx_data,

    // Transmission completion
    output reg tx_done

);

// ========================================
// SPI INPUT SYNCHRONIZERS
// ========================================

reg [1:0] sck_sync;
reg [1:0] cs_sync;

reg sck_prev;
reg cs_prev;

// ========================================
// TRANSMISSION REGISTERS
// ========================================

reg [7:0] tx_latched;
reg [3:0] bit_count;

// ========================================
// SPI EDGE DETECTION
// ========================================

wire sck_rising =
    sck_sync[1] & ~sck_prev;

wire sck_falling =
    ~sck_sync[1] & sck_prev;

wire cs_falling =
    ~cs_sync[1] & cs_prev;

// ========================================
// SYNCHRONIZE ASYNCHRONOUS SPI INPUTS
// ========================================

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        sck_sync <= 2'b00;
        cs_sync  <= 2'b11;

        sck_prev <= 1'b0;
        cs_prev  <= 1'b1;

    end

    else begin

        sck_sync <= {
            sck_sync[0],
            spi_sck
        };

        cs_sync <= {
            cs_sync[0],
            spi_cs_n
        };

        sck_prev <= sck_sync[1];
        cs_prev  <= cs_sync[1];

    end

end

// ========================================
// SINGLE-CLOCK SPI TRANSMITTER
// ========================================

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        tx_latched <= 8'h00;
        bit_count  <= 4'd0;
        tx_done    <= 1'b0;

    end

    else begin

        // Default: completion is a
        // single-system-clock pulse
        tx_done <= 1'b0;

        // Start of a new SPI transaction
        if (cs_falling) begin

            tx_latched <= tx_data;
            bit_count  <= 4'd0;

        end

        // Chip select inactive
        else if (cs_sync[1]) begin

            bit_count <= 4'd0;

        end

        else begin

            // Master samples MISO on
            // the rising SPI clock edge

            if (sck_rising &&
                bit_count == 4'd7) begin

                tx_done <= 1'b1;

            end

            // Prepare next bit after
            // falling SPI clock edge

            if (sck_falling &&
                bit_count < 4'd8) begin

                bit_count <= bit_count + 1'b1;

            end

        end

    end

end

// ========================================
// SPI MODE 0, MSB FIRST
// ========================================

// First bit becomes available after
// synchronized chip-select detection.
//
// Master must provide sufficient
// CS-to-first-SCK setup time.

assign spi_miso =

    (!spi_cs_n && !cs_sync[1] &&
     bit_count < 4'd8)

    ? tx_latched[3'd7 - bit_count[2:0]]

    : 1'b0;

endmodule
