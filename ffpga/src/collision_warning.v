
module collision_warning (
    input wire clk,
    input wire reset_n,

    input wire range_valid,
    input wire [9:0] range_value,

    input wire [9:0] warning_threshold,
    input wire [9:0] critical_threshold,

    output reg risk_warning,
    output reg critical_risk,
    output reg risk_valid
);

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin
        risk_warning <= 1'b0;
        critical_risk <= 1'b0;
        risk_valid <= 1'b0;
    end

    else begin

        risk_valid <= 1'b0;

        if (range_valid) begin

            // Critical collision risk
            if (range_value <= critical_threshold) begin
                risk_warning <= 1'b0;
                critical_risk <= 1'b1;
            end

            // Vehicle approaching
            else if (range_value <= warning_threshold) begin
                risk_warning <= 1'b1;
                critical_risk <= 1'b0;
            end

            // Safe distance
            else begin
                risk_warning <= 1'b0;
                critical_risk <= 1'b0;
            end

            risk_valid <= 1'b1;

        end
    end
end

endmodule
