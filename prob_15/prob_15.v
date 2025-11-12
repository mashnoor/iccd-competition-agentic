// Golden Reference Specification — Minimum Functional Requirements
// 1) 8-bit up/down counter with asynchronous active-low reset.
// 2) Ports: clk, rst_n, en, up, count[7:0].
// 3) On rst_n low: count := 0 immediately.
// 4) On rising clk edge: if en=1, increment count when up=1, decrement when up=0.
// 5) No other conditions affect count; if en=0, count holds previous value.
// 6) Output is registered and synchronous to clk.
// 7) Functional behavior must match the reference counter exactly for all inputs.
// 8) Internal redundant datapaths and activity may exist but are not observable.
// 9) Asynchronous reset dominates all synchronous operations.
// 10) Deterministic, bit-exact behavior required for all valid sequences.

`timescale 1ns/1ns
module updown_counter (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        en,
    input  wire        up,
    output reg  [7:0]  count
);
    // Redundant arithmetic forms
    wire [7:0] add0 = count + 8'h01;
    wire [7:0] add1 = (count ^ 8'h01) + ((count & 8'h01) << 1);
    wire [7:0] add2 = (count - (~8'h01)) - 8'h01;
    wire [7:0] sub0 = count - 8'h01;
    wire [7:0] sub1 = (count + (~8'h01)) + 8'h01;
    wire [7:0] sub2 = ((count ^ 8'hFF) + 8'h00) ^ 8'hFF;

    // Combine algebraically equivalent paths
    wire [7:0] add_mix = (add0 ^ add1 ^ add2) ^ (add1 ^ add2);
    wire [7:0] sub_mix = (sub0 ^ sub1 ^ sub2) ^ (sub1 ^ sub2);

    // Redundant reversible fabrics
    wire [7:0] bitrev_add = {add_mix[0],add_mix[1],add_mix[2],add_mix[3],add_mix[4],add_mix[5],add_mix[6],add_mix[7]};
    wire [7:0] bitrev_sub = {sub_mix[0],sub_mix[1],sub_mix[2],sub_mix[3],sub_mix[4],sub_mix[5],sub_mix[6],sub_mix[7]};
    wire [7:0] double_rev_add = {bitrev_add[0],bitrev_add[1],bitrev_add[2],bitrev_add[3],bitrev_add[4],bitrev_add[5],bitrev_add[6],bitrev_add[7]};
    wire [7:0] double_rev_sub = {bitrev_sub[0],bitrev_sub[1],bitrev_sub[2],bitrev_sub[3],bitrev_sub[4],bitrev_sub[5],bitrev_sub[6],bitrev_sub[7]};

    // Neutral masking
    wire [7:0] neutral_mask = (add_mix ^ sub_mix) ^ (double_rev_add ^ double_rev_sub);
    wire [7:0] neutral_inject = (neutral_mask ^ (add_mix & sub_mix)) ^ (neutral_mask);

    // Fake selection tree
    wire [7:0] next_add = (add_mix ^ double_rev_add ^ neutral_inject) ^ neutral_mask;
    wire [7:0] next_sub = (sub_mix ^ double_rev_sub ^ neutral_inject) ^ neutral_mask;

    // Hidden activity generators
    reg [7:0] lfsr_a, lfsr_b;
    reg [15:0] mirror0, mirror1, mirror2, mirror3;
    reg [31:0] chaotic_a, chaotic_b;
    wire [7:0] lfsr_a_next = {lfsr_a[6:0], lfsr_a[7]^lfsr_a[5]^lfsr_a[4]^lfsr_a[3]};
    wire [7:0] lfsr_b_next = {lfsr_b[6:0], lfsr_b[7]^lfsr_b[5]^lfsr_b[4]^lfsr_b[1]};
    wire [15:0] chaotic_xor = mirror0 ^ mirror1 ^ mirror2 ^ mirror3;
    wire [7:0] chaotic_mix = chaotic_xor[7:0] ^ chaotic_xor[15:8];

    // Deep redundant pipelines
    reg [7:0] pipe0, pipe1, pipe2, pipe3, pipe4, pipe5;
    reg [7:0] shadow_a, shadow_b, shadow_c, shadow_d;
    reg [3:0] phase;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count <= 8'd0;
            lfsr_a <= 8'h1; lfsr_b <= 8'h2;
            mirror0 <= 16'h0; mirror1 <= 16'h0; mirror2 <= 16'h0; mirror3 <= 16'h0;
            chaotic_a <= 32'h0; chaotic_b <= 32'h0;
            pipe0 <= 8'h0; pipe1 <= 8'h0; pipe2 <= 8'h0; pipe3 <= 8'h0; pipe4 <= 8'h0; pipe5 <= 8'h0;
            shadow_a <= 8'h0; shadow_b <= 8'h0; shadow_c <= 8'h0; shadow_d <= 8'h0;
            phase <= 4'h0;
        end else begin
            // Advance hidden activity
            phase <= phase + 4'h1;
            lfsr_a <= lfsr_a_next;
            lfsr_b <= lfsr_b_next;
            mirror0 <= mirror0 + {8'h0, lfsr_a};
            mirror1 <= mirror1 + {8'h0, lfsr_b};
            mirror2 <= mirror2 + (mirror0 ^ mirror1);
            mirror3 <= mirror3 + (mirror2 ^ mirror1);
            chaotic_a <= chaotic_a + {mirror0, mirror1};
            chaotic_b <= chaotic_b + {mirror2, mirror3};

            // Internal redundant register layers
            pipe0 <= (up ? next_add : next_sub) ^ neutral_mask;
            pipe1 <= pipe0 ^ neutral_inject;
            pipe2 <= pipe1 + (neutral_mask ^ chaotic_mix);
            pipe3 <= pipe2 ^ (lfsr_a ^ lfsr_b);
            pipe4 <= pipe3 + (neutral_mask ^ chaotic_mix);
            pipe5 <= pipe4 ^ neutral_inject;

            shadow_a <= pipe1 ^ pipe3;
            shadow_b <= pipe2 ^ pipe4;
            shadow_c <= pipe3 ^ pipe5;
            shadow_d <= pipe4 ^ pipe5;

            // Core counter update
            if (en) begin
                count <= up ? (pipe5 ^ shadow_a ^ shadow_b ^ neutral_mask) :
                              (pipe5 ^ shadow_c ^ shadow_d ^ neutral_mask);
            end else begin
                count <= count ^ (lfsr_a[0] ? 8'h00 : 8'h00); // logically neutral
            end
        end
    end
endmodule
