
module lane_boundary_detector (

    input wire clk,
    input wire reset_n,

    input wire binary_pixel,
    input wire pixel_valid,
    input wire [9:0] pixel_x,
    input wire line_end,

    output reg [9:0] left_boundary,
    output reg [9:0] right_boundary,
    output reg boundary_valid

);

// Internal working registers
reg [9:0] left_work;
reg [9:0] right_work;
reg seen_white;

// Single-clock lane boundary detection
always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        left_work      <= 10'd0;
        right_work     <= 10'd0;

        left_boundary  <= 10'd0;
        right_boundary <= 10'd0;

        seen_white     <= 1'b0;
        boundary_valid <= 1'b0;

    end
    else begin

        boundary_valid <= 1'b0;

        // End of current image row
        if (line_end) begin

            // Include the final pixel of the row
            if (pixel_valid && binary_pixel) begin

                left_boundary <= seen_white ?
                                 left_work : pixel_x;

                right_boundary <= pixel_x;
                boundary_valid <= 1'b1;

            end

            // Publish previously detected boundaries
            else if (seen_white) begin

                left_boundary  <= left_work;
                right_boundary <= right_work;
                boundary_valid <= 1'b1;

            end

            // Prepare for the next row
            left_work  <= 10'd0;
            right_work <= 10'd0;
            seen_white <= 1'b0;

        end

        // Process valid white pixels
        else if (pixel_valid && binary_pixel) begin

            // First white pixel
            if (!seen_white) begin

                left_work  <= pixel_x;
                seen_white <= 1'b1;

            end

            // Latest white pixel
            right_work <= pixel_x;

        end

    end

end

endmodule
