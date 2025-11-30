module CircuitFSM(
    input wire clk,                      // 系统时钟（必须）
    input wire rst_n,                    // 复位（必须）
    input wire [1:0] func_sw,            // 功能选择拨码（00=输入/01=生成/10=展示/11=运算）
    input wire confirm_btn,              // 确认按键（无消抖，按下触发）
    input wire [3:0] op_type_sw,         // 运算类型选择拨码（0=转置/1=加法/2=标量乘/3=矩阵乘/4=卷积）
    output reg error_led,                // 错误LED（高电平亮）
    output reg [7:0] seg_data,           // 数码管段选，高电平有效
    output reg [7:0] seg_cs              // 数码管位选
);




// 按键按下信号（消抖后：低电平=按下，与原逻辑一致）
//wire btn_press = !confirm_btn; // 简单消抖处理，实际应用中建议使用更完善的消抖模块



// -------------------------- 状态定义 --------------------------
parameter   IDLE        = 4'd0,    // 空闲状态（复位后过渡态）
            MENU        = 4'd1,    // 主菜单（用户选功能）
            MATRIX_INPUT = 4'd2,    // 矩阵输入（UART接收数据写入存储）
            MATRIX_GEN  = 4'd3,    // 矩阵生成（自动生成数据写入存储）
            MATRIX_SHOW = 4'd4,    // 矩阵展示（读取存储数据通过UART输出）
            OP_SELECT   = 4'd5,    // 运算类型选择（选加/乘/转置等）
            OPRAND_SELECT = 4'd6,  // 运算数选择（选参与运算的矩阵/标量）
            CALC        = 4'd7,    // 运算执行（等待运算单元完成）
            ERROR_STATE = 4'd8,    // 错误状态（出现错误时跳转）
            FINISH      = 4'd9;    // 运算完成（提示结果，等待返回菜单）


//功能选择                      
parameter FUNC_INPUT = 2'b00, // 矩阵输入
          FUNC_GEN   = 2'b01, // 矩阵生成
          FUNC_SHOW  = 2'b10, // 矩阵展示
          FUNC_CALC    = 2'b11; // 矩阵运算            
//矩阵运算类型
parameter   OP_TRANSPOSE = 4'd0,    // 矩阵转置（T）
            OP_ADD       = 4'd1,    // 矩阵加法（A）
            OP_SCALAR_MUL= 4'd2,    // 标量乘法（B）
            OP_MATRIX_MUL= 4'd3,    // 矩阵乘法（C）
            OP_CONV      = 4'd4;    // 卷积（J）




// -------------------------- 7段数码管字符编码--------------------------            
parameter CHAR_t = 8'b00011110,  // 转置（t）
          CHAR_A = 8'b11101110,  // 加法（A）
          CHAR_B = 8'b11111110,  // 标量乘法（B）
          CHAR_C = 8'b10011100,  // 矩阵乘法（C）
          CHAR_J = 8'b01110000,  // 卷积（J）
          CHAR_NULL = 8'b00000000; // 熄灭
parameter NUM_0 = 8'b11111100, NUM_1 = 8'b01100000, NUM_2 = 8'b11011010,
          NUM_3 = 8'b11110010, NUM_4 = 8'b01100110, NUM_5 = 8'b10110110,
          NUM_6 = 8'b10111110, NUM_7 = 8'b11100000, NUM_8 = 8'b11111110,
          NUM_9 = 8'b11110110;          


// 状态寄存器
reg [3:0] state;
reg [3:0] next_state;





// 状态转移时序逻辑
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= IDLE;
       
    end else begin
        state <= next_state;
    end
end




// 输出信号时序逻辑
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        error_led <= 1'b0;
        seg_data <= CHAR_NULL;
        seg_cs <= 8'b00000001;
    end else begin
        // 默认值
        seg_cs <= 8'b00000001;//默认选择第0位数码管
        error_led <= 1'b0;
          case (state)
            MENU: seg_data <= NUM_1;          // 菜单：显示"1"
            MATRIX_INPUT: seg_data <= NUM_2;  // 输入：显示"2"
            MATRIX_GEN: seg_data <= NUM_3;    // 生成：显示"3"
            MATRIX_SHOW: seg_data <= NUM_4;   // 展示：显示"4"
            OP_SELECT: begin                  // 运算选择：显示对应字符
                case (op_type_sw)
                    OP_TRANSPOSE: seg_data <= CHAR_t;
                    OP_ADD:       seg_data <= CHAR_A;
                    OP_SCALAR_MUL:seg_data <= CHAR_B;
                    OP_MATRIX_MUL:seg_data <= CHAR_C;
                    OP_CONV:      seg_data <= CHAR_J;
                    default:      seg_data <= CHAR_NULL;
                endcase
            end
            OPRAND_SELECT: begin
               
            end
            CALC: begin
                // 运算完成信号处理
                
            end
            ERROR_STATE: begin
                error_led <= 1'b1;  // 点亮错误LED
                seg_data <= CHAR_NULL; // 显示错误（全亮）
            end
            IDLE:seg_data <= CHAR_NULL; // 空闲状态显示熄灭
            default: begin
                seg_data <= CHAR_NULL; // 其他状态显示熄灭
            end
        endcase
    end
end

// 状态转移组合逻辑
always @(*) begin
    next_state = state;  // 默认保持当前状态
    case (state)
        IDLE: begin
            next_state = MENU;  // 复位后直接进入主菜单
        end
        MENU: begin
            if (confirm_btn) begin  // 消抖后的按键按下
                case (func_sw)
                    FUNC_INPUT: next_state = MATRIX_INPUT;
                    FUNC_GEN: next_state = MATRIX_GEN;
                    FUNC_SHOW: next_state = MATRIX_SHOW;
                    FUNC_CALC: next_state = OP_SELECT;
                    default: next_state = MENU;  // 无效功能，保持菜单
                endcase
            end
        end
        MATRIX_INPUT: begin
            if (confirm_btn) next_state = MENU;  // 按下返回菜单
            else if (error_led) next_state = ERROR_STATE;  // 错误跳转
        end
        MATRIX_GEN: begin
            if (confirm_btn) next_state = MENU;
            else if (error_led) next_state = ERROR_STATE;
        end
        MATRIX_SHOW: begin
            if (confirm_btn) next_state = MENU;
        end
        OP_SELECT: begin
            if (confirm_btn) begin  // 消抖后的按键按下
                // 仅当运算类型有效时，进入运算数选择
                if (op_type_sw >= OP_TRANSPOSE && op_type_sw <= OP_CONV) begin
                    next_state = OPRAND_SELECT;
                end else begin
                    next_state = OP_SELECT;  // 无效类型，保持当前状态
                end
            end
        end
        OPRAND_SELECT: begin
            if (confirm_btn) next_state = CALC;  // 按下进入运算
            else if (error_led) next_state = ERROR_STATE;
        end
        CALC: begin
            next_state = FINISH;  // 简化：运算直接完成
        end
        FINISH: begin
            if (confirm_btn) next_state = MENU;  // 按下返回菜单
        end
        ERROR_STATE: begin
            if (confirm_btn) next_state = MENU;  // 按下返回菜单
        end
        default: next_state = IDLE;
    endcase
end


endmodule