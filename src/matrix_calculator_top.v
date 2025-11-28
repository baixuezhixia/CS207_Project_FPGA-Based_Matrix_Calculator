/*******************************************************************************
* Matrix Calculator Top Level
* Description: Top-level integration of all matrix calculator modules
* Coordinates memory, controller, arithmetic units, and UART interface
*******************************************************************************/

// 系统开机后进入主菜单供用户选择具体功能：1. 矩阵输入及存储，2. 矩阵生成及存储，3. 矩阵
// 展示，4. 矩阵运算。每种模式结束后可以选择继续停留在该模式下，也可以选择返回到主菜单。
// memory 要逐元素写入，在memory内部设置一个指针 用来指向当前写入的位置 以便实现覆盖功能
// 对于计算功能 这里不对memory写出提出太高要求 根据提供地址逐位输出

// Memory最好设计的简单一点 然后上边有控制数据流动的板块作为大脑

module matrix_calculator_top #(
    parameter DATA_WIDTH = 32,
    parameter MAX_MATRIX_SIZE = 32,
    parameter ADDR_WIDTH = 10,
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD_RATE = 115200
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    // UART interface
    input wire uart_rx,
    output wire uart_tx,

    // Status LEDs (optional)
    output wire [3:0] status_leds,
    output wire operation_done_led,
    output wire error_led,

    // Debug interface (optional)
    output wire [7:0] debug_state,
    output wire [15:0] debug_counter
);

// Internal signals for module interconnection
wire [7:0] operation_code;
wire start_operation;
wire operation_done;
wire operation_error;

// Matrix configuration
wire [5:0] matrix_a_rows, matrix_a_cols;
wire [5:0] matrix_b_rows, matrix_b_cols;

// Memory interface signals
wire memory_read_enable_a, memory_write_enable_a;
wire [ADDR_WIDTH-1:0] memory_read_addr_a, memory_write_addr_a;
wire [DATA_WIDTH-1:0] memory_read_data_a, memory_write_data_a;

wire memory_read_enable_b, memory_write_enable_b;
wire [ADDR_WIDTH-1:0] memory_read_addr_b, memory_write_addr_b;
wire [DATA_WIDTH-1:0] memory_read_data_b, memory_write_data_b;

// Arithmetic unit signals
wire arithmetic_enable;
wire [2:0] arithmetic_op_code;
wire [DATA_WIDTH-1:0] arithmetic_operand_a, arithmetic_operand_b;
wire [DATA_WIDTH-1:0] arithmetic_result;
wire arithmetic_done;

// Data path signals
wire data_path_enable;
wire pipeline_stall;
wire [DATA_WIDTH-1:0] data_path_result;

// UART interface signals
wire [7:0] command_operation, command_data_type;
wire [5:0] command_matrix_a_rows, command_matrix_a_cols;
wire [5:0] command_matrix_b_rows, command_matrix_b_cols;
wire command_valid;
wire command_ready;

wire [7:0] response_status;
wire response_valid;
wire response_ready;

// Memory base addresses
wire [ADDR_WIDTH-1:0] matrix_a_start_addr;
wire [ADDR_WIDTH-1:0] matrix_b_start_addr;
wire [ADDR_WIDTH-1:0] matrix_result_start_addr;
wire memory_ready;

// Status signals
wire uart_rx_active, uart_tx_active;
wire uart_rx_error, uart_tx_error;

// Internal state registers
reg [3:0] system_state;
reg [15:0] operation_counter;
reg [31:0] cycle_counter;

// System states
localparam SYS_IDLE = 4'd0;
localparam SYS_LOAD_DATA = 4'd1;
localparam SYS_EXECUTE = 4'd2;
localparam SYS_STORE_RESULT = 4'd3;
localparam SYS_SEND_RESPONSE = 4'd4;

// Instantiate UART Interface
uart_interface #(
    .CLK_FREQ(CLK_FREQ),
    .BAUD_RATE(BAUD_RATE),
    .FIFO_DEPTH(32),
    .FIFO_ADDR_WIDTH(5)
) uart_inst (
    .clk(clk),
    .reset(reset),
    .rx(uart_rx),
    .tx(uart_tx),
    .command_operation(command_operation),
    .command_matrix_a_rows(command_matrix_a_rows),
    .command_matrix_a_cols(command_matrix_a_cols),
    .command_matrix_b_rows(command_matrix_b_rows),
    .command_matrix_b_cols(command_matrix_b_cols),
    .command_data_type(command_data_type),
    .command_valid(command_valid),
    .command_ready(command_ready),
    .response_status(response_status),
    .response_valid(response_valid),
    .response_ready(response_ready),
    .rx_active(uart_rx_active),
    .tx_active(uart_tx_active),
    .rx_error(uart_rx_error),
    .tx_error(uart_tx_error),
    .rx_byte_counter(),
    .tx_byte_counter()
);

