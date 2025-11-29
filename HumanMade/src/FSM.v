module CircuitFSM(
    input wire clk,
    input wire rst_n,
    input wire [3:0] mode_sw,         // 拨码开关选择模式
    input wire confirm_btn,           // 按键确认
    input wire [7:0] uart_data_in,    // UART输入数据
    input wire uart_data_valid,       // UART输入数据有效

    // 新增接口
    input wire [3:0] op_type_sw,      // 运算类型选择拨码
    input wire [3:0] scalar_sw,       // 标量输入拨码
    input wire [3:0] matrix_sel_sw,   // 矩阵编号选择拨码
    input wire calc_done,             // 运算完成信号
    input wire error_flag,            // 错误标志输入
    input wire [3:0] countdown_in,    // 倒计时输入（秒）
    input wire [7:0] matrix_data_in,  // 外部矩阵数据输入
    input wire matrix_data_valid,     // 外部矩阵数据有效

    output reg [3:0] state_out,       // 当前状态输出（调试用）
    output reg error_led,             // 错误LED指示
    output reg [3:0] countdown_out,   // 倒计时输出（给数码管）
    output reg [7:0] uart_data_out,   // UART输出数据
    output reg uart_data_send,        // UART发送使能
    output reg [7:0] matrix_data_out, // 输出到矩阵存储的数据
    output reg matrix_data_we         // 矩阵数据写使能
    // ...可根据后续需要扩展接口...
);

parameter   IDLE = 4'd0,
            MENU = 4'd1,
            MATRIX_INPUT = 4'd2,
            MATRIX_GEN = 4'd3,
            MATRIX_SHOW = 4'd4,
            OP_SELECT = 4'd5,
            OPRAND_SELECT = 4'd6,
            CALC = 4'd7,
            ERROR_STATE = 4'd8,
            FINISH = 4'd9;

// 状态寄存器
reg [3:0] state, next_state;

// 状态转移时序逻辑
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        state <= IDLE;
    else
        state <= next_state;
end

// 输出信号时序逻辑
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        error_led <= 1'b0;
        countdown_out <= 4'd0;
        uart_data_out <= 8'd0;
        uart_data_send <= 1'b0;
        matrix_data_out <= 8'd0;
        matrix_data_we <= 1'b0;
    end else begin
        // 默认值
        error_led <= 1'b0;
        countdown_out <= countdown_in;
        uart_data_out <= 8'd0;
        uart_data_send <= 1'b0;
        matrix_data_out <= 8'd0;
        matrix_data_we <= 1'b0;

        case (state)
            MATRIX_INPUT: begin
                // UART输入有效时写入矩阵
                if (uart_data_valid) begin
                    matrix_data_out <= uart_data_in;
                    matrix_data_we <= 1'b1;
                end
                // 错误标志处理
                if (error_flag)
                    error_led <= 1'b1;
            end
            MATRIX_GEN: begin
                // 生成矩阵时可用matrix_data_in/matrix_data_valid
                if (matrix_data_valid) begin
                    matrix_data_out <= matrix_data_in;
                    matrix_data_we <= 1'b1;
                end
                if (error_flag)
                    error_led <= 1'b1;
            end
            MATRIX_SHOW: begin
                // 展示矩阵时通过UART输出
                uart_data_out <= matrix_data_in; // 假设matrix_data_in为要展示的数据
                uart_data_send <= matrix_data_valid;
            end
            OP_SELECT: begin
                // 运算类型选择可通过op_type_sw
                // 可根据需要输出到外部或内部寄存
            end
            OPRAND_SELECT: begin
                // 运算数选择可通过matrix_sel_sw
                // 错误处理
                if (error_flag)
                    error_led <= 1'b1;
                // 倒计时显示
                countdown_out <= countdown_in;
            end
            CALC: begin
                // 运算完成信号处理
                if (calc_done) begin
                    uart_data_out <= 8'hAA; // 示例：输出完成标志
                    uart_data_send <= 1'b1;
                end
                if (error_flag)
                    error_led <= 1'b1;
            end
            ERROR_STATE: begin
                error_led <= 1'b1;
                countdown_out <= countdown_in;
            end
            default: begin
                // 其他状态默认处理
            end
        endcase
    end
end

// 状态转移组合逻辑
always @(*) begin
    next_state = state;
    case (state)
        IDLE: begin
            next_state = MENU;
        end
        MENU: begin
            if (confirm_btn) begin
                case (mode_sw)
                    4'd1: next_state = MATRIX_INPUT;
                    4'd2: next_state = MATRIX_GEN;
                    4'd3: next_state = MATRIX_SHOW;
                    4'd4: next_state = OP_SELECT;
                    default: next_state = MENU;
                endcase
            end
        end
        MATRIX_INPUT: begin
            // 错误时进入ERROR_STATE，否则按键返回菜单
            if (error_flag)
                next_state = ERROR_STATE;
            else if (confirm_btn)
                next_state = MENU;
        end
        MATRIX_GEN: begin
            if (error_flag)
                next_state = ERROR_STATE;
            else if (confirm_btn)
                next_state = MENU;
        end
        MATRIX_SHOW: begin
            if (confirm_btn)
                next_state = MENU;
        end
        OP_SELECT: begin
            if (confirm_btn)
                next_state = OPRAND_SELECT;
        end
        OPRAND_SELECT: begin
            if (error_flag)
                next_state = ERROR_STATE;
            else if (confirm_btn)
                next_state = CALC;
        end
        CALC: begin
            // 运算完成信号驱动状态转移
            if (calc_done)
                next_state = FINISH;
            else if (error_flag)
                next_state = ERROR_STATE;
        end
        FINISH: begin
            if (confirm_btn)
                next_state = MENU;
        end
        ERROR_STATE: begin
            if (confirm_btn)
                next_state = MENU;
        end
        default: next_state = IDLE;
    endcase
end

// 输出当前状态
always @(*) begin
    state_out = state;
end

endmodule