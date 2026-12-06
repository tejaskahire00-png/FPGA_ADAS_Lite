
`timescale 1ns/1ps

module adas_top_tb;

// ========================================
// INPUT AND OUTPUT SIGNALS
// ========================================

reg clk;
reg reset_n;

reg spi_sck;
reg spi_cs_n;
reg spi_mosi;

wire spi_miso;
wire spi_miso_oe;
wire clk_en;

// PLL configuration outputs
wire pll_en;
wire [5:0] pll_refdiv;
wire [11:0] pll_fbdiv;
wire [2:0] pll_postdiv1;
wire [2:0] pll_postdiv2;
wire pll_bypass;
wire pll_clk_selection;

// ========================================
// CLOCK AND IMAGE PARAMETERS
// ========================================

// System clock: 12.5 MHz
localparam HALF_CLK = 40;

// SPI clock: 500 kHz
localparam HALF_SPI = 1000;

// Chip select settling time
localparam CS_GAP = 2000;

// Image dimensions
localparam IMAGE_WIDTH = 160;
localparam IMAGE_HEIGHT = 120;
localparam TOTAL_PIXELS = 19200;

// ========================================
// IMAGE MEMORY AND TEST VARIABLES
// ========================================

reg [7:0] image_memory [0:19199];

reg [7:0] received;
reg [7:0] pixel_value;
reg [7:0] status_response;
reg [7:0] fsm_response;

reg frame_sending;
reg image_loaded;

integer i;
integer x;
integer y;

integer pixels_sent;
integer checks;
integer errors;

// ========================================
// DEVICE UNDER TEST
// ========================================

adas_top DUT (

    .clk(clk),
    .reset_n(reset_n),

    .spi_sck(spi_sck),
    .spi_cs_n(spi_cs_n),
    .spi_mosi(spi_mosi),

    .spi_miso(spi_miso),
    .spi_miso_oe(spi_miso_oe),

    .clk_en(clk_en),

    .pll_en(pll_en),
    .pll_refdiv(pll_refdiv),
    .pll_fbdiv(pll_fbdiv),
    .pll_postdiv1(pll_postdiv1),
    .pll_postdiv2(pll_postdiv2),
    .pll_bypass(pll_bypass),
    .pll_clk_selection(pll_clk_selection)

);

// ========================================
// GENERATE 12.5 MHz SYSTEM CLOCK
// ========================================

initial begin

    clk = 1'b0;

    forever #HALF_CLK clk = ~clk;

end

// ========================================
// GENERATE WAVEFORM FOR GTKWAVE
// ========================================

initial begin

    $dumpfile("adas_top_tb.vcd");

    $dumpvars(1, adas_top_tb);
    $dumpvars(1, DUT);

end

// ========================================
// TASK 1: CHECK TEST RESULT
// ========================================

task check;

    input condition;
    input [799:0] description;

    begin

        checks = checks + 1;

        if (condition !== 1'b1) begin

            errors = errors + 1;

            $display(
                "FAIL: %0s",
                description
            );

        end

        else begin

            $display(
                "PASS: %0s",
                description
            );

        end

    end

endtask

// ========================================
// TASK 2: START SPI TRANSACTION
// ========================================

task begin_spi;

    begin

        spi_sck = 1'b0;
        spi_cs_n = 1'b0;

        // Allow CS synchronizers to settle
        #CS_GAP;

    end

endtask

// ========================================
// TASK 3: END SPI TRANSACTION
// ========================================

task end_spi;

    begin

        spi_sck = 1'b0;

        // Allow final synchronized edge
        #HALF_SPI;

        spi_cs_n = 1'b1;

        #CS_GAP;

    end

endtask

// ========================================
// TASK 4: TRANSFER SPI BYTE
// ========================================

// SPI Mode 0
// MSB first
// SCK = 500 kHz

task transfer_byte;

    input [7:0] data_out;
    output [7:0] data_in;

    integer bit_index;

    begin

        data_in = 8'd0;

        for (
            bit_index = 7;
            bit_index >= 0;
            bit_index = bit_index - 1
        ) begin

            // Prepare MOSI before rising edge

            spi_mosi = data_out[bit_index];

            #HALF_SPI;

            // Rising SPI clock edge

            spi_sck = 1'b1;

            // Sample MISO

            #1;

            data_in[bit_index] = spi_miso;

            #(HALF_SPI - 1);

            // Falling SPI clock edge

            spi_sck = 1'b0;

        end

    end

endtask

// ========================================
// TASK 5: SEND COMMAND
// ========================================

task send_command;

    input [7:0] command;

    reg [7:0] ignored;

    begin

        begin_spi;

        transfer_byte(
            command,
            ignored
        );

        end_spi;

    end

endtask

// ========================================
// TASK 6: SET PIXEL THRESHOLD
// ========================================

task set_threshold;

    input [7:0] value;

    reg [7:0] ignored;

    begin

        begin_spi;

        transfer_byte(
            8'hA1,
            ignored
        );

        transfer_byte(
            value,
            ignored
        );

        end_spi;

    end

endtask

// ========================================
// TASK 7: SET VEHICLE DISTANCE
// ========================================

task set_range;

    input [9:0] value;

    reg [7:0] ignored;

    begin

        begin_spi;

        transfer_byte(
            8'hA3,
            ignored
        );

        transfer_byte(
            {6'd0, value[9:8]},
            ignored
        );

        transfer_byte(
            value[7:0],
            ignored
        );

        end_spi;

    end

endtask

// ========================================
// TASK 8: READ FPGA SNAPSHOT
// ========================================

task read_snapshot;

    input [7:0] request;
    output [7:0] response;

    begin

        // Request the required snapshot

        send_command(request);

        // Start separate SPI transaction

        begin_spi;

        transfer_byte(
            8'hA5,
            response
        );

        end_spi;

    end

endtask

// ========================================
// TASK 9: TRANSMIT ACTUAL IMAGE
// ========================================

task send_actual_frame;

    reg [7:0] ignored;

    begin

        pixels_sent = 0;

        frame_sending = 1'b1;

        $display("--------------------------------");

        $display("TRANSMITTING ACTUAL ROAD IMAGE");

        $display("--------------------------------");

        begin_spi;

        // Start image frame

        transfer_byte(
            8'hA0,
            ignored
        );

        // Transmit 160 x 120 grayscale pixels

        for (
            y = 0;
            y < IMAGE_HEIGHT;
            y = y + 1
        ) begin

            for (
                x = 0;
                x < IMAGE_WIDTH;
                x = x + 1
            ) begin

                pixel_value =
                    image_memory[
                        y * IMAGE_WIDTH + x
                    ];

                transfer_byte(
                    pixel_value,
                    ignored
                );

                pixels_sent =
                    pixels_sent + 1;

            end

            // Display progress

            if (
                (y == 29) ||
                (y == 59) ||
                (y == 89) ||
                (y == 119)
            ) begin

                $display(
                    "Rows completed=%0d Pixels=%0d",
                    y + 1,
                    pixels_sent
                );

            end

        end

        end_spi;

        frame_sending = 1'b0;

        $display(
            "IMAGE TRANSMISSION COMPLETE"
        );

        $display(
            "Total pixels transmitted = %0d",
            pixels_sent
        );

    end

endtask

// ========================================
// MAIN TEST SEQUENCE
// ========================================

initial begin

    // Initialize test variables

    errors = 0;
    checks = 0;

    i = 0;
    x = 0;
    y = 0;

    pixels_sent = 0;

    pixel_value = 8'd0;
    received = 8'd0;

    status_response = 8'd0;
    fsm_response = 8'd0;

    frame_sending = 1'b0;
    image_loaded = 1'b0;

    reset_n = 1'b1;

    spi_sck = 1'b0;
    spi_cs_n = 1'b1;
    spi_mosi = 1'b0;

    $display("--------------------------------");

    $display("ADAS LITE ACTUAL IMAGE TEST");

    $display("System Clock = 12.5 MHz");

    $display("SPI Clock = 500 kHz");

    $display("--------------------------------");

    // ====================================
    // INITIALIZE IMAGE MEMORY
    // ====================================

    for (
        i = 0;
        i < TOTAL_PIXELS;
        i = i + 1
    ) begin

        image_memory[i] = 8'bxxxxxxxx;

    end

    // ====================================
    // LOAD ACTUAL ROAD IMAGE
    // ====================================

    $readmemh(
        "sim/road_image.hex",
        image_memory
    );

    // ====================================
    // VERIFY IMAGE MEMORY
    // ====================================

    image_loaded = 1'b1;

    for (
        i = 0;
        i < TOTAL_PIXELS;
        i = i + 1
    ) begin

        if ((^image_memory[i]) === 1'bx)

            image_loaded = 1'b0;

    end

    // CHECK 1

    check(
        image_loaded === 1'b1,
        "Actual road image loaded successfully"
    );

    if (image_loaded !== 1'b1) begin

        $display(
            "FAIL: Check road_image.hex path"
        );

        $finish;

    end

    // ====================================
    // DISPLAY FINAL SCANLINE
    // ====================================

    $display("--------------------------------");

    $display("WHITE PIXELS IN FINAL SCANLINE");

    for (
        i = 0;
        i < IMAGE_WIDTH;
        i = i + 1
    ) begin

        if (
            image_memory[
                19040 + i
            ] >= 8'd180
        ) begin

            $display(
                "White pixel at x=%0d Intensity=%0d",
                i,
                image_memory[19040 + i]
            );

        end

    end

    $display("--------------------------------");

    // ====================================
    // APPLY SYSTEM RESET
    // ====================================

    #10;

    reset_n = 1'b0;

    // Hold reset for five system clocks

    repeat (5) @(negedge clk);

    reset_n = 1'b1;

    #CS_GAP;

    // ====================================
    // CHECK 2: INITIAL FSM
    // ====================================

    read_snapshot(
        8'hA4,
        received
    );

    $display(
        "Initial FSM = %02h",
        received
    );

    check(
        received === 8'h06,
        "Initial FAULT state"
    );

    // ====================================
    // CONFIGURE THRESHOLD
    // ====================================

    set_threshold(8'd180);

    $display(
        "Threshold configured to 180"
    );

    // ====================================
    // CONFIGURE SAFE VEHICLE DISTANCE
    // ====================================

    set_range(10'd300);

    $display(
        "Simulated distance = 300 cm"
    );

    // ====================================
    // CHECK 3: RANGE VALID
    // ====================================

    read_snapshot(
        8'hA4,
        received
    );

    check(
        received === 8'h46,
        "Range valid - waiting for image"
    );

    // ====================================
    // TRANSMIT COMPLETE ROAD IMAGE
    // ====================================

    send_actual_frame;

    // Allow image pipeline to settle

    #CS_GAP;

    // ====================================
    // CHECK 4: COMPLETE IMAGE TRANSMISSION
    // ====================================

    check(
        pixels_sent == TOTAL_PIXELS,
        "Complete actual image transmitted"
    );

    // ====================================
    // CHECK 5: READ STATUS REGISTER
    // ====================================

    read_snapshot(
        8'hA2,
        status_response
    );

    $display(
        "ADAS Status = %02h",
        status_response
    );

    check(
        status_response === 8'h40,
        "Frame completed - no warnings"
    );

    // ====================================
    // CHECK 6: READ FSM RESPONSE
    // ====================================

    read_snapshot(
        8'hA4,
        fsm_response
    );

    $display(
        "ADAS FSM Response = %02h",
        fsm_response
    );

    $display(
        "ADAS FSM State = %b",
        fsm_response[2:0]
    );

    check(
        fsm_response === 8'hC1,
        "Actual image detected as NORMAL"
    );

    // ====================================
    // DISPLAY FPGA DRIVING CONDITION
    // ====================================

    case (fsm_response[2:0])

        3'b000:
            $display(
                "RESULT: INIT"
            );

        3'b001:
            $display(
                "RESULT: NORMAL DRIVING"
            );

        3'b010:
            $display(
                "RESULT: LEFT DEPARTURE"
            );

        3'b011:
            $display(
                "RESULT: RIGHT DEPARTURE"
            );

        3'b100:
            $display(
                "RESULT: COLLISION CAUTION"
            );

        3'b101:
            $display(
                "RESULT: CRITICAL COLLISION"
            );

        3'b110:
            $display(
                "RESULT: SENSOR OR LANE FAULT"
            );

        default:
            $display(
                "RESULT: UNKNOWN STATE"
            );

    endcase

    // ====================================
    // FINAL TEST SUMMARY
    // ====================================

    $display("--------------------------------");

    $display("ACTUAL IMAGE TEST COMPLETE");

    $display(
        "Lane Centre = %0d",
        DUT.lane_center
    );

    $display(
        "Lateral Offset = %0d",
        DUT.center_offset
    );

    $display(
        "Total checks = %0d",
        checks
    );

    $display(
        "Total errors = %0d",
        errors
    );

    if (errors == 0)

        $display(
            "ALL ACTUAL IMAGE TESTS PASSED"
        );

    else

        $display(
            "ACTUAL IMAGE TEST FAILED"
        );

    $display("--------------------------------");

    #CS_GAP;

    $finish;

end

// ========================================
// SIMULATION WATCHDOG: 500 ms
// ========================================

initial begin

    #500000000;

    errors = errors + 1;

    $display(
        "FAIL: Simulation watchdog expired"
    );

    $finish;

end

endmodule
