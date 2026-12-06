
// ADAS Lite - Vicharak Shrike Lite
// FPGA: Renesas SLG47910
// System clock: 12.5 MHz using PLL
// Image resolution: 160 x 120
// SPI mode 0, MSB first

(* top *)
module adas_top #(

    parameter [9:0] IMAGE_CENTER = 10'd80,
    parameter [9:0] DEPARTURE_THRESHOLD = 10'd10,
    parameter [9:0] WARNING_THRESHOLD = 10'd200,
    parameter [9:0] CRITICAL_THRESHOLD = 10'd100,
    parameter [9:0] MIN_LANE_WIDTH = 10'd20,
    parameter [9:0] MAX_WHITE_PIXELS = 10'd32

)(

    // ====================================
    // EXISTING HARDWARE PORTS
    // ====================================

    (* iopad_external_pin, clkbuf_inhibit *)
    input wire clk,

    (* iopad_external_pin *)
    input wire reset_n,

    (* iopad_external_pin *)
    input wire spi_sck,

    (* iopad_external_pin *)
    input wire spi_cs_n,

    (* iopad_external_pin *)
    input wire spi_mosi,

    (* iopad_external_pin *)
    output wire spi_miso,

    (* iopad_external_pin *)
    output wire spi_miso_oe,

    (* iopad_external_pin *)
    output wire clk_en,

    // ====================================
    // NEW PLL CONTROL PORTS
    // ====================================

    (* iopad_external_pin *)
    output wire pll_en,

    (* iopad_external_pin *)
    output wire [5:0] pll_refdiv,

    (* iopad_external_pin *)
    output wire [11:0] pll_fbdiv,

    (* iopad_external_pin *)
    output wire [2:0] pll_postdiv1,

    (* iopad_external_pin *)
    output wire [2:0] pll_postdiv2,

    (* iopad_external_pin *)
    output wire pll_bypass,

    (* iopad_external_pin *)
    output wire pll_clk_selection

);

// ========================================
// OSCILLATOR AND PLL CONFIGURATION
// ========================================

// Enable internal 50 MHz oscillator

assign clk_en = 1'b1;

// PLL output frequency:
// (50 * 21) / (2 * 7 * 6) = 12.5 MHz

assign pll_en = 1'b1;

assign pll_refdiv = 6'd2;

assign pll_fbdiv = 12'd21;

assign pll_postdiv1 = 3'd7;

assign pll_postdiv2 = 3'd6;

assign pll_bypass = 1'b0;

assign pll_clk_selection = 1'b0;

// SPI MISO output enable

assign spi_miso_oe = ~spi_cs_n;

// ========================================
// 1. SPI RECEIVER
// ========================================

wire [7:0] rx_data;

wire rx_valid;

spi_slave_rx u_rx (

    .clk(clk),
    .reset_n(reset_n),

    .spi_sck(spi_sck),
    .spi_cs_n(spi_cs_n),
    .spi_mosi(spi_mosi),

    .pixel_data(rx_data),
    .pixel_valid(rx_valid),

    .pixel_x(),
    .pixel_y(),

    .frame_start(),
    .line_end(),
    .frame_end()

);

// ========================================
// 2. COMMAND DECODER
// ========================================

wire [7:0] pixel_data;
wire [7:0] threshold;

wire pixel_valid;
wire frame_start;
wire frame_active;
wire frame_done;

wire status_request;
wire decoder_error;

reg threshold_pending;

reg [1:0] range_phase;
reg [1:0] range_hi;

reg range_hi_ok;

reg [9:0] range_value;

reg range_valid;
reg range_error;

reg error_latched;

reg select_fsm;

reg [7:0] fsm_snapshot;

wire [2:0] current_state;

reg lane_seen;
reg range_seen;

