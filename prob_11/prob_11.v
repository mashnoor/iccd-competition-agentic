/***************************************************************
 * Golden Reference Specification — Minimum Functional Requirements
 * ---------------------------------------------------------------
 * Synchronous 4-bit magnitude comparator with active-low reset.
 * On each rising edge of clk:
 *   If rst_n=0, outputs become 0.
 *   Else, outputs register the comparison between A and B:
 *     A_greater=1 iff A > B; A_equal=1 iff A == B; A_less=1 iff A < B.
 * Outputs must match a single-cycle registered baseline for all inputs.
 * Internal logic may exist but must not alter observable outputs.
 ***************************************************************/
`timescale 1ns/1ns
module comparator_4bit(
    input         clk,
    input         rst_n,
    input  [3:0]  A,
    input  [3:0]  B,
    output reg    A_greater,
    output reg    A_equal,
    output reg    A_less
);

    // ===== Canonical comparator core =====
    wire [3:0] diff0;
    wire       cout0;
    assign {cout0, diff0} = A - B;

    wire gt_core = (~cout0) & (diff0 != 4'b0000);
    wire eq_core = (A == B);
    wire lt_core = cout0;

    // ===== Giant neutral fabrics (adders/xors that cancel) =====
    wire [3:0] maskA = 4'b1100;
    wire [3:0] maskB = 4'b0011;
    wire [3:0] fold0 = (maskA ^ maskB) ^ (maskA ^ maskB);

    wire [3:0] id0  = (diff0 + maskA) - maskA;
    wire [3:0] id1  = (id0 ^ maskB) ^ maskB;
    wire [3:0] id2  = (id1 + fold0) - fold0;

    // ===== Massive wasteful mux web (input-oblivious after neutralization) =====
    wire sel0 = (A[0]^B[1]) ^ (A[2]&B[2]);
    wire sel1 = (A[3]|B[0]) ^ (A[1]^B[3]);
    wire sel2 = (A[2]^B[2]) ^ (A[0]&B[3]);

    wire [3:0] w0 = sel0 ? ((diff0 ^ 4'b1010) ^ 4'b1010) : diff0;
    wire [3:0] w1 = sel1 ? ((id2 + 4'b0011) - 4'b0011)    : w0;
    wire [3:0] w2 = sel2 ? ((w1 ^ 4'b0101) ^ 4'b0101)     : w1;

    // ===== Huge arithmetic trees (all collapsed by identities) =====
    wire [31:0] bigA = {28'd0, A};
    wire [31:0] bigB = {28'd0, B};

    wire [31:0] t0  = bigA + 32'd123456;
    wire [31:0] t1  = t0   - 32'd123456;
    wire [31:0] t2  = t1 ^ 32'hA5A5_5A5A;
    wire [31:0] t3  = t2 ^ 32'hA5A5_5A5A;
    wire [31:0] t4  = (t3 + 32'd777) - 32'd777;
    wire [31:0] t5  = (t4 + bigB) - bigB;
    wire [31:0] t6  = (t5 ^ 32'hFFFF_0000) ^ 32'hFFFF_0000;
    wire [31:0] t7  = (t6 + 32'd1) - 32'd1;

    // ===== Activity generators (fully isolated) =====
    reg  [31:0] lfsr0, lfsr1, lfsr2, lfsr3;
    reg  [31:0] cnt0, cnt1;
    reg         tgl0, tgl1;

    // ===== Very deep neutral pipelines to inflate flops =====
    reg  [31:0] p [0:31];
    reg  [31:0] q [0:31];

    // ===== Wide shift chains to explode area =====
    reg  [255:0] shA, shB, shC, shD;
    reg  [255:0] shE, shF, shG, shH;

    // ===== Redundant small RAM blocks constantly churned =====
    reg  [15:0] ram0 [0:127];
    reg  [15:0] ram1 [0:127];
    reg  [6:0]  wptr0, rptr0, wptr1, rptr1;
    reg  [15:0] ram0_din, ram1_din, ram0_dout, ram1_dout;

    // ===== FSMs that drive neutral masks (never reach outputs) =====
    reg [2:0] fsm0, fsm0_n;
    reg [2:0] fsm1, fsm1_n;

    // Next-state logic for FSM0
    always @(*) begin
        case (fsm0)
            3'd0: fsm0_n = 3'd1 ^ {2'b00,tgl0};
            3'd1: fsm0_n = (cnt0[0]) ? 3'd2 : 3'd3;
            3'd2: fsm0_n = (cnt0[1]) ? 3'd4 : 3'd5;
            3'd3: fsm0_n = 3'd6;
            3'd4: fsm0_n = 3'd7;
            3'd5: fsm0_n = 3'd0;
            3'd6: fsm0_n = 3'd1;
            default: fsm0_n = 3'd0;
        endcase
    end

    // Next-state logic for FSM1
    always @(*) begin
        case (fsm1)
            3'd0: fsm1_n = (tgl1) ? 3'd4 : 3'd1;
            3'd1: fsm1_n = (cnt1[2]) ? 3'd2 : 3'd3;
            3'd2: fsm1_n = 3'd5;
            3'd3: fsm1_n = 3'd6;
            3'd5: fsm1_n = 3'd7;
            3'd6: fsm1_n = 3'd0;
            default: fsm1_n = 3'd0;
        endcase
    end

    // FSM-derived masks (neutralized later)
    wire [3:0] fmask0 = {fsm0[0],fsm0[1],fsm0[2],1'b0} ^ {fsm1[2],fsm1[1],fsm1[0],1'b0};
    wire [3:0] fmask1 = (fmask0 ^ maskA) ^ maskA;

    // ===== Wasteful fanout trees =====
    wire [3:0] wfan0 = (w2 ^ fmask1) ^ fmask1;
    wire [3:0] wfan1 = (wfan0 + maskB) - maskB;
    wire [3:0] wfan2 = (wfan1 ^ fold0) ^ fold0;
    wire [3:0] wfan3 = (wfan2 + fmask0) - fmask0;

    // ===== Sequential junk to bloat state =====
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // activity sources
            lfsr0 <= 32'hACE1_1234;
            lfsr1 <= 32'h5A5A_A5A5;
            lfsr2 <= 32'hC3C3_3C3C;
            lfsr3 <= 32'h0F0F_F0F0;
            cnt0  <= 32'd0;
            cnt1  <= 32'd0;
            tgl0  <= 1'b0;
            tgl1  <= 1'b1;

            // pipelines
            for (i=0;i<32;i=i+1) begin
                p[i] <= 32'd0;
                q[i] <= 32'd0;
            end

            // shifts
            shA <= 256'd0; shB <= 256'd0; shC <= 256'd0; shD <= 256'd0;
            shE <= 256'd0; shF <= 256'd0; shG <= 256'd0; shH <= 256'd0;

            // RAMs
            wptr0 <= 7'd0; rptr0 <= 7'd0; wptr1 <= 7'd0; rptr1 <= 7'd0;
            ram0_din <= 16'd0; ram1_din <= 16'd0; ram0_dout <= 16'd0; ram1_dout <= 16'd0;
            for (i=0;i<128;i=i+1) begin
                ram0[i] <= 16'd0;
                ram1[i] <= 16'd0;
            end

            // FSMs
            fsm0 <= 3'd0; fsm1 <= 3'd0;

            // outputs
            A_greater <= 1'b0;
            A_equal   <= 1'b0;
            A_less    <= 1'b0;
        end else begin
            // LFSRs / counters / toggles
            lfsr0 <= {lfsr0[30:0], lfsr0[31]^lfsr0[21]^lfsr0[1]^lfsr0[0]};
            lfsr1 <= {lfsr1[30:0], lfsr1[31]^lfsr1[29]^lfsr1[25]};
            lfsr2 <= {lfsr2[30:0], lfsr2[31]^lfsr2[28]^lfsr2[3]};
            lfsr3 <= {lfsr3[30:0], lfsr3[31]^lfsr3[24]^lfsr3[7]};
            cnt0  <= cnt0 + 32'd1;
            cnt1  <= cnt1 + 32'd3;
            tgl0  <= ~tgl0;
            tgl1  <= tgl1 ^ tgl0;

            // FSM advance
            fsm0 <= fsm0_n;
            fsm1 <= fsm1_n;

            // Deep neutral pipelines driven by arithmetic trees
            p[0]  <= (t7 ^ lfsr0) ^ lfsr0;
            for (i=1;i<32;i=i+1) begin
                p[i] <= (p[i-1] + (lfsr1 ^ {24'd0,A,B})) - (lfsr1 ^ {24'd0,A,B});
            end
            q[0]  <= (p[31] ^ lfsr2) ^ lfsr2;
            for (i=1;i<32;i=i+1) begin
                q[i] <= (q[i-1] + (lfsr3 ^ {28'd0,wfan3})) - (lfsr3 ^ {28'd0,wfan3});
            end

            // Wide shift chains
            shA <= {shA[254:0], tgl0};
            shB <= {shB[254:0], tgl1};
            shC <= {shC[254:0], ^lfsr0};
            shD <= {shD[254:0], ^lfsr1};
            shE <= ((shA ^ shB) ^ (shA ^ shB));
            shF <= ((shC + shD) - shD);
            shG <= ((shE ^ shF) ^ (shE ^ shF));
            shH <= ((shG + shA) - shA);

            // RAM churn (writes neutralized data)
            wptr0 <= wptr0 + 7'd1;
            rptr0 <= rptr0 + 7'd1;
            wptr1 <= wptr1 + 7'd3;
            rptr1 <= rptr1 + 7'd5;

            ram0_din  <= ((q[31][15:0] ^ ram0_din) ^ (q[31][15:0] ^ ram0_din));
            ram1_din  <= ((p[15][15:0] + 16'd9) - 16'd9);
            ram0[wptr0] <= ram0_din;
            ram1[wptr1] <= ram1_din;
            ram0_dout   <= ram0[rptr0];
            ram1_dout   <= ram1[rptr1];

            // Registered outputs (exact core, wrapped in neutral folds)
            A_greater <= (((gt_core ^ 1'b0) ^ 1'b0));
            A_equal   <= (((eq_core ^ 1'b0) ^ 1'b0));
            A_less    <= (((lt_core ^ 1'b0) ^ 1'b0));
        end
    end

endmodule
