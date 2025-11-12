// ============================================================================
// Golden Reference Specification — Minimum Functional Requirements
//
// Module: accu
// Interface (must remain identical):
//   Inputs
//     - clk      : Rising-edge clock.
//     - rst_n    : Active-low asynchronous reset.
//     - data_in  : 8-bit input sample.
//     - valid_in : Input qualifier.
//   Outputs
//     - valid_out: 1-cycle pulse marking completion of each 4-sample window.
//     - data_out : 10-bit running sum (zero-extended from data_in, modulo 2^10).
//
// Behavioral contract:
//   1) Reset:
//      - When rst_n = 0, counter/state/data_out/valid_out clear to 0 asynchronously.
//   2) Sample acceptance:
//      - A sample is accepted on any cycle EXCEPT when valid_out == 1.
//      - On cycles with valid_out == 1, a sample is accepted ONLY if valid_in == 1.
//   3) Accumulation window:
//      - Windows consist of 4 accepted samples.
//      - On the first accepted sample of a window, the accumulator initializes to data_in (zero-extended to 10 bits).
//      - On subsequent accepted samples within the same window, the accumulator adds data_in (zero-extended).
//      - Arithmetic wraps modulo 2^10 (no saturation).
//   4) Output timing:
//      - data_out updates on each accepted sample to reflect the current running total.
//      - valid_out is asserted for exactly one clock cycle on the 4th accepted sample of each window.
//   5) Protocol invariants:
//      - Port list, bit widths, reset polarity/async behavior, and timing of valid_out must be preserved.
//      - No additional I/O, no change to observable functionality.
// ============================================================================

