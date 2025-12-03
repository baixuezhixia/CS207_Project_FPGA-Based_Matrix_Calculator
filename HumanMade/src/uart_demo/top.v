`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// 公司: 
// 工程�?: 
// 
// 创建日期: 2025/10/10 21:33:20
// 设计名称: 
// 模块名称: top
// 项目名称: 
// 目标器件: 
// 工具版本: 
// 描述: 顶层模块，包含UART收发和LED显示
// 
// 依赖: 
// 
// 修订:
// 修订 0.01 - 文件创建
// 其他说明:
// 
//////////////////////////////////////////////////////////////////////////////////

module top(
    input  wire clk,           // 100MHz 时钟
    //input  wire [7:0] key,     // 按键输入 这里不用�?
    input  wire uart_rx,       // UART接收引脚
    output wire uart_tx,       // UART发�?�引�?
    output reg [7:0] led,      // LED显示接收到的数据
    input uart_tx_rst_n,       // UART发�?�复位（低有效）
    input uart_rx_rst_n,       // UART接收复位（低有效�?
    input fifo_rst_n,       // FIFO复位（低有效�?(可能用不上哈) 后边这仨可能合并起来
    input send_one,            // 发�?�按键，按下�?次发送一次数�?
    output uart_tx_work,       // UART发�?�工作状态指�?
    output uart_rx_work,        // UART接收工作状�?�指�?
    output fifo_empty // 暂时加这�? 用来debug
);

    // ===== UART接收相关信号 =====
    wire [7:0] rx_data;
    wire rx_done;
    
    // UART接收工作状�?�指�?
    assign uart_rx_work = uart_rx_rst_n;
    uart_rx #(
        .CLK_FREQ(100_000_000),
        .BAUD_RATE(115200)
    ) uart_rx_inst (
        .clk(clk),
        .rst_n(uart_rx_rst_n),
        .rx(uart_rx),
        .rx_data(rx_data),
        .rx_done(rx_done)
    );


    wire fifo_full;
    //wire fifo_empty;
    wire [7:0] tx_data;
    reg read_fifo;
    sync_fifo #(
        .BUF_SIZE(128),
        .BUF_WIDTH(8)
    ) fifo (
        .i_clk(clk),
        .i_rst(fifo_rst_n),
        .i_w_en(rx_done),
        .i_r_en(read_fifo),
        .i_data(rx_data),
        .o_data(tx_data),
        .o_buf_empty(fifo_empty),
        .o_buf_full(fifo_full)
    );


    // ===============================
    // UART发�?��?�辑
    // ===============================
    // 以下为按键消抖处理，�?测按键上升沿
    reg send_one_d1, send_one_d2;
    always @(posedge clk or negedge uart_tx_rst_n) begin
         if(!uart_tx_rst_n) begin
            send_one_d1 <= 1'b0;
            send_one_d2 <= 1'b0;
         end
         else begin 
            send_one_d1 <= send_one;
            send_one_d2 <= send_one_d1;
         end
    end
    wire send_flag; 
    assign send_flag = ~send_one_d1 & send_one_d2; // �?测按键上升沿

    // 寄存sending的状态，发�?�直到fifo空了为止
    reg sending;
    always @(posedge clk, negedge uart_rx_rst_n) begin
        if (!uart_rx_rst_n)
            sending <= 1'b0;
        else if (send_flag && !sending && !fifo_empty)
            sending <= 1'b1;
        else if (fifo_empty == 1'b1)
            sending <= 1'b0;
    end

    // 允许读取fifo
    reg tx_start_delayed;
    wire tx_busy;
    always @(posedge clk, negedge uart_rx_rst_n) begin
        if (!uart_rx_rst_n)
            read_fifo <= 1'b0;
        else if (sending && !fifo_empty && !read_fifo && !tx_busy && !tx_start_delayed)
            read_fifo <= 1'b1;
        else
            read_fifo <= 1'b0;
    end
    

    // <--- 2. 增加�?个always块来产生延迟信号
    always @(posedge clk or negedge uart_rx_rst_n) begin
        if (!uart_rx_rst_n)
            tx_start_delayed <= 1'b0;
        else
            tx_start_delayed <= read_fifo;
    end

    
    // UART发�?�工作状态指�?
    assign uart_tx_work = uart_tx_rst_n;

    uart_tx #(
        .CLK_FREQ(100_000_000),
        .BAUD_RATE(115200)
    ) uart_tx_inst (
        .clk(clk),
        .rst_n(uart_tx_rst_n),
        .tx_start(tx_start_delayed),
        .tx_data(tx_data),   // 发�?�当前按键状�?
        .tx(uart_tx),
        .tx_busy(tx_busy)
    );

    // ===== LED显示接收到的数据 =====
    always @(posedge clk or negedge uart_rx_rst_n) begin
        if (!uart_rx_rst_n)
            led <= 8'b0;
        else if (rx_done)
            led <= rx_data;
    end

endmodule
