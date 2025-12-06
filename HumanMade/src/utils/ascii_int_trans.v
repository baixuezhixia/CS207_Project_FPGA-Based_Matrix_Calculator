module translator(
    input [7:0] ascii,
    output [3:0] num
);
always @(*) begin
    case(ascii)
        8'h30: assign num = 4'd0;
        8'h31: assign num = 4'd1;
        8'h32: assign num = 4'd2;
        8'h33: assign num = 4'd3;
        8'h34: assign num = 4'd4;
        8'h35: assign num = 4'd5;
        8'h36: assign num = 4'd6;
        8'h37: assign num = 4'd7;
        8'h38: assign num = 4'd8;
        8'h39: assign num = 4'd9;
        default: assign num = 4'd0; // 默认情况
    endcase
end
endmodule