
`timescale 1ns/1ps

module command_decoder_tb;

reg clk;
reg reset_n;

reg [7:0] rx_data;
reg rx_valid;

wire [7:0] pixel_data;
wire pixel_valid;

wire frame_start;
wire frame_active;
wire frame_done;

wire [7:0] threshold;

wire status_request;
wire command_error;

integer error_count;
integer pixel_count;
integer i;

command_decoder DUT (

    .clk(clk),
    .reset_n(reset_n),

    .rx_data(rx_data),
    .rx_valid(rx_valid),

    .pixel_data(pixel_data),
    .pixel_valid(pixel_valid),

    .frame_start(frame_start),
    .frame_active(frame_active),
    .frame_done(frame_done),

    .threshold(threshold),

    .status_request(status_request),
    .command_error(command_error)

);

// Generate 50 MHz clock
initial begin

    $dumpfile("command_decoder_tb.vcd");
    $dumpvars(0, command_decoder_tb);

    clk = 0;

    forever #10 clk = ~clk;

end

// Send one byte to decoder
task send_byte;

    input [7:0] data;

    begin

        @(negedge clk);

        rx_data = data;
        rx_valid = 1'b1;

        @(posedge clk);
        #1;

    end

endtask

// Stop byte transmission
task stop_byte;

    begin

        @(negedge clk);

        rx_valid = 1'b0;
        rx_data = 8'd0;

    end

endtask

initial begin

    reset_n = 0;
    rx_data = 0;
    rx_valid = 0;

    error_count = 0;
    pixel_count = 0;

    // Reset
    repeat (2) @(posedge clk);
    #1;

    reset_n = 1;

    // --------------------------------
    // TEST 1: Threshold configuration
    // --------------------------------

    send_byte(8'hA1);
    stop_byte();

    send_byte(8'd100);
    stop_byte();

    if (threshold !== 8'd100) begin

        $display("FAIL: Threshold configuration");

        error_count = error_count + 1;

    end

    else begin

        $display("PASS: Threshold configuration");

    end

    // --------------------------------
    // TEST 2: Status request
    // --------------------------------

    send_byte(8'hA2);

    if (status_request !== 1'b1) begin

        $display("FAIL: Status request");

        error_count = error_count + 1;

    end

    else begin

        $display("PASS: Status request");

    end

    stop_byte();

    // --------------------------------
    // TEST 3: Invalid command
    // --------------------------------

    send_byte(8'hFF);

    if (command_error !== 1'b1) begin

        $display("FAIL: Invalid command");

        error_count = error_count + 1;

    end

    else begin

        $display("PASS: Invalid command");

    end

    stop_byte();

    // --------------------------------
    // TEST 4: Frame start
    // --------------------------------

    send_byte(8'hA0);

    if (frame_start !== 1'b1 ||
        frame_active !== 1'b1) begin

        $display("FAIL: Frame start");

        error_count = error_count + 1;

    end

    else begin

        $display("PASS: Frame start");

    end

    stop_byte();

    // --------------------------------
    // TEST 5: First pixel reception
    // --------------------------------

    send_byte(8'd50);

    if (pixel_valid !== 1'b1 ||
        pixel_data !== 8'd50) begin

        $display("FAIL: First pixel reception");

        error_count = error_count + 1;

    end

    else begin

        $display("PASS: First pixel reception");

    end

    pixel_count = pixel_count + 1;

    stop_byte();

    // --------------------------------
    // TEST 6: Remaining image pixels
    // --------------------------------

    for (i = 1; i < 19200; i = i + 1) begin

        send_byte(i % 256);

        if (pixel_valid !== 1'b1) begin

            $display("FAIL: Pixel valid at count %d", i);

            error_count = error_count + 1;

        end

        if (pixel_data !== (i % 256)) begin

            $display("FAIL: Pixel data at count %d", i);

            error_count = error_count + 1;

        end

        pixel_count = pixel_count + 1;

        if (i == 19199) begin

            if (frame_done !== 1'b1 ||
                frame_active !== 1'b0) begin

                $display("FAIL: Frame completion");

                error_count = error_count + 1;

            end

            else begin

                $display("PASS: Frame completion");

            end

        end

        else begin

            if (frame_done !== 1'b0) begin

                $display("FAIL: Early frame completion");

                error_count = error_count + 1;

            end

        end

        stop_byte();

    end

    // --------------------------------
    // TEST 7: Frame inactive
    // --------------------------------

    if (frame_active !== 1'b0) begin

        $display("FAIL: Frame active after completion");

        error_count = error_count + 1;

    end

    else begin

        $display("PASS: Frame inactive after completion");

    end

    // --------------------------------
    // FINAL REPORT
    // --------------------------------

    $display("----------------------------------------");

    $display("COMMAND DECODER TEST COMPLETE");

    $display("Total pixels received = %d", pixel_count);

    $display("Total errors = %d", error_count);

    $display("----------------------------------------");

    if (error_count == 0)

        $display("ALL TESTS PASSED");

    else

        $display("TEST FAILED");

    $finish;

end

endmodule
