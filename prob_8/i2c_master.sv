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
        end else begin
            data_valid <= 1'b0;

            if (clk_cnt != CLK_DIV-1) begin
                clk_cnt <= clk_cnt + 1'b1;
            end else begin
                clk_cnt <= {CLK_DIV{1'b0}};
                scl_level <= ~scl_level;
            end

            scl_oe <= 1'b1;
            scl_o  <= scl_level;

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
                    sda_o  <= tx_byte[bit_cnt];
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
                    sda_o  <= tx_byte[bit_cnt];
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
                        read_data[bit_cnt] <= sda_i;
                        if (bit_cnt == 0) state <= STATE_READ_ACK;
                        else bit_cnt <= bit_cnt - 1'b1;
                    end
                end
                STATE_READ_ACK: begin
                    sda_oe <= 1'b1;
                    sda_o  <= 1'b1;
                    if (scl_level) begin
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