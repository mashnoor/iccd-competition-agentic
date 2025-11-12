module shift18(
  input clk,
  input load,
  input ena,
  input [1:0] amount,
  input [63:0] data,
  output reg [63:0] q
);

  wire [63:0] sh_l1 = {q[62:0], 1'b0};
  wire [63:0] sh_l8 = {q[55:0], 8'b0};
  wire [63:0] sh_r1 = {q[63], q[63:1]};
  wire [63:0] sh_r8 = {{8{q[63]}}, q[63:8]};

  always @(posedge clk) begin
    if (load) begin
      q <= data;
    end else if (ena) begin
      case (amount)
        2'b00: q <= sh_l1;
        2'b01: q <= sh_l8;
        2'b10: q <= sh_r1;
        2'b11: q <= sh_r8;
      endcase
    end
  end

endmodule