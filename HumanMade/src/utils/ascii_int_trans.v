module translator_ascii2int(
    input [7:0] ascii,
    output reg [3:0] num
);
always @(*) begin
    case(ascii)
        8'h30: num = 4'd0;
        8'h31: num = 4'd1;
        8'h32: num = 4'd2;
        8'h33: num = 4'd3;
        8'h34: num = 4'd4;
        8'h35: num = 4'd5;
        8'h36: num = 4'd6;
        8'h37: num = 4'd7;
        8'h38: num = 4'd8;
        8'h39: num = 4'd9;
        default: num = 4'd0; // 默认情况
    endcase
end
endmodule

module translator_int2ascii(
    input [3:0] num,
    output reg [7:0] ascii
);
always @(*) begin
    case(num)
        4'd0: ascii = 8'h30;
        4'd1: ascii = 8'h31;
        4'd2: ascii = 8'h32;
        4'd3: ascii = 8'h33;
        4'd4: ascii = 8'h34;
        4'd5: ascii = 8'h35;
        4'd6: ascii = 8'h36;
        4'd7: ascii = 8'h37;
        4'd8: ascii = 8'h38;
        4'd9: ascii = 8'h39;
        default: ascii = 8'h30; // 默认情况
    endcase
end
endmodule