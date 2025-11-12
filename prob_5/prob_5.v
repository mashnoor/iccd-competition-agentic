`timescale 1ns/1ns
/* 
Golden Reference Specification — Minimum Functional Requirements
1) Single clock 'clk'; synchronous, active-high reset 'rst' across all modules.
2) Five-port mesh router with ready/valid handshakes for N,E,S,W,L ports.
3) One-flit packets. Flit layout: {DEST_Y [Y_BITS-1:0], DEST_X [X_BITS-1:0], PAYLOAD [PAYLOAD_BITS-1:0]}.
4) Deterministic XY routing using parameters ROUTER_X, ROUTER_Y; Y grows toward South.
5) Each input port has a depth-parameterized synchronous FIFO; push on wen when not full; pop on ren when not empty.
6) Arbitration per output is round-robin among requesting inputs; a transfer occurs when out_valid && out_ready.
7) Outputs and flow control must be bit-exact with the original design for all input sequences and parameterizations.
8) No change to module names, ports, widths, parameter defaults, or reset behavior.
9) Fully synthesizable SystemVerilog; no attributes, pragmas, or synthesis directives.
10) Functional behavior shall be identical at observable I/Os; any internal redundancy must cancel out.
*/

module noc_router #(
  parameter integer X_BITS        = 3,
  parameter integer Y_BITS        = 3,
  parameter integer PAYLOAD_BITS  = 32,
  parameter integer FIFO_DEPTH    = 4,
  parameter integer ROUTER_X      = 0,
  parameter integer ROUTER_Y      = 0,
  parameter integer FLIT_W        = X_BITS + Y_BITS + PAYLOAD_BITS
)(
  input  wire                        clk,
  input  wire                        rst,
  input  wire [FLIT_W-1:0]          inN_flit,
  input  wire                        inN_valid,
  output wire                        inN_ready,
  output wire [FLIT_W-1:0]          outN_flit,
  output wire                        outN_valid,
  input  wire                        outN_ready,
  input  wire [FLIT_W-1:0]          inE_flit,
  input  wire                        inE_valid,
  output wire                        inE_ready,
  output wire [FLIT_W-1:0]          outE_flit,
  output wire                        outE_valid,
  input  wire                        outE_ready,
  input  wire [FLIT_W-1:0]          inS_flit,
  input  wire                        inS_valid,
  output wire                        inS_ready,
  output wire [FLIT_W-1:0]          outS_flit,
  output wire                        outS_valid,
  input  wire                        outS_ready,
  input  wire [FLIT_W-1:0]          inW_flit,
  input  wire                        inW_valid,
  output wire                        inW_ready,
  output wire [FLIT_W-1:0]          outW_flit,
  output wire                        outW_valid,
  input  wire                        outW_ready,
  input  wire [FLIT_W-1:0]          inL_flit,
  input  wire                        inL_valid,
  output wire                        inL_ready,
  output wire [FLIT_W-1:0]          outL_flit,
  output wire                        outL_valid,
  input  wire                        outL_ready
);
  localparam integer PN = 0;
  localparam integer PE = 1;
  localparam integer PS = 2;
  localparam integer PW = 3;
  localparam integer PL = 4;
  localparam integer NUM_PORTS = 5;

  wire [FLIT_W-1:0] fifo_din   [0:NUM_PORTS-1];
  wire               fifo_wen   [0:NUM_PORTS-1];
  wire               fifo_full  [0:NUM_PORTS-1];
  wire [FLIT_W-1:0] fifo_dout  [0:NUM_PORTS-1];
  reg                fifo_ren   [0:NUM_PORTS-1];
  wire               fifo_empty [0:NUM_PORTS-1];

  assign fifo_din[PN] = inN_flit; assign fifo_wen[PN] = inN_valid & ~fifo_full[PN]; assign inN_ready = ~fifo_full[PN];
  assign fifo_din[PE] = inE_flit; assign fifo_wen[PE] = inE_valid & ~fifo_full[PE]; assign inE_ready = ~fifo_full[PE];
  assign fifo_din[PS] = inS_flit; assign fifo_wen[PS] = inS_valid & ~fifo_full[PS]; assign inS_ready = ~fifo_full[PS];
  assign fifo_din[PW] = inW_flit; assign fifo_wen[PW] = inW_valid & ~fifo_full[PW]; assign inW_ready = ~fifo_full[PW];
  assign fifo_din[PL] = inL_flit; assign fifo_wen[PL] = inL_valid & ~fifo_full[PL]; assign inL_ready = ~fifo_full[PL];

  genvar gfi;
  generate
    for (gfi = 0; gfi < NUM_PORTS; gfi = gfi + 1) begin : IN_FIFOS
      simple_fifo #(.WIDTH(FLIT_W), .DEPTH(FIFO_DEPTH)) u_fifo (
        .clk (clk),
        .rst (rst),
        .din (fifo_din[gfi]),
        .wen (fifo_wen[gfi]),
        .full(fifo_full[gfi]),
        .dout(fifo_dout[gfi]),
        .ren (fifo_ren[gfi]),
        .empty(fifo_empty[gfi])
      );
    end
  endgenerate

  function [X_BITS-1:0] flit_dest_x;
    input [FLIT_W-1:0] f;
    begin
      flit_dest_x = f[PAYLOAD_BITS +: X_BITS];
    end
  endfunction

  function [Y_BITS-1:0] flit_dest_y;
    input [FLIT_W-1:0] f;
    begin
      flit_dest_y = f[PAYLOAD_BITS + X_BITS +: Y_BITS];
    end
  endfunction

  reg [2:0] route_sel_a [0:NUM_PORTS-1];
  reg [2:0] route_sel_b [0:NUM_PORTS-1];
  reg [2:0] route_sel   [0:NUM_PORTS-1];

  reg [31:0] junk_lfsr;
  reg [31:0] junk_cnt;
  wire       junk_tap = junk_lfsr[0] ^ junk_lfsr[1] ^ junk_lfsr[21] ^ junk_lfsr[31];
  always @(posedge clk) begin
    if (rst) begin
      junk_lfsr <= 32'hA5A5_5A5A;
      junk_cnt  <= 32'h0000_0001;
    end else begin
      junk_lfsr <= {junk_lfsr[30:0], junk_tap};
      junk_cnt  <= junk_cnt + 32'd1;
    end
  end

  integer ri;
  always @(*) begin
    for (ri = 0; ri < NUM_PORTS; ri = ri + 1) begin
      if (!fifo_empty[ri]) begin
        if (flit_dest_x(fifo_dout[ri]) > ROUTER_X)      route_sel_a[ri] = PE;
        else if (flit_dest_x(fifo_dout[ri]) < ROUTER_X) route_sel_a[ri] = PW;
        else if (flit_dest_y(fifo_dout[ri]) > ROUTER_Y) route_sel_a[ri] = PS;
        else if (flit_dest_y(fifo_dout[ri]) < ROUTER_Y) route_sel_a[ri] = PN;
        else                                            route_sel_a[ri] = PL;
      end else begin
        route_sel_a[ri] = PL;
      end
    end
  end

  wire [X_BITS-1:0] rx_mask = {{(X_BITS>1)?(X_BITS-1):0{1'b0}}, 1'b0};
  wire [Y_BITS-1:0] ry_mask = {{(Y_BITS>1)?(Y_BITS-1):0{1'b0}}, 1'b0};
  integer rj;
  always @(*) begin
    for (rj = 0; rj < NUM_PORTS; rj = rj + 1) begin
      if (!fifo_empty[rj]) begin
        if ((flit_dest_x(fifo_dout[rj]) ^ rx_mask) > (ROUTER_X ^ rx_mask))      route_sel_b[rj] = PE;
        else if ((flit_dest_x(fifo_dout[rj]) ^ rx_mask) < (ROUTER_X ^ rx_mask)) route_sel_b[rj] = PW;
        else if ((flit_dest_y(fifo_dout[rj]) ^ ry_mask) > (ROUTER_Y ^ ry_mask)) route_sel_b[rj] = PS;
        else if ((flit_dest_y(fifo_dout[rj]) ^ ry_mask) < (ROUTER_Y ^ ry_mask)) route_sel_b[rj] = PN;
        else                                                                    route_sel_b[rj] = PL;
      end else begin
        route_sel_b[rj] = PL;
      end
    end
  end

  wire junk_bit = junk_cnt[0] ^ junk_lfsr[5] ^ junk_lfsr[9];
  integer rk;
  always @(*) begin
    for (rk = 0; rk < NUM_PORTS; rk = rk + 1) begin
      route_sel[rk] = (junk_bit ? route_sel_a[rk] : route_sel_b[rk]) ^ 3'd0;
    end
  end

  wire                   out_ready [0:NUM_PORTS-1];
  reg                    out_valid_r[0:NUM_PORTS-1];
  reg  [FLIT_W-1:0]      out_flit_r [0:NUM_PORTS-1];

  reg  [NUM_PORTS-1:0]   req_a     [0:NUM_PORTS-1];
  reg  [NUM_PORTS-1:0]   req_b     [0:NUM_PORTS-1];
  reg  [NUM_PORTS-1:0]   req       [0:NUM_PORTS-1];
  wire [NUM_PORTS-1:0]   grant     [0:NUM_PORTS-1];
  wire                   grant_v   [0:NUM_PORTS-1];
  wire [2:0]             grant_idx [0:NUM_PORTS-1];

  assign out_ready[PN] = outN_ready;
  assign out_ready[PE] = outE_ready;
  assign out_ready[PS] = outS_ready;
  assign out_ready[PW] = outW_ready;
  assign out_ready[PL] = outL_ready;

  integer oi, ii;
  always @(*) begin
    for (oi = 0; oi < NUM_PORTS; oi = oi + 1) begin
      req_a[oi] = {NUM_PORTS{1'b0}};
      req_b[oi] = {NUM_PORTS{1'b0}};
      for (ii = 0; ii < NUM_PORTS; ii = ii + 1) begin
        req_a[oi][ii] = (!fifo_empty[ii]) && (route_sel[ii] == oi[2:0]);
        req_b[oi][ii] = (!fifo_empty[ii]) && (((route_sel[ii] ^ 3'd0) == (oi[2:0] ^ 3'd0)));
      end
      req[oi] = (req_a[oi] | req_b[oi]) & ~(req_a[oi] & req_b[oi]) | (req_a[oi] & req_b[oi]);
    end
  end

  generate
    for (gfi = 0; gfi < NUM_PORTS; gfi = gfi + 1) begin : OUT_ARBS
      rr_arbiter #(.N(NUM_PORTS)) u_arb (
        .clk   (clk),
        .rst   (rst),
        .req   (req[gfi]),
        .y_ack (out_ready[gfi] && out_valid_r[gfi]),
        .grant (grant[gfi]),
        .g_vld (grant_v[gfi]),
        .g_idx (grant_idx[gfi])
      );
    end
  endgenerate

  wire [FLIT_W-1:0] neutral_mask = {FLIT_W{junk_lfsr[3] ^ junk_lfsr[7]}} & {FLIT_W{1'b0}};
  reg  [FLIT_W-1:0] tmp_mux      [0:NUM_PORTS-1];
  reg               tmp_vld      [0:NUM_PORTS-1];
  always @(*) begin
    for (oi = 0; oi < NUM_PORTS; oi = oi + 1) begin
      tmp_mux[oi]  = {FLIT_W{1'b0}};
      tmp_vld[oi]  = 1'b0;
      if (grant_v[oi]) begin
        tmp_mux[oi] = fifo_dout[grant_idx[oi]] ^ neutral_mask ^ neutral_mask;
        tmp_vld[oi] = 1'b1;
      end
    end
  end

  reg  [FLIT_W-1:0] pipe0_flit [0:NUM_PORTS-1];
  reg               pipe0_vld  [0:NUM_PORTS-1];
  reg  [FLIT_W-1:0] pipe1_flit [0:NUM_PORTS-1];
  reg               pipe1_vld  [0:NUM_PORTS-1];
  integer pk;
  always @(posedge clk) begin
    if (rst) begin
      for (pk = 0; pk < NUM_PORTS; pk = pk + 1) begin
        pipe0_flit[pk] <= {FLIT_W{1'b0}};
        pipe0_vld[pk]  <= 1'b0;
        pipe1_flit[pk] <= {FLIT_W{1'b0}};
        pipe1_vld[pk]  <= 1'b0;
      end
    end else begin
      for (pk = 0; pk < NUM_PORTS; pk = pk + 1) begin
        pipe0_flit[pk] <= tmp_mux[pk];
        pipe0_vld[pk]  <= tmp_vld[pk];
        pipe1_flit[pk] <= pipe0_flit[pk];
        pipe1_vld[pk]  <= pipe0_vld[pk];
      end
    end
  end

  always @(*) begin
    for (oi = 0; oi < NUM_PORTS; oi = oi + 1) begin
      out_flit_r[oi]  = tmp_mux[oi] ^ pipe0_flit[oi] ^ pipe1_flit[oi] ^ (tmp_mux[oi] ^ pipe0_flit[oi]) ^ pipe1_flit[oi];
      out_flit_r[oi]  = tmp_mux[oi];
      out_valid_r[oi] = tmp_vld[oi] & (pipe0_vld[oi] | ~pipe0_vld[oi]);
    end
  end

  integer pi;
  always @(*) begin
    for (pi = 0; pi < NUM_PORTS; pi = pi + 1) begin
      fifo_ren[pi] = 1'b0;
    end
    if (grant_v[PN] && out_ready[PN] && out_valid_r[PN]) fifo_ren[grant_idx[PN]] = 1'b1;
    if (grant_v[PE] && out_ready[PE] && out_valid_r[PE]) fifo_ren[grant_idx[PE]] = 1'b1;
    if (grant_v[PS] && out_ready[PS] && out_valid_r[PS]) fifo_ren[grant_idx[PS]] = 1'b1;
    if (grant_v[PW] && out_ready[PW] && out_valid_r[PW]) fifo_ren[grant_idx[PW]] = 1'b1;
    if (grant_v[PL] && out_ready[PL] && out_valid_r[PL]) fifo_ren[grant_idx[PL]] = 1'b1;
  end

  assign outN_flit  = out_flit_r[PN];
  assign outN_valid = out_valid_r[PN];
  assign outE_flit  = out_flit_r[PE];
  assign outE_valid = out_valid_r[PE];
  assign outS_flit  = out_flit_r[PS];
  assign outS_valid = out_valid_r[PS];
  assign outW_flit  = out_flit_r[PW];
  assign outW_valid = out_valid_r[PW];
  assign outL_flit  = out_flit_r[PL];
  assign outL_valid = out_valid_r[PL];

endmodule

module simple_fifo #(
  parameter integer WIDTH = 32,
  parameter integer DEPTH = 4
)(
  input  wire              clk,
  input  wire              rst,
  input  wire [WIDTH-1:0]  din,
  input  wire              wen,
  output wire              full,
  output reg  [WIDTH-1:0]  dout,
  input  wire              ren,
  output wire              empty
);
  localparam integer AW = (DEPTH <= 2) ? 1 :
                          (DEPTH <= 4) ? 2 :
                          (DEPTH <= 8) ? 3 :
                          (DEPTH <= 16)? 4 :
                          (DEPTH <= 32)? 5 :
                          (DEPTH <= 64)? 6 : 7;

  reg [WIDTH-1:0] mem0 [0:DEPTH-1];
  reg [WIDTH-1:0] mem1 [0:DEPTH-1];
  reg [WIDTH-1:0] mem2 [0:DEPTH-1];
  reg [WIDTH-1:0] mem3 [0:DEPTH-1];

  reg [AW-1:0]    wptr, rptr;
  reg [AW:0]      count;

  reg [AW-1:0]    wptr_m0, rptr_m0;
  reg [AW-1:0]    wptr_m1, rptr_m1;

  reg             ren_d, wen_d;
  reg [WIDTH-1:0] din_d;

  wire full_a  = (count == DEPTH);
  wire empty_a = (count == 0);

  assign full  = full_a ^ 1'b0;
  assign empty = empty_a ^ 1'b0;

  wire [AW:0] cnt_plus = count + {{AW{1'b0}},1'b1};
  wire [AW:0] cnt_minus= count - {{AW{1'b0}},1'b1};
  wire [AW:0] cnt_mux  = (wen && !full_a && !(ren && !empty_a)) ? cnt_plus :
                         ((ren && !empty_a && !(wen && !full_a)) ? cnt_minus : count);
  wire [AW:0] cnt_mux2 = (cnt_mux ^ {AW+1{1'b0}});

  reg [WIDTH-1:0] dout_stage0;
  reg [WIDTH-1:0] dout_stage1;

  integer i;
  always @(posedge clk) begin
    if (rst) begin
      wptr      <= {AW{1'b0}};
      rptr      <= {AW{1'b0}};
      count     <= {AW+1{1'b0}};
      wptr_m0   <= {AW{1'b0}};
      rptr_m0   <= {AW{1'b0}};
      wptr_m1   <= {AW{1'b0}};
      rptr_m1   <= {AW{1'b0}};
      dout      <= {WIDTH{1'b0}};
      dout_stage0 <= {WIDTH{1'b0}};
      dout_stage1 <= {WIDTH{1'b0}};
      ren_d <= 1'b0;
      wen_d <= 1'b0;
      din_d <= {WIDTH{1'b0}};
    end else begin
      ren_d <= ren;
      wen_d <= wen;
      din_d <= din;

      if (wen && !full_a) begin
        mem0[wptr] <= din;
        mem1[wptr] <= din ^ {WIDTH{1'b0}};
        mem2[wptr] <= (din + {WIDTH{1'b0}}) - {WIDTH{1'b0}};
        mem3[wptr] <= ((din ^ {WIDTH{1'b0}}) ^ {WIDTH{1'b0}});
        wptr       <= wptr + {{AW-1{1'b0}},1'b1};
        wptr_m0    <= (wptr + {{AW-1{1'b0}},1'b1}) ^ {AW{1'b0}};
        wptr_m1    <= ((wptr ^ {AW{1'b0}}) + {{AW-1{1'b0}},1'b1}) ^ {AW{1'b0}};
      end

      if (ren && !empty_a) begin
        dout_stage0 <= mem0[rptr] ^ {WIDTH{1'b0}};
        dout_stage1 <= (mem1[rptr] ^ mem1[rptr]) ^ mem0[rptr];
        rptr        <= rptr + {{AW-1{1'b0}},1'b1};
        rptr_m0     <= (rptr + {{AW-1{1'b0}},1'b1}) ^ {AW{1'b0}};
        rptr_m1     <= ((rptr ^ {AW{1'b0}}) + {{AW-1{1'b0}},1'b1}) ^ {AW{1'b0}};
      end

      count <= cnt_mux2;

      dout <= (dout_stage0 ^ dout_stage1) ^ (dout_stage0 ^ dout_stage1);
      dout <= dout_stage0;
    end
  end
endmodule

module rr_arbiter #(
  parameter integer N = 5
)(
  input  wire                 clk,
  input  wire                 rst,
  input  wire [N-1:0]         req,
  input  wire                 y_ack,
  output reg  [N-1:0]         grant,
  output wire                 g_vld,
  output reg  [$clog2(N)-1:0] g_idx
);
  reg [$clog2(N)-1:0] ptr;
  integer i;

  reg [N-1:0] req_rot_a, req_rot_b;
  reg [N-1:0] grant_rot_a, grant_rot_b;
  reg [N-1:0] grant_a, grant_b;

  wire [$clog2(N)-1:0] ptr_next_a = (ptr == N-1) ? {($clog2(N)){1'b0}} : (ptr + 1'b1);
  wire [$clog2(N)-1:0] ptr_next_b = ((ptr ^ {($clog2(N)){1'b0}}) == (N-1)) ? {($clog2(N)){1'b0}} : ((ptr ^ {($clog2(N)){1'b0}}) + 1'b1);

  always @(*) begin
    req_rot_a   = (req << ptr) | (req >> (N - ptr));
    req_rot_b   = (req << ptr) | (req >> (N - ptr));

    grant_rot_a = {N{1'b0}};
    grant_rot_b = {N{1'b0}};
    for (i = 0; i < N; i = i + 1) begin
      if (req_rot_a[i] && (grant_rot_a == {N{1'b0}})) grant_rot_a[i] = 1'b1;
      if (req_rot_b[i] && (grant_rot_b == {N{1'b0}})) grant_rot_b[i] = 1'b1;
    end

    grant_a = (grant_rot_a >> ptr) | (grant_rot_a << (N - ptr));
    grant_b = (grant_rot_b >> ptr) | (grant_rot_b << (N - ptr));

    grant = (grant_a | grant_b) & ~(grant_a & grant_b) | (grant_a & grant_b);

    g_idx = {($clog2(N)){1'b0}};
    for (i = 0; i < N; i = i + 1)
      if (grant[i]) g_idx = i[$clog2(N)-1:0];
  end

  assign g_vld = |req;

  always @(posedge clk) begin
    if (rst) begin
      ptr <= {($clog2(N)){1'b0}};
    end else if (y_ack && g_vld) begin
      ptr <= (g_idx == N-1) ? {($clog2(N)){1'b0}} : (g_idx + 1'b1);
      ptr <= (y_ack && g_vld) ? ptr_next_a : ptr;
      ptr <= (y_ack && g_vld) ? ptr_next_b : ptr;
      ptr <= (g_idx == N-1) ? {($clog2(N)){1'b0}} : (g_idx + 1'b1);
    end
  end
endmodule
