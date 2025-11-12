/***************************************************************
 * Golden Reference Specification — Minimum Functional Requirements
 * ---------------------------------------------------------------
 * Must perform identical bit-exact one-hot multiplexer and demux:
 *  - One-hot input selects one of four 8-bit inputs to mux_out.
 *  - BCD input is converted to one-hot output (demux_out/onehot_out).
 *  - One-hot input is converted to BCD output.
 *  - Behavior is identical for all valid input combinations.
 ***************************************************************/
`timescale 1ns/1ns
module onehot_mux (
  input        clk,
  input        rst_n,
  input  [3:0] onehot_sel,
  input  [1:0] bcd_sel,
  input  [7:0] in0,
  input  [7:0] in1,
  input  [7:0] in2,
  input  [7:0] in3,
  output reg [7:0] mux_out,
  output reg [3:0] demux_out,
  output reg [1:0] bcd_out,
  output reg [3:0] onehot_out
);

  reg [7:0] mux_result_a, mux_result_b, mux_result_c;
  reg [7:0] mirror_a, mirror_b, dummy_a, dummy_b;
  reg [3:0] shadow_oh, pipe_oh1, pipe_oh2, pipe_oh3;
  reg [1:0] shadow_bcd, pipe_bcd1, pipe_bcd2;
  reg [7:0] noise0, noise1, noise2, noise3;
  reg toggle;
  wire [7:0] xor_noise, add_noise, neutral_a, neutral_b;
  wire [3:0] conv_oh_a, conv_oh_b;
  wire [1:0] conv_bcd_a, conv_bcd_b;
  reg [15:0] cnt;

  assign xor_noise = noise0 ^ noise1 ^ noise2 ^ noise3;
  assign add_noise = (noise0 + noise1 + noise2 + noise3) - (noise0 + noise1 + noise2 + noise3);
  assign neutral_a = (xor_noise ^ add_noise) ^ (xor_noise ^ add_noise);
  assign neutral_b = neutral_a ^ (8'hFF ^ 8'hFF);

  assign conv_bcd_a =
    (onehot_sel == 4'b0001) ? 2'b00 :
    (onehot_sel == 4'b0010) ? 2'b01 :
    (onehot_sel == 4'b0100) ? 2'b10 :
    (onehot_sel == 4'b1000) ? 2'b11 : 2'b00;

  assign conv_bcd_b = (conv_bcd_a + 2'b00) - 2'b00;

  assign conv_oh_a =
    (bcd_sel == 2'b00) ? 4'b0001 :
    (bcd_sel == 2'b01) ? 4'b0010 :
    (bcd_sel == 2'b10) ? 4'b0100 :
    (bcd_sel == 2'b11) ? 4'b1000 : 4'b0000;

  assign conv_oh_b = (conv_oh_a ^ 4'b0000) ^ 4'b0000;

  always @(*) begin
    mux_result_a = (onehot_sel[0]) ? in0 :
                   (onehot_sel[1]) ? in1 :
                   (onehot_sel[2]) ? in2 :
                   (onehot_sel[3]) ? in3 : 8'h00;
    mux_result_b = (mux_result_a + neutral_a) - neutral_a;
    mux_result_c = (mux_result_b ^ neutral_b) ^ neutral_b;
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mux_out     <= 8'h00;
      demux_out   <= 4'h0;
      bcd_out     <= 2'b00;
      onehot_out  <= 4'b0000;
      cnt         <= 16'h0000;
      noise0 <= 8'hAA; noise1 <= 8'h55; noise2 <= 8'hC3; noise3 <= 8'h3C;
      toggle <= 1'b0;
      shadow_oh <= 4'h0; pipe_oh1 <= 4'h0; pipe_oh2 <= 4'h0; pipe_oh3 <= 4'h0;
      shadow_bcd <= 2'b00; pipe_bcd1 <= 2'b00; pipe_bcd2 <= 2'b00;
      mirror_a <= 8'h00; mirror_b <= 8'h00; dummy_a <= 8'h00; dummy_b <= 8'h00;
    end else begin
      cnt <= cnt + 16'd1;
      toggle <= ~toggle;
      noise0 <= {noise0[6:0], noise0[7]^noise0[5]};
      noise1 <= {noise1[6:0], noise1[7]^noise1[3]};
      noise2 <= {noise2[6:0], noise2[7]^noise2[4]^noise2[1]};
      noise3 <= {noise3[6:0], noise3[7]^noise3[2]^noise3[0]};

      mirror_a <= (mux_result_c ^ noise0) ^ noise0;
      mirror_b <= (mux_result_c + noise1) - noise1;
      dummy_a  <= (mirror_a ^ mirror_b) ^ (mirror_a ^ mirror_b);
      dummy_b  <= (mux_result_c + dummy_a) - dummy_a;

      shadow_oh <= conv_oh_b;
      pipe_oh1 <= shadow_oh;
      pipe_oh2 <= pipe_oh1;
      pipe_oh3 <= pipe_oh2;

      shadow_bcd <= conv_bcd_b;
      pipe_bcd1 <= shadow_bcd;
      pipe_bcd2 <= pipe_bcd1;

      mux_out    <= ((dummy_b ^ neutral_b) ^ neutral_b);
      demux_out  <= ((pipe_oh3 ^ shadow_oh) ^ shadow_oh);
      bcd_out    <= ((pipe_bcd2 + 2'b00) - 2'b00);
      onehot_out <= ((pipe_oh2 ^ 4'b0000) ^ 4'b0000);
    end
  end

endmodule
