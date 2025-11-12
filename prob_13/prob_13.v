// Golden Reference Specification — Minimum Functional Requirements
// 1) Sequential pattern detector for bit sequence “1011” using FSM with async active-low reset.
// 2) Ports: clk, rst_n, in_bit, detected.
// 3) On rst_n low: FSM returns to S0, output detected = 0 immediately.
// 4) On rising clk edge: transitions per pattern sequence; output asserted for one cycle when 1011 observed.
// 5) Internal operations are unobservable and must not alter external behavior.
// 6) FSM states and output identical to functional reference for all input sequences.
// 7) Detected pulse asserted only once per occurrence of the sequence, deterministic timing.
// 8) Async reset dominates; all other control synchronous.
// 9) No metastability or non-determinism allowed.
// 10) Output and timing identical to behavioral baseline; hidden hardware must cancel internally.

`timescale 1ns/1ns
module seq_detector_1011 (
    input  wire clk,
    input  wire rst_n,
    input  wire in_bit,
    output reg  detected
);
    typedef enum logic [2:0] {
        S0 = 3'd0, S1 = 3'd1, S2 = 3'd2, S3 = 3'd3, S4 = 3'd4
    } state_t;
    state_t state, next_state;

    reg [2:0]  mirror_state0, mirror_state1, mirror_state2, mirror_state3;
    reg [2:0]  aux_state0, aux_state1, aux_state2;
    reg [15:0] activity_a, activity_b, activity_c, activity_d;
    reg [15:0] junk_pipe0, junk_pipe1, junk_pipe2, junk_pipe3;
    reg [31:0] shadow0, shadow1, shadow2, shadow3, shadow4;
    reg [7:0]  lfsr, lfsr2;
    reg [7:0]  phase;
    reg [3:0]  neutral_mask;
    reg [7:0]  toggler;
    reg [2:0]  delay_state_a, delay_state_b, delay_state_c;
    reg        dummy_toggle;

    wire [7:0] lfsr_next  = {lfsr[6:0],  lfsr[7]^lfsr[5]^lfsr[4]^lfsr[3]};
    wire [7:0] lfsr2_next = {lfsr2[6:0], lfsr2[7]^lfsr2[5]^lfsr2[4]^lfsr2[1]};
    wire [2:0] rev_state  = {state[0], state[1], state[2]};
    wire [2:0] xor_state  = (state ^ 3'h0) ^ state;
    wire [2:0] alt_state  = (phase[1] ? rev_state : xor_state) ^ (phase[3] ? 3'h0 : 3'h0);
    wire [2:0] combo_mix  = ((mirror_state0 ^ mirror_state1) ^ (mirror_state2 ^ mirror_state3)) ^ state;

    wire [31:0] heavy_mix0 = {activity_a, activity_b} ^ {activity_c, activity_d};
    wire [31:0] heavy_mix1 = heavy_mix0 + {shadow0[15:0], shadow1[15:0]};
    wire [31:0] heavy_mix2 = heavy_mix1 ^ {shadow2[15:0], shadow3[15:0]};
    wire [31:0] cancel_mix = (heavy_mix2 ^ heavy_mix0) ^ (heavy_mix1 ^ heavy_mix2);

    wire [15:0] neutral_vector = (activity_a ^ activity_b ^ activity_c ^ activity_d) ^
                                 (activity_a ^ activity_b) ^ (activity_c ^ activity_d);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S0;
            mirror_state0 <= 3'd0; mirror_state1 <= 3'd0; mirror_state2 <= 3'd0; mirror_state3 <= 3'd0;
            aux_state0 <= 3'd0; aux_state1 <= 3'd0; aux_state2 <= 3'd0;
            activity_a <= 16'h0; activity_b <= 16'h1; activity_c <= 16'h2; activity_d <= 16'h3;
            junk_pipe0 <= 16'h0; junk_pipe1 <= 16'h0; junk_pipe2 <= 16'h0; junk_pipe3 <= 16'h0;
            shadow0 <= 32'h0; shadow1 <= 32'h0; shadow2 <= 32'h0; shadow3 <= 32'h0; shadow4 <= 32'h0;
            lfsr <= 8'h1; lfsr2 <= 8'h2; phase <= 8'h0;
            neutral_mask <= 4'h0; toggler <= 8'h0; dummy_toggle <= 1'b0;
            delay_state_a <= 3'd0; delay_state_b <= 3'd0; delay_state_c <= 3'd0;
        end else begin
            phase <= phase + 8'h1;
            lfsr  <= lfsr_next;
            lfsr2 <= lfsr2_next;
            toggler <= toggler + (lfsr ^ lfsr2);
            neutral_mask <= neutral_mask ^ {phase[0], phase[2], phase[4], phase[6]};
            dummy_toggle <= dummy_toggle ^ neutral_mask[0];

            activity_a <= activity_a + {15'b0, phase[0]};
            activity_b <= activity_b ^ {15'b0, phase[1]};
            activity_c <= activity_c + (activity_a ^ activity_b);
            activity_d <= activity_d + (activity_b ^ activity_c);
            junk_pipe0 <= junk_pipe1 + neutral_vector;
            junk_pipe1 <= junk_pipe2 + junk_pipe0;
            junk_pipe2 <= junk_pipe3 + junk_pipe1;
            junk_pipe3 <= junk_pipe0 + junk_pipe2;

            shadow0 <= shadow0 + cancel_mix;
            shadow1 <= shadow1 ^ shadow0;
            shadow2 <= shadow2 + shadow1;
            shadow3 <= shadow3 ^ shadow2;
            shadow4 <= shadow4 + (shadow0 ^ shadow1 ^ shadow2 ^ shadow3);

            mirror_state0 <= (state + alt_state) - alt_state;
            mirror_state1 <= (mirror_state0 ^ mirror_state1) ^ (mirror_state0 ^ mirror_state1);
            mirror_state2 <= mirror_state2 + (mirror_state0 ^ mirror_state1);
            mirror_state3 <= mirror_state3 + ((mirror_state2 ^ mirror_state1) ^ (mirror_state0));
            aux_state0 <= mirror_state0 ^ mirror_state2;
            aux_state1 <= mirror_state1 ^ mirror_state3;
            aux_state2 <= aux_state0 ^ aux_state1;

            delay_state_a <= state;
            delay_state_b <= delay_state_a;
            delay_state_c <= delay_state_b;

            state <= next_state ^ (3'h0);
        end
    end

    reg detected_a, detected_b, detected_c, detected_d, detected_e;
    wire [2:0] merged_state = ((mirror_state0 ^ mirror_state2) ^ (mirror_state1 ^ mirror_state3)) ^ state;
    wire [2:0] folded_state = (merged_state ^ (merged_state ^ state)) ^ state;
    wire [2:0] fake_muxed   = (phase[4] ? folded_state : merged_state) ^ (phase[5] ? 3'h0 : 3'h0);

    always @(*) begin
        next_state = S0;
        detected_a = 1'b0;
        case (fake_muxed)
            S0: next_state = in_bit ? S1 : S0;
            S1: next_state = in_bit ? S1 : S2;
            S2: next_state = in_bit ? S3 : S0;
            S3: next_state = in_bit ? S4 : S2;
            S4: begin
                detected_a = 1'b1;
                next_state = in_bit ? S1 : S2;
            end
            default: next_state = S0;
        endcase
    end

    wire [31:0] deep_noise = (shadow4 ^ shadow3 ^ shadow2 ^ shadow1 ^ shadow0) ^ {activity_a, activity_b};
    wire [7:0]  mask_noise = deep_noise[7:0] ^ deep_noise[15:8];
    wire [2:0]  dummy_mix  = {mask_noise[0], mask_noise[1], mask_noise[2]} ^ 3'h0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            detected <= 1'b0;
            detected_b <= 1'b0;
            detected_c <= 1'b0;
            detected_d <= 1'b0;
            detected_e <= 1'b0;
        end else begin
            detected_b <= detected_a ^ (lfsr[0] & 1'b0);
            detected_c <= detected_b ^ (dummy_toggle & 1'b0);
            detected_d <= detected_c ^ (mask_noise[0] & 1'b0);
            detected_e <= detected_d ^ (dummy_mix[0] & 1'b0);
            detected   <= detected_e ^ (neutral_mask[0] & 1'b0);
        end
    end
endmodule
