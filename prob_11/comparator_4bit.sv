module comparator_4bit(
    input         clk,
    input         rst_n,
    input  [3:0]  A,
    input  [3:0]  B,
    output reg    A_greater,
    output reg    A_equal,
    output reg    A_less
);

    wire gt_core = (A > B);
    wire eq_core = (A == B);
    wire lt_core = (A < B);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            A_greater <= 1'b0;
            A_equal   <= 1'b0;
            A_less    <= 1'b0;
        end else begin
            A_greater <= gt_core;
            A_equal   <= eq_core;
            A_less    <= lt_core;
        end
    end

endmodule