`timescale 1ns/1ns
module aes(
    input   clk,
    input   start,
    input   rstn,
    input   [127:0] plain_text,
    input   [127:0] cipher_key,
    output  done,
    output  [9:0] completed_round,
    output  [127:0] cipher_text
);
wire accept;
wire [3:0] rndNo;
wire enbSB;
wire enbSR;
wire enbMC;
wire enbAR;
wire enbKS;

AEScntx aes_cnt_1 (
    .clk(clk),
    .start(start),
    .rstn(rstn),
    .accept(accept),
    .rndNo(rndNo),
    .enbSB(enbSB),
    .enbSR(enbSR),
    .enbMC(enbMC),
    .enbAR(enbAR),
    .enbKS(enbKS),
    .done(done),
    .completed_round(completed_round)
);

AESCore aes_core_1 (
    .clk(clk),
    .rstn(rstn),
    .plain_text(plain_text),
    .cipher_key(cipher_key),
    .accept(accept),
    .rndNo(rndNo),
    .enbSB(enbSB),
    .enbSR(enbSR),
    .enbMC(enbMC),
    .enbAR(enbAR),
    .enbKS(enbKS),
    .cipher_text(cipher_text)
);
endmodule

module AEScntx(
    input   clk,
    input   start,
    input   rstn,
    output  accept,
    output  reg [3:0] rndNo,
    output  enbSB,
    output  enbSR,
    output  enbMC,
    output  enbAR,
    output  enbKS,
    output  reg done,
    output  [9:0] completed_round
);
reg [3:0] rndNo_gray;
reg [3:0] next_rndNo_gray;
reg [7:0] internal_counter;
wire [3:0] rndNo_binary;

always @ (posedge clk or negedge rstn) begin
    if (~rstn) begin
        rndNo_gray <= 4'b0;
        done <= 1'b0;
        internal_counter <= 8'b0;
    end else begin
        internal_counter <= internal_counter + {7'b0, start};
        rndNo_gray <= next_rndNo_gray;
        done <= (rndNo_binary == 10);
    end
end

always @ (*) begin
    if (start) begin
        if (rndNo_binary < 10) begin
            case (rndNo_gray)
                4'b0000: next_rndNo_gray = 4'b0001;
                4'b0001: next_rndNo_gray = 4'b0011;
                4'b0011: next_rndNo_gray = 4'b0010;
                4'b0010: next_rndNo_gray = 4'b0110;
                4'b0110: next_rndNo_gray = 4'b0111;
                4'b0111: next_rndNo_gray = 4'b0101;
                4'b0101: next_rndNo_gray = 4'b0100;
                4'b0100: next_rndNo_gray = 4'b1100;
                4'b1100: next_rndNo_gray = 4'b1101;
                4'b1101: next_rndNo_gray = 4'b1111;
                default: next_rndNo_gray = 4'b0000;
            endcase
        end else begin
            next_rndNo_gray = 4'b0000;
        end
    end else begin
        next_rndNo_gray = rndNo_gray;
    end
end

assign rndNo_binary[3] = rndNo_gray[3];
assign rndNo_binary[2] = rndNo_gray[2] ^ rndNo_binary[3];
assign rndNo_binary[1] = rndNo_gray[1] ^ rndNo_binary[2];
assign rndNo_binary[0] = rndNo_gray[0] ^ rndNo_binary[1];
assign rndNo = rndNo_binary;

assign enbSB = (rndNo_binary >= 1) && (rndNo_binary <= 10);
assign enbSR = enbSB;
assign enbMC = (rndNo_binary >= 1) && (rndNo_binary <= 9);
assign enbAR = 1'b1;
assign enbKS = (rndNo_binary >= 1) && (rndNo_binary <= 10);
assign accept = (rndNo_binary == 0);
assign completed_round = 10'b1000000000 >> (10 - rndNo_binary);
endmodule

module AESCore(
    input   clk,
    input   rstn,
    input   [127:0] plain_text,
    input   [127:0] cipher_key,
    input   accept,
    input   [3:0] rndNo,
    input   enbSB,
    input   enbSR,
    input   enbMC,
    input   enbAR,
    input   enbKS,
    output  reg [127:0] cipher_text
);
wire [127:0] inKS, inSB;
wire [127:0] outKS, outSB, outSR, outMC, outAR;
reg [127:0] round_key;
wire clk_gated;
reg gated_enable;

assign clk_gated = clk & gated_enable;

always @ (posedge clk_gated or negedge rstn) begin
    if (~rstn) begin
        round_key <= 128'b0;
        cipher_text <= 128'b0;
        gated_enable <= 1'b0;
    end else begin
        round_key <= outKS;
        cipher_text <= outAR;
        gated_enable <= enbSB | enbSR | enbMC | enbAR | enbKS;
    end
end

assign inSB = accept ? plain_text : cipher_text;
assign inKS = accept ? cipher_key : round_key;

KeySchedule_top key_schedule_1(
    .ip_key(inKS),
    .enable(enbKS),
    .rndNo(rndNo),
    .op_key(outKS)
);

subBytes_top sub_bytes_1(
    .ip(inSB),
    .enable(enbSB),
    .op(outSB)
);

shiftRows_top shift_rows_1(
    .ip(outSB),
    .enable(enbSR),
    .op(outSR)
);

MixCol_top mix_col_1(
    .ip(outSR),
    .enable(enbMC),
    .op(outMC)
);

AddRndKey_top add_rndkey_1(
    .ip(outMC),
    .ip_key(outKS),
    .enable(enbAR),
    .op(outAR)
);
endmodule

module aes_sbox(ip,op);
  input [7:0] ip;
  output  [7:0] op;
  reg [7:0] op;
  always @ (ip)
    case (ip)
      8'h00: op=8'h63; 8'h01: op=8'h7c; 8'h02: op=8'h77; 8'h03: op=8'h7b;
      8'h04: op=8'hf2; 8'h05: op=8'h6b; 8'h06: op=8'h6f; 8'h07: op=8'hc5;
      8'h08: op=8'h30; 8'h09: op=8'h01; 8'h0a: op=8'h67; 8'h0b: op=8'h2b;
      8'h0c: op=8'hfe; 8'h0d: op=8'hd7; 8'h0e: op=8'hab; 8'h0f: op=8'h76;
      8'h10: op=8'hca; 8'h11: op=8'h82; 8'h12: op=8'hc9; 8'h13: op=8'h7d;
      8'h14: op=8'hfa; 8'h15: op=8'h59; 8'h16: op=8'h47; 8'h17: op=8'hf0;
      8'h18: op=8'had; 8'h19: op=8'hd4; 8'h1a: op=8'ha2; 8'h1b: op=8'haf;
      8'h1c: op=8'h9c; 8'h1d: op=8'ha4; 8'h1e: op=8'h72; 8'h1f: op=8'hc0;
      8'h20: op=8'hb7; 8'h21: op=8'hfd; 8'h22: op=8'h93; 8'h23: op=8'h26;
      8'h24: op=8'h36; 8'h25: op=8'h3f; 8'h26: op=8'hf7; 8'h27: op=8'hcc;
      8'h28: op=8'h34; 8'h29: op=8'ha5; 8'h2a: op=8'he5; 8'h2b: op=8'hf1;
      8'h2c: op=8'h71; 8'h2d: op=8'hd8; 8'h2e: op=8'h31; 8'h2f: op=8'h15;
      8'h30: op=8'h04; 8'h31: op=8'hc7; 8'h32: op=8'h23; 8'h33: op=8'hc3;
      8'h34: op=8'h18; 8'h35: op=8'h96; 8'h36: op=8'h05; 8'h37: op=8'h9a;
      8'h38: op=8'h07; 8'h39: op=8'h12; 8'h3a: op=8'h80; 8'h3b: op=8'he2;
      8'h3c: op=8'heb; 8'h3d: op=8'h27; 8'h3e: op=8'hb2; 8'h3f: op=8'h75;
      8'h40: op=8'h09; 8'h41: op=8'h83; 8'h42: op=8'h2c; 8'h43: op=8'h1a;
      8'h44: op=8'h1b; 8'h45: op=8'h6e; 8'h46: op=8'h5a; 8'h47: op=8'ha0;
      8'h48: op=8'h52; 8'h49: op=8'h3b; 8'h4a: op=8'hd6; 8'h4b: op=8'hb3;
      8'h4c: op=8'h29; 8'h4d: op=8'he3; 8'h4e: op=8'h2f; 8'h4f: op=8'h84;
      8'h50: op=8'h53; 8'h51: op=8'hd1; 8'h52: op=8'h00; 8'h53: op=8'hed;
      8'h54: op=8'h20; 8'h55: op=8'hfc; 8'h56: op=8'hb1; 8'h57: op=8'h5b;
      8'h58: op=8'h6a; 8'h59: op=8'hcb; 8'h5a: op=8'hbe; 8'h5b: op=8'h39;
      8'h5c: op=8'h4a; 8'h5d: op=8'h4c; 8'h5e: op=8'h58; 8'h5f: op=8'hcf;
      8'h60: op=8'hd0; 8'h61: op=8'hef; 8'h62: op=8'haa; 8'h63: op=8'hfb;
      8'h64: op=8'h43; 8'h65: op=8'h4d; 8'h66: op=8'h33; 8'h67: op=8'h85;
      8'h68: op=8'h45; 8'h69: op=8'hf9; 8'h6a: op=8'h02; 8'h6b: op=8'h7f;
      8'h6c: op=8'h50; 8'h6d: op=8'h3c; 8'h6e: op=8'h9f; 8'h6f: op=8'ha8;
      8'h70: op=8'h51; 8'h71: op=8'ha3; 8'h72: op=8'h40; 8'h73: op=8'h8f;
      8'h74: op=8'h92; 8'h75: op=8'h9d; 8'h76: op=8'h38; 8'h77: op=8'hf5;
      8'h78: op=8'hbc; 8'h79: op=8'hb6; 8'h7a: op=8'hda; 8'h7b: op=8'h21;
      8'h7c: op=8'h10; 8'h7d: op=8'hff; 8'h7e: op=8'hf3; 8'h7f: op=8'hd2;
      8'h80: op=8'hcd; 8'h81: op=8'h0c; 8'h82: op=8'h13; 8'h83: op=8'hec;
      8'h84: op=8'h5f; 8'h85: op=8'h97; 8'h86: op=8'h44; 8'h87: op=8'h17;
      8'h88: op=8'hc4; 8'h89: op=8'ha7; 8'h8a: op=8'h7e; 8'h8b: op=8'h3d;
      8'h8c: op=8'h64; 8'h8d: op=8'h5d; 8'h8e: op=8'h19; 8'h8f: op=8'h73;
      8'h90: op=8'h60; 8'h91: op=8'h81; 8'h92: op=8'h4f; 8'h93: op=8'hdc;
      8'h94: op=8'h22; 8'h95: op=8'h2a; 8'h96: op=8'h90; 8'h97: op=8'h88;
      8'h98: op=8'h46; 8'h99: op=8'hee; 8'h9a: op=8'hb8; 8'h9b: op=8'h14;
      8'h9c: op=8'hde; 8'h9d: op=8'h5e; 8'h9e: op=8'h0b; 8'h9f: op=8'hdb;
      8'ha0: op=8'he0; 8'ha1: op=8'h32; 8'ha2: op=8'h3a; 8'ha3: op=8'h0a;
      8'ha4: op=8'h49; 8'ha5: op=8'h06; 8'ha6: op=8'h24; 8'ha7: op=8'h5c;
      8'ha8: op=8'hc2; 8'ha9: op=8'hd3; 8'haa: op=8'hac; 8'hab: op=8'h62;
      8'hac: op=8'h91; 8'had: op=8'h95; 8'hae: op=8'he4; 8'haf: op=8'h79;
      8'hb0: op=8'he7; 8'hb1: op=8'hc8; 8'hb2: op=8'h37; 8'hb3: op=8'h6d;
      8'hb4: op=8'h8d; 8'hb5: op=8'hd5; 8'hb6: op=8'h4e; 8'hb7: op=8'ha9;
      8'hb8: op=8'h6c; 8'hb9: op=8'h56; 8'hba: op=8'hf4; 8'hbb: op=8'hea;
      8'hbc: op=8'h65; 8'hbd: op=8'h7a; 8'hbe: op=8'hae; 8'hbf: op=8'h08;
      8'hc0: op=8'hba; 8'hc1: op=8'h78; 8'hc2: op=8'h25; 8'hc3: op=8'h2e;
      8'hc4: op=8'h1c; 8'hc5: op=8'ha6; 8'hc6: op=8'hb4; 8'hc7: op=8'hc6;
      8'hc8: op=8'he8; 8'hc9: op=8'hdd; 8'hca: op=8'h74; 8'hcb: op=8'h1f;
      8'hcc: op=8'h4b; 8'hcd: op=8'hbd; 8'hce: op=8'h8b; 8'hcf: op=8'h8a;
      8'hd0: op=8'h70; 8'hd1: op=8'h3e; 8'hd2: op=8'hb5; 8'hd3: op=8'h66;
      8'hd4: op=8'h48; 8'hd5: op=8'h03; 8'hd6: op=8'hf6; 8'hd7: op=8'h0e;
      8'hd8: op=8'h61; 8'hd9: op=8'h35; 8'hda: op=8'h57; 8'hdb: op=8'hb9;
      8'hdc: op=8'h86; 8'hdd: op=8'hc1; 8'hde: op=8'h1d; 8'hdf: op=8'h9e;
      8'he0: op=8'he1; 8'he1: op=8'hf8; 8'he2: op=8'h98; 8'he3: op=8'h11;
      8'he4: op=8'h69; 8'he5: op=8'hd9; 8'he6: op=8'h8e; 8'he7: op=8'h94;
      8'he8: op=8'h9b; 8'he9: op=8'h1e; 8'hea: op=8'h87; 8'heb: op=8'he9;
      8'hec: op=8'hce; 8'hed: op=8'h55; 8'hee: op=8'h28; 8'hef: op=8'hdf;
      8'hf0: op=8'h8c; 8'hf1: op=8'ha1; 8'hf2: op=8'h89; 8'hf3: op=8'h0d;
      8'hf4: op=8'hbf; 8'hf5: op=8'he6; 8'hf6: op=8'h42; 8'hf7: op=8'h68;
      8'hf8: op=8'h41; 8'hf9: op=8'h99; 8'hfa: op=8'h2d; 8'hfb: op=8'h0f;
      8'hfc: op=8'hb0; 8'hfd: op=8'h54; 8'hfe: op=8'hbb; 8'hff: op=8'h16;
    endcase
endmodule

module KeySchedule_top(
    input   [127:0] ip_key,
    input   enable,
    input   [3:0] rndNo,
    output  [127:0] op_key
);
reg [31:0] rcon;
wire [31:0] rot_word;
wire [31:0] sub_word;
wire [31:0] xor_word [3:0];

assign rot_word = { ip_key[23:0], ip_key[31:24] };
assign xor_word[3] = ip_key[127:96] ^ sub_word ^ rcon;
assign xor_word[2] = ip_key[95:64] ^ xor_word[3];
assign xor_word[1] = ip_key[63:32] ^ xor_word[2];
assign xor_word[0] = ip_key[31:0] ^ xor_word[1];
assign op_key = enable ? { xor_word[3], xor_word[2], xor_word[1], xor_word[0] } : ip_key;

always @ (rndNo) begin
    case (rndNo)
        4'h1: rcon=32'h01000000; 4'h2: rcon=32'h02000000;
        4'h3: rcon=32'h04000000; 4'h4: rcon=32'h08000000;
        4'h5: rcon=32'h10000000; 4'h6: rcon=32'h20000000;
        4'h7: rcon=32'h40000000; 4'h8: rcon=32'h80000000;
        4'h9: rcon=32'h1b000000; 4'ha: rcon=32'h36000000;
        default: rcon=32'h00000000;
    endcase
end

genvar i;
generate
    for (i=0; i<4; i=i+1) begin: GEN_SBOX
        aes_sbox sbox(
            .ip(rot_word[8*i +: 8]),
            .op(sub_word[8*i +: 8])
        );
    end
endgenerate
endmodule

module AddRndKey_top(
    input   [127:0] ip,
    input   [127:0] ip_key,
    input   enable,
    output  [127:0] op
);
assign op = enable ? (ip ^ ip_key) : ip;
endmodule

module MixCol_top(
    input   [127:0] ip,
    input   enable,
    output  [127:0] op
);
wire [127:0] out;
assign op = enable ? out : ip;
genvar i;
generate
    for (i=0; i<4; i=i+1) begin: GEN_MULT
        matrix_mult mult(
            .ip(ip[32*i +: 32]),
            .op(out[32*i +: 32])
        );
    end
endgenerate
endmodule

module matrix_mult(
    input   [31:0] ip,
    output  [31:0] op
);
wire [7:0] b0;
wire [7:0] b1;
wire [7:0] b2;
wire [7:0] b3;
wire [7:0] a0;
wire [7:0] a1;
wire [7:0] a2;
wire [7:0] a3;

assign a0 = ip[31:24];
assign a1 = ip[23:16];
assign a2 = ip[15:8];
assign a3 = ip[7:0];

assign b0 = (a0[7]==1'b1)?((a0<<1)^(8'h1b)):(a0<<1);
assign b1 = (a1[7]==1'b1)?((a1<<1)^(8'h1b)):(a1<<1);
assign b2 = (a2[7]==1'b1)?((a2<<1)^(8'h1b)):(a2<<1);
assign b3 = (a3[7]==1'b1)?((a3<<1)^(8'h1b)):(a3<<1);

assign op[31:24] = b0^a3^a2^b1^a1;
assign op[23:16] = b1^a0^a3^b2^a2;
assign op[15:8]  = b2^a1^a0^b3^a3;
assign op[7:0]   = b3^a2^a1^b0^a0;
endmodule

module subBytes_top(
    input   [127:0] ip,
    input   enable,
    output  [127:0] op
);
wire [127:0] out;
assign op = enable ? out : ip;
genvar i;
generate
    for (i=0; i<16; i=i+1) begin: GEN_SBOX
        aes_sbox sbox(
            .ip(ip[8*i +: 8]),
            .op(out[8*i +: 8])
        );
    end
endgenerate
endmodule

module shiftRows_top(
    input   [127:0] ip,
    input   enable,
    output  [127:0] op
);
wire [127:0] out;
assign out[127:120] = ip[127:120];
assign out[119:112] = ip[87:80];
assign out[111:104] = ip[47:40];
assign out[103:96]  = ip[7:0];

assign out[95:88]   = ip[95:88];
assign out[87:80]   = ip[55:48];
assign out[79:72]   = ip[15:8];
assign out[71:64]   = ip[103:96];

assign out[63:56]   = ip[63:56];
assign out[55:48]   = ip[23:16];