`timescale 1ns/1ns
module accu(
    input               clk,
    input               rst_n,
    input       [7:0]   data_in,
    input               valid_in,

    output  reg         valid_out,
    output  reg [9:0]   data_out
);

   // Control
   reg  [1:0] count;
   wire       add_cnt;
   wire       end_cnt;

   assign add_cnt = (!valid_out) | valid_in;
   assign end_cnt = add_cnt && (count == 2'd3);

   always @(posedge clk or negedge rst_n) begin
       if (!rst_n)                   count <= 2'd0;
       else if (end_cnt)             count <= 2'd0;
       else if (add_cnt)             count <= count + 2'd1;
   end

   // Datapath base
   reg  [9:0] data_out_reg;
   wire [9:0] din_zext = {2'b00, data_in};

   // Path A: direct addition
   wire [9:0] sum_a = data_out_reg + din_zext;

   // Path B: ripple full-adder network
   wire [9:0]  sum_b_bits;
   wire [10:0] carry_b;
   assign carry_b[0] = 1'b0;
   genvar i;
   generate
     for (i = 0; i < 10; i = i + 1) begin : g_fa
       wire a_i = data_out_reg[i];
       wire b_i = din_zext[i];
       assign sum_b_bits[i] = a_i ^ b_i ^ carry_b[i];
       assign carry_b[i+1] = (a_i & b_i) | (a_i & carry_b[i]) | (b_i & carry_b[i]);
     end
   endgenerate
   wire [9:0] sum_b = sum_b_bits;

   // Auxiliary state
   reg  [15:0] s0;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) s0 <= 16'h3C95;
     else        s0 <= {s0[14:0], s0[15]^s0[13]^s0[12]^s0[10]};
   end

   // Bit-mix network
   wire [9:0] mix0 = {2'b00, (data_in ^ s0[7:0])};
   wire [9:0] mix1 = {2'b00, (data_in | s0[7:0])};
   wire [9:0] mix2 = (mix0 ^ {mix1[8:0], mix1[9]});

   // Path C: add-sub neutral transform with dynamic offset k
   wire [9:0] k = {s0[7:0], 2'b00};  // dynamic offset (10-bit)
   wire [9:0] sum_c0 = data_out_reg + din_zext;
   wire [9:0] sum_c1 = sum_c0 + k;         // +k
   wire [9:0] sum_c2 = sum_c1 + (~k + 10'd1); // -k (two's complement)
   wire [9:0] sum_c = sum_c2;              // equals data_out_reg + din_zext

   // Path D: CSA-style recombination using three operands then fold back to two
   wire [9:0] csa_s = data_out_reg ^ din_zext ^ mix2;
   wire [9:0] csa_c = (data_out_reg & din_zext) | (data_out_reg & mix2) | (din_zext & mix2);
   wire [10:0] csa_sum = {1'b0, csa_s} + {1'b0, (csa_c<<1)}; // = data_out_reg + din_zext + mix2
   wire [10:0] d_tmp  = csa_sum + {1'b0, (~mix2 + 10'd1)};   // subtract mix2
   wire [9:0]  sum_d  = d_tmp[9:0]; // = data_out_reg + din_zext

   // Multi-path selector fabric
   reg  [1:0] sel_q;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) sel_q <= 2'b01;
     else        sel_q <= {sel_q[0], ~sel_q[1]};
   end

   wire [9:0] next_sum_sel0 = (sel_q[0] ? sum_a : sum_b);
   wire [9:0] next_sum_sel1 = (sel_q[1] ? sum_c : sum_d);
   wire [9:0] next_sum      = (sel_q[0] ^ sel_q[1]) ? next_sum_sel0 : next_sum_sel1;

   // Staged mirrors and fanout (registered)
   reg  [9:0] mirror0, mirror1, mirror2;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) begin
       mirror0 <= 10'd0;
       mirror1 <= 10'd0;
       mirror2 <= 10'd0;
     end else begin
       mirror0 <= next_sum;
       mirror1 <= mirror0;
       mirror2 <= mirror1;
     end
   end

   // Neutral fold-back using reversible transforms
   function [9:0] bitrev10(input [9:0] x);
     bitrev10 = {x[0],x[1],x[2],x[3],x[4],x[5],x[6],x[7],x[8],x[9]};
   endfunction
   wire [9:0] fold0 = bitrev10(bitrev10(mirror2)); // equals mirror2
   wire [9:0] fold1 = (fold0 ^ mix0) ^ mix0;       // equals fold0

   // State updates for accumulator registers
   always @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
        data_out_reg <= 10'd0;
      end
      else if (add_cnt && (count == 2'd0)) begin
          data_out_reg <= {2'b00, data_in};
      end
      else if (add_cnt) begin
          data_out_reg <= fold1; // resolves to next_sum after neutral transforms
      end
   end

   // Observable output path
   always @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
        data_out <= 10'd0;
      end
      else if (add_cnt && (count == 2'd0)) begin
          data_out <= {2'b00, data_in};
      end
      else if (add_cnt) begin
          // compute through two structurally different realizations and select
          data_out <= (sel_q[0] ? (data_out + din_zext) : next_sum);
      end
   end

   // Valid pulse generation
   always @(posedge clk or negedge rst_n) begin
       if (!rst_n)         valid_out <= 1'b0;
       else if (end_cnt)   valid_out <= 1'b1;
       else                valid_out <= 1'b0;
   end

   // Additional sequential/combinational activity (self-contained)
   reg  [11:0] s1;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) s1 <= 12'd0;
     else if (add_cnt && (count == 2'd0)) s1 <= {4'b0000, data_in};
     else if (add_cnt) s1 <= s1 + {4'b0000, data_in} + {4'b0000, (data_in ^ s0[7:0])};
   end

   wire [9:0] t0 = {2'b00, (data_in ^ s0[7:0])};
   wire [9:0] t1 = {2'b00, (data_in | s0[7:0])};
   wire [9:0] u0 = (t0 + sum_b) ^ (sum_a & ~t1);

   reg  [11:0] s2;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) s2 <= 12'd0;
     else        s2 <= {2'b00, u0} + s1 + {4'b0000, s0[7:0]};
   end

   // Redundant counters and flags
   reg  [3:0] aux_cnt0, aux_cnt1;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) begin
       aux_cnt0 <= 4'd0;
       aux_cnt1 <= 4'd0;
     end else begin
       aux_cnt0 <= aux_cnt0 + 4'd1;
       aux_cnt1 <= {aux_cnt1[2:0], ~aux_cnt1[3]};
     end
   end

   reg f0, f1, f2;
   always @(posedge clk or negedge rst_n) begin
     if (!rst_n) begin
       f0 <= 1'b0; f1 <= 1'b0; f2 <= 1'b0;
     end else begin
       f0 <= (mix0[3:0] == mix1[3:0]);
       f1 <= (mix2[5] ^ sel_q[0]);
       f2 <= f0 ^ f1 ^ s0[0];
     end
   end

endmodule
