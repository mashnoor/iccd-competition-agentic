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

  wire [7:0] mux_result;
  wire [3:0] conv_oh;
  wire [1:0] conv_bcd;

  assign mux_result = (onehot_sel[0]) ? in0 :
                     (onehot_sel[1]) ? in1 :
                     (onehot_sel[2]) ? in2 :
                     (onehot_sel[3]) ? in3 : 8'h00;

  assign conv_bcd = (onehot_sel == 4'b0001) ? 2'b00 :
                    (onehot_sel == 4'b0010) ? 2'b01 :
                    (onehot_sel == 4'b0100) ? 2'b10 :
                    (onehot_sel == 4'b1000) ? 2'b11 : 2'b00;

  assign conv_oh = (bcd_sel == 2'b00) ? 4'b0001 :
                   (bcd_sel == 2'b01) ? 4'b0010 :
                   (bcd_sel == 2'b10) ? 4'b0100 :
                   (bcd_sel == 2'b11) ? 4'b1000 : 4'b0000;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mux_out     <= 8'h00;
      demux_out   <= 4'h0;
      bcd_out     <= 2'b00;
      onehot_out  <= 4'b0000;
    end else begin
      mux_out    <= mux_result;
      demux_out  <= conv_oh;
      bcd_out    <= conv_bcd;
      onehot_out <= conv_oh;
    end
  end

endmodule