
module lane_departure (

    input wire clk,
    input wire reset_n,

    input wire [9:0] left_boundary,
    input wire [9:0] right_boundary,
    input wire boundary_valid,

    input wire [9:0] image_center,
    input wire [9:0] departure_threshold,

    output reg [9:0] lane_center,
    output reg signed [10:0] center_offset,

    output reg departure_detected,
    output reg departure_valid

);

// ========================================
// INTERMEDIATE CALCULATIONS
// ========================================

// 11-bit addition prevents overflow
wire [10:0] boundary_sum;

assign boundary_sum =
    {1'b0, left_boundary} +
    {1'b0, right_boundary};

// Divide by 2 using bit selection
// Avoids width truncation warning
wire [9:0] calculated_center;

assign calculated_center =
    boundary_sum[10:1];

// Signed lateral offset
wire signed [10:0] offset_temp;

assign offset_temp =
    $signed({1'b0, calculated_center}) -
    $signed({1'b0, image_center});

// Extend threshold to signed 11 bits
wire signed [10:0] threshold_extended;

assign threshold_extended =
    $signed({1'b0, departure_threshold});

// ========================================
// LANE DEPARTURE LOGIC
// ========================================

always @(posedge clk or negedge reset_n) begin

    if (!reset_n) begin

        lane_center <= 10'd0;

        center_offset <= 11'sd0;

        departure_detected <= 1'b0;

        departure_valid <= 1'b0;

    end

    else begin

        departure_valid <= 1'b0;

        if (boundary_valid) begin

            lane_center <= calculated_center;

            center_offset <= offset_temp;

            departure_valid <= 1'b1;

            // Positive offset:
            // Vehicle shifted towards left

            if (offset_temp > threshold_extended)

                departure_detected <= 1'b1;

            // Negative offset:
            // Vehicle shifted towards right

            else if (offset_temp < -threshold_extended)

                departure_detected <= 1'b1;

            // Vehicle within acceptable limits

            else

                departure_detected <= 1'b0;

        end

    end

end

endmodule
