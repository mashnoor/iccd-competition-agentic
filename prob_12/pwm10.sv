module pwm10 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [9:0]  duty,
    output reg         pwm_out
);
    reg [9:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= 10'h000;
            pwm_out <= 1'b0;
        end else begin
            cnt <= cnt + 10'h001;
            pwm_out <= (cnt < duty);
        end
    end
endmodule