// Instantiate Matrix Memory
matrix_memory #(
    .DATA_WIDTH(DATA_WIDTH),
    .MAX_MATRIX_SIZE(MAX_MATRIX_SIZE),
    .ADDR_WIDTH(ADDR_WIDTH)
) memory_inst (
    .clk(clk),
    .reset(reset),
    // Port A - connected to data path
    .port_a_write_enable(memory_write_enable_a),
    .port_a_write_addr(memory_write_addr_a),
    .port_a_write_data(memory_write_data_a),
    .port_a_read_enable(memory_read_enable_a),
    .port_a_read_addr(memory_read_addr_a),
    .port_a_read_data(memory_read_data_a),
    // Port B - connected to controller
    .port_b_write_enable(memory_write_enable_b),
    .port_b_write_addr(memory_write_addr_b),
    .port_b_write_data(memory_write_data_b),
    .port_b_read_enable(memory_read_enable_b),
    .port_b_read_addr(memory_read_addr_b),
    .port_b_read_data(memory_read_data_b),
    // Matrix configuration
    .matrix_a_rows(matrix_a_rows),
    .matrix_a_cols(matrix_a_cols),
    .matrix_b_rows(matrix_b_rows),
    .matrix_b_cols(matrix_b_cols),
    // Status
    .memory_ready(memory_ready),
    .matrix_a_start_addr(matrix_a_start_addr),
    .matrix_b_start_addr(matrix_b_start_addr),
    .matrix_result_start_addr(matrix_result_start_addr)
);

// Instantiate Matrix Controller
matrix_controller #(
    .DATA_WIDTH(DATA_WIDTH),
    .MAX_MATRIX_SIZE(MAX_MATRIX_SIZE),
    .ADDR_WIDTH(ADDR_WIDTH)
) controller_inst (
    .clk(clk),
    .reset(reset),
    .operation_code(command_operation),
    .start_operation(start_operation),
    .operation_done(operation_done),
    .operation_error(operation_error),
    .matrix_a_rows(command_matrix_a_rows),
    .matrix_a_cols(command_matrix_a_cols),
    .matrix_b_rows(command_matrix_b_rows),
    .matrix_b_cols(command_matrix_b_cols),
    // Memory interface
    .memory_read_enable(memory_read_enable_b),
    .memory_write_enable(memory_write_enable_b),
    .memory_read_addr(memory_read_addr_b),
    .memory_write_addr(memory_write_addr_b),
    .memory_read_data(memory_read_data_b),
    .memory_write_data(memory_write_data_b),
    // Arithmetic interface
    .arithmetic_enable(arithmetic_enable),
    .arithmetic_op_code(arithmetic_op_code),
    .operand_a(arithmetic_operand_a),
    .operand_b(arithmetic_operand_b),
    .arithmetic_result(arithmetic_result),
    .arithmetic_done(arithmetic_done),
    // Debug
    .current_state_debug(debug_state),
    .operation_counter(debug_counter)
);

