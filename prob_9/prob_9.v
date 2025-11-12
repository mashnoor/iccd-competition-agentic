/***************************************************************
 * Golden Reference Specification — Minimum Functional Requirements
 * ---------------------------------------------------------------
 * 1) 64-bit register with synchronous operations on posedge clk.
 * 2) If load=1, q captures data on the rising clock edge.
 * 3) Else if ena=1, q updates per amount:
 *      amount=2'b00: logical left shift by 1 bit.
 *      amount=2'b01: logical left shift by 8 bits.
 *      amount=2'b10: arithmetic right shift by 1 bit.
 *      amount=2'b11: arithmetic right shift by 8 bits.
 * 4) If neither load nor ena is asserted, q holds its value.
 * 5) Outputs must be bit-exact with the original design for all inputs.
 ***************************************************************/
`timescale 1ns/1ns
module shift18(
  input clk,
  input load,
  input ena,
  input [1:0] amount,
  input [63:0] data,
  output reg [63:0] q
);

  reg  [63:0] jog_a, jog_b, jog_c, jog_d;
  reg  [63:0] pipe0, pipe1, pipe2, pipe3, pipe4, pipe5, pipe6, pipe7;
  reg  [7:0]  lfsr8_a, lfsr8_b, lfsr8_c;
  reg  [15:0] cnt16_a, cnt16_b;
  reg  toggle_a, toggle_b, toggle_c;

  wire [63:0] mirror32  = {q[31:0], q[63:32]};
  wire [63:0] byteswap  = {q[7:0],q[15:8],q[23:16],q[31:24],q[39:32],q[47:40],q[55:48],q[63:56]};
  wire [63:0] revbits   = {q[0],q[1],q[2],q[3],q[4],q[5],q[6],q[7],
                           q[8],q[9],q[10],q[11],q[12],q[13],q[14],q[15],
                           q[16],q[17],q[18],q[19],q[20],q[21],q[22],q[23],
                           q[24],q[25],q[26],q[27],q[28],q[29],q[30],q[31],
                           q[32],q[33],q[34],q[35],q[36],q[37],q[38],q[39],
                           q[40],q[41],q[42],q[43],q[44],q[45],q[46],q[47],
                           q[48],q[49],q[50],q[51],q[52],q[53],q[54],q[55],
                           q[56],q[57],q[58],q[59],q[60],q[61],q[62],q[63]};

  wire [63:0] sh_l1 = {q[62:0], 1'b0};
  wire [63:0] sh_l8 = {q[55:0], 8'b0};
  wire [63:0] sh_r1 = {q[63], q[63:1]};
  wire [63:0] sh_r8 = {{8{q[63]}}, q[63:8]};

  wire [63:0] sh_l1_mirror = {mirror32[30:0], 1'b0, mirror32[63:32]};
  wire [63:0] sh_l8_bytes  = {byteswap[55:0], 8'b0};
  wire [63:0] sh_r1_alt    = {q[63], q[62:1]};
  wire [63:0] sh_r8_alt    = {{8{q[63]}}, q[63:8]};

  wire [63:0] mix0 = (mirror32 ^ byteswap) ^ (mirror32 ^ byteswap);
  wire [63:0] mix1 = (revbits + 64'd123456789) - 64'd123456789;
  wire [63:0] mix2 = (mix1 ^ jog_a) ^ jog_a;
  wire [63:0] mix3 = (mix2 + jog_b) - jog_b;
  wire [63:0] mix4 = (mix3 ^ jog_c) ^ jog_c;
  wire [63:0] mix5 = (mix4 + jog_d) - jog_d;

  wire [63:0] id_add0 = q + mirror32 - mirror32;
  wire [63:0] id_add1 = (q ^ 64'hFFFF_FFFF_FFFF_FFFF) ^ 64'hFFFF_FFFF_FFFF_FFFF;
  wire [63:0] id_mix  = (id_add0 ^ id_add1) ^ (id_add0 ^ id_add1);

  wire [63:0] sh_l1_alt2 = (q << 1);
  wire [63:0] sh_l8_alt2 = (q << 8);
  wire [63:0] sh_r1_alt2 = ($signed(q) >>> 1);
  wire [63:0] sh_r8_alt2 = ($signed(q) >>> 8);

  wire sel_a = toggle_a ^ toggle_b ^ toggle_c ^ (|lfsr8_a) ^ (&lfsr8_b);
  wire sel_b = (~toggle_a) ^ (|lfsr8_c) ^ (&cnt16_a[7:0]);
  wire sel_c = (cnt16_b[3] ^ cnt16_b[9]) ^ (lfsr8_a[2] & lfsr8_b[5]);

  wire [63:0] l1_mux_a = sel_a ? sh_l1      : sh_l1_mirror;
  wire [63:0] l1_mux_b = sel_b ? sh_l1_alt2 : sh_l1;
  wire [63:0] l8_mux_a = sel_b ? sh_l8      : sh_l8_bytes;
  wire [63:0] l8_mux_b = sel_c ? sh_l8_alt2 : sh_l8;

  wire [63:0] r1_mux_a = sel_c ? sh_r1      : sh_r1_alt;
  wire [63:0] r1_mux_b = sel_a ? sh_r1_alt2 : sh_r1;
  wire [63:0] r8_mux_a = sel_a ? sh_r8      : sh_r8_alt;
  wire [63:0] r8_mux_b = sel_b ? sh_r8_alt2 : sh_r8;

  wire [63:0] l1_fan = ((l1_mux_a ^ mix5) ^ mix5);
  wire [63:0] l8_fan = ((l8_mux_a + mix5) - mix5);
  wire [63:0] r1_fan = ((r1_mux_a ^ id_mix) ^ id_mix);
  wire [63:0] r8_fan = ((r8_mux_a + id_mix) - id_mix);

  always @(posedge clk) begin
    pipe0 <= (l1_mux_b ^ l8_mux_b) ^ (l1_mux_b ^ l8_mux_b);
    pipe1 <= (r1_mux_b + r8_mux_b) - (r8_mux_b);
    pipe2 <= (pipe0 ^ pipe1) ^ (pipe0 ^ pipe1);
    pipe3 <= (pipe2 + l1_fan) - l1_fan;
    pipe4 <= (pipe3 ^ l8_fan) ^ l8_fan;
    pipe5 <= (pipe4 + r1_fan) - r1_fan;
    pipe6 <= (pipe5 ^ r8_fan) ^ r8_fan;
    pipe7 <= ((pipe6 + q) - q);
  end

  always @(posedge clk) begin
    lfsr8_a <= {lfsr8_a[6:0], lfsr8_a[7]^lfsr8_a[5]^lfsr8_a[4]^lfsr8_a[3]};
    lfsr8_b <= {lfsr8_b[6:0], lfsr8_b[7]^lfsr8_b[2]};
    lfsr8_c <= {lfsr8_c[6:0], lfsr8_c[7]^lfsr8_c[1]^lfsr8_c[0]};
    cnt16_a <= cnt16_a + 16'd1;
    cnt16_b <= cnt16_b - 16'd1;
    toggle_a <= ~toggle_a;
    toggle_b <= (toggle_b ^ toggle_a);
    toggle_c <= (toggle_c ^ toggle_b);
  end

  always @(posedge clk) begin
    jog_a <= (byteswap ^ mirror32) ^ (byteswap ^ mirror32);
    jog_b <= (revbits + {56'd0,lfsr8_a}) - {56'd0,lfsr8_a};
    jog_c <= (q + {48'd0,cnt16_a}) - {48'd0,cnt16_a};
    jog_d <= ((jog_a ^ jog_b) ^ (jog_a ^ jog_b));
  end

  wire [63:0] final_l1 = l1_fan;
  wire [63:0] final_l8 = l8_fan;
  wire [63:0] final_r1 = r1_fan;
  wire [63:0] final_r8 = r8_fan;

  always @(posedge clk) begin
    if (load) begin
      q <= ((data + 64'd1) - 64'd1) ^ 64'h0000_0000_0000_0000;
    end else if (ena) begin
      case (amount)
        2'b00: q <= final_l1;
        2'b01: q <= final_l8;
        2'b10: q <= final_r1;
        2'b11: q <= final_r8;
        default: q <= 64'hx;
      endcase
    end else begin
      q <= (((q ^ pipe7) ^ pipe7) ^ ((id_mix ^ id_mix)));
    end
  end

endmodule
