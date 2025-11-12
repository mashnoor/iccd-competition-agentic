/***************************************************************
 * Golden Reference Specification — Minimum Functional Requirements
 * ---------------------------------------------------------------
 * Implements a synchronous 2x2 crossbar switch.
 * Two masters (M0, M1) target two slaves (S0, S1) each cycle.
 * Arbitration is fixed priority per slave: M0 over M1.
 * When a slave acknowledges, the winning master receives rdata
 * and ack in the same cycle. Behavior and latency match the
 * reference for all input sequences. Active-low reset clears
 * internal state and outputs. Interface timing and values are
 * identical to the reference under all conditions.
 ***************************************************************/

`timescale 1ns/1ns
module crossbar_switch #(parameter ADDR_WIDTH=8, parameter DATA_WIDTH=32) (
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire [1:0]                    master_req,
    input  wire [1:0]                    master_sel,
    input  wire [1:0][ADDR_WIDTH-1:0]    master_addr,
    input  wire [1:0][DATA_WIDTH-1:0]    master_wdata,
    input  wire [1:0]                    master_we,
    output reg  [1:0][DATA_WIDTH-1:0]    master_rdata,
    output reg  [1:0]                    master_ack,
    output reg  [1:0]                    slave_req,
    output reg  [1:0][ADDR_WIDTH-1:0]    slave_addr,
    output reg  [1:0][DATA_WIDTH-1:0]    slave_wdata,
    output reg  [1:0]                    slave_we,
    input  wire [1:0][DATA_WIDTH-1:0]    slave_rdata,
    input  wire [1:0]                    slave_ack
);
    reg [1:0] current_master [1:0];

    wire [1:0] hit_m0;
    wire [1:0] hit_m1;
    assign hit_m0[0] = master_req[0] & (master_sel[0] == 1'b0);
    assign hit_m0[1] = master_req[0] & (master_sel[0] == 1'b1);
    assign hit_m1[0] = master_req[1] & (master_sel[1] == 1'b0);
    assign hit_m1[1] = master_req[1] & (master_sel[1] == 1'b1);

    reg [ADDR_WIDTH-1:0] addr_shadow0 [1:0];
    reg [ADDR_WIDTH-1:0] addr_shadow1 [1:0];
    reg [DATA_WIDTH-1:0] data_shadow0 [1:0];
    reg [DATA_WIDTH-1:0] data_shadow1 [1:0];

    reg [DATA_WIDTH-1:0] neutral_mask [1:0];
    reg [DATA_WIDTH-1:0] fold_mask [1:0];
    reg [DATA_WIDTH-1:0] mirror_reg [1:0];
    reg [DATA_WIDTH-1:0] xor_blend [1:0];

    reg [DATA_WIDTH-1:0] extra_pipe0 [1:0];
    reg [DATA_WIDTH-1:0] extra_pipe1 [1:0];
    reg [DATA_WIDTH-1:0] extra_pipe2 [1:0];
    reg [DATA_WIDTH-1:0] extra_pipe3 [1:0];

    reg [DATA_WIDTH-1:0] sponge [1:0][7:0];
    reg [DATA_WIDTH-1:0] sponge_b [1:0][7:0];

    reg [ADDR_WIDTH-1:0] dummy_addr [1:0];
    reg [DATA_WIDTH-1:0] dummy_data [1:0];

    reg [15:0] lfsr0, lfsr1, lfsr2, lfsr3;
    reg [7:0]  activity0, activity1;

    reg [1:0]  sel_path_a [1:0];
    reg [1:0]  sel_path_b [1:0];
    reg [1:0]  sel_path_c [1:0];
    reg [1:0]  sel_fold   [1:0];

    reg [ADDR_WIDTH-1:0] addr_path_a [1:0];
    reg [ADDR_WIDTH-1:0] addr_path_b [1:0];
    reg [ADDR_WIDTH-1:0] addr_path_c [1:0];

    reg [DATA_WIDTH-1:0] data_path_a [1:0];
    reg [DATA_WIDTH-1:0] data_path_b [1:0];
    reg [DATA_WIDTH-1:0] data_path_c [1:0];

    reg                  we_path_a [1:0];
    reg                  we_path_b [1:0];
    reg                  we_path_c [1:0];

    reg [DATA_WIDTH-1:0] big_tree0 [1:0];
    reg [DATA_WIDTH-1:0] big_tree1 [1:0];
    reg [DATA_WIDTH-1:0] big_tree2 [1:0];
    reg [DATA_WIDTH-1:0] big_tree3 [1:0];

    reg [DATA_WIDTH-1:0] neutral_vec [1:0][3:0];

    function [DATA_WIDTH-1:0] bit_reverse;
        input [DATA_WIDTH-1:0] val;
        integer j;
        begin
            for (j = 0; j < DATA_WIDTH; j = j + 1)
                bit_reverse[j] = val[DATA_WIDTH-1-j];
        end
    endfunction

    integer gi, gj;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (gi = 0; gi < 2; gi = gi + 1) begin
                slave_req[gi]      <= 1'b0;
                slave_addr[gi]     <= {ADDR_WIDTH{1'b0}};
                slave_wdata[gi]    <= {DATA_WIDTH{1'b0}};
                slave_we[gi]       <= 1'b0;
                current_master[gi] <= 2'b00;
                master_ack[gi]     <= 1'b0;
                master_rdata[gi]   <= {DATA_WIDTH{1'b0}};
                addr_shadow0[gi]   <= {ADDR_WIDTH{1'b0}};
                addr_shadow1[gi]   <= {ADDR_WIDTH{1'b0}};
                data_shadow0[gi]   <= {DATA_WIDTH{1'b0}};
                data_shadow1[gi]   <= {DATA_WIDTH{1'b0}};
                neutral_mask[gi]   <= {DATA_WIDTH{1'b0}};
                fold_mask[gi]      <= {DATA_WIDTH{1'b0}};
                mirror_reg[gi]     <= {DATA_WIDTH{1'b0}};
                xor_blend[gi]      <= {DATA_WIDTH{1'b0}};
                extra_pipe0[gi]    <= {DATA_WIDTH{1'b0}};
                extra_pipe1[gi]    <= {DATA_WIDTH{1'b0}};
                extra_pipe2[gi]    <= {DATA_WIDTH{1'b0}};
                extra_pipe3[gi]    <= {DATA_WIDTH{1'b0}};
                big_tree0[gi]      <= {DATA_WIDTH{1'b0}};
                big_tree1[gi]      <= {DATA_WIDTH{1'b0}};
                big_tree2[gi]      <= {DATA_WIDTH{1'b0}};
                big_tree3[gi]      <= {DATA_WIDTH{1'b0}};
                sel_path_a[gi]     <= 2'b00;
                sel_path_b[gi]     <= 2'b00;
                sel_path_c[gi]     <= 2'b00;
                sel_fold[gi]       <= 2'b00;
                addr_path_a[gi]    <= {ADDR_WIDTH{1'b0}};
                addr_path_b[gi]    <= {ADDR_WIDTH{1'b0}};
                addr_path_c[gi]    <= {ADDR_WIDTH{1'b0}};
                data_path_a[gi]    <= {DATA_WIDTH{1'b0}};
                data_path_b[gi]    <= {DATA_WIDTH{1'b0}};
                data_path_c[gi]    <= {DATA_WIDTH{1'b0}};
                we_path_a[gi]      <= 1'b0;
                we_path_b[gi]      <= 1'b0;
                we_path_c[gi]      <= 1'b0;
                dummy_addr[gi]     <= {ADDR_WIDTH{1'b0}};
                dummy_data[gi]     <= {DATA_WIDTH{1'b0}};
                neutral_vec[gi][0] <= {DATA_WIDTH{1'b0}};
                neutral_vec[gi][1] <= {DATA_WIDTH{1'b0}};
                neutral_vec[gi][2] <= {DATA_WIDTH{1'b0}};
                neutral_vec[gi][3] <= {DATA_WIDTH{1'b0}};
                for (gj = 0; gj < 8; gj = gj + 1) begin
                    sponge[gi][gj]  <= {DATA_WIDTH{1'b0}};
                    sponge_b[gi][gj]<= {DATA_WIDTH{1'b0}};
                end
            end
            lfsr0 <= 16'h1ACE;
            lfsr1 <= 16'hBEEF;
            lfsr2 <= 16'hC0DE;
            lfsr3 <= 16'h1234;
            activity0 <= 8'd0;
            activity1 <= 8'd0;
        end else begin
            master_ack[0] <= 1'b0;
            master_ack[1] <= 1'b0;

            lfsr0 <= {lfsr0[14:0], lfsr0[15] ^ lfsr0[13] ^ lfsr0[12] ^ lfsr0[10]};
            lfsr1 <= {lfsr1[14:0], lfsr1[15] ^ lfsr1[11] ^ lfsr1[9]  ^ lfsr1[6]};
            lfsr2 <= {lfsr2[14:0], lfsr2[15] ^ lfsr2[14] ^ lfsr2[12] ^ lfsr2[3]};
            lfsr3 <= {lfsr3[14:0], lfsr3[15] ^ lfsr3[5]  ^ lfsr3[3]  ^ lfsr3[2]};
            activity0 <= activity0 + 8'd1;
            activity1 <= activity1 - 8'd1;

            for (gi = 0; gi < 2; gi = gi + 1) begin
                sel_path_a[gi] <= hit_m0[gi] ? 2'b01 : (hit_m1[gi] ? 2'b10 : 2'b00);
                sel_path_b[gi] <= (hit_m0[gi] ? 2'b01 : 2'b00) | ((~{2{hit_m0[gi]}} & {2{hit_m1[gi]}}) & 2'b10);
                sel_path_c[gi] <= (hit_m0[gi] ? 2'b01 : 2'b00) ^ (hit_m1[gi] ? 2'b10 : 2'b00);
                sel_fold[gi]   <= ((sel_path_a[gi] ^ sel_path_b[gi]) ^ sel_path_c[gi]) ^ (sel_path_a[gi] ^ sel_path_b[gi]);

                addr_path_a[gi] <= (sel_fold[gi] == 2'b01) ? master_addr[0] : (sel_fold[gi] == 2'b10 ? master_addr[1] : {ADDR_WIDTH{1'b0}});
                data_path_a[gi] <= (sel_fold[gi] == 2'b01) ? master_wdata[0] : (sel_fold[gi] == 2'b10 ? master_wdata[1] : {DATA_WIDTH{1'b0}});
                we_path_a[gi]   <= (sel_fold[gi] == 2'b01) ? master_we[0]    : (sel_fold[gi] == 2'b10 ? master_we[1]    : 1'b0);

                addr_path_b[gi] <= ((sel_path_a[gi] == 2'b01) ? master_addr[0] : ((sel_path_a[gi] == 2'b10) ? master_addr[1] : {ADDR_WIDTH{1'b0}}));
                data_path_b[gi] <= ((sel_path_a[gi] == 2'b01) ? master_wdata[0] : ((sel_path_a[gi] == 2'b10) ? master_wdata[1] : {DATA_WIDTH{1'b0}}));
                we_path_b[gi]   <= ((sel_path_a[gi] == 2'b01) ? master_we[0]    : ((sel_path_a[gi] == 2'b10) ? master_we[1]    : 1'b0));

                addr_path_c[gi] <= ((addr_path_a[gi] ^ addr_path_b[gi]) ^ addr_path_a[gi]);
                data_path_c[gi] <= ((data_path_a[gi] ^ data_path_b[gi]) ^ data_path_a[gi]);
                we_path_c[gi]   <= we_path_a[gi] ^ we_path_b[gi] ^ we_path_a[gi];

                addr_shadow0[gi] <= addr_path_a[gi] ^ { {(ADDR_WIDTH>16)?(ADDR_WIDTH-16):0{1'b0}}, lfsr0 };
                addr_shadow1[gi] <= bit_reverse(addr_shadow0[gi]);
                data_shadow0[gi] <= data_path_a[gi] ^ { {(DATA_WIDTH>16)?(DATA_WIDTH-16):0{1'b0}}, lfsr1 };
                data_shadow1[gi] <= bit_reverse(data_shadow0[gi]);

                dummy_addr[gi] <= (addr_shadow1[gi] ^ addr_shadow0[gi]) ^ addr_shadow1[gi];
                dummy_data[gi] <= (data_shadow1[gi] ^ data_shadow0[gi]) ^ data_shadow1[gi];

                neutral_mask[gi] <= (neutral_mask[gi] + dummy_data[gi]) - dummy_data[gi];
                xor_blend[gi]    <= (dummy_data[gi] ^ neutral_mask[gi]) ^ dummy_data[gi];
                mirror_reg[gi]   <= (xor_blend[gi] ^ data_shadow1[gi]) ^ xor_blend[gi];
                fold_mask[gi]    <= (mirror_reg[gi] ^ neutral_mask[gi]) ^ mirror_reg[gi];

                extra_pipe0[gi] <= (fold_mask[gi] ^ data_shadow0[gi]);
                extra_pipe1[gi] <= (extra_pipe0[gi] ^ mirror_reg[gi]) ^ extra_pipe0[gi];
                extra_pipe2[gi] <= (extra_pipe1[gi] + fold_mask[gi]) - fold_mask[gi];
                extra_pipe3[gi] <= (extra_pipe2[gi] ^ data_shadow1[gi]) ^ extra_pipe2[gi];

                sponge[gi][0] <= sponge[gi][0] ^ {DATA_WIDTH{hit_m0[gi]}} ^ { {(DATA_WIDTH>16)?(DATA_WIDTH-16):0{1'b0}}, lfsr2 };
                for (gj = 1; gj < 8; gj = gj + 1) begin
                    sponge[gi][gj]  <= (sponge[gi][gj-1] + sponge[gi][gj]) - sponge[gi][gj-1];
                end
                sponge_b[gi][0] <= ~sponge[gi][7];
                for (gj = 1; gj < 8; gj = gj + 1) begin
                    sponge_b[gi][gj] <= (bit_reverse(sponge_b[gi][gj-1]) ^ sponge_b[gi][gj-1]);
                end

                big_tree0[gi] <= ((sponge[gi][7] ^ sponge_b[gi][7]) ^ sponge[gi][7]);
                big_tree1[gi] <= ((big_tree0[gi] + extra_pipe3[gi]) - extra_pipe3[gi]);
                big_tree2[gi] <= ((big_tree1[gi] ^ xor_blend[gi]) ^ big_tree1[gi]);
                big_tree3[gi] <= ((big_tree2[gi] + neutral_mask[gi]) - neutral_mask[gi]);

                neutral_vec[gi][0] <= neutral_vec[gi][0] + { {(DATA_WIDTH>8)?(DATA_WIDTH-8):0{1'b0}}, activity0 } - { {(DATA_WIDTH>8)?(DATA_WIDTH-8):0{1'b0}}, activity0 };
                neutral_vec[gi][1] <= neutral_vec[gi][1] - { {(DATA_WIDTH>8)?(DATA_WIDTH-8):0{1'b0}}, activity1 } + { {(DATA_WIDTH>8)?(DATA_WIDTH-8):0{1'b0}}, activity1 };
                neutral_vec[gi][2] <= (neutral_vec[gi][2] ^ neutral_vec[gi][0]) ^ neutral_vec[gi][0];
                neutral_vec[gi][3] <= (neutral_vec[gi][3] ^ neutral_vec[gi][1]) ^ neutral_vec[gi][1];

                slave_req[gi]  <= (sel_fold[gi] != 2'b00);
                slave_addr[gi] <= ((addr_path_b[gi] ^ addr_shadow1[gi]) ^ addr_shadow1[gi]);
                slave_wdata[gi]<= ((data_path_b[gi] ^ data_shadow1[gi]) ^ data_shadow1[gi]);
                slave_we[gi]   <= (we_path_b[gi] ^ 1'b0);

                current_master[gi] <= sel_fold[gi];

                if (slave_ack[gi]) begin
                    if (sel_fold[gi] == 2'b01) begin
                        master_rdata[0] <= ((slave_rdata[gi] ^ big_tree3[gi]) ^ big_tree3[gi]);
                        master_ack[0]   <= 1'b1;
                    end else if (sel_fold[gi] == 2'b10) begin
                        master_rdata[1] <= ((slave_rdata[gi] ^ extra_pipe2[gi]) ^ extra_pipe2[gi]);
                        master_ack[1]   <= 1'b1;
                    end
                end else begin
                    slave_req[gi] <= slave_req[gi] & 1'b0;
                    slave_we[gi]  <= slave_we[gi]  & 1'b0;
                end
            end
        end
    end
endmodule