// Instantiate Arithmetic Unit
matrix_arithmetic #(
    .DATA_WIDTH(DATA_WIDTH),
    .FRACTIONAL_BITS(16)
) arithmetic_inst (
    .clk(clk),
    .reset(reset),
    .enable(arithmetic_enable),
    .operation_code(arithmetic_op_code),
    .done(arithmetic_done),
    .operand_a(arithmetic_operand_a),
    .operand_b(arithmetic_operand_b),
    .result(arithmetic_result),
    .dot_product_mode(command_operation == 8'h03), // Multiplication mode
    .dot_product_reset(1'b0),
    .dot_product_accumulator(),
    .overflow(),
    .underflow()
);

// Instantiate Data Path
// data_path #(
//     .DATA_WIDTH(DATA_WIDTH),
//     .MAX_MATRIX_SIZE(MAX_MATRIX_SIZE),
//     .ADDR_WIDTH(ADDR_WIDTH)
// ) data_path_inst (
//     .clk(clk),
//     .reset(reset),
//     .operation_type(command_operation[2:0]),
//     .data_path_enable(data_path_enable),
//     .pipeline_stall(pipeline_stall),
//     .data_path_ready(data_path_ready),
//     // Memory connections would go here
//     .memory_data_a(memory_read_data_a),
//     .memory_data_b(memory_read_data_b),
//     .memory_data_result(arithmetic_result),
//     .memory_write_data(memory_write_data_a),
//     // Arithmetic connections
//     .arithmetic_result(arithmetic_result),
//     .arithmetic_operand_a(arithmetic_operand_a),
//     .arithmetic_operand_b(arithmetic_operand_b),
//     // Address connections
//     .addr_a(memory_read_addr_a),
//     .addr_b(memory_read_addr_b),
//     .addr_result(memory_write_addr_a),
//     .memory_read_addr(memory_read_addr_a),
//     .memory_write_addr(memory_write_addr_a)
// );

// Simplified connections for initial implementation
assign memory_read_enable_a = memory_read_enable_b;
assign memory_read_addr_a = memory_read_addr_b;
assign memory_write_enable_a = memory_write_enable_b;
assign memory_write_addr_a = memory_write_addr_b;
assign memory_write_data_a = memory_write_data_b;

// System control FSM
always @(posedge clk) begin
    if (reset) begin
        system_state <= SYS_IDLE;
        start_operation <= 1'b0;
        operation_counter <= 16'd0;
        cycle_counter <= 32'd0;
    end else begin
        cycle_counter <= cycle_counter + 1;

        case (system_state)
            SYS_IDLE: begin
                start_operation <= 1'b0;

                if (command_valid && memory_ready) begin
                    // Accept command and configure matrices
                    matrix_a_rows <= command_matrix_a_rows;
                    matrix_a_cols <= command_matrix_a_cols;
                    matrix_b_rows <= command_matrix_b_rows;
                    matrix_b_cols <= command_matrix_b_cols;

                    system_state <= SYS_LOAD_DATA;
                    command_ready <= 1'b1;
                end else begin
                    command_ready <= 1'b0;
                end
            end

            SYS_LOAD_DATA: begin
                command_ready <= 1'b0;
                // In a complete implementation, this would handle data loading
                // For now, we'll proceed directly to execution
                system_state <= SYS_EXECUTE;
            end

            SYS_EXECUTE: begin
                start_operation <= 1'b1;

                if (operation_done) begin
                    start_operation <= 1'b0;
                    operation_counter <= operation_counter + 1;
                    system_state <= SYS_STORE_RESULT;
                end else if (operation_error) begin
                    start_operation <= 1'b0;
                    system_state <= SYS_SEND_RESPONSE;
                end
            end

            SYS_STORE_RESULT: begin
                // In a complete implementation, this would handle result storage
                system_state <= SYS_SEND_RESPONSE;
            end

            SYS_SEND_RESPONSE: begin
                // Send response back via UART
                response_status <= operation_error ? 8'h01 : 8'h00; // Error or success
                response_valid <= 1'b1;

                if (response_ready) begin
                    response_valid <= 1'b0;
                    system_state <= SYS_IDLE;
                end
            end

            default: begin
                system_state <= SYS_IDLE;
            end
        endcase
    end
end

// Status LED assignments
assign status_leds[0] = system_state[0];
assign status_leds[1] = system_state[1];
assign status_leds[2] = uart_rx_active;
assign status_leds[3] = uart_tx_active;
assign operation_done_led = operation_done;
assign error_led = operation_error || uart_rx_error || uart_tx_error;

// Debug outputs
// assign debug_state = current_state_debug;
// assign debug_counter = operation_counter;

// Simple debug outputs for now
assign debug_state = {4'h0, system_state};
assign debug_counter = operation_counter;

endmodule

/*******************************************************************************
* Clock Divider Module (if needed for slower operations)
*******************************************************************************/

module clock_divider #(
    parameter DIVISOR = 2
)(
    input wire clk,
    input wire reset,
    output reg divided_clk
);

reg [$clog2(DIVISOR)-1:0] counter;

always @(posedge clk) begin
    if (reset) begin
        counter <= 0;
        divided_clk <= 1'b0;
    end else begin
        if (counter == DIVISOR - 1) begin
            counter <= 0;
            divided_clk <= ~divided_clk;
        end else begin
            counter <= counter + 1;
        end
    end
end

endmodule

/*******************************************************************************
* Reset Synchronizer Module
*******************************************************************************/

module reset_synchronizer (
    input wire clk,
    input wire async_reset,
    output reg sync_reset
);

reg [1:0] reset_shift;

always @(posedge clk) begin
    reset_shift[0] <= async_reset;
    reset_shift[1] <= reset_shift[0];
    sync_reset <= reset_shift[1];
end

endmodule