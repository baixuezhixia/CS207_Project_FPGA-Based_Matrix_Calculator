`timescale 1ns / 1ps
module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 256
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] din,
    input  wire                  rd_en,
    output wire [DATA_WIDTH-1:0] dout, // 输出数据
    output wire                  empty,
    output wire                  full
);
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    reg [7:0] wr_ptr; // 2^8 = 256
    reg [7:0] rd_ptr;
    reg [8:0] count;  // 记录有多少个数据

    // 写逻辑
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
        end else if (wr_en && !full) begin
            mem[wr_ptr] <= din;
            wr_ptr <= wr_ptr + 1;
        end
    end

    // 读逻辑
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr <= 0;
        end else if (rd_en && !empty) begin
            rd_ptr <= rd_ptr + 1;
        end
    end

    // 计数逻辑
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) count <= 0;
        else begin
            case ({wr_en && !full, rd_en && !empty})
                2'b10: count <= count + 1;
                2'b01: count <= count - 1;
                default: count <= count;
            endcase
        end
    end

    assign empty = (count == 0);
    assign full  = (count == DEPTH);
    
    // 关键：为了简化你的控制，这里使用组合逻辑直接输出当前指针的数据
    // 这意味着只要 rd_en 还没来，dout 上就已经准备好要读的那个数据了
    assign dout = mem[rd_ptr]; 

endmodule