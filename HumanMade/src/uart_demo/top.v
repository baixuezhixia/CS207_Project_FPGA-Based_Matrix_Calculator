`timescale 1ns / 1ps

module top(
    input  wire clk,       
    // input  wire rst_n,  // 注释掉的保留原样
    input  wire [7:0] key, // 这个接口虽然没用，但保留在这里
    input  wire uart_rx,   
    output wire uart_tx,   
    output reg [7:0] led,  
    input uart_tx_rst_n,   
    input uart_rx_rst_n,   
    input fifo_rst_n,      // 专门给FIFO用的复位
    input send_one,        // 发送按键
    output uart_tx_work,
    output uart_rx_work
);

    // ==========================================
    // 1. 信号定义
    // ==========================================
    // RX 模块信号
    wire [7:0] rx_data;
    wire rx_done;

    // FIFO 模块信号
    wire [7:0] fifo_dout;   // 从FIFO读出的数据
    wire fifo_empty;
    wire fifo_full;
    reg  fifo_rd_en;        // 读使能，由状态机控制

    // TX 模块信号
    reg  tx_start_reg;      // 发送开始信号，由状态机控制
    wire tx_busy;

    // 按键信号
    reg send_one_d1, send_one_d2;
    wire send_flag;

    // 指示灯输出 (复位信号状态)
    assign uart_rx_work = uart_rx_rst_n;
    assign uart_tx_work = uart_tx_rst_n;

    // ==========================================
    // 2. UART 接收模块 (保持不变)
    // ==========================================
    uart_rx #(
        .CLK_FREQ(100_000_000),
        .BAUD_RATE(115200)
    ) uart_rx_inst (
        .clk(clk),
        .rst_n(uart_rx_rst_n),
        .rx(uart_rx),
        .rx_data(rx_data),
        .rx_done(rx_done) // 这里接收完成直接作为 FIFO 的写使能
    );

    // ==========================================
    // 3. FIFO 模块 (新增部分)
    // ==========================================
    // 请确保你的工程里添加了我之前给你的 sync_fifo.v 文件
    sync_fifo #(
        .DATA_WIDTH(8),
        .DEPTH(256)      // 深度可以按需调整
    ) u_fifo (
        .clk(clk),
        .rst_n(fifo_rst_n), // 使用专门的 fifo_rst_n
        
        // 写端口 (连接 UART RX)
        .wr_en(rx_done),
        .din(rx_data),
        .full(fifo_full),   // 暂时不处理满信号，可以悬空
        
        // 读端口 (连接 UART TX 和 状态机)
        .rd_en(fifo_rd_en),
        .dout(fifo_dout),
        .empty(fifo_empty)
    );

    // ==========================================
    // 4. 按键检测逻辑 (保留你的逻辑)
    // ==========================================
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
    // 检测下降沿 (假设按下为低电平)
    // 如果你的按键是按下为高电平，这里应该是 send_one_d1 & ~send_one_d2
    assign send_flag = ~send_one_d1 & send_one_d2; 

    // ==========================================
    // 5. 自动发送状态机 (核心修改)
    // ==========================================
    // 替代了原本直接 assign tx_start 的逻辑
    localparam S_IDLE      = 0;
    localparam S_CHECK     = 1;
    localparam S_SEND      = 2;
    localparam S_WAIT_BUSY = 3;
    localparam S_WAIT_DONE = 4;

    reg [2:0] state;

    always @(posedge clk or negedge uart_tx_rst_n) begin
        if (!uart_tx_rst_n) begin
            state <= S_IDLE;
            fifo_rd_en <= 0;
            tx_start_reg <= 0;
        end else begin
            case (state)
                S_IDLE: begin
                    tx_start_reg <= 0;
                    fifo_rd_en <= 0;
                    // 按键按下，且 FIFO 里有数据才开始
                    if (send_flag) begin
                        state <= S_CHECK;
                    end
                end

                S_CHECK: begin
                    if (!fifo_empty) begin
                        // 有数据，准备发送
                        state <= S_SEND;
                    end else begin
                        // 没数据了，回空闲
                        state <= S_IDLE;
                    end
                end

                S_SEND: begin
                    if (!tx_busy) begin
                        tx_start_reg <= 1; // 触发串口发送
                        fifo_rd_en   <= 1; // 同时从FIFO移出这个数据(指向下一个)
                        state        <= S_WAIT_BUSY;
                    end
                end

                S_WAIT_BUSY: begin
                    tx_start_reg <= 0;
                    fifo_rd_en   <= 0;
                    // 等待一拍，确保 busy 信号反应过来（或者直接跳到 WAIT_DONE）
                    state <= S_WAIT_DONE;
                end

                S_WAIT_DONE: begin
                    // 等待串口发送完成
                    if (!tx_busy) begin
                        state <= S_CHECK; // 回去检查还有没有数据
                    end
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

    // ==========================================
    // 6. UART 发送模块 (接口已对齐)
    // ==========================================
    uart_tx #(
        .CLK_FREQ(100_000_000),
        .BAUD_RATE(115200)
    ) uart_tx_inst (
        .clk(clk),
        .rst_n(uart_tx_rst_n),
        
        .tx_start(tx_start_reg), // 连状态机
        .tx_data(fifo_dout),     // 连 FIFO 输出 (不连 key 了)
        
        .tx(uart_tx),
        .tx_busy(tx_busy)
    );

    // ==========================================
    // 7. LED 显示 (保留逻辑)
    // ==========================================
    always @(posedge clk or negedge uart_rx_rst_n) begin
        if (!uart_rx_rst_n)
            led <= 8'b0;
        else if (rx_done)
            led <= rx_data; // 显示最新接收到的一个字节
    end

endmodule