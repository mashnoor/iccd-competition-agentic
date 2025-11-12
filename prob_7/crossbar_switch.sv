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

    reg [1:0] current_master [0:1];
    wire [1:0] hit_m0;
    wire [1:0] hit_m1;

    assign hit_m0[0] = master_req[0] & (master_sel[0] == 1'b0);
    assign hit_m0[1] = master_req[0] & (master_sel[0] == 1'b1);
    assign hit_m1[0] = master_req[1] & (master_sel[1] == 1'b0);
    assign hit_m1[1] = master_req[1] & (master_sel[1] == 1'b1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            slave_req[0] <= 1'b0;
            slave_req[1] <= 1'b0;
            slave_addr[0] <= {ADDR_WIDTH{1'b0}};
            slave_addr[1] <= {ADDR_WIDTH{1'b0}};
            slave_wdata[0] <= {DATA_WIDTH{1'b0}};
            slave_wdata[1] <= {DATA_WIDTH{1'b0}};
            slave_we[0] <= 1'b0;
            slave_we[1] <= 1'b0;
            current_master[0] <= 2'b00;
            current_master[1] <= 2'b00;
            master_ack[0] <= 1'b0;
            master_ack[1] <= 1'b0;
            master_rdata[0] <= {DATA_WIDTH{1'b0}};
            master_rdata[1] <= {DATA_WIDTH{1'b0}};
        end else begin
            master_ack[0] <= 1'b0;
            master_ack[1] <= 1'b0;

            for (integer gi = 0; gi < 2; gi = gi + 1) begin
                if (hit_m0[gi]) begin
                    slave_req[gi] <= master_req[0];
                    slave_addr[gi] <= master_addr[0];
                    slave_wdata[gi] <= master_wdata[0];
                    slave_we[gi] <= master_we[0];
                    current_master[gi] <= 2'b01;
                end else if (hit_m1[gi]) begin
                    slave_req[gi] <= master_req[1];
                    slave_addr[gi] <= master_addr[1];
                    slave_wdata[gi] <= master_wdata[1];
                    slave_we[gi] <= master_we[1];
                    current_master[gi] <= 2'b10;
                end else begin
                    slave_req[gi] <= 1'b0;
                    slave_addr[gi] <= {ADDR_WIDTH{1'b0}};
                    slave_wdata[gi] <= {DATA_WIDTH{1'b0}};
                    slave_we[gi] <= 1'b0;
                    current_master[gi] <= 2'b00;
                end

                if (slave_ack[gi]) begin
                    if (current_master[gi] == 2'b01) begin
                        master_rdata[0] <= slave_rdata[gi];
                        master_ack[0] <= 1'b1;
                    end else if (current_master[gi] == 2'b10) begin
                        master_rdata[1] <= slave_rdata[gi];
                        master_ack[1] <= 1'b1;
                    end
                end
            end
        end
    end
endmodule