/*******************************************************************************
* Top-Level Controller (Annotated Version)
* 顶层控制器：负责协调 UART 输入输出、状态机跳转以及内存读写等功�??
*******************************************************************************/
module top_controller #(
    parameter MAX_MATRIX_SIZE = 32, // �??大矩阵尺寸参数（目前主要用于定义位宽，实际�?�辑中限制为 5x5�??
    parameter DATA_WIDTH = 4,       // 数据位宽（注意：实际内存使用 8 位，这里参数主要用于兼容旧模块）
    parameter MATRIX_COUNT = 4,     // 矩阵数量参数
    parameter SCALAR_WIDTH = 4      // 标量位宽
)(
    // --- 系统信号 ---
    input wire clk,          // 系统时钟 (100MHz)
    input wire rst,          // 复位信号 (高电平有效，EGO1 板载按钮通常为按下高电平)
    
    // --- FSM 控制接口 (连接板载�???关和按钮) ---
    input wire [1:0] func_sw,    // 功能选择拨码�??00=Input, 01=Gen, 10=Show, 11=Calc
    input wire [2:0] op_sw,      // 运算类型拨码：用�?? Calc 阶段选择加法、乘法等
    input wire [1:0] matrix_num,
    input wire clear_data,
    input wire confirm_btn,      // 确认按钮：用于状态跳转（如从 MENU 进入功能状�?�）
    output wire error_led,       // 错误指示灯：状�?�机进入 ERROR_STATE 时点�??
    output wire [7:0] seg_cs,    // 数码管片选信�??
    output wire [7:0] seg_data0,  // 数码管段选信号（显示当前状�?�数字）            
    output wire [7:0] seg_data1,  // 数码管段选信号（显示倒计时）

    // --- UART 接口 (连接 PC 串口) ---
    input wire rx,           // UART 接收引脚
    output wire tx           // UART 发�?�引�??
);  
    // 生成低电平有效的复位信号，很多模块习惯用 rst_n
    wire rst_n;
    assign rst_n = ~rst;
    // reg [1:0] matrix_num;
    // always @(posedge clk) begin
    // matrix_num <= 2'b11;
    // end
    reg [1:0] matrix_num_reg;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            matrix_num_reg <= 2'b11;      // 你想默认支持的 slot 数
        else
            matrix_num_reg <= matrix_num; // 打一拍的拨码值
    end

    // ========================================================================
    // 1. 状�?�机定义 (FSM States)
    // ========================================================================
    // 定义主状态机的状态编码，�?? CircuitFSM 模块保持�??�??
    parameter   IDLE        = 4'd0, // 空闲
                MENU        = 4'd1, // 菜单（等待�?�择功能�??
                MATRIX_INPUT = 4'd2, // 矩阵输入模式
                MATRIX_GEN  = 4'd3, // 矩阵生成模式
                MATRIX_SHOW = 4'd4, // 矩阵显示模式
                OP_SELECT   = 4'd5, // 运算选择
                OPRAND_SELECT = 4'd6, // 操作数�?�择
                CALC        = 4'd7, // 计算
                ERROR_STATE = 4'd8, // 错误状态
                FINISH      = 4'd9; // 完成状态
    // 计算状态
    parameter   OP_TRANSPOSE = 3'd0,
            OP_ADD       = 3'd1,
            OP_SCALAR_MUL= 3'd2,
            OP_MATRIX_MUL= 3'd3,
            OP_CONV      = 3'd4;


    // ========================================================================
    // 2. 实例化主状�?�机 (CircuitFSM)
    // ========================================================================
    // 这个模块负责处理按键消抖、数码管显示以及主状态的跳转
    wire [3:0] fsm_state;       // 当前主状�??
    wire [2:0] operation_type;  // 当前选择的运算类�??
    CircuitFSM fsm_inst (
        .clk(clk), 
        .rst(rst), 
        .force_error(1'b0),     // 暂时不强制报�??
        .func_sw(func_sw),      // 连接拨码�??�??
        .confirm_btn(confirm_btn), // 连接确认按钮
        .op_sw(op_sw),     // 连接运算拨码
        .error_led(error_led),  // 输出错误 LED
        .seg_data0(seg_data0),    // 输出数码管段�??
        .seg_data1(seg_data1),
        .seg_cs(seg_cs),        // 输出数码管片�??
        .state_out(fsm_state),  // 输出当前状�?�供 top_controller 使用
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
    // 4. UART 发�?�模�?? (UART TX)
    // ========================================================================
    // 负责将并�?? 8-bit 数据转为串行发�??
    wire tx_fifo_empty;         // 发�?? FIFO 空标�??
    wire [7:0] tx_fifo_rd_data; // �?? FIFO 读出的准备发送的数据
    reg tx_fifo_wr_en;          // 写使能：我们控制这个信号把数据放�?? FIFO
    reg [7:0] tx_fifo_wr_data;  // 写数据：我们要发送的数据内容
    wire tx_busy;               // UART 忙标�??

    // 实例�??? UART 发�?�驱�???
    uart_tx #(.CLK_FREQ(100_000_000), .BAUD_RATE(115200)) uart_tx_inst (
        .clk(clk), 
        .rst_n(rst_n), 
        // 自动发�?��?�辑：只�??? FIFO 不空�??? UART 不忙，就自动启动发�??
        .tx_start(tx_start_delayed), 
        .tx_data(tx_fifo_rd_data), 
        .tx(tx), 
        .tx_busy(tx_busy)
    );

    wire read_tx_fifo;
    assign read_tx_fifo =  ( ~tx_fifo_empty && ~tx_busy && ~tx_start_delayed); // �??测发送触发上升沿
    // <--- 2. 增加�??�?? always 块来产生延迟信号
    reg tx_start_delayed;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tx_start_delayed <= 1'b0;
        else
            tx_start_delayed <= read_tx_fifo;
    end

    // 实例化发�??? FIFO (缓冲我们要发的数�???)
    sync_fifo #(.BUF_SIZE(512), .CNT_WIDTH(10), .BUF_WIDTH(8)) tx_fifo (
        .i_clk(clk), 
        .i_rst(rst_n), 
        .i_w_en(tx_fifo_wr_en), // 写端口由我们的状态机控制
        // 读端口由 UART 状�?�控制：UART 空闲�?? FIFO 有数据时自动�??
        .i_r_en(read_tx_fifo), 
        .i_data(tx_fifo_wr_data), 
        .o_data(tx_fifo_rd_data), 
        .o_buf_empty(tx_fifo_empty), 
        .o_buf_full() // 暂时不处理满标志，假设发送�?�度够快或数据量不大
    );

    // ========================================================================
    // 5. 输入处理逻辑 (Input Filtering & FIFO)
    // ========================================================================
    // 这一块非常关键：负责过滤掉空格和换行等非数字字符，只把纯数字存入 FIFO
    wire [7:0] fifo_out_data;   // 从输�?? FIFO 读出的数据（ASCII 码）
    reg read_fifo;              // 读使能：我们的状态机控制这个信号来取�??
    
    // 判断接收到的字符是否为数�??? '0'-'9' (ASCII 0x30-0x39)
    wire is_digit;
    assign is_digit = (rx_data >= 8'h30) && (rx_data <= 8'h39);
    wire [7:0] translated_num;
    assign translated_num = rx_data - 8'h30; // 转换为数�?? (ASCII '0' -> 0)
    
    // 写使能�?�辑：只有当 UART 接收完成 (rx_done) �??? 是数�??? (is_digit) 时才写入
    wire fifo_write_en = rx_done && is_digit;

    // 实例化输�??? FIFO
    wire fifo_empty; // 输入 FIFO 空标�??
    sync_fifo #(.BUF_SIZE(128), .BUF_WIDTH(8), .CNT_WIDTH(8)) rx_fifo (
        .i_clk(clk), 
        .i_rst(rst_n), 
        .i_w_en(fifo_write_en), // 自动过滤写入
        .i_r_en(read_fifo),     // 手动控制读取
        .i_data(translated_num), // 写入转换后的数�?
        .o_data(fifo_out_data), 
        .o_buf_empty(fifo_empty), 
        .o_buf_full() 
    );

    // 1. 声明信号
    reg  [30:0] lfsr_state;
    wire [7:0]  lfsr_data_out;
    wire [30:0] lfsr_state_out;
    reg  [3:0]  rand_digit;

    // 2. 实例化 lfsr
    lfsr #(
        .LFSR_WIDTH(31),
        .LFSR_POLY(31'h10000001),
        .LFSR_CONFIG("FIBONACCI"),
        .LFSR_FEED_FORWARD(0),
        .REVERSE(0),
        .DATA_WIDTH(8)
    ) u_lfsr (
        .data_in(8'd0),         // 伪随机数发生器 data_in 通常为 0
        .state_in(lfsr_state),
        .data_out(lfsr_data_out),
        .state_out(lfsr_state_out)
    );

    // 3. 在 always 块中驱动
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr_state <= 31'h1; // 非零种子
            rand_digit <= 4'd0;
        end else begin
            lfsr_state <= lfsr_state_out;
            rand_digit <= lfsr_data_out % 10; // 0~9 随机数
        end
    end


    // ========================================================================
    // 7. 内存管理器接�?? (Memory Manager Interface)
    // ========================================================================
    // 定义连接�?? memory_manager 的所有信�??
    wire [7:0] manager_rd_data; // 读出的数�??
    reg manager_wr_en, manager_rd_en; // 读写使能
    reg [2:0] manager_wr_h, manager_wr_w, manager_rd_h, manager_rd_w; // 读写尺寸
    reg [2:0] manager_wr_row, manager_wr_col, manager_rd_row, manager_rd_col; // 读写坐标
    reg [7:0] manager_wr_data; // 写入的数�???
    reg [1:0] manager_rd_id; // 读取矩阵 ID (0 �?? 1)
    reg manager_wr_matrix_done; // 写入完成信号（用于翻转内部指针）
    reg [2:0] manager_wr_done_h, manager_wr_done_w; // 完成写入的矩阵尺�??

    // 实例化内存管理器
    matrix_memory_manager mem_manager (
        .clk(clk), .rst_n(rst_n), .clear_all_data(clear_data),
        // 写接口连�??
        .wr_en(manager_wr_en), .wr_height(manager_wr_h), .wr_width(manager_wr_w),
        .wr_row(manager_wr_row), .wr_col(manager_wr_col), .wr_data(manager_wr_data),
        // 读接口连�??
        .rd_en(manager_rd_en), .rd_height(manager_rd_h), .rd_width(manager_rd_w),
        .rd_id(manager_rd_id), .rd_row(manager_rd_row), .rd_col(manager_rd_col), .rd_data(manager_rd_data),
        // 控制信号连接
        .wr_matrix_done(manager_wr_matrix_done), .wr_done_height(manager_wr_done_h), .wr_done_width(manager_wr_done_w),
        .active_slot_num(matrix_num_reg)
    );


    // ========================================================================
    // 8. 子状态机变量定义
    // ========================================================================
    reg [3:0] input_step; // 输入阶段的步骤计数器
    reg [3:0] show_step;  // 显示阶段的步骤计数器
    reg [4:0] gen_step;   // 生成阶段的步骤计数器
    reg [4:0] calc_step; // 得大一点

    reg [2:0] gen_num;
    reg [2:0] gen_num_count;
    // 输入阶段用的临时寄存�???
    reg [2:0] rx_matrix_h;
    reg [2:0] rx_matrix_w; 
    reg [2:0] rx_row_count, rx_col_count;
    
    // 显示阶段用的临时寄存�???
    reg [2:0] show_matrix_h, show_matrix_w;
    reg  [1:0]  show_matrix_id;
    reg [2:0] show_row_count, show_col_count;

    // =========================
    // 矩阵加法相关变量声明
    // =========================
    reg [2:0] add_matrix_h;      // 加法矩阵高度
    reg [2:0] add_matrix_w;      // 加法矩阵宽度
    reg [2:0] add_row_count;     // 当前处理的行
    reg [2:0] add_col_count;     // 当前处理的列
    reg [7:0] add_operand_a;     // 第一个操作数
    reg [7:0] add_operand_b;     // 第二个操作数

    // =========================
    // 矩阵乘法相关变量声明
    // =========================
    reg [2:0] mm_id1, mm_id2;           // 两个输入矩阵ID
    reg [2:0] mm_id1_height, mm_id1_width;
    reg [2:0] mm_id2_height, mm_id2_width;
    reg [2:0] mm_row, mm_col, mm_k;     // 结果矩阵行、列、累加下标
    reg [15:0] mm_acc;                  // 累加器，宽度可根据需求调整
    reg [7:0] mm_a, mm_b;               // 暂存A、B元素

    // =========================
    // 标量乘法相关变量声明
    // =========================
    reg [7:0] scalar_val;
    reg [2:0] scalar_matrix_id;
    reg [2:0] scalar_matrix_h;
    reg [2:0] scalar_matrix_w;
    reg [2:0] scalar_row, scalar_col;

    // =========================
    // 转置相关变量声明
    // =========================
    reg [2:0] trans_matrix_id;
    reg [2:0] trans_matrix_h;
    reg [2:0] trans_matrix_w;
    reg [2:0] trans_row, trans_col;

    // 卷积
    reg[3:0] conv_step_outer;
    reg[3:0] conv_step_inner;
    reg[3:0] trans_step;

    // ========================================================================
    // 9. 主�?�辑 (Main Always Block)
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
            gen_step <= 0;
            calc_step <= 0;
            gen_num <= 0;
            
            rx_matrix_h <= 0; rx_matrix_w <= 0;
            rx_row_count <= 0; rx_col_count <= 0;
            gen_num_count <= 0;
            
            show_matrix_h <= 0; show_matrix_w <= 0;
            show_matrix_id <= 0;
            show_row_count <= 0; show_col_count <= 0;
        end else begin
            // --- 默认逻辑：脉冲信号自动归�?? ---
            // 这些信号只需要维持一个周期高电平，所以默认设�?? 0
            // 如果状�?�机里置 1 了，会在当前周期有效，下个周期自动变�?? 0
            read_fifo <= 0;
            tx_fifo_wr_en <= 0;
            manager_wr_en <= 0;
            manager_rd_en <= 0;
            manager_wr_matrix_done <= 0;

            // 根据主状态机 (fsm_state) 进行分支
            case (fsm_state)
                // 如果在菜单或空闲，重置子状�?�机步骤
                IDLE, MENU: begin
                    input_step <= 0;
                    show_step <= 0;
                end

                MATRIX_INPUT: begin
                    case (input_step)
                        // --- 获取高度 ---
                        0: begin 
                            manager_wr_en <= 0; // 确保写使能初始为0
                            if (!fifo_empty) begin
                                read_fifo <= 1; // 1. 请求
                                input_step <= 1;
                            end
                        end
                        1: begin // 2. 等待 (关键�??)
                            read_fifo <= 0;
                            input_step <= 2;
                        end
                        2: begin 
                            read_fifo <= 0;    
                            rx_matrix_h <= fifo_out_data[2:0]; // 3. 锁存
                            input_step <= 3;
                        end

                        // --- 获取宽度 ---
                        3: begin 
                            if (!fifo_empty) begin
                                read_fifo <= 1; // 1. 请求
                                input_step <= 4;
                            end
                        end
                        4: begin // 2. 等待 (关键�??)
                            read_fifo <= 0;
                            input_step <= 5;
                        end
                        5: begin 
                            rx_matrix_w <= fifo_out_data[2:0]; 
                            rx_row_count <= 0;
                            rx_col_count <= 0;
                            read_fifo <= 0;
                            input_step <= 7;   // 这样可以吗！！！！！�??
                        end

                        // --- 循环获取矩阵元素 ---
                        7: begin
                            manager_wr_en <= 0; // 确保写使能初始为 0
                            if (!fifo_empty) begin
                                read_fifo <= 1;     // 2. 等待 (关键�??)
                                input_step <= 9;
                            end else begin
                                read_fifo <= 0; // 保持读使能为 0，等待数据到�??
                                input_step <= 7; // 保持在此步，继续等待
                            end
                        end
                        9: begin
                            read_fifo <= 0; // 清除读使�??
                            input_step <= 8; // 回到等待下一个数
                        end
                        8: begin // 3. 锁存并写�??
                            manager_wr_en <= 1;
                            manager_wr_h <= rx_matrix_h;
                            manager_wr_w <= rx_matrix_w;
                            manager_wr_row <= rx_row_count;
                            manager_wr_col <= rx_col_count;
                            manager_wr_data <= {4'd0, fifo_out_data[3:0]}; 
                            read_fifo <= 0;

                            if (rx_col_count == rx_matrix_w - 1) begin
                                rx_col_count <= 0;
                                if (rx_row_count == rx_matrix_h - 1) begin
                                    manager_wr_matrix_done <= 1;
                                    manager_wr_done_h <= rx_matrix_h;
                                    manager_wr_done_w <= rx_matrix_w;
                                    input_step <= 0; 
                                end else begin
                                    rx_row_count <= rx_row_count + 1;
                                    input_step <= 7;
                                end
                        end else begin
                            rx_col_count <= rx_col_count + 1;
                            input_step <= 7; 
                        end
                    end
                endcase
            end

                MATRIX_GEN: begin
                    case (gen_step)
                        // --- 获取高度 ---
                        0: begin 
                            manager_wr_en <= 0; // 确保写使能初始为0
                            gen_num <= 0;
                            if (!fifo_empty) begin
                                read_fifo <= 1; // 1. 请求
                                gen_step <= 1;
                            end
                        end
                        1: begin // 2. 等待 (关键�??)
                            read_fifo <= 0;
                            gen_step <= 2;
                        end
                        2: begin 
                            read_fifo <= 0;    
                            rx_matrix_h <= fifo_out_data[2:0]; // 3. 锁存
                            gen_step <= 3;
                        end

                        // --- 获取宽度 ---
                        3: begin 
                            if (!fifo_empty) begin
                                read_fifo <= 1; // 1. 请求
                                gen_step <= 4;
                            end
                        end
                        4: begin // 2. 等待 (关键�??)
                            read_fifo <= 0;
                            gen_step <= 5;
                        end
                        5: begin 
                            rx_matrix_w <= fifo_out_data[2:0]; 
                            // rx_row_count <= 0;
                            // rx_col_count <= 0;
                            read_fifo <= 0;
                            gen_step <= 10;   // 这样可以吗！！！！！�??
                        end
                        10: begin
                            if (!fifo_empty) begin
                                read_fifo <= 1; // 1. 请求
                                gen_step <= 11;
                            end
                        end
                        11: begin // 2. 等待 (关键�??)
                            read_fifo <= 0;
                            gen_step <= 6;
                        end
                        6: begin 
                            read_fifo <= 0;
                            gen_num <= fifo_out_data[2:0]; // 3. 锁存
                            gen_step <= 8;
                            rx_row_count <= 0;
                            rx_col_count <= 0;
                        end
                        7: begin
                            manager_wr_en <= 0;
                        end
                        // --- 循环获取矩阵元素 ---
                        // 7: begin
                        //     manager_wr_en <= 0; // 确保写使能初始为 0
                        // end
                        // 9: begin
                        //     read_fifo <= 0; // 清除读使�??
                        //     gen_step <= 8; // 回到等待下一个数
                        // end
                        8: begin // 3. 锁存并写�??
                            manager_wr_en <= 1;
                            manager_wr_h <= rx_matrix_h;
                            manager_wr_w <= rx_matrix_w;
                            manager_wr_row <= rx_row_count;
                            manager_wr_col <= rx_col_count;
                            manager_wr_data <= {4'd0, rand_digit[3:0]}; 
                            //read_fifo <= 0;

                            if (rx_col_count == rx_matrix_w - 1) begin
                                rx_col_count <= 0;
                                if (rx_row_count == rx_matrix_h - 1) begin
                                    manager_wr_matrix_done <= 1;
                                    manager_wr_done_h <= rx_matrix_h;
                                    manager_wr_done_w <= rx_matrix_w;
                                    if (gen_num_count == gen_num - 1) begin
                                        gen_step <= 0; 
                                    end else begin
                                        gen_num_count <= gen_num_count + 1;
                                        rx_row_count <= 0;
                                        rx_col_count <= 0;
                                        gen_step <= 7;
                                    end
                                    gen_step <= 0; 
                                end else begin
                                    rx_row_count <= rx_row_count + 1;
                                    gen_step <= 7;
                                end
                        end else begin
                            rx_col_count <= rx_col_count + 1;
                            gen_step <= 7; 
                        end
                    end
                endcase
            end

                // ============================================================
                // MATRIX SHOW 逻辑 (已修�?? FIFO 读取延迟问题)
                // ============================================================
                MATRIX_SHOW: begin
                    // 状�?�机重新设计：偶数步发起读请求，奇数步锁存数�???
                    case (show_step)
                        // --- 获取高度 ---
                        0: begin // 步骤0：检查FIFO并请求数�???
                            if (!fifo_empty) begin
                                read_fifo <= 1;
                                show_step <= 1;
                            end
                        end
                        1: begin // 步骤1：等�?? (关键�??)
                            read_fifo <= 0;
                            show_step <= 2;
                        end
                        // --- 获取宽度 ---
                        2: begin // 步骤2：检查FIFO并请求数�???
                            read_fifo <= 0;
                            show_matrix_h <= fifo_out_data[2:0];
                            show_step <= 3;
                        end
                        3: begin // 步骤3：检查FIFO并请求数�???
                            if (!fifo_empty) begin
                                read_fifo <= 1;
                                show_step <= 4;
                            end
                        end
                        4: begin 
                            read_fifo <= 0;
                            show_step <= 5;
                        end
                        5: begin // 步骤3：锁存宽度数�???
                            show_matrix_w <= fifo_out_data[2:0];
                            show_matrix_id <= 0; // 默认先显�??? ID 0
                            show_step <= 6;      // 跳转到发送换行符
                            read_fifo <= 0;
                        end
                        
                        // --- �???始显示流�??? ---
                        6: begin // 步骤4：发送换行符 (作为矩阵�???始标�???)
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= 8'h0A; // ASCII Line Feed
                            show_row_count <= 0;
                            show_col_count <= 0;
                            show_step <= 12;
                        end
                        12: begin // send id
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= show_matrix_id + 8'h30; // ASCII Line Feed
                            show_step <= 13;
                        end
                        13:begin
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= 8'h0A; // ASCII Line Feed
                            show_step <= 7;
                        end
                        7: begin // 步骤5：发起读内存请求
                            tx_fifo_wr_en <= 0;
                            manager_rd_en <= 1;
                            manager_rd_h <= show_matrix_h; // 指定读取矩阵高度
                            manager_rd_w <= show_matrix_w;
                            manager_rd_id <= show_matrix_id;
                            manager_rd_row <= show_row_count;
                            manager_rd_col <= show_col_count;
                            show_step <= 10; // 跳转到等待内存数�???
                        end
                        10: begin // 步骤10：等待内存数�?? (关键�??
                            manager_rd_en <= 0;
                            show_step <= 8;
                        end
                        8: begin // 步骤8：发送低4�??? (Hex转ASCII)
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= manager_rd_data + 8'h30; 
                            show_step <= 9;
                        end
                        9: begin // 步骤9：发送空格并判断循环
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= 8'h20; // Space
                            
                            if (show_col_count == show_matrix_w - 1) begin
                                show_col_count <= 0;
                                if (show_row_count == show_matrix_h - 1) begin
                                    if (show_matrix_id != matrix_num_reg) begin
                                        show_matrix_id <= show_matrix_id+1; // 切换�??? ID 1
                                        show_step <= 6; // 回去发换行符，开始显示第二个矩阵
                                    end else begin
                                        show_step <= 0; // 两个都显示完了，回到等待输入
                                    end
                                end else begin
                                    show_row_count <= show_row_count + 1;
                                    show_step <= 11; // 读下�???�???
                                end
                            end else begin
                                show_col_count <= show_col_count + 1;
                                show_step <= 7; // 读下�???�???
                            end
                        end
                        11: begin
                            tx_fifo_wr_en <= 1;
                            tx_fifo_wr_data <= 8'h0A; // 换行符
                            show_step <= 7; // 继续下一行
                        end
                    endcase
                end
                OP_SELECT: begin // 在op select阶段下，再次对operation type开启操作
                    case(operation_type)
                        OP_ADD: begin
                            case(calc_step)
                                0: begin // Request height from FIFO
                                if (!fifo_empty) begin
                                    read_fifo <= 1;
                                    calc_step <= 1;
                                end
                            end
                            1: begin // Wait cycle
                                read_fifo <= 0;
                                calc_step <= 2;
                            end
                            2: begin // Latch height
                                read_fifo <= 0;
                                add_matrix_h <= fifo_out_data[2:0];
                                calc_step <= 3;
                            end
                            
                            // Step 3-5: Reuse FIFO reading logic to get matrix width
                            3: begin // 获取矩阵宽度
                                if (!fifo_empty) begin
                                    read_fifo <= 1;
                                    calc_step <= 4;
                                end
                            end
                            4: begin // Wait cycle
                                read_fifo <= 0;
                                calc_step <= 5;
                            end
                            5: begin // 存储矩阵宽度
                                read_fifo <= 0;
                                add_matrix_w <= fifo_out_data[2:0];
                                add_row_count <= 0;
                                add_col_count <= 0;
                                // yyy : 初始化为0所以最后检查到为width-1的时候处理下一行
                                calc_step <= 6; // Move to computation phase
                            end
                            
                            // Step 6+: Perform addition using memory manager
                            6: begin // Read first operand (Matrix 0)
                                manager_rd_en <= 1; //这里矩阵读取使能了
                                manager_rd_id <= 0; // First matrix
                                // 然后矩阵长款也被获取(之前latch的部分)
                                manager_rd_h <= add_matrix_h;
                                manager_rd_w <= add_matrix_w;
                                manager_rd_row <= add_row_count;
                                manager_rd_col <= add_col_count;
                                calc_step <= 7;
                            end
                            7: begin // Wait for read data
                                manager_rd_en <= 0;
                                calc_step <= 8;
                            end
                            8: begin // Store first operand
                                add_operand_a <= manager_rd_data;
                                
                                // Read second operand (Matrix 1)
                                manager_rd_en <= 1;
                                manager_rd_id <= 1; // Second matrix
                                manager_rd_h <= add_matrix_h; // YYY ： 好像是manager类里面设计了连续的读入所以需要一直读取
                                manager_rd_w <= add_matrix_w;
                                manager_rd_row <= add_row_count;
                                manager_rd_col <= add_col_count;
                                calc_step <= 9;
                            end
                            9: begin // Wait for read data
                                manager_rd_en <= 0;
                                calc_step <= 10;
                            end
                            10: begin // Store second operand and compute sum
                                add_operand_b <= manager_rd_data;
                                
                                // Write result to Matrix 2 (result matrix)
                                manager_wr_en <= 1; // YYY : 现在已经可以写入
                                // yyy : 实际运算发生地方
                                manager_wr_data <= add_operand_a + add_operand_b;
                                manager_wr_h <= add_matrix_h;
                                manager_wr_w <= add_matrix_w;
                                manager_wr_row <= add_row_count;
                                manager_wr_col <= add_col_count;
                                calc_step <= 11;
                            end
                            11: begin // Advance to next element
                                manager_wr_en <= 0;
                                
                                // Check if we've completed the current row
                                if (add_col_count == add_matrix_w - 1) begin
                                    add_col_count <= 0;
                                    // Check if we've completed all rows
                                    if (add_row_count == add_matrix_h - 1) begin
                                        // Addition complete, return to initial step
                                        calc_step <= 0;
                                        // TODO: Transition to appropriate state (e.g., FINISH or MATRIX_SHOW)
                                    end else begin
                                        // Move to next row
                                        add_row_count <= add_row_count + 1;
                                        calc_step <= 6;
                                    end
                                end else begin
                                    // Move to next column
                                    add_col_count <= add_col_count + 1;
                                    calc_step <= 6;
                                end
                                end
                            endcase
                        end
                        OP_MATRIX_MUL: begin // I want 6 nums, id, height, width, id, height, 
                            case(calc_step)
                                // 0-9: 读取参数
                                0: begin // 读取第一个矩阵ID
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 1;
                                    end
                                end
                                1: begin
                                    read_fifo <= 0;
                                    calc_step <= 2;
                                end
                                2: begin
                                    read_fifo <= 0;
                                    mm_id1 <= fifo_out_data[2:0];
                                    calc_step <= 3;
                                end
                                3: begin // 步骤0：检查FIFO并请求数�?
                                if (!fifo_empty) begin
                                    read_fifo <= 1;
                                    calc_step <= 4;
                                end
                                end
                                4: begin
                                    read_fifo <= 0;
                                    calc_step <= 5;
                                end
                                // --- 获取宽度 ---
                                5: begin // 步骤2：检查FIFO并请求数�?
                                    read_fifo <= 0;
                                    mm_id1_height <= fifo_out_data[2:0];
                                    calc_step <= 6;
                                end
                                6: begin // 读取第一个矩阵宽度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 7;
                                    end
                                end
                                7: begin
                                    read_fifo <= 0;
                                    calc_step <= 8;
                                end
                                8: begin
                                    mm_id1_width <= fifo_out_data[2:0];
                                    calc_step <= 9;
                                end
                                9: begin // 读取第二个矩阵ID
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 10;
                                    end
                                end
                                10: begin
                                    read_fifo <= 0;
                                    calc_step <= 11;
                                end
                                11: begin
                                    mm_id2 <= fifo_out_data[2:0];
                                    calc_step <= 12;
                                end
                                12: begin // 读取第二个矩阵高度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 13;
                                    end
                                end
                                13: begin
                                    read_fifo <= 0;
                                    calc_step <= 14;
                                end
                                14: begin
                                    mm_id2_height <= fifo_out_data[2:0];
                                    calc_step <= 15;
                                end
                                15: begin // 读取第二个矩阵宽度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 16;
                                    end
                                end
                                16: begin
                                    read_fifo <= 0;
                                    calc_step <= 17;
                                end
                                17: begin
                                    mm_id2_width <= fifo_out_data[2:0];
                                    // 初始化循环变量
                                    mm_row <= 0;
                                    mm_col <= 0;
                                    mm_k <= 0;
                                    mm_acc <= 0;
                                    calc_step <= 20;
                                end

                                // 20+: 三重循环实现矩阵乘法
                                20: begin // 读A
                                    manager_rd_en <= 1;
                                    manager_rd_id <= mm_id1;
                                    manager_rd_h <= mm_id1_height;
                                    manager_rd_w <= mm_id1_width;
                                    manager_rd_row <= mm_row;
                                    manager_rd_col <= mm_k;
                                    calc_step <= 21;
                                end
                                21: begin // 等待A
                                    manager_rd_en <= 0;
                                    calc_step <= 22;
                                end
                                22: begin // 存A，读B
                                    mm_a <= manager_rd_data;
                                    manager_rd_en <= 1;
                                    manager_rd_id <= mm_id2;
                                    manager_rd_h <= mm_id2_height;
                                    manager_rd_w <= mm_id2_width;
                                    manager_rd_row <= mm_k;
                                    manager_rd_col <= mm_col;
                                    calc_step <= 23;
                                end
                                23: begin // 等待B
                                    manager_rd_en <= 0;
                                    calc_step <= 24;
                                end
                                24: begin // 累加
                                    mm_b <= manager_rd_data;
                                    mm_acc <= mm_acc + mm_a * manager_rd_data;
                                    // 判断k是否到头
                                    if (mm_k == mm_id1_width - 1) begin
                                        calc_step <= 25;
                                    end else begin
                                        mm_k <= mm_k + 1;
                                        calc_step <= 20;
                                    end
                                end
                                25: begin // 写结果
                                    manager_wr_en <= 1;
                                    manager_wr_data <= mm_acc[7:0]; // 只取低8位
                                    manager_wr_h <= mm_id1_height;
                                    manager_wr_w <= mm_id2_width;
                                    manager_wr_row <= mm_row;
                                    manager_wr_col <= mm_col;
                                    calc_step <= 26;
                                end
                                26: begin // 归零写使能，准备下一个元素
                                    manager_wr_en <= 0;
                                    mm_acc <= 0;
                                    mm_k <= 0;
                                    // 判断列是否到头
                                    if (mm_col == mm_id2_width - 1) begin
                                        mm_col <= 0;
                                        // 判断行是否到头
                                        if (mm_row == mm_id1_height - 1) begin
                                            calc_step <= 0; // 结束，回到初始
                                            // 可选：跳转到FINISH或其它状态
                                        end else begin
                                            mm_row <= mm_row + 1;
                                            calc_step <= 20;
                                        end
                                    end else begin
                                        mm_col <= mm_col + 1;
                                        calc_step <= 20;
                                    end
                                end
                            endcase
                        end
                        OP_SCALAR_MUL: begin // I want an int input, then id, height, width
                            case(calc_step)
                                // 0-11: 读取参数 (Scalar, ID, H, W)
                                0: begin // 读取标量值
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 1;
                                    end
                                end
                                1: begin
                                    read_fifo <= 0;
                                    calc_step <= 2;
                                end
                                2: begin
                                    scalar_val <= fifo_out_data;
                                    calc_step <= 3;
                                end
                                3: begin // 读取矩阵ID
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 4;
                                    end
                                end
                                4: begin
                                    read_fifo <= 0;
                                    calc_step <= 5;
                                end
                                5: begin
                                    scalar_matrix_id <= fifo_out_data[2:0];
                                    calc_step <= 6;
                                end
                                6: begin // 读取高度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 7;
                                    end
                                end
                                7: begin
                                    read_fifo <= 0;
                                    calc_step <= 8;
                                end
                                8: begin
                                    scalar_matrix_h <= fifo_out_data[2:0];
                                    calc_step <= 9;
                                end
                                9: begin // 读取宽度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 10;
                                    end
                                end
                                10: begin
                                    read_fifo <= 0;
                                    calc_step <= 11;
                                end
                                11: begin
                                    scalar_matrix_w <= fifo_out_data[2:0];
                                    scalar_row <= 0;
                                    scalar_col <= 0;
                                    calc_step <= 12;
                                end

                                // 12+: 遍历矩阵进行乘法
                                12: begin // 读源矩阵
                                    manager_rd_en <= 1;
                                    manager_rd_id <= scalar_matrix_id;
                                    manager_rd_h <= scalar_matrix_h;
                                    manager_rd_w <= scalar_matrix_w;
                                    manager_rd_row <= scalar_row;
                                    manager_rd_col <= scalar_col;
                                    calc_step <= 13;
                                end
                                13: begin // 等待数据
                                    manager_rd_en <= 0;
                                    calc_step <= 14;
                                end
                                14: begin // 计算并写入结果
                                    manager_wr_en <= 1;
                                    manager_wr_data <= manager_rd_data * scalar_val; // 截断取低8位
                                    manager_wr_h <= scalar_matrix_h;
                                    manager_wr_w <= scalar_matrix_w;
                                    manager_wr_row <= scalar_row;
                                    manager_wr_col <= scalar_col;
                                    calc_step <= 15;
                                end
                                15: begin // 循环控制
                                    manager_wr_en <= 0;
                                    if (scalar_col == scalar_matrix_w - 1) begin
                                        scalar_col <= 0;
                                        if (scalar_row == scalar_matrix_h - 1) begin
                                            // 完成
                                            manager_wr_matrix_done <= 1;
                                            manager_wr_done_h <= scalar_matrix_h;
                                            manager_wr_done_w <= scalar_matrix_w;
                                            calc_step <= 0;
                                        end else begin
                                            scalar_row <= scalar_row + 1;
                                            calc_step <= 12;
                                        end
                                    end else begin
                                        scalar_col <= scalar_col + 1;
                                        calc_step <= 12;
                                    end
                                end
                            endcase
                        end
                        OP_TRANSPOSE: begin // I want id, height, width
                            case(calc_step)
                                // 0-8: 读取参数 (ID, H, W)
                                0: begin // 读取矩阵ID
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 1;
                                    end
                                end
                                1: begin
                                    read_fifo <= 0;
                                    calc_step <= 2;
                                end
                                2: begin
                                    trans_matrix_id <= fifo_out_data[2:0];
                                    calc_step <= 3;
                                end
                                3: begin // 读取高度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 4;
                                    end
                                end
                                4: begin
                                    read_fifo <= 0;
                                    calc_step <= 5;
                                end
                                5: begin
                                    trans_matrix_h <= fifo_out_data[2:0];
                                    calc_step <= 6;
                                end
                                6: begin // 读取宽度
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        calc_step <= 7;
                                    end
                                end
                                7: begin
                                    read_fifo <= 0;
                                    calc_step <= 8;
                                end
                                8: begin
                                    trans_matrix_w <= fifo_out_data[2:0];
                                    trans_row <= 0;
                                    trans_col <= 0;
                                    calc_step <= 9;
                                end

                                // 9+: 遍历矩阵进行转置
                                9: begin // 读源矩阵 (r, c)
                                    manager_rd_en <= 1;
                                    manager_rd_id <= trans_matrix_id;
                                    manager_rd_h <= trans_matrix_h;
                                    manager_rd_w <= trans_matrix_w;
                                    manager_rd_row <= trans_row;
                                    manager_rd_col <= trans_col;
                                    calc_step <= 10;
                                end
                                10: begin // 等待数据
                                    manager_rd_en <= 0;
                                    calc_step <= 11;
                                end
                                11: begin // 写入结果 (c, r) -> 注意行列互换
                                    manager_wr_en <= 1;
                                    manager_wr_data <= manager_rd_data;
                                    manager_wr_h <= trans_matrix_w; // 结果高度 = 源宽度
                                    manager_wr_w <= trans_matrix_h; // 结果宽度 = 源高度
                                    manager_wr_row <= trans_col;    // 结果行 = 源列
                                    manager_wr_col <= trans_row;    // 结果列 = 源行
                                    calc_step <= 12;
                                end
                                12: begin // 循环控制 (遍历源矩阵的维度)
                                    manager_wr_en <= 0;
                                    if (trans_col == trans_matrix_w - 1) begin
                                        trans_col <= 0;
                                        if (trans_row == trans_matrix_h - 1) begin
                                            // 完成
                                            manager_wr_matrix_done <= 1;
                                            manager_wr_done_h <= trans_matrix_w; // 结果尺寸
                                            manager_wr_done_w <= trans_matrix_h;
                                            calc_step <= 0;
                                        end else begin
                                            trans_row <= trans_row + 1;
                                            calc_step <= 9;
                                        end
                                    end else begin
                                        trans_col <= trans_col + 1;
                                        calc_step <= 9;
                                    end
                                end
                            endcase
                        end
                        OP_CONV: begin
                            // 卷积
                        end
                        default: begin
                            // 啥事也别干
                        end
                    endcase
                    end
            endcase
        end
    end
endmodule