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
    input wire [1:0] func_sw,    // 功能选择拨码??00=Input, 01=Gen, 10=Show, 11=Calc
    input wire [2:0] op_sw,      // 运算类型拨码：用?? Calc 阶段选择加法、乘法等
    input wire [1:0] matrix_num,
    input wire clear_data,
    input wire step_btn,         // [新增] 步骤确认按钮：用于计算流程中的确认 (防止与 confirm_btn 冲突)  
    input wire rand_sel_on,      
    input wire confirm_btn,      // 确认按钮：用于状态跳转（如从 MENU 进入功能状�?�）
    input wire [3:0] cd_sw,    // 用于设置倒计时时长的拨码开关
    output wire error_led,       // 错误指示灯：状�?�机进入 ERROR_STATE 时点�??
    output wire [7:0] seg_cs,    // 数码管片选信�??
    output wire [7:0] seg_data0,  // 数码管段选信号（显示当前状�?�数字）            
    output wire [7:0] seg_data1,  // 数码管段选信号（显示倒计时）

    // --- UART 接口 (连接 PC 串口) ---
    input wire rx,           // UART 接收引脚
    output wire tx           // UART 发�?�引�??
);  

    //错误检测相关变量声明
    reg force_error_reg;
    reg illegal_input_seen;
    reg operand_check_pass;
    reg operand_check_done;
    reg operand_error_trigger;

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
                OPERAND_ERROR =4'd6, //运算数错误倒计时状态
                CALC        = 4'd7, // 计算
                ERROR_STATE = 4'd8, // 错误状态
                FINISH      = 4'd9; // 完成状态
                
    // 计算状态
    parameter   OP_TRANSPOSE = 3'd0,
            OP_ADD       = 3'd1,
            OP_SCALAR_MUL= 3'd2,
            OP_MATRIX_MUL= 3'd3,
            OP_CONV      = 3'd4;

    // [新增] 组合逻辑：直接读取 op_sw 判断是否为双操作数运算 (加法 或 矩阵乘法)
    // 这样设计非常方便，无需时钟驱动，状态变化立即可见
    wire is_binary_op;
    assign is_binary_op = (operation_type == OP_ADD) || (operation_type == OP_MATRIX_MUL);

    parameter   OP_SHOW_ALL_INFO = 4'd0,     // 2.4.2 显示所有已存矩阵信息
                OP_WAIT_DIM_INPUT = 4'd1,    // 2.4.3.a 输入 m n
                OP_SHOW_MATCH_LIST = 4'd2,   // 2.4.3.b 显示匹配矩阵并编号
                OP_WAIT_ID_SELECT = 4'd3,    // 2.4.3.c 用户选编号
                OP_VALIDATE = 4'd4,          // 2.4.3.e 合法性校验
                OP_READY_TO_CALC = 4'd5,
                OP_WAIT_DIM_INPUT2    = 4'd6,    // 2.4.4.a 输入 m n
                OP_SHOW_MATCH_LIST2 = 4'd7,   // 2.4.4.b 显示匹配矩阵并编号
                OP_WAIT_ID_SELECT2 = 4'd8,     // 进入 CALC
                OP_CONFIRMATION = 4'd9;        // [新增] 确认状态
    reg [4:0] op_ui_state;



    // ========================================================================
    // 2. 实例化主状�?�机 (CircuitFSM)
    // ========================================================================
    // 这个模块负责处理按键消抖、数码管显示以及主状态的跳转
    wire [3:0] fsm_state;       // 当前主状�??
    wire [2:0] operation_type;  // 当前选择的运算类�??
    CircuitFSM fsm_inst (
        .clk(clk), 
        .rst(rst), 
        .force_error(force_error_reg),     //针对top模块的错误检测（FSM中的错误检测已实现）
        .func_sw(func_sw),      // 连接拨码�??�??
        .confirm_btn(confirm_btn), // 连接确认按钮
        .op_sw(op_sw),     // 连接运算拨码
        .operand_check_done(operand_check_done),
        .operand_check_pass(operand_check_pass),
        .operand_cd_cfg(cd_sw), // 连接倒计时拨码
        .operand_error_trigger(operand_error_trigger), // 连接运算数错误触发信号
        .error_led(error_led),  // 输出错误 LED
        .seg_data0(seg_data0),    // 输出数码管段�??
        .seg_data1(seg_data1),
        .seg_cs(seg_cs),        // 输出数码管片�??
        .state_out(fsm_state),  // 输出当前状�?�供 top_controller 使用
        .operation_type_out(operation_type), // 输出运算类型
        .reset_select_inputs(reset_select_inputs),
        .conv_cycle_value(conv_total_cycle_latch),
        .conv_finished(conv_finished)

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
    wire tx_fifo_full;
    // 实例化发�??? FIFO (缓冲我们要发的数�???)
    sync_fifo #(.BUF_SIZE(2048), .CNT_WIDTH(12), .BUF_WIDTH(8)) tx_fifo (
        .i_clk(clk), 
        .i_rst(rst_n), 
        .i_w_en(tx_fifo_wr_en), // 写端口由我们的状态机控制
        // 读端口由 UART 状�?�控制：UART 空闲�?? FIFO 有数据时自动�??
        .i_r_en(read_tx_fifo), 
        .i_data(tx_fifo_wr_data), 
        .o_data(tx_fifo_rd_data), 
        .o_buf_empty(tx_fifo_empty), 
        .o_buf_full(tx_fifo_full) // 暂时不处理满标志，假设发送�?�度够快或数据量不大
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
    
    reg [31:0] conv_total_cycle_cnt;   // 运行中计数
    reg [31:0] conv_total_cycle_latch; // 最终锁存，用于数码管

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
    // 卷积使用的固定输入图像 ROM
    // ========================================================================
    input_image_rom conv_image_rom (
        .clk(clk),
        .x(conv_img_x),
        .y(conv_img_y),
        .data_out(conv_img_data)
    );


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

    reg [2:0] search_height, search_width;
    wire [3:0] search_result;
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
        .active_slot_num(matrix_num_reg), .search_height(search_height), .search_width(search_width),
        .search_result(search_result)
    );


    // ========================================================================
    // 8. 子状态机变量定义
    // ========================================================================
    reg [3:0] input_step; // 输入阶段的步骤计数器
    reg [3:0] show_step;  // 显示阶段的步骤计数器
    reg [4:0] gen_step;   // 生成阶段的步骤计数器
    reg [7:0] calc_step; // 得大一点

    reg [3:0] rand_num_sel;; // 随机数选择器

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
    reg [7:0] add_result;        // 加法结果缓存，避免直接依赖写口

    // =========================
    // 矩阵乘法相关变量声明
    // =========================
    reg [2:0] mm_id1, mm_id2;           // 两个输入矩阵ID
    reg [2:0] mm_id1_height, mm_id1_width;
    reg [2:0] mm_id2_height, mm_id2_width;
    reg [2:0] mm_row, mm_col, mm_k;     // 结果矩阵行、列、累加下标
    reg [15:0] mm_acc;                  // 累加器，宽度可根据需求调整
    reg [7:0] mm_a, mm_b;               // 暂存A、B元素
    reg [15:0] mm_result;               // 矩阵乘法单元结果缓存
    reg [9:0] mm_result_tmp;            // 打印用临时余数

    // =========================
    // 标量乘法相关变量声明
    // =========================
    reg [7:0] scalar_val;
    reg [2:0] scalar_matrix_id;
    reg [2:0] scalar_matrix_h;
    reg [2:0] scalar_matrix_w;
    reg [2:0] scalar_row, scalar_col;
    reg [7:0] scalar_result;            // 标量乘法结果缓存
    reg [7:0] scalar_result_tmp;        // 打印用临时余数

    // =========================
    // 转置相关变量声明
    // =========================
    reg [2:0] trans_matrix_id;
    reg [2:0] trans_matrix_h;
    reg [2:0] trans_matrix_w;
    reg [2:0] trans_row, trans_col;
    reg [7:0] trans_value;              // 转置读出的数
    reg [7:0] trans_value_tmp;          // 打印用临时余数

    // 卷积
    reg[3:0] conv_step_outer;
    reg[3:0] conv_step_inner;
    reg[3:0] trans_step;
    reg [3:0] conv_out_row, conv_out_col; // 输出位置 (0~7, 0~9)
    reg [1:0] conv_kr, conv_kc;           // 卷积核行、列 (0~2)
    reg [15:0] conv_acc;                  // 卷积累加器
    reg [9:0]  conv_result_tmp;           // 打印用临时余数
    reg [3:0]  conv_img_x, conv_img_y;    // ROM 地址
    reg [3:0]  conv_img_data_d;           // ROM 数据打一拍，保证对齐
    reg [7:0]  conv_kernel_d;             // 卷积核元素打一拍
    wire [3:0] conv_img_data;             // ROM 输出

    localparam CONV_OUT_H = 4'd8;         // 10-3+1 = 8 行
    localparam CONV_OUT_W = 5'd10;        // 12-3+1 = 10 列

    // --- Added for Selection Flow & Timer ---
    reg [3:0] dim_input_step;
    reg [7:0] match_list_step; // [修复] 增加位宽至 5 位，防止步骤 16+ 溢出回 0
    reg [1:0] check_id_iter;
    reg [2:0] print_r, print_c;
    reg [1:0] selected_matrix_id1, selected_matrix_id2;
    reg [2:0] matrix1_h, matrix1_w, matrix2_h, matrix2_w;
    reg [3:0] confirm_step;
    
    // Timer Signals
    reg timer_en;
    reg timer_load;
    wire [3:0] time_left;
    wire is_timeout;
    reg [3:0] config_countdown_time;

    // --- Added for OP_SHOW_ALL_INFO ---
    reg [4:0] info_step;
    reg [2:0] info_h, info_w;
    reg [7:0] total_matrices;
    wire [2:0] dim_count_wire;
    // 计算当前规格下的矩阵数量 (统计 search_result 中 1 的个数)
    assign dim_count_wire = search_result[0] + search_result[1] + search_result[2] + search_result[3];
    // ----------------------------------
    //========================
    //“输入非法时重新输入”功能
    //========================
    reg [3:0] compute_state;
    reg conv_finished;


    // ========================================================================
    // 9. 主?辑 (Main Always Block)
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // --- 复位逻辑：所有寄存器清零 ---
            read_fifo <= 0;
            tx_fifo_wr_en <= 0;
            manager_wr_en <= 0;
            manager_rd_en <= 0;
            manager_wr_matrix_done <= 0;

            force_error_reg <= 0;
            illegal_input_seen <= 0;
            operand_error_trigger <= 0;
            operand_check_pass <= 0;
            operand_check_done <= 0;
            
            input_step <= 0;
            show_step <= 0;
            gen_step <= 0;
            calc_step <= 0;
            gen_num <= 0;

            add_result <= 0;
            mm_result <= 0;
            mm_result_tmp <= 0;
            scalar_result <= 0;
            scalar_result_tmp <= 0;
            trans_value <= 0;
            trans_value_tmp <= 0;
            conv_out_row <= 0;
            conv_out_col <= 0;
            conv_kr <= 0;
            conv_kc <= 0;
            conv_acc <= 0;
            conv_result_tmp <= 0;
            conv_img_x <= 0;
            conv_img_y <= 0;
            conv_img_data_d <= 0;
            conv_kernel_d <= 0;

            op_ui_state <= 0;
            
            rx_matrix_h <= 0; rx_matrix_w <= 0;
            rx_row_count <= 0; rx_col_count <= 0;
            gen_num_count <= 0;
            
            show_matrix_h <= 0; show_matrix_w <= 0;
            show_matrix_id <= 0;
            show_row_count <= 0; show_col_count <= 0;
            
            info_step <= 0; // Reset info_step
            
            // Reset new registers
            dim_input_step <= 0;
            match_list_step <= 0;
            confirm_step <= 0;
            config_countdown_time <= 4'd10; // Default 10s
            timer_en <= 0;
            timer_load <= 0;

            illegal_input_seen <= 1'b0;
            conv_finished <= 1'b0;
        end else begin

            if (rx_done) begin
                if (!is_digit) begin
                    // 收到一个非法字符，非0~9
                    illegal_input_seen <= 1'b1;
                end else begin
                    // 收到一个合法数字，可以认为“错误被纠正”
                    illegal_input_seen <= 1'b0;
                end
            end
                // --- 默认逻辑：脉冲信号自动归�?? ---
                // 这些信号只需要维持一个周期高电平，所以默认设�?? 0
                // 如果状�?�机里置 1 了，会在当前周期有效，下个周期自动变�?? 0
            read_fifo <= 0;
            tx_fifo_wr_en <= 0;
            manager_wr_en <= 0;
            manager_rd_en <= 0;
            manager_wr_matrix_done <= 0;
            force_error_reg <= 0;
            operand_error_trigger <= 0;
            operand_check_done <= 0;
            operand_check_pass <= 0;
            //在倒计时结束前复位输入选择
            if(reset_select_inputs)begin
                op_ui_state <= OP_SHOW_ALL_INFO;
                info_step <=0;
                dim_input_step <=0;
                match_list_step <=0;
                confirm_step <=0;
                
                matrix1_h <=0;
                matrix1_w <=0;
                matrix2_h <=0;
                matrix2_w <=0;
                selected_matrix_id1 <=0;
                selected_matrix_id2 <=0;

                calc_step <=0;
                add_row_count <=0;
                add_col_count <=0;
                add_result <=0;
                mm_row <=0;
                mm_col <=0;
                mm_k <=0;
                mm_acc <=0;
                mm_result <=0;
                mm_result_tmp <=0;
                scalar_row <=0;
                scalar_col <=0;
                scalar_result <=0;
                scalar_result_tmp <=0;
                trans_row <=0;
                trans_col <=0;
                trans_value <=0;
                trans_value_tmp <=0;
                conv_out_row <=0;
                conv_out_col <=0;
                conv_kr <=0;
                conv_kc <=0;
                conv_acc <=0;
                conv_result_tmp <=0;
                conv_kernel_d <=0;
                conv_img_data_d <=0;
            end


           

            // 根据主状态机 (fsm_state) 进行分支
            case (fsm_state)
                // 如果在菜单或空闲，重置子状�?�机步骤
                IDLE, MENU: begin
                    input_step <= 0;
                    show_step <= 0;

                    // [新增] 重置 OP_SELECT 子状态机的变量
                    op_ui_state <= OP_SHOW_ALL_INFO; 
                    info_step <= 0;
                    dim_input_step <= 0;
                    match_list_step <= 0;
                    confirm_step <= 0;
                    calc_step <= 0;
                end

                MATRIX_INPUT: begin
                    if(illegal_input_seen)begin
                        force_error_reg <=1'b1;
                        input_step <=0;
                end else begin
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
                            if(fifo_out_data[2:0]==0||fifo_out_data[2:0]>3'd5)begin
                                force_error_reg <= 1'b1; // 高度非法，进入ERROR_STATE
                                input_step <= 0; // 回到初始步，等待下一次输入
                            end else begin
                            input_step <= 3;
                            end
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

                            if(fifo_out_data[2:0]==3'd0||fifo_out_data[2:0]>3'd5)begin
                                force_error_reg <= 1'b1; // 宽度非法，进入ERROR_STATE
                                input_step <= 0; // 回到初始步，等待下一次输入
                            end else begin
                            input_step <= 7;   // 这样可以吗！！！！！�??
                            end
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
            end

                MATRIX_GEN: begin
                    case (gen_step)
                        // --- 获取高度 ---
                        0: begin 
                            manager_wr_en <= 0; // 确保写使能初始为0
                            gen_num <= 0;
                            gen_num_count <= 0;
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
                            gen_step <= 8;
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
                // MATRIX SHOW 逻辑 (已修?? FIFO 读取延迟问题)
                // ============================================================
                MATRIX_SHOW: begin
                    // 状�?�机重新设计：偶数步发起读请求，奇数步锁存数�???
                    if(illegal_input_seen)begin
                        force_error_reg <=1'b1;
                        show_step <=0;
                    end else begin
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
                            if(fifo_out_data[2:0]==0||fifo_out_data[2:0]>3'd5)begin
                                force_error_reg <= 1'b1; // 高度非法，进入ERROR_STATE
                                show_step <= 0; // 回到初始步，等待下一次输入
                            end else begin
                            show_step <= 3;
                            end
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
                            read_fifo <= 0;

                            if(fifo_out_data[2:0]==0||fifo_out_data[2:0]>3'd5)begin
                                force_error_reg <= 1'b1; // 宽度非法，进入ERROR_STATE
                                show_step <= 0; // 回到初始步，等待下一次输入
                            end else begin
                            show_step <= 6;      // 跳转到发送换行符
                            end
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
                end
                OP_SELECT: begin // 在op select阶段下，再次对operation type开启操作
                    case(op_ui_state)
                        OP_SHOW_ALL_INFO: begin
                            case(info_step)
                                0: begin // Init
                                    info_h <= 1;
                                    info_w <= 1;
                                    total_matrices <= 0;
                                    info_step <= 1;
                                end
                                1: begin // Set search params
                                    search_height <= info_h;
                                    search_width <= info_w;
                                    info_step <= 2;
                                end
                                2: begin // Accumulate total
                                    total_matrices <= total_matrices + dim_count_wire;
                                    if (info_w == 5) begin
                                        info_w <= 1;
                                        if (info_h == 5) begin
                                            info_step <= 3; 
                                        end else begin
                                            info_h <= info_h + 1;
                                            info_step <= 1;
                                        end
                                    end else begin
                                        info_w <= info_w + 1;
                                        info_step <= 1;
                                    end
                                end
                                3: begin // Print Total Count
                                    tx_fifo_wr_en <= 1;
                                    if (total_matrices >= 10) begin
                                        tx_fifo_wr_data <= (total_matrices / 10) + 8'h30;
                                        info_step <= 20;
                                    end else begin
                                        tx_fifo_wr_data <= total_matrices + 8'h30;
                                        info_step <= 4;
                                    end
                                end
                                20: begin
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= (total_matrices % 10) + 8'h30;
                                    info_step <= 4;
                                end
                                4: begin // Print Newline
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h0A;
                                    info_h <= 1;
                                    info_w <= 1;
                                    info_step <= 5;
                                end
                                5: begin // Set search params for details
                                    search_height <= info_h;
                                    search_width <= info_w;
                                    info_step <= 6;
                                end
                                6: begin // Check and Print
                                    if (dim_count_wire > 0) begin
                                        // Print m
                                        tx_fifo_wr_en <= 1;
                                        tx_fifo_wr_data <= info_h + 8'h30;
                                        info_step <= 7;
                                    end else begin
                                        info_step <= 12; // Skip
                                    end
                                end
                                7: begin // *
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h2A; 
                                    info_step <= 8;
                                end
                                8: begin // n
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= info_w + 8'h30;
                                    info_step <= 9;
                                end
                                9: begin // *
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h2A;
                                    info_step <= 10;
                                end
                                10: begin // x
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= dim_count_wire + 8'h30;
                                    info_step <= 11;
                                end
                                11: begin // Space
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h20;
                                    info_step <= 12;
                                end
                                12: begin // Loop control
                                    tx_fifo_wr_en <= 0;
                                    if (info_w == 5) begin
                                        info_w <= 1;
                                        if (info_h == 5) begin
                                            info_step <= 13;
                                        end else begin
                                            info_h <= info_h + 1;
                                            info_step <= 5;
                                        end
                                    end else begin
                                        info_w <= info_w + 1;
                                        info_step <= 5;
                                    end
                                end
                                13: begin // Finish
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h0A; // Final newline
                                    matrix1_h <= 0;
                                    matrix1_w <= 0;
                                    matrix2_h <= 0;
                                    matrix2_w <= 0;
                                    selected_matrix_id1 <= 0;
                                    selected_matrix_id2 <= 0;
                                    calc_step <= 0;
                                    add_row_count <= 0;
                                    add_col_count <= 0;
                                    mm_row <= 0;
                                    mm_col <= 0;
                                    mm_k <= 0;
                                    mm_acc <= 0;
                                    op_ui_state <= OP_WAIT_DIM_INPUT; // Changed from OP_READY_TO_CALC
                                    dim_input_step <= 0;
                                end
                            endcase
                        end

                        // --- 1. Input Dimensions for Matrix 1 ---
                        OP_WAIT_DIM_INPUT: begin
                            case(dim_input_step)
                                0: begin // Print 'M'
                                    tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4D; // 'M'
                                    dim_input_step <= 10;
                                end
                                10: begin // Print '>'
                                    tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; // '>'
                                    dim_input_step <= 11; // [修复] 跳转到新的等待步骤 11，而不是回 0
                                end
                                11: begin // [修复] 原来的步骤 0 改为 11 (Request height / Wait for input)
                                    tx_fifo_wr_en <= 0;
                                    if (rand_sel_on) begin
                                        // 如果随机选择开启，直接使用随机数，卷积强制 3x3
                                        matrix1_h <= (operation_type == OP_CONV) ? 3'd3 : ((lfsr_data_out[2:0] % 5) + 1);
                                        matrix1_w <= (operation_type == OP_CONV) ? 3'd3 : (((lfsr_data_out[5:3] % 5) + 1));
                                        // 二元运算时同时生成第二个矩阵尺寸
                                        // [修复] 使用表达式直接赋值，避免非阻塞赋值导致的旧值引用问题
                                        if (operation_type == OP_ADD) begin
                                            matrix2_h <= (operation_type == OP_CONV) ? 3'd3 : ((lfsr_data_out[2:0] % 5) + 1);
                                            matrix2_w <= (operation_type == OP_CONV) ? 3'd3 : (((lfsr_data_out[5:3] % 5) + 1));
                                        end else if (operation_type == OP_MATRIX_MUL) begin
                                            matrix2_h <= (operation_type == OP_CONV) ? 3'd3 : (((lfsr_data_out[5:3] % 5) + 1)); // matrix1_w
                                            matrix2_w <= ((lfsr_data_out[7:5] % 5) + 1);
                                        end
                                        // 直接进入匹配列表（随机模式会在列表里自动选 ID）
                                        dim_input_step <= 0;
                                        op_ui_state <= OP_SHOW_MATCH_LIST;
                                        match_list_step <= 0;
                                    end else
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        dim_input_step <= 1;
                                    end
                                end
                                1: begin read_fifo <= 0; dim_input_step <= 2; end
                                2: begin 
                                    matrix1_h <= fifo_out_data[2:0]; 
                                    if(fifo_out_data[2:0]==0||fifo_out_data[2:0]>3'd5)begin
                                        operand_error_trigger <= 1'b1; // 高度非法，触发操作数错误
                                        operand_check_done <= 1'b1;
                                        operand_check_pass <= 1'b0;
                                        op_ui_state <= OP_SHOW_ALL_INFO; // 返回信息显示状态
                                        dim_input_step <=0;
                                        matrix1_h <=0;
                                    end else begin
                                    dim_input_step <= 3; 
                                    end
                                end
                                3: begin // Print 'N'
                                    tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4E; // 'N'
                                    dim_input_step <= 13;
                                end
                                13: begin // Print '>'
                                    tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; // '>'
                                    dim_input_step <= 4;
                                end
                                4: begin // Request width
                                    tx_fifo_wr_en <= 0;
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        dim_input_step <= 5;
                                    end
                                end
                                5: begin read_fifo <= 0; dim_input_step <= 6; end
                                6: begin 
                                    matrix1_w <= fifo_out_data[2:0]; 
                                    dim_input_step <= 0;
                                    op_ui_state <= OP_SHOW_MATCH_LIST;
                                    match_list_step <= 0;
                                end
                            endcase
                        end

                        // --- 2. Show List & Select Matrix 1 ---
                        OP_SHOW_MATCH_LIST: begin
                            begin
                                case (match_list_step)
                                    0: begin
                                        search_height <= matrix1_h;
                                        search_width  <= matrix1_w;
                                        check_id_iter <= 0;
                                        match_list_step <= 1;
                                    end
                                    1: begin // Check if ID exists
                                        if (search_result[check_id_iter] == 1'b1) begin
                                            tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h49; // 'I'
                                            match_list_step <= 2;
                                        end else begin
                                            match_list_step <= 10; // Next ID
                                        end
                                    end
                                    2: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h44; match_list_step <= 3; end // 'D'
                                    3: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20; match_list_step <= 4; end // ' '
                                    4: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= check_id_iter + 8'h30; match_list_step <= 5; end
                                    5: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3A; match_list_step <= 6; end // ':'
                                    6: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; match_list_step <= 7; end // '\n'
                                    7: begin print_r <= 0; print_c <= 0; match_list_step <= 8; end
                                    8: begin // Read Memory
                                        manager_rd_en <= 1;
                                        manager_rd_id <= check_id_iter;
                                        manager_rd_h  <= search_height;
                                        manager_rd_w  <= search_width;
                                        manager_rd_row <= print_r;
                                        manager_rd_col <= print_c;
                                        match_list_step <= 12;
                                    end
                                    12: begin manager_rd_en <= 0; match_list_step <= 9; end
                                    9: begin // Print Data
                                        tx_fifo_wr_en <= 1;
                                        if (manager_rd_data < 10) tx_fifo_wr_data <= manager_rd_data + 8'h30;
                                        else tx_fifo_wr_data <= 8'h41 + (manager_rd_data - 10);
                                        match_list_step <= 13;
                                    end
                                    13: begin // Loop
                                        tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20;
                                        if (print_c == search_width - 1) begin
                                            tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A;
                                            print_c <= 0;
                                            if (print_r == search_height - 1) match_list_step <= 10;
                                            else begin print_r <= print_r + 1; match_list_step <= 8; end
                                        end else begin
                                            print_c <= print_c + 1; match_list_step <= 8;
                                        end
                                    end
                                    10: begin // Next ID
                                        tx_fifo_wr_en <= 0;
                                        if (check_id_iter == 3) match_list_step <= 15;
                                        else begin check_id_iter <= check_id_iter + 1; match_list_step <= 1; end
                                    end
                                    15: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h53; match_list_step <= 16; end // S
                                    16: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h45; match_list_step <= 17; end // E
                                    17: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4C; match_list_step <= 18; end // L
                                    18: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; match_list_step <= 19; end // >
                                    19: begin
                                        tx_fifo_wr_en <= 0;
                                        if (!fifo_empty) begin read_fifo <= 1; match_list_step <= 20; end
                                    end
                                    20: begin read_fifo <= 0; match_list_step <= 21; end
                                    21: begin
                                        if (fifo_out_data <= 3 && search_result[fifo_out_data[1:0]] == 1'b1) begin
                                            selected_matrix_id1 <= fifo_out_data[1:0];
                                            
                                            // [修改] 使用新的组合逻辑信号 is_binary_op 来决定流程
                                            // 如果是双操作数运算 (Add/Mul)，去输入第二个矩阵尺寸
                                            // 否则 (Transpose/Scalar)，直接去确认
                                            if (is_binary_op) begin
                                                op_ui_state <= OP_WAIT_DIM_INPUT2;
                                                dim_input_step <= 0;
                                            end else begin
                                                op_ui_state <= OP_CONFIRMATION;
                                                confirm_step <= 0;
                                            end
                                            // match_list_step <= 0; // [修复] 移除此行，防止状态切换未生效时导致列表重印循环
                                        end else begin
                                            force_error_reg <= 1'b1; // 选择了不存在的矩阵 ID，进入 ERROR_STATE
                                        end
                                    end
                                endcase
                            end
                        end

                        // --- 3. Input Dimensions for Matrix 2 (Binary Ops) ---
                        OP_WAIT_DIM_INPUT2: begin
                            if (rand_sel_on) begin
                                // 已在随机模式下生成过 matrix2 尺寸，直接去列表 2
                                op_ui_state <= OP_SHOW_MATCH_LIST2;
                                match_list_step <= 0;
                                dim_input_step <= 0;
                            end else begin
                                case(dim_input_step)
                                    0: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4D; dim_input_step <= 10; end // M
                                    10: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; dim_input_step <= 1; end // >
                                    1: begin tx_fifo_wr_en <= 0; if (!fifo_empty) begin read_fifo <= 1; dim_input_step <= 2; end end
                                    2: begin read_fifo <= 0; dim_input_step <= 3; end
                                    3: begin matrix2_h <= fifo_out_data[2:0]; 
                                    if(fifo_out_data[2:0]==0||fifo_out_data[2:0]>3'd5)begin
                                        operand_error_trigger <= 1'b1; // 高度非法，触发操作数错误
                                        operand_check_done <= 1'b1;
                                        operand_check_pass <= 1'b0;
                                        op_ui_state <= OP_SHOW_ALL_INFO;//重置状态 
                                        dim_input_step <=0;
                                        matrix2_h <=0;
                                    end else begin
                                    dim_input_step <= 4; 
                                    end
                                    end
                                    4: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4E; dim_input_step <= 14; end // N
                                    14: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; dim_input_step <= 5; end // >
                                    5: begin tx_fifo_wr_en <= 0; if (!fifo_empty) begin read_fifo <= 1; dim_input_step <= 6; end end
                                    6: begin read_fifo <= 0; dim_input_step <= 7; end
                                    7: begin 
                                        matrix2_w <= fifo_out_data[2:0]; 
                                        dim_input_step <= 0;
                                        op_ui_state <= OP_SHOW_MATCH_LIST2;
                                        match_list_step <= 0;
                                    end
                                endcase
                            end
                        end

                        // --- 4. Show List & Select Matrix 2 ---
                        OP_SHOW_MATCH_LIST2: begin
                            begin
                                // Reuse logic structure, just different storage
                                case (match_list_step)
                                    0: begin
                                        search_height <= matrix2_h;
                                        search_width  <= matrix2_w;
                                        check_id_iter <= 0;
                                        match_list_step <= 1;
                                    end
                                    1: begin if (search_result[check_id_iter] == 1'b1) begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h49; match_list_step <= 2; end else match_list_step <= 10; end
                                    2: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h44; match_list_step <= 3; end
                                    3: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20; match_list_step <= 4; end
                                    4: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= check_id_iter + 8'h30; match_list_step <= 5; end
                                    5: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3A; match_list_step <= 6; end
                                    6: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; match_list_step <= 7; end
                                    7: begin print_r <= 0; print_c <= 0; match_list_step <= 8; end
                                    8: begin manager_rd_en <= 1; manager_rd_id <= check_id_iter; manager_rd_h <= search_height; manager_rd_w <= search_width; manager_rd_row <= print_r; manager_rd_col <= print_c; match_list_step <= 12; end
                                    12: begin manager_rd_en <= 0; match_list_step <= 9; end
                                    9: begin tx_fifo_wr_en <= 1; if (manager_rd_data < 10) tx_fifo_wr_data <= manager_rd_data + 8'h30; else tx_fifo_wr_data <= 8'h41 + (manager_rd_data - 10); match_list_step <= 13; end
                                    13: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20; if (print_c == search_width - 1) begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; print_c <= 0; if (print_r == search_height - 1) match_list_step <= 10; else begin print_r <= print_r + 1; match_list_step <= 8; end end else begin print_c <= print_c + 1; match_list_step <= 8; end end
                                    10: begin tx_fifo_wr_en <= 0; if (check_id_iter == 3) match_list_step <= 15; else begin check_id_iter <= check_id_iter + 1; match_list_step <= 1; end end
                                    15: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h53; match_list_step <= 16; end
                                    16: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h45; match_list_step <= 17; end
                                    17: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4C; match_list_step <= 18; end
                                    18: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; match_list_step <= 19; end
                                    19: begin tx_fifo_wr_en <= 0; if (!fifo_empty) begin read_fifo <= 1; match_list_step <= 20; end end
                                    20: begin read_fifo <= 0; match_list_step <= 21; end
                                    21: begin
                                        if (fifo_out_data <= 3 && search_result[fifo_out_data[1:0]] == 1'b1) begin
                                            selected_matrix_id2 <= fifo_out_data[1:0];
                                            op_ui_state <= OP_CONFIRMATION;
                                            confirm_step <= 0;
                                            // match_list_step <= 0; // [修复] 移除此行
                                        end else begin
                                            force_error_reg <= 1'b1; // 选择了不存在的矩阵 ID，进入 ERROR_STATE
                                        end
                                    end
                                endcase
                            end
                        end

                        // --- 5. Confirmation ---
                        OP_CONFIRMATION: begin // Replaced OP_VALIDATE with Confirmation first
                            if (confirm_step == 0) begin
                                // timer_load <= 1; timer_en <= 0; // [Timer Removed]
                                confirm_step <= 1;
                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3F; // '?'
                            end else begin
                                // timer_load <= 0; timer_en <= 1; // [Timer Removed]
                                // if (is_timeout) begin // [Timer Removed]
                                //     op_ui_state <= OP_SHOW_ALL_INFO; // Timeout reset
                                //     timer_en <= 0;
                                // end else 
                                if (step_btn) begin // [修改] 使用 step_btn 替代 confirm_btn
                                    op_ui_state <= OP_VALIDATE;
                                    // timer_en <= 0; // [Timer Removed]
                                end
                            end
                        end

                        // --- 6. Validate ---
                        OP_VALIDATE: begin
                            if(operation_type==OP_MATRIX_MUL)begin
                                if(matrix1_w!=matrix2_h)begin
                                    operand_check_done<=1'b1;
                                    operand_check_pass<=1'b0;
                                    mm_row<=0; mm_col<=0; mm_k<=0; mm_acc<=0;
                                    operand_error_trigger<=1'b1;
                                    op_ui_state<=OP_SHOW_ALL_INFO;
                                    info_step<=0;
                                    dim_input_step<=0;
                                    match_list_step<=0;
                                    confirm_step<=0;
                                    matrix1_h<=0;matrix1_w<=0;
                                    matrix2_h<=0;matrix2_w<=0;
                                    selected_matrix_id1<=0;
                                    selected_matrix_id2<=0;
                                   end else begin
                                    operand_check_done<=1'b1;
                                    operand_check_pass<=1'b1;
                                     add_row_count<=0;
                                     add_col_count<=0;
                                    calc_step<=0;
                                    op_ui_state<=OP_READY_TO_CALC;
                                   end
                            end
                            else if(operation_type==OP_ADD)begin
                                if(matrix1_h!=matrix2_h||matrix1_w!=matrix2_w)begin
                                    operand_check_done<=1'b1;
                                    operand_check_pass<=1'b0;
                                    operand_error_trigger<=1'b1;
                                    op_ui_state<=OP_SHOW_ALL_INFO;
                                    info_step<=0;
                                    dim_input_step<=0;
                                    match_list_step<=0;
                                    confirm_step<=0;

                                    matrix1_h<=0;matrix1_w<=0;
                                    matrix2_h<=0;matrix2_w<=0;
                                    selected_matrix_id1<=0;
                                    selected_matrix_id2<=0;
                                   end else begin
                                    operand_check_done<=1'b1;
                                    operand_check_pass<=1'b1;
                                     add_row_count<=0;
                                     add_col_count<=0;
                                    calc_step<=0;
                                    op_ui_state<=OP_READY_TO_CALC;
                                   end
                            end
                            else if(operation_type==OP_CONV)begin
                                // 卷积仅接受单个 3x3 卷积核
                                if(matrix1_h!=3 || matrix1_w!=3)begin
                                    operand_check_done<=1'b1;
                                    operand_check_pass<=1'b0;
                                    operand_error_trigger<=1'b1;
                                    op_ui_state<=OP_SHOW_ALL_INFO;
                                    info_step<=0;
                                    dim_input_step<=0;
                                    match_list_step<=0;
                                    confirm_step<=0;
                                    matrix1_h<=0;matrix1_w<=0;
                                    selected_matrix_id1<=0;
                                end else begin
                                    operand_check_done<=1'b1;
                                    operand_check_pass<=1'b1;
                                    conv_out_row<=0;
                                    conv_out_col<=0;
                                    conv_kr<=0;
                                    conv_kc<=0;
                                    conv_acc<=0;
                                    calc_step<=0;
                                    op_ui_state<=OP_READY_TO_CALC;
                                end
                            end
                            else begin
                                operand_check_done <= 1'b1;
                                operand_check_pass <= 1'b1;
                                scalar_row <= 0; scalar_col <= 0;
                                trans_row <= 0; trans_col <= 0;
                                mm_row <= 0; mm_col <= 0; mm_k <= 0; mm_acc <= 0;
                                add_row_count <= 0; add_col_count <= 0;
                                calc_step <= 0;
                                op_ui_state <= OP_READY_TO_CALC;
                            end
                        end

                        OP_READY_TO_CALC: begin
                            case(operation_type) // This starts the calculation procedure, some prior steps are needed.
                                OP_ADD: begin
                                    case(calc_step)
                                        // Simplified OP_ADD using pre-selected IDs
                                        0: begin // Read first operand
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id1;
                                            manager_rd_h <= matrix1_h;
                                            manager_rd_w <= matrix1_w;
                                            manager_rd_row <= add_row_count;
                                            manager_rd_col <= add_col_count;
                                            calc_step <= 1;
                                        end
                                        1: begin manager_rd_en <= 0; calc_step <= 2; end
                                        2: begin 
                                            add_operand_a <= manager_rd_data;
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id2;
                                            manager_rd_h <= matrix1_h; // Add requires same dims
                                            manager_rd_w <= matrix1_w;
                                            manager_rd_row <= add_row_count;
                                            manager_rd_col <= add_col_count;
                                            calc_step <= 3;
                                        end
                                        3: begin manager_rd_en <= 0; calc_step <= 4; end
                                        4: begin 
                                            add_operand_b <= manager_rd_data;
                                            add_result <= add_operand_a + manager_rd_data;
                                            calc_step <= 10; // 跳转到打印步骤
                                        end
                                        10: begin // [新增] 打印结果
                                            tx_fifo_wr_en <= 1;
                                            // 大于10时分两位打印
                                            if (add_result >= 10) begin
                                                tx_fifo_wr_data <= (add_result / 10) + 8'h30;
                                                calc_step <= 30;
                                            end else begin
                                                tx_fifo_wr_data <= add_result + 8'h30;
                                                calc_step <= 11;
                                            end
                                        end
                                        30: begin // [新增] 打印第二位
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= (add_result % 10) + 8'h30;
                                            calc_step <= 11;
                                        end
                                        11: begin // [新增] 打印空格
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= 8'h20;
                                            calc_step <= 5;
                                        end
                                        5: begin 
                                            tx_fifo_wr_en <= 0;
                                            if (add_col_count == matrix1_w - 1) begin
                                                // [新增] 换行打印
                                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A;
                                                
                                                add_col_count <= 0;
                                                if (add_row_count == matrix1_h - 1) begin
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO; // Done
                                                end else begin
                                                    add_row_count <= add_row_count + 1;
                                                    calc_step <= 0;
                                                end
                                            end else begin
                                                add_col_count <= add_col_count + 1;
                                                calc_step <= 0;
                                            end
                                        end
                                    endcase
                                end
                                OP_MATRIX_MUL: begin 
                                    // Simplified OP_MATRIX_MUL using pre-selected IDs
                                    case(calc_step)
                                        0: begin // Init
                                            mm_row <= 0; mm_col <= 0; mm_k <= 0; mm_acc <= 0;
                                            calc_step <= 20;
                                        end
                                        20: begin // Read A
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id1;
                                            manager_rd_h <= matrix1_h;
                                            manager_rd_w <= matrix1_w;
                                            manager_rd_row <= mm_row;
                                            manager_rd_col <= mm_k;
                                            calc_step <= 21;
                                        end
                                        21: begin manager_rd_en <= 0; calc_step <= 22; end
                                        22: begin 
                                            mm_a <= manager_rd_data;
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id2;
                                            manager_rd_h <= matrix2_h;
                                            manager_rd_w <= matrix2_w;
                                            manager_rd_row <= mm_k;
                                            manager_rd_col <= mm_col;
                                            calc_step <= 23;
                                        end
                                        23: begin manager_rd_en <= 0; calc_step <= 24; end
                                        24: begin // 使用当前乘积直接决定是否打印，避免漏乘最后一项
                                            mm_b <= manager_rd_data;
                                            if (mm_k == matrix1_w - 1) begin
                                                mm_result <= mm_acc + mm_a * manager_rd_data; // 包含最后一乘
                                                calc_step <= 27; // 跳转到打印
                                                mm_acc <= 0; // 提前清零，为下一元素准备
                                            end else begin
                                                mm_acc <= mm_acc + mm_a * manager_rd_data;
                                                mm_k <= mm_k + 1;
                                                calc_step <= 20;
                                            end
                                        end
                                        27: begin // 打印结果（支持三位数）
                                            tx_fifo_wr_en <= 1;
                                            if (mm_result >= 100) begin
                                                tx_fifo_wr_data <= (mm_result / 100) + 8'h30;
                                                mm_result_tmp <= mm_result % 100;
                                                calc_step <= 36;
                                            end else if (mm_result >= 10) begin
                                                tx_fifo_wr_data <= (mm_result / 10) + 8'h30;
                                                mm_result_tmp <= mm_result % 10;
                                                calc_step <= 37;
                                            end else begin
                                                tx_fifo_wr_data <= mm_result[7:0] + 8'h30;
                                                calc_step <= 28;
                                            end
                                        end
                                        36: begin // 第二位（百位后的十位）
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= (mm_result_tmp / 10) + 8'h30;
                                            mm_result_tmp <= mm_result_tmp % 10;
                                            calc_step <= 37;
                                        end
                                        37: begin // 最后一位
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= mm_result_tmp + 8'h30;
                                            calc_step <= 28;
                                        end
                                        28: begin // [新增] 打印空格
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= 8'h20;
                                            calc_step <= 26;
                                        end
                                        26: begin 
                                            tx_fifo_wr_en <= 0;
                                            mm_k <= 0;
                                            if (mm_col == matrix2_w - 1) begin
                                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; // [新增] 换行
                                                mm_col <= 0;
                                                if (mm_row == matrix1_h - 1) begin
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO;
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
                                OP_SCALAR_MUL: begin // [修改] 适配新的 UI 流程
                                    case(calc_step)
                                        // 0: 提示输入标量
                                        0: begin 
                                            tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h53; // 'S'
                                            calc_step <= 1;
                                        end
                                        1: begin 
                                            tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; // '>'
                                            calc_step <= 2;
                                        end
                                        2: begin // 等待输入
                                            tx_fifo_wr_en <= 0;
                                            if (!fifo_empty) begin
                                                read_fifo <= 1;
                                                calc_step <= 3;
                                            end
                                        end
                                        3: begin
                                            read_fifo <= 0;
                                            calc_step <= 4;
                                        end
                                        4: begin
                                            scalar_val <= fifo_out_data;
                                            // 使用之前选好的矩阵参数
                                            scalar_matrix_id <= selected_matrix_id1;
                                            scalar_matrix_h <= matrix1_h;
                                            scalar_matrix_w <= matrix1_w;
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
                                            scalar_result <= manager_rd_data * scalar_val; // 截断取低8位
                                            calc_step <= 16; // 跳转到打印
                                        end
                                        16: begin // [新增] 打印
                                            tx_fifo_wr_en <= 1;
                                            if (scalar_result >= 10) begin
                                                tx_fifo_wr_data <= (scalar_result / 10) + 8'h30;
                                                scalar_result_tmp <= scalar_result % 10;
                                                calc_step <= 18;
                                            end else begin
                                                tx_fifo_wr_data <= scalar_result + 8'h30;
                                                calc_step <= 17;
                                            end
                                        end
                                        18: begin // 打印个位
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= scalar_result_tmp + 8'h30;
                                            calc_step <= 17;
                                        end
                                        17: begin // [新增] 空格
                                            tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20;
                                            calc_step <= 15;
                                        end
                                        15: begin // 循环控制
                                            tx_fifo_wr_en <= 0;
                                            if (scalar_col == scalar_matrix_w - 1) begin
                                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; // [新增] 换行
                                                scalar_col <= 0;
                                                if (scalar_row == scalar_matrix_h - 1) begin
                                                    // 完成
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO;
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
                                        0: begin // Use selected ID
                                            trans_matrix_id <= selected_matrix_id1;
                                            trans_matrix_h <= matrix1_h; // Source H
                                            trans_matrix_w <= matrix1_w; // Source W
                                            trans_row <= 0; // Result Row (0 to W-1)
                                            trans_col <= 0; // Result Col (0 to H-1)
                                            calc_step <= 9;
                                        end
                                        9: begin // 读源矩阵 (c, r) -> (trans_col, trans_row)
                                            manager_rd_en <= 1;
                                            manager_rd_id <= trans_matrix_id;
                                            manager_rd_h <= trans_matrix_h;
                                            manager_rd_w <= trans_matrix_w;
                                            manager_rd_row <= trans_col; // Source Row = Result Col
                                            manager_rd_col <= trans_row; // Source Col = Result Row
                                            calc_step <= 10;
                                        end
                                        10: begin // 等待数据
                                            manager_rd_en <= 0;
                                            calc_step <= 11;
                                        end
                                        11: begin // 捕获数据
                                            trans_value <= manager_rd_data;
                                            calc_step <= 13;
                                        end
                                        13: begin // 打印（支持两位）
                                            tx_fifo_wr_en <= 1;
                                            if (trans_value >= 10) begin
                                                tx_fifo_wr_data <= (trans_value / 10) + 8'h30;
                                                trans_value_tmp <= trans_value % 10;
                                                calc_step <= 14;
                                            end else begin
                                                tx_fifo_wr_data <= trans_value + 8'h30;
                                                calc_step <= 16;
                                            end
                                        end
                                        14: begin // 打印个位
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= trans_value_tmp + 8'h30;
                                            calc_step <= 16;
                                        end
                                        16: begin // 打印空格
                                            tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20;
                                            calc_step <= 12;
                                        end
                                        12: begin // 循环控制 (遍历结果矩阵的维度)
                                            tx_fifo_wr_en <= 0;
                                            if (trans_col == trans_matrix_h - 1) begin // Inner loop: Result Col (0 to Source H - 1)
                                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; // 换行
                                                trans_col <= 0;
                                                if (trans_row == trans_matrix_w - 1) begin // Outer loop: Result Row (0 to Source W - 1)
                                                    // 完成
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO;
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
                                    case(calc_step)
                                        0: begin
                                            // 初始化输出坐标与累加器
                                            conv_out_row <= 0;
                                            conv_out_col <= 0;
                                            conv_kr <= 0;
                                            conv_kc <= 0;
                                            conv_acc <= 0;
                                            conv_kernel_d <= 0;
                                            conv_img_data_d <= 0;
                                            calc_step <= 40;
                                        end
                                        40: begin // 发起一次核与图像的读
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id1;
                                            manager_rd_h <= 3'd3;
                                            manager_rd_w <= 3'd3;
                                            manager_rd_row <= conv_kr;
                                            manager_rd_col <= conv_kc;

                                            conv_img_x <= conv_out_row + conv_kr; // 图像行
                                            conv_img_y <= conv_out_col + conv_kc; // 图像列
                                            calc_step <= 41;
                                        end
                                        41: begin // 保持读使能，给同步 RAM 一个完整周期
                                            manager_rd_en <= 1;
                                            calc_step <= 42;
                                        end
                                        42: begin // 关读使能，并打一拍对齐 ROM/RAM 数据
                                            manager_rd_en <= 0;
                                            conv_kernel_d <= manager_rd_data;
                                            conv_img_data_d <= conv_img_data;
                                            calc_step <= 43;
                                        end
                                        43: begin // 累加（使用对齐后的值）
                                            conv_acc <= conv_acc + conv_kernel_d * conv_img_data_d;
                                            if (conv_kc == 2) begin
                                                conv_kc <= 0;
                                                if (conv_kr == 2) begin
                                                    calc_step <= 70; // 一个输出像素完成
                                                end else begin
                                                    conv_kr <= conv_kr + 1;
                                                    calc_step <= 40;
                                                end
                                            end else begin
                                                conv_kc <= conv_kc + 1;
                                                calc_step <= 40;
                                            end
                                        end

                                        // 打印卷积结果（支持最多三位数）
                                        70: begin
                                            tx_fifo_wr_en <= 1;
                                            if (conv_acc >= 100) begin
                                                tx_fifo_wr_data <= (conv_acc / 100) + 8'h30;
                                                conv_result_tmp <= conv_acc % 100;
                                                calc_step <= 71;
                                            end else if (conv_acc >= 10) begin
                                                tx_fifo_wr_data <= (conv_acc / 10) + 8'h30;
                                                conv_result_tmp <= conv_acc % 10;
                                                calc_step <= 72;
                                            end else begin
                                                tx_fifo_wr_data <= conv_acc[7:0] + 8'h30;
                                                calc_step <= 74;
                                            end
                                        end
                                        71: begin // 百位之后的十位
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= (conv_result_tmp / 10) + 8'h30;
                                            conv_result_tmp <= conv_result_tmp % 10;
                                            calc_step <= 72;
                                        end
                                        72: begin // 个位
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= conv_result_tmp + 8'h30;
                                            calc_step <= 74;
                                        end
                                        74: begin // 空格
                                            tx_fifo_wr_en <= 1;
                                            tx_fifo_wr_data <= 8'h20;
                                            calc_step <= 75;
                                        end
                                        75: begin // 行列推进
                                            tx_fifo_wr_en <= 0;
                                            conv_acc <= 0;
                                            conv_kr <= 0;
                                            conv_kc <= 0;
                                            conv_kernel_d <= 0;
                                            conv_img_data_d <= 0;
                                            if (conv_out_col == CONV_OUT_W - 1) begin
                                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; // 换行
                                                conv_out_col <= 0;
                                                if (conv_out_row == CONV_OUT_H - 1) begin
                                                    conv_finished <= 1'b1;
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO;
                                                end else begin
                                                    conv_out_row <= conv_out_row + 1;
                                                    calc_step <= 40;
                                                end
                                            end else begin
                                                conv_out_col <= conv_out_col + 1;
                                                calc_step <= 40;
                                            end
                                        end
                                    endcase
                                end
                                default: begin
                                    // 啥事也别干
                                end
                            endcase
                        end
                    endcase
                end
            endcase
        end
    end


// always @(posedge clk or negedge rst_n) begin
//     if (!rst_n) begin
//         conv_total_cycle_cnt   <= 0;
//         conv_total_cycle_latch <= 0;
//     end else begin
//         /* ---------- 1. 进入 OP_CONV，开始计数 ---------- */
//         if (op_ui_state == OP_CONV) begin
//             conv_total_cycle_cnt <= conv_total_cycle_cnt + 1;
//         end

//         /* ---------- 2. 第一次真正开始计算，清零 ---------- */
//         if (op_ui_state == OP_CONV &&
//             calc_step == 40 &&
//             conv_out_row == 0 && conv_out_col == 0 &&
//             conv_kr == 0 && conv_kc == 0) begin
//             conv_total_cycle_cnt <= 0;
//         end

//         /* ---------- 3. 整个输出矩阵完成，锁存 ---------- */
//         if (op_ui_state == OP_CONV &&
//             calc_step == 75 &&
//             conv_out_row == CONV_OUT_H - 1 &&
//             conv_out_col == CONV_OUT_W - 1) begin
//             conv_total_cycle_latch <= conv_total_cycle_cnt;
//         end
//     end
// end
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        conv_total_cycle_cnt   <= 0;
        conv_total_cycle_latch <= 0;
    end else begin
        if(op_ui_state == OP_READY_TO_CALC && operation_type == OP_CONV) begin
            // 开始卷积操作，清零计数器
            conv_total_cycle_cnt <= conv_total_cycle_cnt + 1;
            conv_total_cycle_latch <= conv_total_cycle_cnt;
        end
    end
end

endmodule