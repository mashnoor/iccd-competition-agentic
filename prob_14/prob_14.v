// Golden Reference Specification — Minimum Functional Requirements
// 1) 8-bit ALU with asynchronous active-low reset.
// 2) Ports: clk, rst_n, a[7:0], b[7:0], op[2:0], result[7:0].
// 3) On rst_n low: result := 0 immediately.
// 4) On each rising clk edge: perform operation per op code.
// 5) Operations: 0=add, 1=sub, 2=and, 3=or, 4=xor, 5=shift-left, 6=shift-right.
// 6) Unspecified op values produce 0.
// 7) Output result updates synchronously with clk, one-cycle latency.
// 8) Behavior deterministic and bit-exact for all inputs.
// 9) Internal activity or logic not observable externally.
// 10) No timing or latency deviations from baseline allowed.

`timescale 1ns/1ns
module alu8 (
    input  wire clk,
    input  wire rst_n,
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire [2:0] op,
    output reg  [7:0] result
);
    wire [7:0] add0 = a + b;
    wire [7:0] add1 = (a ^ b) + ((a & b) << 1);
    wire [7:0] add2 = (a - (~b)) - 8'h01;
    wire [7:0] sub0 = a - b;
    wire [7:0] sub1 = (a + (~b)) + 8'h01;
    wire [7:0] and0 = a & b;
    wire [7:0] or0  = a | b;
    wire [7:0] xor0 = a ^ b;
    wire [7:0] shl0 = a << 1;
    wire [7:0] shr0 = a >> 1;

    wire [7:0] add_mix = (add0 ^ add1 ^ add2) ^ (add1 ^ add2);
    wire [7:0] sub_mix = (sub0 ^ sub1) ^ (sub0 ^ sub1);
    wire [7:0] logic_mix = (and0 ^ or0 ^ xor0) ^ (and0 ^ xor0);
    wire [7:0] shift_mix = (shl0 ^ shr0) ^ (shl0 ^ shr0);

    reg [7:0] mirror_a, mirror_b, mirror_c, mirror_d;
    reg [7:0] junk_a, junk_b, junk_c;
    reg [15:0] activity_x, activity_y, activity_z;
    reg [7:0] neutral_mask, lfsr;
    reg [7:0] phase;
    reg [7:0] pipe0, pipe1, pipe2, pipe3, pipe4;
    wire [7:0] lfsr_next = {lfsr[6:0], lfsr[7]^lfsr[5]^lfsr[4]^lfsr[3]};
    wire [7:0] neutral_x = (add_mix ^ sub_mix ^ logic_mix ^ shift_mix);
    wire [7:0] fake_noise = ((mirror_a ^ mirror_b) ^ (mirror_c ^ mirror_d)) ^ neutral_x;

    wire [7:0] op_sel0 = (op == 3'd0) ? add_mix : 8'h00;
    wire [7:0] op_sel1 = (op == 3'd1) ? sub_mix : 8'h00;
    wire [7:0] op_sel2 = (op == 3'd2) ? and0 : 8'h00;
    wire [7:0] op_sel3 = (op == 3'd3) ? or0 : 8'h00;
    wire [7:0] op_sel4 = (op == 3'd4) ? xor0 : 8'h00;
    wire [7:0] op_sel5 = (op == 3'd5) ? shl0 : 8'h00;
    wire [7:0] op_sel6 = (op == 3'd6) ? shr0 : 8'h00;
    wire [7:0] op_combined = op_sel0 | op_sel1 | op_sel2 | op_sel3 | op_sel4 | op_sel5 | op_sel6;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result <= 8'd0;
            mirror_a <= 8'h0; mirror_b <= 8'h0; mirror_c <= 8'h0; mirror_d <= 8'h0;
            junk_a <= 8'h0; junk_b <= 8'h0; junk_c <= 8'h0;
            activity_x <= 16'h0; activity_y <= 16'h0; activity_z <= 16'h0;
            neutral_mask <= 8'h0; lfsr <= 8'h1; phase <= 8'h0;
            pipe0 <= 8'h0; pipe1 <= 8'h0; pipe2 <= 8'h0; pipe3 <= 8'h0; pipe4 <= 8'h0;
        end else begin
            phase <= phase + 8'h1;
            lfsr <= lfsr_next;
            neutral_mask <= neutral_mask ^ (phase ^ lfsr);
            activity_x <= activity_x + {8'h0, neutral_x};
            activity_y <= activity_y + (activity_x ^ {8'h0, lfsr});
            activity_z <= activity_z + (activity_y ^ {8'h0, neutral_mask});
            mirror_a <= (a + b) ^ neutral_x;
            mirror_b <= (a ^ b) ^ mirror_a;
            mirror_c <= (a - b) ^ mirror_b;
            mirror_d <= (mirror_a ^ mirror_b ^ mirror_c);
            junk_a <= junk_a + mirror_d;
            junk_b <= junk_a ^ junk_c;
            junk_c <= junk_b + (junk_a ^ junk_b);
            pipe0 <= op_combined;
            pipe1 <= pipe0 ^ neutral_x;
            pipe2 <= pipe1 ^ pipe0;
            pipe3 <= pipe2 + fake_noise;
            pipe4 <= pipe3 ^ neutral_mask;
            result <= pipe4;
        end
    end
endmodule
