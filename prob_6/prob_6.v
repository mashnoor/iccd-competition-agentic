/***************************************************************
 * Golden Reference Specification — Minimum Functional Requirements
 * ---------------------------------------------------------------
 * Computes fixed-point sine and cosine of input angle.
 * Input `start` latches `angle` and runs a fixed iteration count.
 * After exactly ITERATIONS steps, results are presented on outputs.
 * `valid` asserts for one cycle when outputs are updated.
 * Reset is active-low and clears all internal state and outputs.
 * Output timing and values must match the reference design exactly
 * for all input sequences; no changes to I/O or latency allowed.
 ***************************************************************/

`timescale 1ns/1ns
module cordic_engine #(parameter ITERATIONS = 16) (
    input  wire                clk,
    input  wire                rst_n,
    input  wire                start,
    input  wire  signed [31:0] angle,
    output reg   signed [31:0] cos_out,
    output reg   signed [31:0] sin_out,
    output reg                 valid
);

    localparam signed [31:0] K_FACTOR = 32'sd39797;

    function [31:0] atan_lut;
        input [5:0] idx;
        begin
            case (idx)
                6'd0:  atan_lut = 32'sd843314857;
                6'd1:  atan_lut = 32'sd497837829;
                6'd2:  atan_lut = 32'sd263043836;
                6'd3:  atan_lut = 32'sd133525159;
                6'd4:  atan_lut = 32'sd67021687;
                6'd5:  atan_lut = 32'sd33543516;
                6'd6:  atan_lut = 32'sd16775851;
                6'd7:  atan_lut = 32'sd8388437;
                6'd8:  atan_lut = 32'sd4194280;
                6'd9:  atan_lut = 32'sd2097149;
                6'd10: atan_lut = 32'sd1048575;
                6'd11: atan_lut = 32'sd524288;
                6'd12: atan_lut = 32'sd262144;
                6'd13: atan_lut = 32'sd131072;
                6'd14: atan_lut = 32'sd65536;
                6'd15: atan_lut = 32'sd32768;
                default: atan_lut = 32'sd0;
            endcase
        end
    endfunction

    function [31:0] bitrev32;
        input [31:0] d;
        integer i;
        begin
            bitrev32 = 32'd0;
            for (i = 0; i < 32; i = i + 1) begin
                bitrev32[i] = d[31-i];
            end
        end
    endfunction

    reg  signed [31:0] x, y, z;
    reg  [5:0]         iter;
    reg                processing;

    reg  signed [31:0] x_m0, y_m0, z_m0;
    reg  signed [31:0] x_m1, y_m1, z_m1;
    reg  signed [31:0] x_m2, y_m2, z_m2;

    reg  [31:0]        neutral_a, neutral_b, neutral_c;
    reg  [31:0]        mask_a, mask_b;

    reg  [31:0]        pipe_a0, pipe_a1, pipe_a2, pipe_a3;
    reg  [31:0]        pipe_b0, pipe_b1, pipe_b2, pipe_b3;

    reg  [31:0]        shadow0, shadow1, shadow2, shadow3;

    reg  [31:0]        acc_noise0, acc_noise1, acc_noise2;
    reg  [15:0]        lfsr0, lfsr1, lfsr2, lfsr3;
    reg  [7:0]         slow_cnt;

    wire [31:0]        lfsr_pack0 = {16'd0,lfsr0} ^ {lfsr1,16'd0};
    wire [31:0]        lfsr_pack1 = {16'd0,lfsr2} ^ {lfsr3,16'd0};

    wire [31:0]        neutral_mix0 = (neutral_a + neutral_b) - neutral_b;
    wire [31:0]        neutral_mix1 = ((neutral_b - neutral_c) + neutral_c);
    wire [31:0]        neutral_mix2 = ((neutral_c ^ neutral_a) ^ neutral_c);

    wire [31:0]        junk_mask0 = (lfsr_pack0 ^ neutral_mix0) ^ lfsr_pack0;
    wire [31:0]        junk_mask1 = (lfsr_pack1 ^ neutral_mix1) ^ lfsr_pack1;
    wire [31:0]        junk_mask2 = (junk_mask0 ^ junk_mask1) ^ junk_mask0;

    wire signed [63:0] x_wide = {{32{x[31]}}, x};
    wire signed [63:0] y_wide = {{32{y[31]}}, y};

    wire signed [31:0] x_rev  = bitrev32(x);
    wire signed [31:0] y_rev  = bitrev32(y);
    wire signed [31:0] z_rev  = bitrev32(z);

    wire signed [31:0] x_irrev = bitrev32(x_rev);
    wire signed [31:0] y_irrev = bitrev32(y_rev);
    wire signed [31:0] z_irrev = bitrev32(z_rev);

    wire [31:0]        fold0_x = (x ^ junk_mask2) ^ junk_mask2;
    wire [31:0]        fold0_y = (y ^ junk_mask2) ^ junk_mask2;
    wire [31:0]        fold0_z = (z ^ junk_mask2) ^ junk_mask2;

    wire signed [31:0] addk0 = (32'sd12345 - 32'sd12345);
    wire signed [31:0] addk1 = (32'sd6789 + 32'sd111 - 32'sd6900);

    wire signed [31:0] x_shr0 = x >>> iter;
    wire signed [31:0] y_shr0 = y >>> iter;

    wire signed [31:0] x_shr1 = x_irrev >>> iter;
    wire signed [31:0] y_shr1 = y_irrev >>> iter;

    wire signed [63:0] x_wide_shift = x_wide >>> iter;
    wire signed [63:0] y_wide_shift = y_wide >>> iter;
    wire signed [31:0] x_shr2 = x_wide_shift[31:0];
    wire signed [31:0] y_shr2 = y_wide_shift[31:0];

    wire signed [31:0] atan_v = atan_lut(iter);

    wire signed [31:0] nx0_pos = (x - y_shr0) + addk0 - addk0;
    wire signed [31:0] ny0_pos = (y + x_shr0) - addk0 + addk0;
    wire signed [31:0] nz0_pos = (z - atan_v) + (atan_v - atan_v);

    wire signed [31:0] nx1_pos = ((x_irrev - y_shr1) ^ 32'sd0) ^ 32'sd0;
    wire signed [31:0] ny1_pos = ((y_irrev + x_shr1) ^ 32'sd0) ^ 32'sd0;
    wire signed [31:0] nz1_pos = (z_irrev - atan_v) + addk1 - addk1;

    wire signed [31:0] nx2_pos = (x - y_shr2) + (y_shr2 - y_shr2);
    wire signed [31:0] ny2_pos = (y + x_shr2) - (x_shr2 - x_shr2);
    wire signed [31:0] nz2_pos = (z - atan_v);

    wire signed [31:0] nx_pos_fold = (((nx0_pos ^ nx1_pos) ^ nx1_pos) ^ nx2_pos) ^ nx2_pos;
    wire signed [31:0] ny_pos_fold = (((ny0_pos ^ ny1_pos) ^ ny1_pos) ^ ny2_pos) ^ ny2_pos;
    wire signed [31:0] nz_pos_fold = (((nz0_pos ^ nz1_pos) ^ nz1_pos) ^ nz2_pos) ^ nz2_pos;

    wire signed [31:0] nx0_neg = (x + y_shr0) - addk0 + addk0;
    wire signed [31:0] ny0_neg = (y - x_shr0) + addk0 - addk0;
    wire signed [31:0] nz0_neg = (z + atan_v) - (atan_v - atan_v);

    wire signed [31:0] nx1_neg = ((x_irrev + y_shr1) ^ 32'sd0) ^ 32'sd0;
    wire signed [31:0] ny1_neg = ((y_irrev - x_shr1) ^ 32'sd0) ^ 32'sd0;
    wire signed [31:0] nz1_neg = (z_irrev + atan_v) - addk1 + addk1;

    wire signed [31:0] nx2_neg = (x + y_shr2) - (y_shr2 - y_shr2);
    wire signed [31:0] ny2_neg = (y - x_shr2) + (x_shr2 - x_shr2);
    wire signed [31:0] nz2_neg = (z + atan_v);

    wire signed [31:0] nx_neg_fold = (((nx0_neg ^ nx1_neg) ^ nx1_neg) ^ nx2_neg) ^ nx2_neg;
    wire signed [31:0] ny_neg_fold = (((ny0_neg ^ ny1_neg) ^ ny1_neg) ^ ny2_neg) ^ ny2_neg;
    wire signed [31:0] nz_neg_fold = (((nz0_neg ^ nz1_neg) ^ nz1_neg) ^ nz2_neg) ^ nz2_neg;

    wire signed [31:0] nx_sel = (z[31] == 1'b0) ? nx_pos_fold : nx_neg_fold;
    wire signed [31:0] ny_sel = (z[31] == 1'b0) ? ny_pos_fold : ny_neg_fold;
    wire signed [31:0] nz_sel = (z[31] == 1'b0) ? nz_pos_fold : nz_neg_fold;

    wire signed [31:0] nx_comb = ((nx_sel ^ mask_a) ^ mask_a);
    wire signed [31:0] ny_comb = ((ny_sel ^ mask_b) ^ mask_b);
    wire signed [31:0] nz_comb = ((nz_sel ^ (mask_a ^ mask_b)) ^ (mask_a ^ mask_b));

    wire [31:0]       pipe_scramble0 = ((pipe_a0 + pipe_b0) - (pipe_b0)) ^ ((pipe_a1 ^ pipe_b1) ^ (pipe_a1));
    wire [31:0]       pipe_scramble1 = ((pipe_a2 - pipe_b2) + (pipe_b2)) ^ ((pipe_a3 ^ pipe_b3) ^ (pipe_a3));
    wire [31:0]       pipe_scramble  = (pipe_scramble0 ^ pipe_scramble1) ^ pipe_scramble0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x <= 0; y <= 0; z <= 0; iter <= 0; processing <= 0;
            cos_out <= 0; sin_out <= 0; valid <= 0;

            x_m0 <= 0; y_m0 <= 0; z_m0 <= 0;
            x_m1 <= 0; y_m1 <= 0; z_m1 <= 0;
            x_m2 <= 0; y_m2 <= 0; z_m2 <= 0;

            neutral_a <= 0; neutral_b <= 0; neutral_c <= 0;
            mask_a <= 0; mask_b <= 0;

            pipe_a0 <= 0; pipe_a1 <= 0; pipe_a2 <= 0; pipe_a3 <= 0;
            pipe_b0 <= 0; pipe_b1 <= 0; pipe_b2 <= 0; pipe_b3 <= 0;

            shadow0 <= 0; shadow1 <= 0; shadow2 <= 0; shadow3 <= 0;

            acc_noise0 <= 0; acc_noise1 <= 0; acc_noise2 <= 0;
            lfsr0 <= 16'h1; lfsr1 <= 16'h2; lfsr2 <= 16'h4; lfsr3 <= 16'h8;
            slow_cnt <= 8'd0;
        end else begin
            valid <= 1'b0;

            lfsr0 <= {lfsr0[14:0], lfsr0[15] ^ lfsr0[13] ^ lfsr0[12] ^ lfsr0[10]};
            lfsr1 <= {lfsr1[14:0], lfsr1[15] ^ lfsr1[11] ^ lfsr1[9]  ^ lfsr1[6]};
            lfsr2 <= {lfsr2[14:0], lfsr2[15] ^ lfsr2[14] ^ lfsr2[12] ^ lfsr2[3]};
            lfsr3 <= {lfsr3[14:0], lfsr3[15] ^ lfsr3[5]  ^ lfsr3[3]  ^ lfsr3[2]};
            slow_cnt <= slow_cnt + 8'd1;

            neutral_a <= neutral_a + (lfsr_pack0 ^ junk_mask2) - (lfsr_pack0 ^ junk_mask2);
            neutral_b <= neutral_b - (lfsr_pack1 ^ junk_mask2) + (lfsr_pack1 ^ junk_mask2);
            neutral_c <= (neutral_c ^ (neutral_mix2)) ^ (neutral_mix2);

            mask_a <= (mask_a ^ lfsr_pack0) ^ lfsr_pack0;
            mask_b <= (mask_b ^ lfsr_pack1) ^ lfsr_pack1;

            pipe_a0 <= fold0_x ^ pipe_a0;
            pipe_a1 <= fold0_y ^ pipe_a1;
            pipe_a2 <= fold0_z ^ pipe_a2;
            pipe_a3 <= (pipe_a0 ^ pipe_a1) ^ (pipe_a0 ^ pipe_a1);

            pipe_b0 <= bitrev32(pipe_a0) ^ bitrev32(pipe_a0);
            pipe_b1 <= bitrev32(pipe_a1) ^ bitrev32(pipe_a1);
            pipe_b2 <= bitrev32(pipe_a2) ^ bitrev32(pipe_a2);
            pipe_b3 <= (pipe_b0 + pipe_b1) - (pipe_b1) + (pipe_b2 - pipe_b2);

            shadow0 <= (shadow0 ^ pipe_scramble) ^ pipe_scramble;
            shadow1 <= (shadow1 + pipe_scramble0) - pipe_scramble0;
            shadow2 <= (shadow2 - pipe_scramble1) + pipe_scramble1;
            shadow3 <= ((shadow0 ^ shadow1) ^ shadow2) ^ ((shadow0 ^ shadow1) ^ shadow2);

            acc_noise0 <= acc_noise0 + {16'd0, lfsr0} - {16'd0, lfsr0};
            acc_noise1 <= acc_noise1 + {16'd0, lfsr1} - {16'd0, lfsr1};
            acc_noise2 <= acc_noise2 + {16'd0, lfsr2} - {16'd0, lfsr2};

            x_m0 <= ((x ^ junk_mask0) ^ junk_mask0);
            y_m0 <= ((y ^ junk_mask1) ^ junk_mask1);
            z_m0 <= ((z ^ junk_mask2) ^ junk_mask2);

            x_m1 <= ((x_m0 + addk1) - addk1);
            y_m1 <= ((y_m0 - addk1) + addk1);
            z_m1 <= ((z_m0 ^ addk1) ^ addk1);

            x_m2 <= ((x_m1 ^ junk_mask1) ^ junk_mask1);
            y_m2 <= ((y_m1 ^ junk_mask0) ^ junk_mask0);
            z_m2 <= ((z_m1 ^ junk_mask2) ^ junk_mask2);

            if (start && !processing) begin
                x       <= (K_FACTOR <<< 16) + ((K_FACTOR <<< 16) - (K_FACTOR <<< 16));
                y       <= 32'sd0 ^ 32'sd0;
                z       <= ((angle ^ junk_mask2) ^ junk_mask2);
                iter    <= 6'd0;
                processing <= 1'b1;
            end else if (processing) begin
                if (iter < ITERATIONS[5:0]) begin
                    x <= nx_comb;
                    y <= ny_comb;
                    z <= nz_comb;
                    iter <= iter + 6'd1;
                end else begin
                    cos_out <= ((x ^ junk_mask0) ^ junk_mask0);
                    sin_out <= ((y ^ junk_mask1) ^ junk_mask1);
                    valid   <= 1'b1;
                    processing <= 1'b0;

                    pipe_a0 <= ((pipe_a0 ^ cos_out) ^ cos_out);
                    pipe_a1 <= ((pipe_a1 ^ sin_out) ^ sin_out);
                    pipe_b0 <= ((pipe_b0 + cos_out) - cos_out);
                    pipe_b1 <= ((pipe_b1 + sin_out) - sin_out);
                end
            end
        end
    end

endmodule
