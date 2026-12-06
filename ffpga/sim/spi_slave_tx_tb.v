
`timescale 1ns/1ps

module spi_slave_tx_tb;

// ========================================
// INPUTS AND OUTPUTS
// ========================================

reg clk;
reg reset_n;

reg spi_sck;
reg spi_cs_n;

reg [7:0] tx_data;

wire spi_miso;
wire tx_done;

reg [7:0] received_data;

integer errors;
integer checks;
integer i;
integer done_count;
integer done_before;

// ========================================
// CLOCK CONFIGURATION
// ========================================

// FPGA system clock: 12.5 MHz
// Period = 80 ns

localparam HALF_CLK = 40;

// SPI clock: 500 kHz
// Period = 2000 ns

localparam HALF_SPI = 1000;

// Chip select setup and recovery time

localparam CS_GAP = 2000;

// ========================================
// DEVICE UNDER TEST
// ========================================

spi_slave_tx DUT (

    .clk(clk),

    .reset_n(reset_n),

    .spi_sck(spi_sck),

    .spi_cs_n(spi_cs_n),

    .spi_miso(spi_miso),

    .tx_data(tx_data),

    .tx_done(tx_done)

);

// ========================================
// GENERATE SYSTEM CLOCK
// ========================================

initial begin

    clk = 1'b0;

    forever #HALF_CLK clk = ~clk;

end

// ========================================
// MONITOR TX COMPLETION PULSES
// ========================================

// tx_done is asserted for one system
// clock cycle in the updated transmitter.

always @(posedge clk or negedge reset_n) begin

    if (!reset_n)

        done_count <= 0;

    else if (tx_done)

        done_count <= done_count + 1;

end

// ========================================
// READ ONE SPI BYTE
// ========================================

task read_byte;

    input [7:0] expected_data;

    begin

        received_data = 8'h00;

        done_before = done_count;

        // Ensure SPI Mode 0 idle condition

        spi_sck = 1'b0;
        spi_cs_n = 1'b1;

        #CS_GAP;

        // Start SPI transaction

        spi_cs_n = 1'b0;

        // Allow chip-select synchronization
        // and transmission register loading

        #CS_GAP;

        // Receive 8 bits, MSB first

        for (i = 0; i < 8; i = i + 1) begin

            #HALF_SPI;

            // Rising edge:
            // Master samples MISO

            spi_sck = 1'b1;

            #1;

            received_data = {

                received_data[6:0],

                spi_miso

            };

            #(HALF_SPI - 1);

            // Falling edge:
            // Slave prepares next bit

            spi_sck = 1'b0;

        end

        // Allow final synchronized events
        // and tx_done monitoring to complete

        #CS_GAP;

        // =================================
        // CHECK 1: RECEIVED BYTE
        // =================================

        checks = checks + 1;

        if (received_data !== expected_data) begin

            $display(
                "FAIL: Expected=%h Received=%h",
                expected_data,
                received_data
            );

            errors = errors + 1;

        end

        else begin

            $display(
                "PASS: Expected=%h Received=%h",
                expected_data,
                received_data
            );

        end

        // =================================
        // CHECK 2: TX COMPLETION
        // =================================

        checks = checks + 1;

        if (done_count !== (done_before + 1)) begin

            $display(
                "FAIL: Expected one tx_done pulse"
            );

            $display(
                "Observed pulses = %0d",
                done_count - done_before
            );

            errors = errors + 1;

        end

        else begin

            $display(
                "PASS: One tx_done pulse detected"
            );

        end

        // End SPI transaction

        spi_cs_n = 1'b1;

        #CS_GAP;

        // =================================
        // CHECK 3: MISO IDLE CONDITION
        // =================================

        checks = checks + 1;

        if (spi_miso !== 1'b0) begin

            $display("FAIL: MISO idle condition");

            errors = errors + 1;

        end

        else begin

            $display("PASS: MISO idle condition");

        end

    end

endtask

// ========================================
// MAIN TEST SEQUENCE
// ========================================

initial begin

    $dumpfile("spi_slave_tx_tb.vcd");

    $dumpvars(0, spi_slave_tx_tb);

    // Initialize inputs

    reset_n = 1'b1;

    spi_sck = 1'b0;

    spi_cs_n = 1'b1;

    tx_data = 8'h00;

    received_data = 8'h00;

    errors = 0;

    checks = 0;

    i = 0;

    done_before = 0;

    // Apply reset

    #10;

    reset_n = 1'b0;

    repeat (5) @(negedge clk);

    reset_n = 1'b1;

    #CS_GAP;

    $display("--------------------------------");

    $display("SPI SLAVE TX TEST STARTED");

    $display("System Clock: 12.5 MHz");

    $display("SPI Clock: 500 kHz");

    $display("SPI Mode: 0");

    $display("--------------------------------");

    // ====================================
    // TEST 1: LANE DEPARTURE PATTERN
    // ====================================

    $display("TEST 1: Transmit AC");

    tx_data = 8'hAC;

    read_byte(8'hAC);

    // ====================================
    // TEST 2: COLLISION WARNING PATTERN
    // ====================================

    $display("TEST 2: Transmit 53");

    tx_data = 8'h53;

    read_byte(8'h53);

    // ====================================
    // TEST 3: MSB HIGH
    // ====================================

    $display("TEST 3: Transmit 80");

    tx_data = 8'h80;

    read_byte(8'h80);

    // ====================================
    // TEST 4: ALL BITS LOW
    // ====================================

    $display("TEST 4: Transmit 00");

    tx_data = 8'h00;

    read_byte(8'h00);

    // ====================================
    // TEST 5: ALL BITS HIGH
    // ====================================

    $display("TEST 5: Transmit FF");

    tx_data = 8'hFF;

    read_byte(8'hFF);

    // ====================================
    // TEST 6: ACTUAL ADAS STATUS RESPONSE
    // ====================================

    $display("TEST 6: Transmit 40");

    tx_data = 8'h40;

    read_byte(8'h40);

    // ====================================
    // TEST 7: ACTUAL ADAS FSM RESPONSE
    // ====================================

    $display("TEST 7: Transmit C1");

    tx_data = 8'hC1;

    read_byte(8'hC1);

    // ====================================
    // FINAL TEST SUMMARY
    // ====================================

    $display("--------------------------------");

    $display("SPI SLAVE TX TEST COMPLETE");

    $display("Total Checks = %0d", checks);

    $display("Total Errors = %0d", errors);

    $display("TX Done Pulses = %0d", done_count);

    $display("--------------------------------");

    if (errors == 0)

        $display("ALL TESTS PASSED");

    else

        $display("SOME TESTS FAILED");

    $finish;

end

// ========================================
// SIMULATION WATCHDOG
// ========================================

// Maximum simulation duration: 1 ms

initial begin

    #1000000;

    $display("FAIL: Simulation watchdog expired");

    $finish;

end

endmodule
