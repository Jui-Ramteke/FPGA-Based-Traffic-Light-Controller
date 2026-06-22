// =============================================================================
// File Name:    traffic_light_controller.v
// Design Title: Parameterizable FPGA-Based Traffic Light Controller
// Module:       traffic_light_controller
// Project:      VLSI & FPGA Course Project - Proof of Work
// Description:  A highly reliable, synthesis-ready, parameterizable 4-way 
//               intersection traffic light controller with low-power clock 
//               enable dividers, input synchronization, emergency override, 
//               pedestrian crossing phase, and nighttime flashing mode.
// =============================================================================

module traffic_light_controller #(
    // State timing parameters (expressed in terms of seconds at 1Hz clk_en)
    parameter integer NS_GREEN_MAX = 15, // Maximum green duration for NS lane
    parameter integer NS_GREEN_MIN = 5,  // Minimum green for NS lane (ensures safe path clearing)
    parameter integer EW_GREEN_MAX = 15, // Maximum green duration for EW lane
    parameter integer EW_GREEN_MIN = 5,  // Minimum green for EW lane
    parameter integer YELLOW_TIME   = 4,  // Transition caution time (Yellow)
    parameter integer RED_CLEAR_TIME = 2,  // All-Red intersection clearance buffer
    parameter integer PED_WALK_TIME  = 8,  // Pedestrian walk crossing time
    parameter integer BLINK_DIV_VAL  = 25000000 // Blinking frequency divider for night mode 
                                                 // (e.g. 1Hz half-period on 50MHz input clock)
) (
    input  wire       clk,        // System Clock (e.g., 50MHz, 100MHz onboard oscillator)
    input  wire       rst_n,      // Asynchronous active-low master reset
    
    // Inputs from sensors and buttons (Debounced / Synchronized)
    input  wire       sensor_ns,  // High when vehicle detected waiting in North-South direction
    input  wire       sensor_ew,  // High when vehicle detected waiting in East-West direction
    input  wire       ped_req,    // High when pedestrian presses walk request button
    input  wire       emergency,  // High for emergency preemption vehicles (all directions Red)
    input  wire       night_mode, // High to switch system to low-power nighttime warning (pulsing warning lights)
    
    // Outputs representing physical colored lights (Active High)
    output reg  [2:0] lights_ns,  // North-South lights: [2]=Red, [1]=Yellow, [0]=Green
    output reg  [2:0] lights_ew,  // East-West lights:   [2]=Red, [1]=Yellow, [0]=Green
    output reg  [1:0] lights_ped, // Pedestrian light:   [1]=Don't Walk (Red), [0]=Walk (Green)
    
    // Diagnostic / Monitoring Outputs for real-time validation in testbench or debug pins
    output wire [3:0] active_state, // Output of current FSM state for debugging/monitoring
    output reg  [7:0] timer_count   // Remaining time counter for the active state
);

    // =========================================================================
    // FSM State Encoding (One-Hot style for FPGA optimization or binary)
    // =========================================================================
    localparam [3:0]
        ST_RESET      = 4'd0,  // Initial startup mode (all directions RED)
        ST_NS_GREEN   = 4'd1,  // North-South GREEN, East-West RED
        ST_NS_YELLOW  = 4'd2,  // North-South YELLOW, East-West RED (Transition)
        ST_RED_CLEAR1 = 4'd3,  // All-Red clearance safety state 
        ST_EW_GREEN   = 4'd4,  // East-West GREEN, North-South RED
        ST_EW_YELLOW  = 4'd5,  // East-West YELLOW, North-South RED (Transition)
        ST_RED_CLEAR2 = 4'd6,  // All-Red clearance safety state
        ST_PED_CROSS  = 4'd7,  // Pedestrian Walk Phase, Vehicles All-Red
        ST_EMERGENCY  = 4'd8,  // Priority Override (All-Red, emergency active)
        ST_NIGHT_WARN = 4'd9;  // Flash Yellow NS, Flash Red EW for warning caution

    // Real-time FSM registers
    reg [3:0] state_reg, next_state;

    // Output State Register mapping
    assign active_state = state_reg;

    // =========================================================================
    // Multi-stage Input Synchronizers (Prevents Metastability from Asynchronous Input Pins)
    // =========================================================================
    reg sync_sensor_ns_q1, sync_sensor_ns;
    reg sync_sensor_ew_q1, sync_sensor_ew;
    reg sync_ped_req_q1,    sync_ped_req;
    reg sync_emergency_q1,  sync_emergency;
    reg sync_night_q1,      sync_night;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_sensor_ns_q1 <= 1'b0;
            sync_sensor_ns    <= 1'b0;
            sync_sensor_ew_q1 <= 1'b0;
            sync_sensor_ew    <= 1'b0;
            sync_ped_req_q1    <= 1'b0;
            sync_ped_req       <= 1'b0;
            sync_emergency_q1  <= 1'b0;
            sync_emergency     <= 1'b0;
            sync_night_q1      <= 1'b0;
            sync_night         <= 1'b0;
        end else begin
            // 2-Stage D-Flip-Flop Synchronizer chains
            sync_sensor_ns_q1 <= sensor_ns;
            sync_sensor_ns    <= sync_sensor_ns_q1;
            
            sync_sensor_ew_q1 <= sensor_ew;
            sync_sensor_ew    <= sync_sensor_ew_q1;
            
            sync_ped_req_q1    <= ped_req;
            sync_ped_req       <= sync_ped_req_q1;
            
            sync_emergency_q1  <= emergency;
            sync_emergency     <= sync_emergency_q1;
            
            sync_night_q1      <= night_mode;
            sync_night         <= sync_night_q1;
        end
    end

    // =========================================================================
    // Latch Pedestrian Walk Request
    // =========================================================================
    // Pedestrian button is a brief press. We latch the request until it gets serviced
    // in ST_PED_CROSS. We clear it when transitioning out of ST_PED_CROSS.
    reg ped_latched;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ped_latched <= 1'b0;
        end else if (sync_ped_req) begin
            ped_latched <= 1'b1; // Latch pedestrian request immediately upon detection
        end else if (state_reg == ST_PED_CROSS) begin
            ped_latched <= 1'b0; // Clear latch once pedestrian phase is entered and active
        end
    end

    // =========================================================================
    // Clock-Enable Divider (1Hz Pulsing Logic for Low-Power Scaled Timekeeping)
    // =========================================================================
    // Generating clk_en pulses instead of a divided high-skew clock preserves 
    // a single central domain which is fundamental for routing resource health.
    reg [27:0] clk_div_reg;
    wire       clk_en_1hz;

    // For simulation speedup, we can use a smaller count if simulation macro is defined
    `ifdef SIMULATION
        // Simulate quickly inside functional testbenches
        assign clk_en_1hz = (clk_div_reg == 28'd4) ? 1'b1 : 1'b0;
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n)
                clk_div_reg <= 28'd0;
            else if (clk_div_reg == 28'd4)
                clk_div_reg <= 28'd0;
            else
                clk_div_reg <= clk_div_reg + 1'b1;
        end
    `else
        // For real physical 50MHz board synthesis execution
        // 50,000,000 ticks = 1 second
        assign clk_en_1hz = (clk_div_reg == 28'd49_999_999) ? 1'b1 : 1'b0;
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n)
                clk_div_reg <= 28'd0;
            else if (clk_div_reg == 28'd49_999_999)
                clk_div_reg <= 28'd0;
            else
                clk_div_reg <= clk_div_reg + 1'b1;
        end
    `endif

    // =========================================================================
    // Night Mode Blinking Clock Enable Generator (e.g. 1Hz Toggle = 2Hz blinking)
    // =========================================================================
    reg [27:0] blink_div_reg;
    reg        blink_signal;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            blink_div_reg <= 28'd0;
            blink_signal  <= 1'b0;
        end else if (blink_div_reg >= (BLINK_DIV_VAL - 1)) begin
            blink_div_reg <= 28'd0;
            blink_signal  <= ~blink_signal; // Toggle blinking indicator
        end else begin
            blink_div_reg <= blink_div_reg + 1'b1;
        end
    end

    // =========================================================================
    // Time Counter logic for State Hold Durations
    // =========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timer_count <= 8'd0;
        end else if (sync_emergency) begin
            timer_count <= 8'd0; // Reset counter instantly on emergency
        end else if (sync_night) begin
            timer_count <= 8'd0; // Reset counter on nighttime warning mode
        end else if (state_reg != next_state) begin
            // Load state timer value upon transition to next state
            case (next_state)
                ST_NS_GREEN:   timer_count <= NS_GREEN_MAX;
                ST_NS_YELLOW:  timer_count <= YELLOW_TIME;
                ST_RED_CLEAR1: timer_count <= RED_CLEAR_TIME;
                ST_EW_GREEN:   timer_count <= EW_GREEN_MAX;
                ST_EW_YELLOW:  timer_count <= YELLOW_TIME;
                ST_RED_CLEAR2: timer_count <= RED_CLEAR_TIME;
                ST_PED_CROSS:  timer_count <= PED_WALK_TIME;
                default:       timer_count <= 8'd0;
            endcase
        end else if (clk_en_1hz) begin
            if (timer_count > 8'd0) begin
                // Decrement timer on vehicular optimization or custom triggers
                // Vehicle Sensor Adaptive reduction: If NS is green and no cars are waiting
                // and East-West has cars, and minimum green safety has been satisfied, 
                // we can accelerate yellow transition!
                if (state_reg == ST_NS_GREEN && !sync_sensor_ns && sync_sensor_ew && (timer_count <= (NS_GREEN_MAX - NS_GREEN_MIN))) begin
                    timer_count <= 8'd0; // Immediately complete Green phase safely
                end
                // Adaptive reduction for EW Green
                else if (state_reg == ST_EW_GREEN && !sync_sensor_ew && sync_sensor_ns && (timer_count <= (EW_GREEN_MAX - EW_GREEN_MIN))) begin
                    timer_count <= 8'd0; // Immediately complete Green phase safely
                end
                // Normal decrement
                else begin
                    timer_count <= timer_count - 1'b1;
                end
            end
        end
    end

    // =========================================================================
    // FSM Sequential Logic (State Update)
    // =========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_reg <= ST_RESET;
        end else begin
            state_reg <= next_state;
        end
    end

    // =========================================================================
    // FSM Combinational Next-State Logic
    // =========================================================================
    always @(*) begin
        // Next state defaults to continuing current state
        next_state = state_reg;

        // Emergency inputs have absolute highest priority override
        if (sync_emergency) begin
            next_state = ST_EMERGENCY;
        end
        // Nightmode is second highest priority check
        else if (sync_night && state_reg != ST_EMERGENCY) begin
            next_state = ST_NIGHT_WARN;
        end
        else begin
            case (state_reg)
                ST_RESET: begin
                    next_state = ST_NS_GREEN; // Default start
                end
                
                ST_NS_GREEN: begin
                    // Move to yellow if timer count is zero
                    if (timer_count == 8'd0) begin
                        next_state = ST_NS_YELLOW;
                    end
                end
                
                ST_NS_YELLOW: begin
                    if (timer_count == 8'd0) begin
                        next_state = ST_RED_CLEAR1;
                    end
                end
                
                ST_RED_CLEAR1: begin
                    if (timer_count == 8'd0) begin
                        // If pedestrian walk request was queued, give priority 
                        if (ped_latched) begin
                            next_state = ST_PED_CROSS;
                        end else begin
                            next_state = ST_EW_GREEN;
                        end
                    end
                end
                
                ST_EW_GREEN: begin
                    if (timer_count == 8'd0) begin
                        next_state = ST_EW_YELLOW;
                    end
                end
                
                ST_EW_YELLOW: begin
                    if (timer_count == 8'd0) begin
                        next_state = ST_RED_CLEAR2;
                    end
                end
                
                ST_RED_CLEAR2: begin
                    if (timer_count == 8'd0) begin
                        // If pedestrian walk request is queued, prioritize
                        if (ped_latched) begin
                            next_state = ST_PED_CROSS;
                        end else begin
                            next_state = ST_NS_GREEN;
                        end
                    end
                end
                
                ST_PED_CROSS: begin
                    if (timer_count == 8'd0) begin
                        // Transition back to NS lane after pedestrian crossing completed
                        next_state = ST_NS_GREEN;
                    end
                end
                
                ST_EMERGENCY: begin
                    if (!sync_emergency) begin
                        // Return to Red clear before turning vehicular greens back on
                        next_state = ST_RED_CLEAR1; 
                    end
                end
                
                ST_NIGHT_WARN: begin
                    if (!sync_night) begin
                        next_state = ST_RESET;
                    end
                end
                
                default: begin
                    next_state = ST_RESET;
                end
            endcase
        end
    end

    // =========================================================================
    // state-dependent light output mapping logic (Moore Outputs)
    // =========================================================================
    always @(*) begin
        // Colors Code representation: Bit 2 = Red, Bit 1 = Yellow, Bit 0 = Green
        case (state_reg)
            ST_RESET: begin
                lights_ns  = 3'b100; // RED
                lights_ew  = 3'b100; // RED
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_NS_GREEN: begin
                lights_ns  = 3'b001; // GREEN
                lights_ew  = 3'b100; // RED
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_NS_YELLOW: begin
                lights_ns  = 3'b010; // YELLOW
                lights_ew  = 3'b100; // RED
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_RED_CLEAR1, ST_RED_CLEAR2: begin
                lights_ns  = 3'b100; // RED
                lights_ew  = 3'b100; // RED
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_EW_GREEN: begin
                lights_ns  = 3'b100; // RED
                lights_ew  = 3'b001; // GREEN
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_EW_YELLOW: begin
                lights_ns  = 3'b100; // RED
                lights_ew  = 3'b010; // YELLOW
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_PED_CROSS: begin
                lights_ns  = 3'b100; // RED
                lights_ew  = 3'b100; // RED
                lights_ped = 2'b01;  // Pedestrian WALK (GREEN)
            end
            
            ST_EMERGENCY: begin
                lights_ns  = 3'b100; // RED (Forces safety halt)
                lights_ew  = 3'b100; // RED
                lights_ped = 2'b10;  // Don't Walk (RED)
            end
            
            ST_NIGHT_WARN: begin
                // Pulsing signals: Night Mode cautions
                // North-South Flashes Yellow: [1] yellow on/off
                // East-West Flashes Red: [2] red on/off
                lights_ns  = blink_signal ? 3'b010 : 3'b000;
                lights_ew  = blink_signal ? 3'b100 : 3'b000;
                lights_ped = blink_signal ? 2'b10 : 2'b00;
            end
            
            default: begin
                lights_ns  = 3'b100;
                lights_ew  = 3'b100;
                lights_ped = 2'b10;
            end
        endcase
    end

endmodule
