
module status_register (
    input wire clk,
    input wire reset_n,

    input wire status_request,

    input wire frame_start,
    input wire frame_active,
    input wire frame_done,

    input wire lane_departure,
    input wire critical_risk,
    input wire risk_warning,

    input wire left_lane_flag,
    input wire right_lane_flag,
    input wire command_error,

    output reg [7:0] status_data,
    output reg status_valid
);

reg frame_done_latched;

always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
        frame_done_latched <= 1'b0;
        status_data <= 8'd0;
        status_valid <= 1'b0;
    end
    else begin

        status_valid <= 1'b0;

        // Clear previous frame completion status
        // when a new frame starts
        if (frame_start)
            frame_done_latched <= 1'b0;

        // Remember that a frame has completed
        if (frame_done)
            frame_done_latched <= 1'b1;

        // Capture the current ADAS status
        // when RP2040 requests it
        if (status_request) begin

            status_data <= {
                frame_active,
                frame_done_latched | frame_done,
                lane_departure,
                critical_risk,
                risk_warning,
                left_lane_flag,
                right_lane_flag,
                command_error
            };

            status_valid <= 1'b1;
        end
    end
end

endmodule

