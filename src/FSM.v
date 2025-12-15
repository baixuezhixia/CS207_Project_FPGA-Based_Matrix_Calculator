module CircuitFSM(
    input wire clk,                      // 系统时钟
    input wire rst,                    // 系统复位 (Active High)
    input wire force_error,  
    input wire [1:0] func_sw,            // 功能选择拨码
    input wire confirm_btn,              // 确认按键 (Active High)
    input wire [2:0] op_sw,         // 运算类型选择拨码

    input wire operand_check_done,
    input wire operand_check_pass,
    input wire [3:0] operand_cd_cfg,     // 运算数错误倒计时配置拨码 
    input wire operand_error_trigger,    // 运算数错误触发信号

    input wire conv_finished,

    input wire [31:0] conv_cycle_value,   // 卷积总周期数（来自 top_controller）


    
    output reg error_led,                // 错误LED
    output reg [7:0] seg_data0,           // 数码管段�?? (位序: [a b c d e f g dp])
    output reg [7:0] seg_data1,          
    output reg [7:0] seg_cs,              // 数码管位�?? (Active High 选中)
    output wire [3:0] state_out,           
    output wire [2:0] operation_type_out,
    output wire reset_select_inputs

);
//s0-s4按下�??1，s5s6按下�??0
// -------------------------- ״̬���� --------------------------
parameter   IDLE        = 4'd0,
            MENU        = 4'd1,
            MATRIX_INPUT = 4'd2,
            MATRIX_GEN  = 4'd3,
            MATRIX_SHOW = 4'd4,
            OP_SELECT   = 4'd5,
            OPERAND_ERROR=4'd6,//未使用
            CALC        = 4'd7,//未使用
            ERROR_STATE = 4'd8,
            FINISH      = 4'd9;

                  
parameter FUNC_INPUT = 2'b00,
          FUNC_GEN   = 2'b01,
          FUNC_SHOW  = 2'b10,
          FUNC_CALC  = 2'b11;            


parameter   OP_TRANSPOSE = 3'd0,
            OP_ADD       = 3'd1,
            OP_SCALAR_MUL= 3'd2,
            OP_MATRIX_MUL= 3'd3,
            OP_CONV      = 3'd4;

// -------------------------- 7段数码管字符编码 (共阳�??: 0=�??, 1=�??, 位序: [a b c d e f g dp]) --------------------------
// 官方数字编码
parameter NUM_0 = 8'b1111_1100; 
parameter NUM_1 = 8'b0110_0000; 
parameter NUM_2 = 8'b1101_1010; 
parameter NUM_3 = 8'b1111_0010; 
parameter NUM_4 = 8'b0110_0110; 
parameter NUM_5 = 8'b1011_0110; 
parameter NUM_6 = 8'b1011_1110;
parameter NUM_7 = 8'b1110_0000;
parameter NUM_8 = 8'b1111_1110;
parameter NUM_9 = 8'b1111_0110; 


// FSM 状�?�字�??
parameter CHAR_t    = 8'b0001_1110;  // t (只亮 d, e, f, g)
parameter CHAR_A    = 8'b1110_1110;  // A (只亮 a,b,c,e,f,g)
parameter CHAR_B    = 8'b0011_1110;  // b (只亮 c,d,e,f,g)
parameter CHAR_C    = 8'b1001_1100;  // C (只亮 a,d,e,f)
parameter CHAR_J    = 8'b0111_1000;  // J (只亮 b,c,d,e)
parameter CHAR_E    = 8'b1001_1110;  // E (只亮 a,d,e,f,g)

parameter CHAR_NULL = 8'b0000_0000;  // 全灭(�??有段都为 '0')

// ״̬�Ĵ���
reg [3:0] state;
reg [3:0] next_state;
reg op_select_stage; //1位标记OP_SELECT阶段�??0-第一阶段，显示�??4”；1-第二阶段，显示运算类型的字符
reg [2:0] op_type_buffer; // 缓存运算类型选择拨码的�??,避免数码管反复更新运算类型的字符


