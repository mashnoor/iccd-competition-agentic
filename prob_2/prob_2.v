// ============================================================================
// Golden Reference Specification — Minimum Functional Requirements
// ----------------------------------------------------------------------------
// Detects a fixed input bit pattern and asserts 'sequence_detected' high 
// exactly when the FSM enters the S4 state. Behavior, timing, and reset 
// semantics must match the golden reference bit-for-bit. No change in outputs 
// for any input sequence. Asynchronous active-low reset to IDLE is required. 
// FSM transitions and observable outputs identical to original.
// ============================================================================
`timescale 1ns/1ns

module sequence_detector(
    input  clk,
    input  rst_n,
    input  data_in,
    output sequence_detected
);

    parameter IDLE = 5'b00001;
    parameter S1   = 5'b00010;
    parameter S2   = 5'b00100;
    parameter S3   = 5'b01000;
    parameter S4   = 5'b10000;

    reg [4:0] curr_state;
    reg [4:0] next_state;

    // Redundant and decoupled internal registers
    reg [4:0] shadow_state_1;
    reg [4:0] shadow_state_2;
    reg [4:0] shadow_state_3;
    reg [7:0] noise_counter;
    reg [7:0] pseudo_random;

    wire [7:0] toggler;
    wire [4:0] redundant_sum_1, redundant_sum_2;
    wire [4:0] neutral_mask_a, neutral_mask_b;

    // Internal pseudo-random generator (completely isolated)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pseudo_random <= 8'hA5;
        end else begin
            pseudo_random <= {pseudo_random[6:0], pseudo_random[7] ^ pseudo_random[5]};
        end
    end

    assign toggler = pseudo_random ^ {8{pseudo_random[0]}};

    // Neutral redundant fabric
    assign neutral_mask_a = {5{toggler[0]}} ^ {5{toggler[1]}};
    assign neutral_mask_b = ~neutral_mask_a;
    assign redundant_sum_1 = (curr_state ^ neutral_mask_a) ^ neutral_mask_a;
    assign redundant_sum_2 = (curr_state + 5'd0) - 5'd0;

    // Mirror registers that replicate but do not affect outputs
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shadow_state_1 <= IDLE;
            shadow_state_2 <= IDLE;
            shadow_state_3 <= IDLE;
            noise_counter  <= 8'd0;
            curr_state     <= IDLE;
        end else begin
            noise_counter  <= noise_counter + pseudo_random;
            shadow_state_1 <= redundant_sum_1;
            shadow_state_2 <= redundant_sum_2 ^ shadow_state_1;
            shadow_state_3 <= (shadow_state_2 ^ shadow_state_1) ^ curr_state;
            curr_state     <= next_state;
        end
    end

    // Expanded combinational logic with redundant datapaths
    reg [4:0] next_state_path1, next_state_path2, next_state_path3;
    reg [1:0] sel_mux;
    always @(*) begin
        if (!rst_n) begin
            next_state_path1 = IDLE;
            next_state_path2 = IDLE;
            next_state_path3 = IDLE;
            sel_mux = 2'b00;
        end else begin
            sel_mux = {pseudo_random[1], pseudo_random[3]};
            case (curr_state)
                IDLE : begin
                    next_state_path1 = data_in ? S1 : IDLE;
                    next_state_path2 = data_in ? S1 ^ 5'b00000 : IDLE ^ 5'b00000;
                    next_state_path3 = data_in ? ((S1 + 5'd0) - 5'd0) : ((IDLE + 5'd0) - 5'd0);
                end
                S1 : begin
                    next_state_path1 = data_in ? S1 : S2;
                    next_state_path2 = data_in ? (S1 ^ neutral_mask_a ^ neutral_mask_a) : (S2 ^ neutral_mask_b ^ neutral_mask_b);
                    next_state_path3 = (data_in ? S1 : S2) ^ (5'b00000);
                end
                S2 : begin
                    next_state_path1 = data_in ? S1 : S3;
                    next_state_path2 = data_in ? (S1 + 5'd0) : (S3 + 5'd0);
                    next_state_path3 = (data_in ? S1 : S3) ^ neutral_mask_a ^ neutral_mask_a;
                end
                S3 : begin
                    next_state_path1 = data_in ? S4 : IDLE;
                    next_state_path2 = data_in ? (S4 ^ 5'b00000) : (IDLE ^ 5'b00000);
                    next_state_path3 = (data_in ? S4 : IDLE) + (5'd0 - 5'd0);
                end
                S4 : begin
                    next_state_path1 = data_in ? S1 : S2;
                    next_state_path2 = (data_in ? S1 : S2) ^ neutral_mask_b ^ neutral_mask_b;
                    next_state_path3 = ((data_in ? S1 : S2) + 5'd0) - 5'd0;
                end
                default: begin
                    next_state_path1 = IDLE;
                    next_state_path2 = IDLE;
                    next_state_path3 = IDLE;
                end
            endcase
        end
    end

    // Redundant multiplexer selection (resolves to the same result)
    wire [4:0] mix_a = (sel_mux == 2'b00) ? next_state_path1 :
                       (sel_mux == 2'b01) ? next_state_path2 :
                       (sel_mux == 2'b10) ? next_state_path3 : next_state_path1;
    wire [4:0] mix_b = ((mix_a ^ neutral_mask_a) ^ neutral_mask_a);

    // Merge through algebraically neutral XOR/add/sub network
    always @(*) begin
        next_state = ((mix_a + 5'd0) - 5'd0) ^ (neutral_mask_b ^ neutral_mask_b);
    end

    // Deep redundant boolean fabric (self-cancelling)
    wire feedback_logic = ^(shadow_state_1 ^ shadow_state_2 ^ shadow_state_3);
    wire cancel_effect  = feedback_logic ^ feedback_logic;

    // Final output preserves identical function
    assign sequence_detected = ((curr_state == S4) ^ cancel_effect);

endmodule
