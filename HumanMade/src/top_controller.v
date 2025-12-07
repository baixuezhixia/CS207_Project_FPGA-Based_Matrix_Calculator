/*******************************************************************************
* Top-Level Controller (Annotated Version)
* 顶层控制器：负责协调 UART 输入输出、状态机跳转以及内存读写。
*******************************************************************************/
module top_controller #(
    parameter MAX_MATRIX_SIZE = 32, // 最大矩阵尺寸参数（目前主要用于定义位宽，实际逻辑中限制为5x5）
    parameter DATA_WIDTH = 4,       // 数据位宽（注意：实际内存用的是8位，这里参数主要用于兼容旧模块）
    parameter MATRIX_COUNT = 4,     // 矩阵数量参数
    parameter SCALAR_WIDTH = 4      // 标量位宽
)(
    // --- 系统信号 ---
    input wire clk,          // 系统时钟 (100MHz)
    input wire rst,          // 复位信号 (高电平有效，EGO1板载按钮通常是按下为高)
    
    // --- FSM 控制接口 (连接板载开关和按钮) ---
    input wire [1:0] func_sw,    // 功能选择拨码：00=Input, 01=Gen, 10=Show, 11=Calc
    input wire [2:0] op_sw,      // 运算类型拨码：用于 Calc 阶段选择加法、乘法等
    input wire confirm_btn,      // 确认按钮：用于状态跳转（如从 MENU 进入功能状态）
    output wire error_led,       // 错误指示灯：状态机进入 ERROR_STATE 时点亮
    output wire [7:0] seg_cs,    // 数码管片选信号
    output wire [7:0] seg_data,  // 数码管段选信号（显示当前状态数字）

    // --- UART 接口 (连接 PC 串口) ---
    input wire rx,           // UART 接收引脚
    output wire tx           // UART 发送引脚
);  
    // 生成低电平有效的复位信号，很多模块习惯用 rst_n
    wire rst_n;
    assign rst_n = ~rst;

    // ========================================================================
    // 1. 状态机定义 (FSM States)
    // ========================================================================
    // 定义主状态机的状态编码，与 CircuitFSM 模块保持一致
    parameter   IDLE        = 4'd0, // 空闲
                MENU        = 4'd1, // 菜单（等待选择功能）
                MATRIX_INPUT = 4'd2, // 矩阵输入模式
                MATRIX_GEN  = 4'd3, // 矩阵生成模式
                MATRIX_SHOW = 4'd4, // 矩阵显示模式
                OP_SELECT   = 4'd5, // 运算选择
                OPRAND_SELECT = 4'd6, // 操作数选择
                CALC        = 4'd7, // 计算中
                ERROR_STATE = 4'd8, // 错误状态
                FINISH      = 4'd9; // 完成状态

    // ========================================================================
    // 2. 实例化主状态机 (CircuitFSM)
    // ========================================================================
    // 这个模块负责处理按键消抖、数码管显示以及主状态的跳转
    wire [3:0] fsm_state;       // 当前主状态
    wire [2:0] operation_type;  // 当前选择的运算类型
    CircuitFSM fsm_inst (
        .clk(clk), 
        .rst(rst), 
        .force_error(1'b0),     // 暂时不强制报错
        .func_sw(func_sw),      // 连接拨码开关
        .confirm_btn(confirm_btn), // 连接确认按钮
        .op_type_sw(op_sw),     // 连接运算拨码
        .error_led(error_led),  // 输出错误LED
        .seg_data(seg_data),    // 输出数码管段选
        .seg_cs(seg_cs),        // 输出数码管片选
        .state_out(fsm_state),  // 输出当前状态给 top_controller 使用
        .operation_type_out(operation_type) // 输出运算类型
    );

    // ========================================================================
    // 3. UART 接收模块 (UART RX)
    // ========================================================================
    // 负责将串行数据转为并行 8-bit 数据
    wire [7:0] rx_data; // 接收到的 8 位数据
    wire rx_done;       // 接收完成脉冲（一个时钟周期高电平）
    uart_rx #(.CLK_FREQ(100_000_000), .BAUD_RATE(115200)) uart_rx_inst (
        .clk(clk), 
        .rst_n(rst_n), 
        .rx(rx), 
        .rx_data(rx_data), 
        .rx_done(rx_done) 
    );

    // ========================================================================
    // 4. UART 发送模块 (UART TX)
    // ========================================================================
    // 负责将并行 8-bit 数据转为串行发送
    wire tx_fifo_empty;         // 发送 FIFO 空标志
    wire [7:0] tx_fifo_rd_data; // 从 FIFO 读出的准备发送的数据
    reg tx_fifo_wr_en;          // 写使能：我们控制这个信号把数据放入 FIFO
    reg [7:0] tx_fifo_wr_data;  // 写数据：我们要发送的数据内容
    wire tx_busy;               // UART 忙标志

    // 实例化 UART 发送驱动
    uart_tx #(.CLK_FREQ(100_000_000), .BAUD_RATE(115200)) uart_tx_inst (
        .clk(clk), 
        .rst_n(rst_n), 
        // 自动发送逻辑：只要 FIFO 不空且 UART 不忙，就自动启动发送
        .tx_start(~tx_fifo_empty && ~tx_busy), 
        .tx_data(tx_fifo_rd_data), 
        .tx(tx), 
        .tx_busy(tx_busy)
    );

    // 实例化发送 FIFO (缓冲我们要发的数据)
    sync_fifo #(.BUF_SIZE(128), .BUF_WIDTH(8)) tx_fifo (
        .i_clk(clk), 
        .i_rst(rst_n), 
        .i_w_en(tx_fifo_wr_en), // 写端口由我们的状态机控制
        // 读端口由 UART 状态控制：UART 空闲且 FIFO 有数时自动读
        .i_r_en(~tx_fifo_empty && ~tx_busy), 
        .i_data(tx_fifo_wr_data), 
        .o_data(tx_fifo_rd_data), 
        .o_buf_empty(tx_fifo_empty), 
        .o_buf_full() // 暂时不处理满标志，假设发送速度够快或数据量不大
    );

    // ========================================================================
    // 5. 输入处理逻辑 (Input Filtering & FIFO)
    // ========================================================================
    // 这一块非常关键：负责过滤掉空格、换行等非数字字符，只把纯数字存入 FIFO
    wire fifo_empty;            // 输入 FIFO 空标志
    wire [7:0] fifo_out_data;   // 从输入 FIFO 读出的数据（ASCII码）
    reg read_fifo;              // 读使能：我们的状态机控制这个信号来取数
    
    // 判断接收到的字符是否为数字 '0'-'9' (ASCII 0x30-0x39)
    wire is_digit = (rx_data >= 8'h30) && (rx_data <= 8'h39);
    
    // 写使能逻辑：只有当 UART 接收完成 (rx_done) 且 是数字 (is_digit) 时才写入
    wire fifo_write_en = rx_done && is_digit;

    // 实例化输入 FIFO
    sync_fifo #(.BUF_SIZE(128), .BUF_WIDTH(8)) rx_fifo (
        .i_clk(clk), 
        .i_rst(rst_n), 
        .i_w_en(fifo_write_en), // 自动过滤写入
        .i_r_en(read_fifo),     // 手动控制读取
        .i_data(rx_data), 
        .o_data(fifo_out_data), 
        .o_buf_empty(fifo_empty), 
        .o_buf_full() 
    );

    // ========================================================================
    // 6. ASCII 转整数模块
    // ========================================================================
    // 将 FIFO 读出的 ASCII 码 (如 0x35) 转换为 4 位整数 (如 4'd5)
    wire [3:0] translated_num;
    translator_ascii2int ascii_to_int (
        .ascii(fifo_out_data), 
        .num(translated_num)
    );

    // ========================================================================
    // 7. 内存管理器接口 (Memory Manager Interface)
    // ========================================================================
    // 定义连接到 memory_manager 的所有信号
    wire [7:0] manager_rd_data; // 读出的数据
    reg manager_wr_en, manager_rd_en; // 读写使能
    reg [2:0] manager_wr_h, manager_wr_w, manager_rd_h, manager_rd_w; // 读写尺寸
    reg [2:0] manager_wr_row, manager_wr_col, manager_rd_row, manager_rd_col; // 读写坐标
    reg [7:0] manager_wr_data; // 写入的数据
    reg manager_rd_id; // 读取的 ID (0 或 1)
    reg manager_wr_matrix_done; // 写入完成信号（用于翻转内部指针）
    reg [2:0] manager_wr_done_h, manager_wr_done_w; // 完成写入的矩阵尺寸

    // 实例化内存管理器
    matrix_memory_manager mem_manager (
        .clk(clk), .rst_n(rst_n), .clear_all_data(1'b0),
        // 写接口连接
        .wr_en(manager_wr_en), .wr_height(manager_wr_h), .wr_width(manager_wr_w),
        .wr_row(manager_wr_row), .wr_col(manager_wr_col), .wr_data(manager_wr_data),
        // 读接口连接
        .rd_en(manager_rd_en), .rd_height(manager_rd_h), .rd_width(manager_rd_w),
        .rd_id(manager_rd_id), .rd_row(manager_rd_row), .rd_col(manager_rd_col), .rd_data(manager_rd_data),
        // 控制信号连接
        .wr_matrix_done(manager_wr_matrix_done), .wr_done_height(manager_wr_done_h), .wr_done_width(manager_wr_done_w)
    );

    // ========================================================================
    // 8. 子状态机变量定义
    // ========================================================================
    reg [2:0] input_step; // 输入阶段的步骤计数器
    reg [3:0] show_step;  // 显示阶段的步骤计数器
    
    // 输入阶段用的临时寄存器
    reg [2:0] rx_matrix_h, rx_matrix_w;
    reg [2:0] rx_row_count, rx_col_count;
    
    // 显示阶段用的临时寄存器
    reg [2:0] show_matrix_h, show_matrix_w;
    reg       show_matrix_id;
    reg [2:0] show_row_count, show_col_count;

    // ========================================================================
    // 9. 主逻辑 (Main Always Block)
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // --- 复位逻辑：所有寄存器清零 ---
            read_fifo <= 0;
            tx_fifo_wr_en <= 0;
            manager_wr_en <= 0;
            manager_rd_en <= 0;
            manager_wr_matrix_done <= 0;
            
            input_step <= 0;
            show_step <= 0;
            
            rx_matrix_h <= 0; rx_matrix_w <= 0;
            rx_row_count <= 0; rx_col_count <= 0;
            
            show_matrix_h <= 0; show_matrix_w <= 0;
            show_matrix_id <= 0;
            show_row_count <= 0; show_col_count <= 0;
        end else begin
            // --- 默认逻辑：脉冲信号自动归零 ---
            // 这些信号只需要维持一个周期高电平，所以默认设为0
            // 如果状态机里置1了，会在当前周期有效，下一周期自动变回0
            read_fifo <= 0;
            tx_fifo_wr_en <= 0;
            manager_wr_en <= 0;
            manager_rd_en <= 0;
            manager_wr_matrix_done <= 0;

            // 根据主状态机 (fsm_state) 进行分支
            case (fsm_state)
                // 如果在菜单或空闲，重置子状态机步骤
                IDLE, MENU: begin
                    input_step <= 0;
                    show_step <= 0;
                end

                // ============================================================
                // MATRIX INPUT 逻辑
                // ============================================================
                MATRIX_INPUT: begin
                    case (input_step)
                        0: begin // 步骤0：等待接收高度
                            if (!fifo_empty) begin // 如果 FIFO 有数
                                read_fifo <= 1;    // 发出读请求
                                rx_matrix_h <= translated_num[2:0]; // 存高度
                                input_step <= 1;   //以此类推
                            end
                        end
                        1: begin // 步骤1：等待接收宽度
                            if (!fifo_empty) begin
                                read_fifo <= 1;
                                rx_matrix_w <= translated_num[2:0]; // 存宽度
                                rx_row_count <= 0; // 重置行列计数
                                rx_col_count <= 0;
                                input_step <= 2;
                            end
                        end
                        2: begin // 步骤2：循环接收数据
                            if (!fifo_empty) begin
                                read_fifo <= 1;
                                // 立即写入内存
                                manager_wr_en <= 1;
                                manager_wr_h <= rx_matrix_h;
                                manager_wr_w <= rx_matrix_w;
                                manager_wr_row <= rx_row_count;
                                manager_wr_col <= rx_col_count;
                                manager_wr_data <= {4'd0, translated_num}; // 补0存入

                                // 更新行列计数器
                                if (rx_col_count == rx_matrix_w - 1) begin
                                    rx_col_count <= 0; // 列满换行
                                    if (rx_row_count == rx_matrix_h - 1) begin
                                        // 行也满了 -> 矩阵接收完毕
                                        manager_wr_matrix_done <= 1; // 告诉管理器翻转指针
                                        manager_wr_done_h <= rx_matrix_h;
                                        manager_wr_done_w <= rx_matrix_w;
                                        input_step <= 0; // 回到起点，准备下一个矩阵
                                    end else begin
                                        rx_row_count <= rx_row_count + 1;
                                    end
                                end else begin
                                    rx_col_count <= rx_col_count + 1;
                                end
                            end
                        end
                    endcase
                end

                // ============================================================
                // MATRIX SHOW 逻辑
                // ============================================================
                MATRIX_SHOW: begin
                    case (show_step)
                        0: begin // 步骤0：等待查询高度
                            if (!fifo_empty) begin
                                read_fifo <= 1;
                                show_matrix_h <= translated_num[2:0];
                                show_step <= 1;
                            end
                        end
                        1: begin // 步骤1：等待查询宽度
                            if (!fifo_empty) begin
                                read_fifo <= 1;
                                show_matrix_w <= translated_num[2:0];
                                show_matrix_id <= 0; // 默认先显示 ID 0
                                show_step <= 2;
                            end
                        end
                        2: begin // 步骤2：发送换行符 (作为矩阵开始标志)
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= 8'h0A; // ASCII Line Feed
                            show_row_count <= 0;
                            show_col_count <= 0;
                            show_step <= 3;
                        end
                        3: begin // 步骤3：发起读内存请求
                            manager_rd_en <= 1;
                            manager_rd_h <= show_matrix_h;
                            manager_rd_w <= show_matrix_w;
                            manager_rd_id <= show_matrix_id;
                            manager_rd_row <= show_row_count;
                            manager_rd_col <= show_col_count;
                            show_step <= 4; // 跳转到等待
                        end
                        4: begin // 步骤4：等待内存数据就绪 (Latency)
                            // 内存读取需要一个时钟周期，这里空转一拍
                            show_step <= 5;
                        end
                        5: begin // 步骤5：发送高4位 (Hex转ASCII)
                            tx_fifo_wr_en <= 1;
                            // 如果是 0-9，加 0x30 ('0')
                            // 如果是 10-15，减 10 加 0x41 ('A')
                            if (manager_rd_data[7:4] <= 9)
                                tx_fifo_wr_data <= manager_rd_data[7:4] + 8'h30;
                            else
                                tx_fifo_wr_data <= manager_rd_data[7:4] - 10 + 8'h41;
                            show_step <= 6;
                        end
                        6: begin // 步骤6：发送低4位 (Hex转ASCII)
                            tx_fifo_wr_en <= 1;
                            if (manager_rd_data[3:0] <= 9)
                                tx_fifo_wr_data <= manager_rd_data[3:0] + 8'h30;
                            else
                                tx_fifo_wr_data <= manager_rd_data[3:0] - 10 + 8'h41;
                            show_step <= 7;
                        end
                        7: begin // 步骤7：发送空格并判断循环
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= 8'h20; // Space
                            
                            // 循环逻辑：列 -> 行 -> ID
                            if (show_col_count == show_matrix_w - 1) begin
                                show_col_count <= 0;
                                if (show_row_count == show_matrix_h - 1) begin
                                    // 当前矩阵显示完毕
                                    if (show_matrix_id == 0) begin
                                        show_matrix_id <= 1; // 切换到 ID 1
                                        show_step <= 2; // 回去发换行符，开始显示第二个矩阵
                                    end else begin
                                        show_step <= 0; // 两个都显示完了，回到等待输入
                                    end
                                end else begin
                                    show_row_count <= show_row_count + 1;
                                    show_step <= 3; // 读下一行
                                end
                            end else begin
                                show_col_count <= show_col_count + 1;
                                show_step <= 3; // 读下一列
                            end
                        end
                    endcase
                end
            endcase
        end
    end
endmodule