// 按键消抖和脉冲生成相�??
reg [19:0] debounce_counter; // 10ms消抖周期�??1,000,000个时钟周�??
reg btn_prev;
reg btn_press;       // 单周期脉冲信�?? (指示按键稳定按下)
reg btn_released;    // 按键释放标志 

// 数码管扫描相�?
reg [4:0]  current_digit;  // 当前扫描到第几位�?0,1,2�?
reg [15:0] scan_div;       // 小分频计数器，用来生成扫描节�?

// 倒计时相�?
//运算错误倒计时
reg [7:0] operand_cd_val;
reg operand_cd_running;
wire [3:0] operand_cd_tens;
wire [3:0] operand_cd_ones;
//将cd_sw配置控制在5~15s，防止非法配置
wire [3:0] operand_cd_cfg_clamped;
assign operand_cd_cfg_clamped = (operand_cd_cfg < 4'd5) ? 4'd5 :
                                 (operand_cd_cfg > 4'd15) ? 4'd15 :
                                 operand_cd_cfg;

assign operand_cd_tens = (operand_cd_val >= 8'd10) ? 4'd1 : 4'd0;
assign operand_cd_ones = (operand_cd_val >= 8'd10) ? (operand_cd_val - 8'd10) : operand_cd_val[3:0];



reg [7:0] countdown_val;      // 倒计时�?? 0~99，先用小范围
reg [26:0] sec_div;           // 粗略 1 秒分频计数器（根据实际时钟可调）
reg        sec_tick;          // 1 秒节拍单周期脉冲
reg [3:0]  prev_state;      // 前一状�?�寄存器，用于检�?"进入MATRIX_INPUT"
reg countdown_started;
wire [3:0] cd_tens;            // 倒计时十�?
wire [3:0] cd_ones;            // 倒计时个�?


assign cd_tens = (countdown_val >= 8'd10) ? 4'd1 : 4'd0;
assign cd_ones = (countdown_val >= 8'd10) ? (countdown_val - 8'd10) : countdown_val[3:0];
//用于倒计时结束前复位输入选择
reg reset_select_inputs_r;
assign reset_select_inputs = reset_select_inputs_r;

//倒计时结束前复位输入选择
always @(posedge clk or posedge rst) begin
    if (rst) begin
        reset_select_inputs_r <= 1'b0;
    end else begin
        // 默认拉低
        reset_select_inputs_r <= 1'b0;

         if (operand_cd_running && operand_cd_val == 8'd0) begin
            reset_select_inputs_r <= 1'b1;
        end
    end
end

// yyy ： 卷积计时逻辑
wire [3:0] conv_cycle_thousands;
wire [3:0] conv_cycle_hundreds;
wire [3:0] conv_cycle_tens;
wire [3:0] conv_cycle_ones;

assign conv_cycle_thousands = (conv_cycle_value >= 1000) ?
                              ((conv_cycle_value / 1000) % 10) : 4'd0;
assign conv_cycle_hundreds = (conv_cycle_value >= 100) ?
                             ((conv_cycle_value / 100) % 10) : 4'd0;
assign conv_cycle_tens = (conv_cycle_value >= 10) ?
                          ((conv_cycle_value / 10) % 10) : 4'd0;
assign conv_cycle_ones = conv_cycle_value % 10;

// -------------------------- 按键消抖与脉冲生成�?�辑 (低电平按�??) --------------------------
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        debounce_counter <= 20'd0;
        btn_prev <= 1'b0;         // 按下�??1，松�??默认0
        btn_press <= 1'b0;
        btn_released <= 1'b1;
    end else begin
        // 记录前一个周期的按键状�??
        btn_prev <= confirm_btn;

        // A. 计数器�?�辑 (低电平按下时计数)
        if (confirm_btn == 1'b0) begin // 未按�?? (1) 时，计数器清�??
            debounce_counter <= 20'd0;
        end else if (debounce_counter == 20'd1000000) begin // 计数到最大�?�，保持
            debounce_counter <= debounce_counter;
        end else begin // 按下 (1) 时，计数器�?�增
            debounce_counter <= debounce_counter + 1'b1;
        end

        // B. 单周期脉冲生�?? (在计数器达到 CNT_MAX - 1 时产生脉�??)
        if (debounce_counter == 20'd999999) begin 
            btn_press <= 1'b1;
        end else begin
            btn_press <= 1'b0;
        end

        // C. 按键释放标志 (确保 FSM 只响应一次按�??)
        // 稳定释放：当按键为低电平 (0) 且没有按下脉冲时，设置为释放状�??
        if (confirm_btn == 1'b0 && btn_press == 1'b0) begin
            btn_released <= 1'b1; 
        end else if (btn_press) begin 
            btn_released <= 1'b0; // 脉冲产生时，清除释放标志
        end
    end
end

//---------------------------数码管扫描时序�?�辑--------------------------
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        scan_div      <= 16'd0;
        current_digit <= 5'd0;
    end else begin
        if (scan_div == 16'd49999) begin   // 这个数可以以后再微调
            scan_div <= 16'd0;

            
            if (current_digit == 5'd4)
                current_digit <= 5'd0;
            else
                current_digit <= current_digit + 1'b1;
        end else begin
            scan_div <= scan_div + 1'b1;
        end
    end
end

//---------------------------数码管轮询显示多个字符--------------------------
always @(*) begin
    // 默认值：全灭
    seg_cs   = 8'b0000_0000;
    seg_data0 = CHAR_NULL;
    seg_data1 = CHAR_NULL;

    case (current_digit)
        5'd0: begin
            // digit 0：保留原来�?�状�? / 运算符�?�的显示
            seg_cs[0] = 1'b1;

            case (state)
                IDLE:          seg_data0 = CHAR_NULL;
                MENU:          seg_data0 = CHAR_NULL;
                MATRIX_INPUT:  seg_data0 = NUM_1;
                MATRIX_GEN:    seg_data0 = NUM_2;
                MATRIX_SHOW:   seg_data0 = NUM_3;
                OP_SELECT: begin
                    if (op_select_stage == 1'b0) begin
                        seg_data0 = NUM_4;
                    end else begin
                        if (op_type_buffer <= 3'b100) begin
                            case(op_type_buffer)
                                OP_TRANSPOSE:  seg_data0 = CHAR_t;
                                OP_ADD:        seg_data0 = CHAR_A;
                                OP_SCALAR_MUL: seg_data0 = CHAR_B;
                                OP_MATRIX_MUL: seg_data0 = CHAR_C;
                                OP_CONV:       seg_data0 = CHAR_J;
                                //非法将跳转至ERROR_STATE,此处只控制显示
                                default:       seg_data0 = CHAR_NULL;
                            endcase
                        end else begin
                            seg_data0 = CHAR_NULL;
                        end
                    end
                end
                CALC:          seg_data0 = CHAR_NULL;//未使用
                FINISH:        seg_data0 = CHAR_NULL;
                ERROR_STATE:   seg_data0 = CHAR_E;
                OPERAND_ERROR: seg_data0 = CHAR_NULL;//未使用
                default:       seg_data0 = CHAR_NULL;
            endcase
        end

        5'd1: begin
            seg_cs[6]   = 1'b1;
            if(state == MATRIX_INPUT) begin
                // 根据cd_tens选择对应数字段码
                case (cd_tens)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL; 
                endcase
            end 
            else if (conv_finished && op_type_buffer == OP_CONV) begin
            case (conv_cycle_tens)
                4'd0: seg_data1 = NUM_0;
                4'd1: seg_data1 = NUM_1;
                4'd2: seg_data1 = NUM_2;
                4'd3: seg_data1 = NUM_3;
                4'd4: seg_data1 = NUM_4;
                4'd5: seg_data1 = NUM_5;
                4'd6: seg_data1 = NUM_6;
                4'd7: seg_data1 = NUM_7;
                4'd8: seg_data1 = NUM_8;
                4'd9: seg_data1 = NUM_9;
                default: seg_data1 = CHAR_NULL;
            endcase
        end
            else if(operand_cd_running)begin
                case (operand_cd_tens)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL;
                endcase
            end else begin
                // 非MATRIX_INPUT状�?�下，不显示倒计�?
                seg_data1 = CHAR_NULL;         
            end
        end

        5'd2: begin
            seg_cs[7]   = 1'b1;

            if(state == MATRIX_INPUT) begin
                // 根据cd_ones选择对应数字段码
                case (cd_ones)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL; 
                endcase
            end 
            else     if (conv_finished && op_type_buffer == OP_CONV) begin
                case (conv_cycle_ones)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL;
                endcase
            end
            else if(operand_cd_running)begin
                case (operand_cd_ones)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL;
                endcase
            end else begin
                // 非MATRIX_INPUT状�?�下，不显示倒计�?
                seg_data1 = CHAR_NULL;         
            end
        end

        5'd3: begin
            seg_cs[4]   = 1'b1;
            if (conv_finished && op_type_buffer == OP_CONV) begin
                case (conv_cycle_thousands)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL;
                endcase
            end else begin
                seg_data1 = CHAR_NULL;
            end
        end

        5'd4: begin
            seg_cs[5]   = 1'b1;
            if (conv_finished && op_type_buffer == OP_CONV) begin
                case (conv_cycle_hundreds)
                    4'd0: seg_data1 = NUM_0;
                    4'd1: seg_data1 = NUM_1;
                    4'd2: seg_data1 = NUM_2;
                    4'd3: seg_data1 = NUM_3;
                    4'd4: seg_data1 = NUM_4;
                    4'd5: seg_data1 = NUM_5;
                    4'd6: seg_data1 = NUM_6;
                    4'd7: seg_data1 = NUM_7;
                    4'd8: seg_data1 = NUM_8;
                    4'd9: seg_data1 = NUM_9;
                    default: seg_data1 = CHAR_NULL;
                endcase
            end else begin
                seg_data1 = CHAR_NULL;
            end
        end

        default: begin
            // 其他位不用，全灭
            seg_cs   = 8'b0000_0000;
            seg_data0 = CHAR_NULL;
            seg_data1 = CHAR_NULL;
        end
    endcase
end
//---------------------------错误LED控制--------------------------
// 只控制 error_led 的时序逻辑
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        error_led <= 1'b0;
    end else begin
        // 默认熄灭
        error_led <= 1'b0;

        // 在 ERROR_STATE 亮灯
        if (state == ERROR_STATE || operand_cd_running) begin
            error_led <= 1'b1;
        end
    end
end


//---------------------------秒节拍分�?--------------------------
// �?单�?�秒”节拍分频（这里先用�? 0.1s，方便调试）
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        sec_div  <= 27'd0;
        sec_tick <= 1'b0;
    end else begin
        if (sec_div == 27'd99_999_999) begin
            sec_div  <= 27'd0;
            sec_tick <= 1'b1;      // 产生�?个周期的脉冲
        end else begin
            sec_div  <= sec_div + 1'b1;
            sec_tick <= 1'b0;
        end
    end
end
//---------------------------运算数倒计时时序----------------------------------------
always @(posedge clk or posedge rst) begin
    if (rst) begin
        operand_cd_val     <= 8'd0;
        operand_cd_running <= 1'b0;
    end else begin
        
        if (operand_error_trigger) begin
            operand_cd_val     <= {4'd0, operand_cd_cfg_clamped}; // 使用拨码开关设定的倒计时
            operand_cd_running <= 1'b1;
        end
        else if (operand_cd_running && sec_tick) begin
            if (operand_cd_val != 8'd0)
                operand_cd_val <= operand_cd_val - 1'b1;
        end

        if (operand_cd_running && operand_check_done && operand_check_pass) begin
            operand_cd_running <= 1'b0;
        end
        
        if (operand_cd_running && operand_cd_val == 8'd0) begin
            operand_cd_running <= 1'b0;
        end
    end
end
//---------------------------进入MATRIX_INPUT时初始化倒计�?--------------------------
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        prev_state <= IDLE;
    end else begin
        prev_state <= state;
    end
end

localparam [7:0] COUNTDOWN_INIT = 8'd19;  // �? 19 �?�?

always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        countdown_val <= 8'd0;
        countdown_started <= 1'b0;
    end else begin
        // 刚进�? MATRIX_INPUT：初始化倒计�?
        if (prev_state != MATRIX_INPUT && state == MATRIX_INPUT) begin
            countdown_val <= COUNTDOWN_INIT;
            countdown_started <= 1'b1;
        end
        // 处于 MATRIX_INPUT 且收到秒节拍：�?�减
        else if (state == MATRIX_INPUT && sec_tick) begin
            if (countdown_val != 8'd0)begin
                countdown_val <= countdown_val - 1'b1;
                countdown_started <= 1'b1;
            end
        end
        // 其他状�?�下不改计数值；下次再进入时会重新初始化
    end
end


// -------------------------- OP_SELECT阶段标记时序逻辑 --------------------------
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        op_select_stage <= 1'b0; // 复位后默认第�??阶段
        op_type_buffer <= 3'd0;
    end else begin
        case (state)
            MENU: begin
                // 从MENU进入OP_SELECT前，重置为第�??阶段
                op_select_stage <= 1'b0;
                op_type_buffer <= 3'd0; 
            end
            OP_SELECT: begin
                // 第一阶段按下确认键，进入第二阶段
                if (btn_press && op_select_stage == 1'b0) begin
                    op_select_stage <= 1'b1;
                    op_type_buffer <= op_sw; // 首次确认：存入当前拨码�??
                end
                else if (btn_press && op_select_stage == 1'b1) begin
                    op_type_buffer <= op_sw; // 再次确认：更新为�??新拨码�??
                end
            end
            default: begin
                // 离开OP_SELECT状�?�，重置为第�??阶段
                op_select_stage <= 1'b0;
                op_type_buffer <= 3'd0;
            end
        endcase
    end
end
// -------------------------- FSM 状�?�转移时序�?�辑 (低电平复�??) --------------------------
always @(posedge clk or posedge rst) begin
    if (rst == 1'b1) begin
        state <= IDLE;
    end else if (force_error) begin
        state <= ERROR_STATE;
    end else begin
        state <= next_state;
    end
end


// -------------------------- 状�?�转移组合�?�辑 --------------------------
always @(*) begin
    next_state = state;
    
    if(operand_cd_running && operand_cd_val == 8'd0) begin
    
        next_state = ERROR_STATE;
    end else
    case (state)
        IDLE: begin
            next_state = MENU;
        end
        MENU: begin
            if (btn_press && btn_released) begin
                case (func_sw)
                    FUNC_INPUT: next_state = MATRIX_INPUT;
                    FUNC_GEN:   next_state = MATRIX_GEN;
                    FUNC_SHOW:  next_state = MATRIX_SHOW;
                    FUNC_CALC:  next_state = OP_SELECT;
                    //由于func_sw只有2位，default状态理论上不会触发，但为了完整性，添加default分支
                    default:    next_state = ERROR_STATE;
                endcase
            end
        end
        MATRIX_INPUT: begin
             if (countdown_val == 8'd0 && countdown_started) begin
                next_state = ERROR_STATE;
             end else if (btn_press) begin
               next_state = MENU;
             end
        end
        MATRIX_GEN: begin
            if (btn_press) next_state = MENU;
        end
        MATRIX_SHOW: begin
            if (btn_press) next_state = MENU;
        end
        OP_SELECT: begin
            if(btn_press && op_select_stage ==1'b1 && op_sw > 3'b100)begin
                next_state = ERROR_STATE;
            end
        end
        FINISH: begin
            if (btn_press) next_state = MENU;
        end
        ERROR_STATE: begin
            if (btn_press) next_state = MENU;
        end
        default: next_state = IDLE;
    endcase
end
assign state_out = state;
assign operation_type_out = op_type_buffer;
endmodule