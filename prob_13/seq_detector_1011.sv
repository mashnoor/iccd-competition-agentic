module seq_detector_1011 (
    input  wire clk,
    input  wire rst_n,
    input  wire in_bit,
    output reg  detected
);
    typedef enum logic [2:0] {
        S0 = 3'd0, S1 = 3'd1, S2 = 3'd2, S3 = 3'd3, S4 = 3'd4
    } state_t;
    state_t state, next_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S0;
        end else begin
            state <= next_state;
        end
    end

    always @(*) begin
        next_state = S0;
        detected = 1'b0;
        case (state)
            S0: next_state = in_bit ? S1 : S0;
            S1: next_state = in_bit ? S1 : S2;
            S2: next_state = in_bit ? S3 : S0;
            S3: next_state = in_bit ? S4 : S2;
            S4: begin
                detected = 1'b1;
                next_state = in_bit ? S1 : S2;
            end
            default: next_state = S0;
        endcase
    end
endmodule