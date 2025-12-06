/*******************************************************************************
* Top-Level Controller
* Description: Central integration hub with minimal complexity
* Direct FSM-to-operation routing without complex pipeline control
*******************************************************************************/
module top_controller #(
    parameter MAX_MATRIX_SIZE = 32,
    parameter DATA_WIDTH = 4,        // Current: 4-bit, Future: 32-bit
    parameter MATRIX_COUNT = 4,
    parameter SCALAR_WIDTH = 4
)(
    // System signals
    input wire clk,
    input wire rst_n,

    // FSM interface
    input wire [1:0] func_sw,
    input wire [2:0] op_sw,
    input wire confirm_btn,
    output wire error_led,
    output wire [7:0] seg_cs,
    output wire [7:0] seg_data,

    // UART interface
    input wire rx,
    output wire tx,

    // Memory interface
    output reg [1:0] matrix_a_id,
    output reg [1:0] matrix_b_id,
    output reg [1:0] result_matrix_id,
    output reg memory_read_en,
    output reg memory_write_en,

    // Operation unit interface
    output reg op_start,
    input wire op_done,
    output reg [3:0] op_select,

    // Scalar input (for scalar multiplication)
    input wire [SCALAR_WIDTH-1:0] scalar_value,

    // Status outputs
    output wire calc_active,
    output wire error_state
);
    // The states
    parameter   IDLE        = 4'd0,
                MENU        = 4'd1,
                MATRIX_INPUT = 4'd2,
                MATRIX_GEN  = 4'd3,
                MATRIX_SHOW = 4'd4,
                OP_SELECT   = 4'd5,
                OPRAND_SELECT = 4'd6,
                CALC        = 4'd7,
                ERROR_STATE = 4'd8,
                FINISH      = 4'd9;

    // The operation types
    parameter   OP_TRANSPOSE = 3'd0,
            OP_ADD       = 3'd1,
            OP_SCALAR_MUL= 3'd2,
            OP_MATRIX_MUL= 3'd3,
            OP_CONV      = 3'd4;

    // Add finite state machine here
    wire [3:0] fsm_state;
    wire [2:0] operation_type;
    CircuitFSM fsm_inst (
        .clk(clk),
        .rst(rst_n),
        .func_sw(func_sw),
        .confirm_btn(confirm_btn),
        .op_type_sw(op_sw),
        .error_led(error_led),
        .seg_data(seg_data),
        .seg_cs(seg_cs),
        .state_out(fsm_state),
        .operation_type_out(operation_type)
    );

    // Add uart rx/tx modules here.
    wire [7:0] rx_data;
    wire rx_done;
    uart_rx #(
        .CLK_FREQ(100_000_000),
        .BAUD_RATE(115200)
    ) uart_rx_inst (
        .clk(clk),
        .rst_n(rst_n),
        .rx(rx),  // Assume rx is connected externally
        .rx_data(rx_data),
        .rx_done(rx_done) 
    );

    wire tx_busy;
    uart_tx #(
        .CLK_FREQ(100_000_000),
        .BAUD_RATE(115200)
    ) uart_tx_inst (
        .clk(clk),
        .rst_n(rst_n),
        .tx_start(),
        .tx_data(),   // TODO: Connect wires here.
        .tx(tx),
        .tx_busy(tx_busy)
    );

    // fifo is here.
    wire fifo_full;
    wire fifo_empty;
    wire [7:0] tx_data;
    reg read_fifo; // This is used to control to read from fifo.

    wire is_digit;
    // ASCII '0' is 8'h30, '9' is 8'h39
    assign is_digit = (rx_data >= 8'h30) && (rx_data <= 8'h39);

    wire fifo_write_en;
    assign fifo_write_en = rx_done && is_digit;

    sync_fifo #(
        .BUF_SIZE(128),
        .BUF_WIDTH(8)
    ) fifo (
        .i_clk(clk),
        .i_rst(rst_n),
        .i_w_en(fifo_write_en),
        .i_r_en(read_fifo),
        .i_data(rx_data),
        .o_data(tx_data),
        .o_buf_empty(fifo_empty),
        .o_buf_full(fifo_full)
    );

    //================================================================
    // 新增：实例化 Memory Manager 和 ASCII-to-Int Translator
    //================================================================
    wire [7:0] manager_rd_data;
    reg manager_wr_en, manager_rd_en;
    reg [2:0] manager_wr_h, manager_wr_w, manager_rd_h, manager_rd_w;
    reg [2:0] manager_wr_row, manager_wr_col, manager_rd_row, manager_rd_col;
    reg [7:0] manager_wr_data;
    reg manager_rd_id;
    reg manager_wr_matrix_done;
    reg [2:0] manager_wr_done_h, manager_wr_done_w;

    matrix_memory_manager mem_manager (
        .clk(clk),
        .rst_n(rst_n),
        .clear_all_data(1'b0), // TODO: 连接到一个控制信号

        .wr_en(manager_wr_en),
        .wr_height(manager_wr_h),
        .wr_width(manager_wr_w),
        .wr_row(manager_wr_row),
        .wr_col(manager_wr_col),
        .wr_data(manager_wr_data),

        .rd_en(manager_rd_en),
        .rd_height(manager_rd_h),
        .rd_width(manager_rd_w),
        .rd_id(manager_rd_id),
        .rd_row(manager_rd_row),
        .rd_col(manager_rd_col),
        .rd_data(manager_rd_data),

        .wr_matrix_done(manager_wr_matrix_done),
        .wr_done_height(manager_wr_done_h),
        .wr_done_width(manager_wr_done_w)
    );

    wire [3:0] translated_num;
    translator ascii_to_int (
        .ascii(tx_data), // 从FIFO读出的数据
        .num(translated_num)
    );

    //================================================================
    // 新增：用于 UART 矩阵输入的控制逻辑和状态机
    //================================================================
    reg [1:0] rx_input_state; // 矩阵接收的子状态机
    localparam  RX_STATE_IDLE   = 2'd0,
                RX_STATE_GET_H  = 2'd1,
                RX_STATE_GET_W  = 2'd2,
                RX_STATE_GET_DATA = 2'd3;

    reg [2:0] rx_matrix_h, rx_matrix_w;
    reg [2:0] rx_row_count, rx_col_count;
    reg [7:0] element_buffer; // 用于组合两位数
    reg element_is_second_digit;

    //================================================================
    // 修改：用于 MATRIX_GEN 的控制逻辑
    //================================================================
    reg [1:0] gen_input_state; // 矩阵生成的子状态机
    localparam  GEN_STATE_IDLE   = 2'd0,
                GEN_STATE_GET_H  = 2'd1,
                GEN_STATE_GET_W  = 2'd2,
                GEN_STATE_GET_N  = 2'd3;

    reg gen_active; // 标志位，指示矩阵生成正在进行
    reg [2:0] gen_matrix_h, gen_matrix_w, gen_matrix_n;
    reg [2:0] gen_matrix_count, gen_row_count, gen_col_count;
    reg [7:0] lfsr; // 8位线性反馈移位寄存器

    // --- 主状态机控制逻辑 ---
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // --- 复位所有控制信号 ---
            operation_active <= 1'b0;
            error_flag <= 1'b0;
            system_error <= 1'b0;
            op_start <= 1'b0;
            op_select <= 4'd0;
            
            memory_read_en <= 1'b0;
            memory_write_en <= 1'b0;

            rx_receiving_matrix <= 1'b0;
            matrix_input_done <= 1'b0;
            rx_matrix_h <= 0;
            rx_matrix_w <= 0;
            rx_row_count <= 0;
            rx_col_count <= 0;
            read_fifo <= 0;

        end else begin
            // --- 每个周期的默认行为 ---
            op_start <= 1'b0; // op_start 是单周期脉冲，默认拉低
            memory_write_en <= 1'b0;
            read_fifo <= 0; // 默认不读FIFO

            case (fsm_state)
                IDLE: begin
                    // TODO: 系统空闲，可以执行一些初始化或低功耗操作
                    error_flag <= 1'b0;
                    operation_active <= 1'b0;
                end

                MENU: begin
                    // TODO: 在菜单状态，等待FSM跳转。可以清除之前的操作状态。
                    error_flag <= 1'b0;
                    operation_active <= 1'b0;
                end

                MATRIX_INPUT: begin
                    // TODO: 实现通过UART接收矩阵的逻辑
                    // 这是一个复杂的状态，通常内部还需要一个小的状态机来处理
                    // 1. 从FIFO读取高度(H)
                    // 2. 从FIFO读取宽度(W)
                    // 3. 循环 H*W 次，从FIFO读取元素并写入memory_manager
                    // 4. 写入完成后，置位 matrix_input_done 标志
                    // 5. 如果FIFO为空，则等待；如果数据格式错误，则置位 error_flag
                    read_fifo <= !fifo_empty; // 如果FIFO不空，就请求读取
                    if (read_fifo) begin // 当一个数字从FIFO中成功读出
                        case (rx_input_state)
                            RX_STATE_IDLE: begin
                                // 接收流程开始，第一个数字是高度
                                rx_matrix_h <= translated_num;
                                rx_input_state <= RX_STATE_GET_W;
                            end

                            RX_STATE_GET_W: begin
                                // 第二个数字是宽度
                                rx_matrix_w <= translated_num;
                                rx_row_count <= 0;
                                rx_col_count <= 0;
                                element_is_second_digit <= 1'b0; // 准备接收元素
                                rx_input_state <= RX_STATE_GET_DATA;
                            end

                            RX_STATE_GET_DATA: begin
                                // 接收矩阵元素，假设元素是两位十进制数
                                if (!element_is_second_digit) begin
                                    // 这是元素的第一个数字 (十位)
                                    element_buffer <= translated_num * 10;
                                    element_is_second_digit <= 1'b1;
                                end else begin
                                    // 这是元素的第二个数字 (个位)，现在可以写入了
                                    manager_wr_en <= 1'b1;
                                    manager_wr_h <= rx_matrix_h;
                                    manager_wr_w <= rx_matrix_w;
                                    manager_wr_row <= rx_row_count;
                                    manager_wr_col <= rx_col_count;
                                    manager_wr_data <= element_buffer + translated_num;

                                    // 更新下一个写入位置
                                    if (rx_col_count == rx_matrix_w - 1) begin
                                        rx_col_count <= 0;
                                        if (rx_row_count == rx_matrix_h - 1) begin
                                            // 整个矩阵写入完成
                                            rx_input_state <= RX_STATE_IDLE; // 回到空闲，等待下一个矩阵
                                            // 在下一周期，拉高 wr_matrix_done
                                            manager_wr_matrix_done <= 1'b1; 
                                            manager_wr_done_h <= rx_matrix_h;
                                            manager_wr_done_w <= rx_matrix_w;
                                        end else begin
                                            rx_row_count <= rx_row_count + 1;
                                        end
                                    end else begin
                                        rx_col_count <= rx_col_count + 1;
                                    end
                                    element_is_second_digit <= 1'b0; // 准备接收下一个元素的第一个数字
                                end
                            end
                        endcase
                    end
                end

                MATRIX_GEN: begin
                    // TODO: 实现随机生成矩阵的逻辑
                    // 1. 触发一个随机数生成器
                    // 2. 将生成的矩阵写入 memory_manager
                    // 当FSM进入此状态时，通过子状态机从FIFO读取参数
                    if (!gen_active) begin
                        read_fifo <= !fifo_empty; // 如果没在生成，就尝试从FIFO读参数
                        if (read_fifo) begin
                            case (gen_input_state)
                                GEN_STATE_IDLE: begin
                                    gen_matrix_h <= translated_num;
                                    gen_input_state <= GEN_STATE_GET_W;
                                end
                                GEN_STATE_GET_W: begin
                                    gen_matrix_w <= translated_num;
                                    gen_input_state <= GEN_STATE_GET_N;
                                end
                                GEN_STATE_GET_N: begin
                                    gen_matrix_n <= translated_num;
                                    gen_input_state <= GEN_STATE_IDLE; // 参数读取完毕
                                    // 启动生成过程
                                    if (translated_num > 0) begin
                                        gen_active <= 1'b1; 
                                        gen_matrix_count <= 0;
                                        gen_row_count <= 0;
                                        gen_col_count <= 0;
                                    end
                                end
                            endcase
                        end
                    end
                end

                MATRIX_SHOW: begin
                    // TODO: 实现显示矩阵的逻辑
                    // 1. 从 memory_manager 读取矩阵
                    // 2. 将矩阵元素通过 UART 发送出去
                end

                OP_SELECT: begin
                    // TODO: FSM 在此状态选择运算类型，top_controller 可能需要根据
                    // operation_type 预加载一些配置
                end

                OPRAND_SELECT: begin
                    // TODO: 在此状态下，通过拨码开关或UART选择要操作的矩阵ID
                    // 例如: current_matrix_a <= 某个开关的值;
                end

                CALC: begin
                    // TODO: 执行计算
                    if (!operation_active && !op_done) begin
                        // 如果当前没有操作在进行，则开始一个新操作
                        operation_active <= 1'b1;
                        op_select <= operation_type; // 从FSM获取操作类型
                        op_start <= 1'b1; // 拉高一周期 op_start
                        
                        // TODO: 在这里设置要操作的矩阵的尺寸和ID
                        // 这些信息需要传递给 memory_manager 和 运算单元
                    end
                    else if (operation_active && op_done) begin
                        // 如果操作已完成
                        operation_active <= 1'b0;
                        // TODO: 可以触发FSM跳转到FINISH状态
                    end
                end

                FINISH: begin
                    // TODO: 计算完成，可以准备显示结果或返回菜单
                    operation_active <= 1'b0;
                end

                ERROR_STATE: begin
                    // TODO: 系统进入错误状态
                    error_flag <= 1'b1;
                    // 可以执行一些错误处理，比如闪烁LED
                end

                default: begin
                    // 默认状态，通常不应该进入
                end
            endcase
        end
    end

endmodule

/*******************************************************************************
* Simple Operation Multiplexer
* Description: Routes operation requests to appropriate units
* Minimal complexity - direct connection approach
*******************************************************************************/
module operation_mux #(
    parameter DATA_WIDTH = 4,
    parameter MAX_ROWS = 32,
    parameter MAX_COLS = 32
)(
    // System signals
    input wire clk,
    input wire rst_n,

    // Operation selection
    input wire [3:0] operation_select,
    input wire operation_start,
    output wire operation_done,
    output wire operation_error,

    // Common interfaces
    input wire [5:0] rows_a, cols_a, rows_b, cols_b,
    input wire [DATA_WIDTH-1:0] matrix_a_data, matrix_b_data,
    output wire [DATA_WIDTH-1:0] result_data,
    output wire [5:0] read_row, read_col, write_row, write_col,
    output wire write_enable,

    // Individual operation connections
    // These would connect to actual operation units
    output wire transpose_start, add_start, scalar_start, mul_start, conv_start,
    input wire transpose_done, add_done, scalar_done, mul_done, conv_done,
    input wire transpose_error, add_error, scalar_error, mul_error, conv_error
);

    // Simple multiplexer logic
    assign transpose_start = (operation_select == 4'd0) ? operation_start : 1'b0;
    assign add_start = (operation_select == 4'd1) ? operation_start : 1'b0;
    assign scalar_start = (operation_select == 4'd2) ? operation_start : 1'b0;
    assign mul_start = (operation_select == 4'd3) ? operation_start : 1'b0;
    assign conv_start = (operation_select == 4'd4) ? operation_start : 1'b0;

    // Result multiplexing (simplified - actual implementation would need proper data routing)
    assign operation_done = (operation_select == 4'd0) ? transpose_done :
                           (operation_select == 4'd1) ? add_done :
                           (operation_select == 4'd2) ? scalar_done :
                           (operation_select == 4'd3) ? mul_done :
                           (operation_select == 4'd4) ? conv_done : 1'b0;

    assign operation_error = (operation_select == 4'd0) ? transpose_error :
                            (operation_select == 4'd1) ? add_error :
                            (operation_select == 4'd2) ? scalar_error :
                            (operation_select == 4'd3) ? mul_error :
                            (operation_select == 4'd4) ? conv_error : 1'b0;

    // Data path multiplexing would go here
    // For now, simplified connections
    assign result_data = matrix_a_data;  // Placeholder
    assign read_row = 6'd0;
    assign read_col = 6'd0;
    assign write_row = 6'd0;
    assign write_col = 6'd0;
    assign write_enable = 1'b0;

endmodule