
module adas_fsm (

    input wire clk,
    input wire reset_n,

    input wire init_done,
    input wire data_valid,

    input wire left_lane_flag,
    input wire right_lane_flag,

    input wire risk_warning,
    input wire critical_risk,

    output reg [2:0] current_state

);

// State encoding
localparam INIT     = 3'b000;
localparam NORMAL   = 3'b001;
localparam LEFT     = 3'b010;
localparam RIGHT    = 3'b011;
localparam CAUTION  = 3'b100;
localparam CRITICAL = 3'b101;
localparam FAULT    = 3'b110;

// Next state register
reg [2:0] next_state;

// Combinational next-state logic
always @(*) begin

    next_state = current_state;

    case (current_state)

        INIT: begin

            if (init_done)
                next_state = NORMAL;
            else
                next_state = INIT;

        end

        default: begin

            // Priority 1: Invalid data
            if (!data_valid)
                next_state = FAULT;

            // Priority 2: Critical collision
            else if (critical_risk)
                next_state = CRITICAL;

            // Priority 3: Vehicle approaching
            else if (risk_warning)
                next_state = CAUTION;

            // Priority 4: Left lane warning
            else if (left_lane_flag)
                next_state = LEFT;

            // Priority 5: Right lane warning
            else if (right_lane_flag)
                next_state = RIGHT;

            // No warning conditions
            else
                next_state = NORMAL;

        end

    endcase

end

// Sequential state register
always @(posedge clk or negedge reset_n) begin

    if (!reset_n)
        current_state <= INIT;

    else
        current_state <= next_state;

end

endmodule
