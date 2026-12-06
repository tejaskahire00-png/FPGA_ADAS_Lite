
module pixel_threshold (
    input wire clk,
    input wire reset_n,
    input wire [7:0] pixel_in,
    input wire pixel_valid,
    input wire [7:0] threshold,
    output reg binary_pixel,
    output reg pixel_out_valid
);

always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
        binary_pixel <= 1'b0;
        pixel_out_valid <= 1'b0;
    end
    else begin
        pixel_out_valid <= pixel_valid;

        if (pixel_valid)
            binary_pixel <= (pixel_in >= threshold);
    end
end

endmodule
