
module line_pixel_counter (
    input wire clk,
    input wire reset_n,
    input wire binary_pixel,
    input wire pixel_valid,
    input wire line_end,
    output reg [9:0] line_pixel_count,
    output reg count_valid
);

reg [9:0] pixel_count;

always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
        pixel_count <= 10'd0;
        line_pixel_count <= 10'd0;
        count_valid <= 1'b0;
    end
    else begin
        count_valid <= 1'b0;

        if (pixel_valid && binary_pixel)
            pixel_count <= pixel_count + 1'b1;

        if (line_end) begin
            line_pixel_count <= pixel_count +
                ((pixel_valid && binary_pixel) ? 10'd1 : 10'd0);

            pixel_count <= 10'd0;
            count_valid <= 1'b1;
        end
    end
end

endmodule
