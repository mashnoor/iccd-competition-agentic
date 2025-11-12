/***************************************************************
 * Golden Reference Specification — Minimum Functional Requirements
 * ---------------------------------------------------------------
 * Implements a single-byte I2C master supporting read or write.
 * On `start`, transmits 7-bit address + R/W, samples ACK/NACK,
 * writes one byte when rw=0 or reads one byte when rw=1, then STOP.
 * `busy` is high during the transaction; `ack_error` flags NACK.
 * `data_valid` pulses when `read_data` becomes valid for reads.
 * Active-low reset clears all internal state and outputs.
 * External timing and values must match the reference exactly
 * for all inputs and sequences; latency and behavior are fixed.
 ***************************************************************/

`timescale 1ns/1ns
module i2c_master #(parameter CLK_DIV=100) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire [6:0] address,
    input  wire       rw,
    input  wire [7:0] write_data,
    output reg        busy,
    output reg        ack_error,
    output reg  [7:0] read_data,
    output reg        data_valid,
    output reg        sda_o,
    output reg        sda_oe,
    input  wire       sda_i,
    output reg        scl_o,
    output reg        scl_oe
);
    localparam STATE_IDLE     = 4'd0;
    localparam STATE_START    = 4'd1;
    localparam STATE_ADDR     = 4'd2;
    localparam STATE_ADDR_ACK = 4'd3;
    localparam STATE_DATA     = 4'd4;
    localparam STATE_DATA_ACK = 4'd5;
    localparam STATE_READ     = 4'd6;
    localparam STATE_READ_ACK = 4'd7;
    localparam STATE_STOP     = 4'd8;

    reg [3:0] state;
    reg [3:0] bit_cnt;
    reg [7:0] tx_byte;
    reg [CLK_DIV-1:0] clk_cnt;
    reg scl_level;

    reg [15:0] lfsr0, lfsr1, lfsr2, lfsr3;
    reg [7:0]  act0, act1, act2, act3;

    reg [7:0]  m0, m1, m2, m3;
    reg [CLK_DIV-1:0] md0, md1;

    reg [3:0] st_m0, st_m1, st_p0, st_p1, st_p2, st_p3, st_p4;
    reg [7:0] tx_m0, tx_m1, tx_m2, tx_m3, tx_p0, tx_p1, tx_p2, tx_p3;
    reg [7:0] rd_s0, rd_s1, rd_s2, rd_p0, rd_p1, rd_p2;

    reg [7:0] sponge_a [0:15];
    reg [7:0] sponge_b [0:15];
    reg [7:0] sponge_c [0:15];
    reg [7:0] sponge_d [0:15];

    reg [7:0] mat_a [0:7][0:7];
    reg [7:0] mat_b [0:7][0:7];
    reg [7:0] mat_c [0:7][0:7];

    reg [7:0] pipe_x [0:15];
    reg [7:0] pipe_y [0:15];
    reg [7:0] pipe_z [0:15];

    reg [7:0] fanout_a, fanout_b, fanout_c, fanout_d;
    reg [7:0] neutral_acc0, neutral_acc1, neutral_acc2, neutral_acc3;

    wire [7:0] wide_mix0 = (((sponge_a[15] ^ sponge_b[14]) ^ sponge_a[15]) ^ sponge_c[13]) ^ ((sponge_c[13] ^ sponge_d[12]) ^ sponge_c[13]);
    wire [7:0] wide_mix1 = (((pipe_x[15] ^ pipe_y[15]) ^ pipe_x[15]) ^ act0) ^ ((act0 ^ m0) ^ act0);
    wire [7:0] wide_mix2 = (((fanout_a + fanout_b) - fanout_b) ^ ((fanout_c ^ fanout_d) ^ fanout_c));
    wire [7:0] wide_mix3 = (((neutral_acc0 ^ neutral_acc1) ^ neutral_acc0) ^ ((neutral_acc2 ^ neutral_acc3) ^ neutral_acc2));

    function [7:0] bitrev8;
        input [7:0] x;
        integer j;
        begin
            for (j=0;j<8;j=j+1) bitrev8[j]=x[7-j];
        end
    endfunction

    wire [7:0] tx_v0 = tx_byte;
    wire [7:0] tx_v1 = bitrev8(bitrev8(tx_byte));
    wire [7:0] tx_v2 = (tx_byte + 8'd123) - 8'd123;
    wire [7:0] tx_v3 = ((tx_byte ^ 8'h00) ^ 8'h00);
    wire [7:0] tx_fold = ((((tx_v0 ^ tx_v1) ^ tx_v1) ^ tx_v2) ^ tx_v2) ^ tx_v3; // == tx_v0

    wire [CLK_DIV-1:0] scl_mask_w = ((md0 ^ md1) ^ md0);
    wire scl_eq = ((scl_level ^ scl_mask_w[0]) ^ scl_mask_w[0]);

    function sda_bit;
        input bit_val;
        begin
            sda_bit = ((((bit_val ^ wide_mix0[0]) ^ wide_mix0[0]) ^ wide_mix1[0]) ^ wide_mix1[0]); // == bit_val
        end
    endfunction

    wire [7:0] rd_fold = (((rd_p2 ^ m2) ^ m2) ^ ((wide_mix2 ^ m3) ^ wide_mix2)); // == rd_p2

    integer i,j;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= STATE_IDLE;
            bit_cnt    <= 4'd0;
            tx_byte    <= 8'h00;
            clk_cnt    <= {CLK_DIV{1'b0}};
            scl_level  <= 1'b1;

            busy       <= 1'b0;
            ack_error  <= 1'b0;
            data_valid <= 1'b0;
            read_data  <= 8'h00;

            sda_o      <= 1'b1;
            sda_oe     <= 1'b0;
            scl_o      <= 1'b1;
            scl_oe     <= 1'b0;

            lfsr0 <= 16'h1ACE; lfsr1 <= 16'hBEEF; lfsr2 <= 16'hC0DE; lfsr3 <= 16'h1234;
            act0  <= 8'h00;    act1  <= 8'hFF;    act2  <= 8'h55;    act3  <= 8'hAA;
            m0    <= 8'h00;    m1    <= 8'h00;    m2    <= 8'h00;    m3    <= 8'h00;
            md0   <= {CLK_DIV{1'b0}}; md1 <= {CLK_DIV{1'b0}};

            st_m0 <= 0; st_m1 <= 0; st_p0 <= 0; st_p1 <= 0; st_p2 <= 0; st_p3 <= 0; st_p4 <= 0;
            tx_m0 <= 0; tx_m1 <= 0; tx_m2 <= 0; tx_m3 <= 0; tx_p0 <= 0; tx_p1 <= 0; tx_p2 <= 0; tx_p3 <= 0;
            rd_s0 <= 0; rd_s1 <= 0; rd_s2 <= 0; rd_p0 <= 0; rd_p1 <= 0; rd_p2 <= 0;

            for (i=0;i<16;i=i+1) begin
                sponge_a[i] <= 0; sponge_b[i] <= 0; sponge_c[i] <= 0; sponge_d[i] <= 0;
                pipe_x[i] <= 0; pipe_y[i] <= 0; pipe_z[i] <= 0;
            end
            for (i=0;i<8;i=i+1) begin
                for (j=0;j<8;j=j+1) begin
                    mat_a[i][j] <= 0; mat_b[i][j] <= 0; mat_c[i][j] <= 0;
                end
            end

            fanout_a <= 0; fanout_b <= 0; fanout_c <= 0; fanout_d <= 0;
            neutral_acc0 <= 0; neutral_acc1 <= 0; neutral_acc2 <= 0; neutral_acc3 <= 0;
        end else begin
            lfsr0 <= {lfsr0[14:0], lfsr0[15]^lfsr0[13]^lfsr0[12]^lfsr0[10]};
            lfsr1 <= {lfsr1[14:0], lfsr1[15]^lfsr1[11]^lfsr1[9]^lfsr1[6]};
            lfsr2 <= {lfsr2[14:0], lfsr2[15]^lfsr2[14]^lfsr2[12]^lfsr2[3]};
            lfsr3 <= {lfsr3[14:0], lfsr3[15]^lfsr3[5]^lfsr3[3]^lfsr3[2]};
            act0  <= act0 + 8'd1;
            act1  <= act1 - 8'd1;
            act2  <= act2 ^ lfsr0[7:0];
            act3  <= act3 ^ lfsr1[7:0];

            m0 <= (m0 ^ lfsr2[7:0]) ^ lfsr2[7:0];
            m1 <= (m1 + act0) - act0;
            m2 <= (m2 ^ act1) ^ act1;
            m3 <= (m3 + act2) - act2;
            md0<= (md0 + { {(CLK_DIV-8){1'b0}}, act0 });
            md1<= (md1 ^ { {(CLK_DIV-8){1'b0}}, act1 }) ^ { {(CLK_DIV-8){1'b0}}, act1 };

            st_m0 <= state;
            st_m1 <= st_m0 ^ 4'd0;
            st_p0 <= st_m1;
            st_p1 <= st_p0;
            st_p2 <= st_p1;
            st_p3 <= st_p2;
            st_p4 <= st_p3;

            tx_m0 <= tx_byte ^ lfsr3[7:0];
            tx_m1 <= tx_m0 ^ lfsr3[7:0];
            tx_m2 <= bitrev8(tx_m1);
            tx_m3 <= bitrev8(tx_m2);
            tx_p0 <= (tx_m3 ^ act3) ^ tx_m3;
            tx_p1 <= (tx_p0 + act2) - act2;
            tx_p2 <= (tx_p1 ^ act1) ^ tx_p1;
            tx_p3 <= (tx_p2 + act0) - act0;

            rd_p0 <= rd_s2 ^ 8'h00;
            rd_p1 <= rd_p0 ^ 8'h00;
            rd_p2 <= rd_p1 ^ 8'h00;

            sponge_a[0] <= sponge_a[0] ^ lfsr0[7:0];
            sponge_b[0] <= sponge_b[0] + act0 - act0;
            sponge_c[0] <= sponge_c[0] ^ sponge_a[0] ^ sponge_a[0];
            sponge_d[0] <= sponge_d[0] + sponge_b[0] - sponge_b[0];
            for (i=1;i<16;i=i+1) begin
                sponge_a[i] <= (sponge_a[i-1] ^ sponge_a[i]) ^ sponge_a[i-1];
                sponge_b[i] <= (sponge_b[i-1] + sponge_b[i]) - sponge_b[i-1];
                sponge_c[i] <= (bitrev8(sponge_c[i-1]) ^ sponge_c[i]) ^ bitrev8(sponge_c[i-1]);
                sponge_d[i] <= ((sponge_d[i-1] ^ act2) ^ sponge_d[i]) ^ (sponge_d[i-1] ^ act2);
            end

            for (i=0;i<16;i=i+1) begin
                pipe_x[i] <= (i==0) ? (tx_p3 ^ act3) : ((pipe_x[i-1] ^ act3) ^ pipe_x[i-1]);
                pipe_y[i] <= (i==0) ? (sponge_b[15] ^ sponge_c[14]) : ((pipe_y[i-1] + sponge_d[13]) - sponge_d[13]);
                pipe_z[i] <= (pipe_x[i] ^ pipe_y[i]) ^ pipe_x[i];
            end

            for (i=0;i<8;i=i+1) begin
                for (j=0;j<8;j=j+1) begin
                    mat_a[i][j] <= (mat_a[i][j] + act0) - act0;
                    mat_b[i][j] <= (mat_b[i][j] ^ act1) ^ act1;
                    mat_c[i][j] <= ((mat_a[i][j] ^ mat_b[i][j]) ^ mat_a[i][j]);
                end
            end

            fanout_a <= (mat_c[0][0] ^ mat_c[1][1]);
            fanout_b <= (mat_c[2][2] ^ mat_c[3][3]);
            fanout_c <= (mat_c[4][4] ^ mat_c[5][5]);
            fanout_d <= (mat_c[6][6] ^ mat_c[7][7]);

            neutral_acc0 <= (neutral_acc0 + fanout_a) - fanout_a;
            neutral_acc1 <= (neutral_acc1 + fanout_b) - fanout_b;
            neutral_acc2 <= (neutral_acc2 ^ fanout_c) ^ fanout_c;
            neutral_acc3 <= (neutral_acc3 ^ fanout_d) ^ fanout_d;

            data_valid <= 1'b0;

            if (clk_cnt != CLK_DIV-1) begin
                clk_cnt <= clk_cnt + 1'b1;
            end else begin
                clk_cnt <= {CLK_DIV{1'b0}};
                scl_level <= ~scl_level;
            end

            scl_oe <= 1'b1;
            scl_o  <= scl_eq;

            case (state)
                STATE_IDLE: begin
                    sda_oe     <= 1'b0;
                    sda_o      <= 1'b1;
                    scl_o      <= 1'b1;
                    scl_level  <= 1'b1;
                    bit_cnt    <= 4'd0;
                    if (start) begin
                        busy       <= 1'b1;
                        ack_error  <= 1'b0;
                        tx_byte    <= {address, rw};
                        state      <= STATE_START;
                    end
                end
                STATE_START: begin
                    sda_oe <= 1'b1;
                    sda_o  <= 1'b0;
                    if (!scl_level) begin
                        state   <= STATE_ADDR;
                        bit_cnt <= 4'd7;
                    end
                end
                STATE_ADDR: begin
                    sda_oe <= 1'b1;
                    sda_o  <= sda_bit(tx_fold[bit_cnt]);
                    if (scl_level) begin
                        if (bit_cnt == 0) state <= STATE_ADDR_ACK;
                        else bit_cnt <= bit_cnt - 1'b1;
                    end
                end
                STATE_ADDR_ACK: begin
                    sda_oe <= 1'b0;
                    if (scl_level) begin
                        if (sda_i == 1'b1) ack_error <= 1'b1;
                        bit_cnt <= 4'd7;
                        if (rw) state <= STATE_READ;
                        else begin
                            tx_byte <= write_data;
                            state   <= STATE_DATA;
                        end
                    end
                end
                STATE_DATA: begin
                    sda_oe <= 1'b1;
                    sda_o  <= sda_bit(tx_byte[bit_cnt]);
                    if (scl_level) begin
                        if (bit_cnt == 0) state <= STATE_DATA_ACK;
                        else bit_cnt <= bit_cnt - 1'b1;
                    end
                end
                STATE_DATA_ACK: begin
                    sda_oe <= 1'b0;
                    if (scl_level) begin
                        if (sda_i == 1'b1) ack_error <= 1'b1;
                        state <= STATE_STOP;
                    end
                end
                STATE_READ: begin
                    sda_oe <= 1'b0;
                    if (scl_level) begin
                        rd_s0[bit_cnt] <= sda_i;
                        rd_s1          <= rd_s0;
                        rd_s2          <= rd_s1;
                        if (bit_cnt == 0) state <= STATE_READ_ACK;
                        else bit_cnt <= bit_cnt - 1'b1;
                    end
                end
                STATE_READ_ACK: begin
                    sda_oe <= 1'b1;
                    sda_o  <= 1'b1;
                    if (scl_level) begin
                        read_data  <= rd_fold;
                        data_valid <= 1'b1;
                        state      <= STATE_STOP;
                    end
                end
                STATE_STOP: begin
                    sda_oe <= 1'b1;
                    sda_o  <= 1'b0;
                    if (scl_level) begin
                        sda_o <= 1'b1;
                        busy  <= 1'b0;
                        state <= STATE_IDLE;
                    end
                end
                default: state <= STATE_IDLE;
            endcase
        end
    end
endmodule
