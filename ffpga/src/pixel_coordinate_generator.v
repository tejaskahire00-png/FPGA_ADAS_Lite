
module pixel_coordinate_generator (
    input wire clk,
    input wire reset_n,
    input wire pixel_valid,

    output reg [9:0] pixel_x,
    output reg [6:0] pixel_y,
    output wire line_end,
    output wire frame_end
);

localparam IMAGE_WIDTH  = 160;
localparam IMAGE_HEIGHT = 120;

assign line_end = pixel_valid && (pixel_x == IMAGE_WIDTH - 1);

assign frame_end = pixel_valid &&
                   (pixel_x == IMAGE_WIDTH - 1) &&
                   (pixel_y == IMAGE_HEIGHT - 1);

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin
        pixel_x <= 10'd0;
        pixel_y <= 7'd0;
    end

    else if (pixel_valid) begin

        if (pixel_x == IMAGE_WIDTH - 1) begin

            pixel_x <= 10'd0;

            if (pixel_y == IMAGE_HEIGHT - 1)
                pixel_y <= 7'd0;
            else
                pixel_y <= pixel_y + 1'b1;

        end

        else begin
            pixel_x <= pixel_x + 1'b1;
        end

    end

end

endmodule
