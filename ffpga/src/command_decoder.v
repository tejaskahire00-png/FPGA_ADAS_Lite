
module command_decoder (
    input wire clk,
    input wire reset_n,

    // SPI receiver interface
    input wire [7:0] rx_data,
    input wire rx_valid,

    // Image pixel output
    output reg [7:0] pixel_data,
    output reg pixel_valid,

    // Frame control
    output reg frame_start,
    output reg frame_active,
    output reg frame_done,

    // Configuration
    output reg [7:0] threshold,

    // Status request
    output reg status_request,

    // Error indication
    output reg command_error
);

localparam IMAGE_WIDTH  = 160;
localparam IMAGE_HEIGHT = 120;
localparam TOTAL_PIXELS = IMAGE_WIDTH * IMAGE_HEIGHT;

localparam CMD_START_FRAME    = 8'hA0;
localparam CMD_SET_THRESHOLD  = 8'hA1;
localparam CMD_REQUEST_STATUS = 8'hA2;

localparam IDLE = 1'b0;
localparam GET_THRESHOLD = 1'b1;

reg state;
reg [14:0] pixel_count;

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        state <= IDLE;
        pixel_count <= 15'd0;

        pixel_data <= 8'd0;
        pixel_valid <= 1'b0;

        frame_start <= 1'b0;
        frame_active <= 1'b0;
        frame_done <= 1'b0;

        threshold <= 8'd128;

        status_request <= 1'b0;
        command_error <= 1'b0;

    end

    else begin

        // Default pulse outputs
        pixel_valid <= 1'b0;
        frame_start <= 1'b0;
        frame_done <= 1'b0;
        status_request <= 1'b0;
        command_error <= 1'b0;

        if (rx_valid) begin

            // Receive threshold value
            if (state == GET_THRESHOLD) begin

                threshold <= rx_data;
                state <= IDLE;

            end

            // Receive image pixels
            else if (frame_active) begin

                pixel_data <= rx_data;
                pixel_valid <= 1'b1;

                if (pixel_count == TOTAL_PIXELS - 1) begin

                    pixel_count <= 15'd0;
                    frame_active <= 1'b0;
                    frame_done <= 1'b1;

                end

                else begin
                    pixel_count <= pixel_count + 1'b1;
                end

            end

            // Decode commands
            else begin

                case (rx_data)

                    CMD_START_FRAME: begin

                        pixel_count <= 15'd0;
                        frame_active <= 1'b1;
                        frame_start <= 1'b1;

                    end

                    CMD_SET_THRESHOLD: begin

                        state <= GET_THRESHOLD;

                    end

                    CMD_REQUEST_STATUS: begin

                        status_request <= 1'b1;

                    end

                    default: begin

                        command_error <= 1'b1;

                    end

                endcase

            end

        end

    end

end

endmodule