wire extension_command =

    (rx_data == 8'hA3) ||
    (rx_data == 8'hA4) ||
    (rx_data == 8'hA5);

wire decoder_rx_valid =

    rx_valid &&
    (range_phase == 2'd0) &&
    (frame_active ||
     threshold_pending ||
     !extension_command);

command_decoder u_decoder (

    .clk(clk),
    .reset_n(reset_n),

    .rx_data(rx_data),
    .rx_valid(decoder_rx_valid),

    .pixel_data(pixel_data),
    .pixel_valid(pixel_valid),

    .frame_start(frame_start),
    .frame_active(frame_active),
    .frame_done(frame_done),

    .threshold(threshold),

    .status_request(status_request),
    .command_error(decoder_error)

);

// ========================================
// EXTENDED SPI COMMAND HANDLING
// ========================================

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        threshold_pending <= 1'b0;

        range_phase <= 2'd0;
        range_hi <= 2'd0;

        range_hi_ok <= 1'b0;

        range_value <= 10'd0;

        range_valid <= 1'b0;
        range_error <= 1'b0;

        select_fsm <= 1'b0;

        fsm_snapshot <= 8'd0;

    end

    else begin

        range_valid <= 1'b0;
        range_error <= 1'b0;

        if (rx_valid) begin

            if (range_phase == 2'd1) begin

                range_hi <= rx_data[1:0];

                range_hi_ok <=
                    (rx_data[7:2] == 6'd0);

                range_phase <= 2'd2;

            end

            else if (range_phase == 2'd2) begin

                range_phase <= 2'd0;

                if (range_hi_ok) begin

                    range_value <= {
                        range_hi,
                        rx_data
                    };

                    range_valid <= 1'b1;

                end

                else begin

                    range_error <= 1'b1;

                end

            end

            else if (threshold_pending) begin

                threshold_pending <= 1'b0;

            end

            else if (!frame_active) begin

                case (rx_data)

                    8'hA1:
                        threshold_pending <= 1'b1;

                    8'hA2:
                        select_fsm <= 1'b0;

                    8'hA3:
                        range_phase <= 2'd1;

                    8'hA4: begin

                        select_fsm <= 1'b1;

                        fsm_snapshot <= {

                            lane_seen,
                            range_seen,
                            error_latched,
                            2'b00,
                            current_state

                        };

                    end

                    default: begin
                    end

                endcase

            end

        end

    end

end

// ========================================
// ERROR LATCH
// ========================================

always @(posedge clk or negedge reset_n) begin

    if (!reset_n)

        error_latched <= 1'b0;

    else if (decoder_error || range_error)

        error_latched <= 1'b1;

    else if (frame_start)

        error_latched <= 1'b0;

end

// ========================================
// 3. PIXEL COORDINATE GENERATOR
// ========================================

wire [9:0] pixel_x;

wire [6:0] pixel_y;

wire line_end;
wire frame_end;

pixel_coordinate_generator u_coordinates (

    .clk(clk),
    .reset_n(reset_n),

    .pixel_valid(pixel_valid),

    .pixel_x(pixel_x),
    .pixel_y(pixel_y),

    .line_end(line_end),
    .frame_end(frame_end)

);

// ========================================
// 4. PIXEL THRESHOLDING
// ========================================

wire binary_pixel;

wire pixel_out_valid;

reg [9:0] x_aligned;

reg line_end_aligned;

reg frame_end_aligned;

pixel_threshold u_threshold (

    .clk(clk),
    .reset_n(reset_n),

    .pixel_in(pixel_data),

    .pixel_valid(pixel_valid),

    .threshold(threshold),

    .binary_pixel(binary_pixel),

    .pixel_out_valid(pixel_out_valid)

);

// Align pixel coordinates with
// registered threshold output

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        x_aligned <= 10'd0;

        line_end_aligned <= 1'b0;

        frame_end_aligned <= 1'b0;

    end

    else begin

        if (pixel_valid)

            x_aligned <= pixel_x;

        line_end_aligned <= line_end;

        frame_end_aligned <= frame_end;

    end

end

// ========================================
// 5. WHITE PIXEL COUNTER
// ========================================

wire [9:0] line_pixel_count;

wire [9:0] left_boundary;

wire [9:0] right_boundary;

wire count_valid;

wire boundary_valid;

line_pixel_counter u_counter (

    .clk(clk),
    .reset_n(reset_n),

    .binary_pixel(binary_pixel),

    .pixel_valid(pixel_out_valid),

    .line_end(line_end_aligned),

    .line_pixel_count(line_pixel_count),

    .count_valid(count_valid)

);

// ========================================
// 6. LANE BOUNDARY DETECTOR
// ========================================

// Source file:
// lane_boundry_detector.v

lane_boundary_detector u_boundary (

    .clk(clk),
    .reset_n(reset_n),

    .binary_pixel(binary_pixel),

    .pixel_valid(pixel_out_valid),

    .pixel_x(x_aligned),

    .line_end(line_end_aligned),

    .left_boundary(left_boundary),

    .right_boundary(right_boundary),

    .boundary_valid(boundary_valid)

);

// ========================================
// FINAL SCANLINE VALIDATION
// ========================================

reg final_row_result;

reg lane_result_due;

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        final_row_result <= 1'b0;

        lane_result_due <= 1'b0;

    end

    else begin

        final_row_result <= frame_end_aligned;

        lane_result_due <= final_row_result;

    end

end

wire [9:0] lane_width =

    right_boundary - left_boundary;

wire qualified_boundary =

    final_row_result &&

    boundary_valid &&

    count_valid &&

    (line_pixel_count >= 10'd2) &&

    (line_pixel_count <= MAX_WHITE_PIXELS) &&

    (right_boundary > left_boundary) &&

    (lane_width >= MIN_LANE_WIDTH);

// ========================================
// 7. LANE DEPARTURE DETECTION
// ========================================

wire [9:0] lane_center;

wire signed [10:0] center_offset;

wire departure_flag;

wire departure_valid;

reg left_lane_flag;

reg right_lane_flag;

reg lane_departure_latched;

lane_departure u_departure (

    .clk(clk),

    .reset_n(reset_n),

    .left_boundary(left_boundary),

    .right_boundary(right_boundary),

    .boundary_valid(qualified_boundary),

    .image_center(IMAGE_CENTER),

    .departure_threshold(DEPARTURE_THRESHOLD),

    .lane_center(lane_center),

    .center_offset(center_offset),

    .departure_detected(departure_flag),

    .departure_valid(departure_valid)

);

// Positive offset: vehicle left
// Negative offset: vehicle right

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        lane_seen <= 1'b0;

        lane_departure_latched <= 1'b0;

        left_lane_flag <= 1'b0;

        right_lane_flag <= 1'b0;

    end

    else if (lane_result_due) begin

        lane_seen <= departure_valid;

        lane_departure_latched <=

            departure_valid &&
            departure_flag;

        left_lane_flag <=

            departure_valid &&
            departure_flag &&
            (center_offset > 11'sd0);

        right_lane_flag <=

            departure_valid &&
            departure_flag &&
            (center_offset < 11'sd0);

    end

end

// ========================================
// 8. COLLISION WARNING
// ========================================

wire risk_warning_raw;

wire critical_risk_raw;

wire risk_valid;

collision_warning u_collision (

    .clk(clk),

    .reset_n(reset_n),

    .range_valid(range_valid),

    .range_value(range_value),

    .warning_threshold(WARNING_THRESHOLD),

    .critical_threshold(CRITICAL_THRESHOLD),

    .risk_warning(risk_warning_raw),

    .critical_risk(critical_risk_raw),

    .risk_valid(risk_valid)

);

always @(posedge clk or negedge reset_n) begin

    if (!reset_n)

        range_seen <= 1'b0;

    else if (range_error)

        range_seen <= 1'b0;

    else if (risk_valid)

        range_seen <= 1'b1;

end

wire risk_warning =

    range_seen && risk_warning_raw;

wire critical_risk =

    range_seen && critical_risk_raw;

// ========================================
// 9. CENTRAL ADAS FSM
// ========================================

// FSM priorities:
// FAULT > CRITICAL > CAUTION >
// LEFT > RIGHT > NORMAL

wire data_valid =

    lane_seen &&
    range_seen &&
    !error_latched;

adas_fsm u_fsm (

    .clk(clk),

    .reset_n(reset_n),

    .init_done(1'b1),

    .data_valid(data_valid),

    .left_lane_flag(left_lane_flag),

    .right_lane_flag(right_lane_flag),

    .risk_warning(risk_warning),

    .critical_risk(critical_risk),

    .current_state(current_state)

);

// ========================================
// 10. STATUS REGISTER
// ========================================

wire [7:0] status_data;

wire status_valid;

status_register u_status (

    .clk(clk),

    .reset_n(reset_n),

    .status_request(status_request),

    .frame_start(frame_start),

    .frame_active(frame_active),

    .frame_done(frame_done),

    .lane_departure(lane_departure_latched),

    .critical_risk(critical_risk),

    .risk_warning(risk_warning),

    .left_lane_flag(left_lane_flag),

    .right_lane_flag(right_lane_flag),

    .command_error(error_latched),

    .status_data(status_data),

    .status_valid(status_valid)

);

// ========================================
// 11. SPI TRANSMITTER
// ========================================

wire [7:0] tx_data =

    select_fsm ?
    fsm_snapshot :
    status_data;

spi_slave_tx u_tx (

    .clk(clk),

    .reset_n(reset_n),

    .spi_sck(spi_sck),

    .spi_cs_n(spi_cs_n),

    .spi_miso(spi_miso),

    .tx_data(tx_data),

    .tx_done()

);

endmodule
