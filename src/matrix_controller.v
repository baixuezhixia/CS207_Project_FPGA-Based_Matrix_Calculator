/*******************************************************************************
* Matrix Operation Controller
* Description: FSM-based controller for matrix operations
* Coordinates arithmetic units and data flow
*******************************************************************************/

module matrix_controller #(
    parameter DATA_WIDTH = 32,
    parameter MAX_MATRIX_SIZE = 32,
    parameter ADDR_WIDTH = 10
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    // Operation interface
    input wire [7:0] operation_code,      // ADD=0x01, SUB=0x02, MUL=0x03, TRANS=0x04
    input wire start_operation,
    output reg operation_done,
    output reg operation_error,

    // Matrix configuration
    input wire [5:0] matrix_a_rows,
    input wire [5:0] matrix_a_cols,
    input wire [5:0] matrix_b_rows,
    input wire [5:0] matrix_b_cols,

    // Memory interface
    output reg memory_read_enable,
    output reg memory_write_enable,
    output reg [ADDR_WIDTH-1:0] memory_read_addr,
    output reg [ADDR_WIDTH-1:0] memory_write_addr,
    input wire [DATA_WIDTH-1:0] memory_read_data,
    output reg [DATA_WIDTH-1:0] memory_write_data,

    // Arithmetic unit interface
    output reg arithmetic_enable,
    output reg [2:0] arithmetic_op_code,  // 000=ADD, 001=SUB, 010=MUL, 011=DOT
    output reg [DATA_WIDTH-1:0] operand_a,
    output reg [DATA_WIDTH-1:0] operand_b,
    input wire [DATA_WIDTH-1:0] arithmetic_result,
    input wire arithmetic_done,

    // Status signals
    output reg [7:0] current_state_debug,
    output reg [15:0] operation_counter
);

// FSM states
localparam IDLE          = 8'h00;
localparam CHECK_INPUTS  = 8'h01;
localparam LOAD_OPERANDS = 8'h02;
localparam EXECUTE_OP    = 8'h03;
localparam STORE_RESULT  = 8'h04;
localparam UPDATE_INDICES = 8'h05;
localparam DONE          = 8'h06;
localparam ERROR         = 8'h07;

// Operation codes
localparam OP_ADD   = 8'h01;
localparam OP_SUB   = 8'h02;
localparam OP_MUL   = 8'h03;
localparam OP_TRANS = 8'h04;

// Arithmetic operation codes
localparam ARITH_ADD = 3'b000;
localparam ARITH_SUB = 3'b001;
localparam ARITH_MUL = 3'b010;
localparam ARITH_DOT = 3'b011;

// State registers
reg [7:0] current_state, next_state;

// Operation indices
reg [5:0] row_index, col_index, dot_index;
reg [ADDR_WIDTH-1:0] a_addr_offset, b_addr_offset, result_addr_offset;

// Internal signals
reg input_valid;
reg [ADDR_WIDTH-1:0] a_base_addr, b_base_addr, result_base_addr;

// Assign debug outputs
assign current_state_debug = current_state;

// Input validation
always @(*) begin
    input_valid = 1'b0;
    operation_error = 1'b0;

    case (operation_code)
        OP_ADD, OP_SUB: begin
            // For addition/subtraction, matrices must have same dimensions
            if ((matrix_a_rows == matrix_b_rows) && (matrix_a_cols == matrix_b_cols) &&
                (matrix_a_rows > 0) && (matrix_a_rows <= MAX_MATRIX_SIZE) &&
                (matrix_a_cols > 0) && (matrix_a_cols <= MAX_MATRIX_SIZE)) begin
                input_valid = 1'b1;
            end else begin
                operation_error = 1'b1;
            end
        end

        OP_MUL: begin
            // For multiplication, A.cols must equal B.rows
            if ((matrix_a_cols == matrix_b_rows) &&
                (matrix_a_rows > 0) && (matrix_a_rows <= MAX_MATRIX_SIZE) &&
                (matrix_a_cols > 0) && (matrix_a_cols <= MAX_MATRIX_SIZE) &&
                (matrix_b_cols > 0) && (matrix_b_cols <= MAX_MATRIX_SIZE)) begin
                input_valid = 1'b1;
            end else begin
                operation_error = 1'b1;
            end
        end

        OP_TRANS: begin
            // Transposition only requires matrix A
            if ((matrix_a_rows > 0) && (matrix_a_rows <= MAX_MATRIX_SIZE) &&
                (matrix_a_cols > 0) && (matrix_a_cols <= MAX_MATRIX_SIZE)) begin
                input_valid = 1'b1;
            end else begin
                operation_error = 1'b1;
            end
        end

        default: begin
            operation_error = 1'b1;
        end
    endcase
end

// FSM state transition
always @(posedge clk) begin
    if (reset) begin
        current_state <= IDLE;
    end else begin
        current_state <= next_state;
    end
end

// FSM next state logic
always @(*) begin
    next_state = current_state;

    case (current_state)
        IDLE: begin
            if (start_operation && input_valid) begin
                next_state = CHECK_INPUTS;
            end else if (start_operation && operation_error) begin
                next_state = ERROR;
            end
        end

        CHECK_INPUTS: begin
            if (operation_error) begin
                next_state = ERROR;
            end else begin
                next_state = LOAD_OPERANDS;
            end
        end

        LOAD_OPERANDS: begin
            next_state = EXECUTE_OP;
        end

        EXECUTE_OP: begin
            if (arithmetic_done) begin
                next_state = STORE_RESULT;
            end
        end

        STORE_RESULT: begin
            next_state = UPDATE_INDICES;
        end

        UPDATE_INDICES: begin
            // Check if operation is complete
            if (operation_complete) begin
                next_state = DONE;
            end else begin
                next_state = LOAD_OPERANDS;
            end
        end

        DONE: begin
            next_state = IDLE;
        end

        ERROR: begin
            next_state = IDLE;
        end

        default: begin
            next_state = IDLE;
        end
    endcase
end

// Operation complete detection
wire operation_complete;
reg [5:0] max_row, max_col;

always @(*) begin
    case (operation_code)
        OP_ADD, OP_SUB: begin
            max_row = matrix_a_rows;
            max_col = matrix_a_cols;
        end

        OP_MUL: begin
            max_row = matrix_a_rows;
            max_col = matrix_b_cols;
        end

        OP_TRANS: begin
            max_row = matrix_a_cols;
            max_col = matrix_a_rows;
        end

        default: begin
            max_row = 0;
            max_col = 0;
        end
    endcase
end

assign operation_complete = (row_index >= max_row) || (col_index >= max_col);

// FSM output logic
always @(posedge clk) begin
    if (reset) begin
        operation_done <= 1'b0;
        operation_error <= 1'b0;
        memory_read_enable <= 1'b0;
        memory_write_enable <= 1'b0;
        arithmetic_enable <= 1'b0;
        row_index <= 6'd0;
        col_index <= 6'd0;
        dot_index <= 6'd0;
        operation_counter <= 16'd0;
    end else begin
        // Default assignments
        operation_done <= 1'b0;
        memory_read_enable <= 1'b0;
        memory_write_enable <= 1'b0;
        arithmetic_enable <= 1'b0;

        case (current_state)
            IDLE: begin
                row_index <= 6'd0;
                col_index <= 6'd0;
                dot_index <= 6'd0;
                operation_counter <= 16'd0;
            end

            LOAD_OPERANDS: begin
                // Load operands based on operation type
                case (operation_code)
                    OP_ADD, OP_SUB, OP_TRANS: begin
                        // Load single element for element-wise operations
                        memory_read_enable <= 1'b1;
                        memory_read_addr <= a_base_addr + calculate_address(row_index, col_index, matrix_a_cols);
                        operand_a <= memory_read_data;

                        if (operation_code != OP_TRANS) begin
                            memory_read_addr <= b_base_addr + calculate_address(row_index, col_index, matrix_b_cols);
                            operand_b <= memory_read_data;
                        end
                    end

                    OP_MUL: begin
                        // Load elements for dot product
                        memory_read_enable <= 1'b1;
                        memory_read_addr <= a_base_addr + calculate_address(row_index, dot_index, matrix_a_cols);
                        operand_a <= memory_read_data;

                        memory_read_addr <= b_base_addr + calculate_address(dot_index, col_index, matrix_b_cols);
                        operand_b <= memory_read_data;
                    end
                endcase
            end

            EXECUTE_OP: begin
                arithmetic_enable <= 1'b1;
                arithmetic_op_code <= get_arithmetic_op_code(operation_code);
                operation_counter <= operation_counter + 1;
            end

            STORE_RESULT: begin
                memory_write_enable <= 1'b1;
                memory_write_addr <= result_base_addr + calculate_address(row_index, col_index, max_col);
                memory_write_data <= arithmetic_result;
            end

            UPDATE_INDICES: begin
                // Update indices based on operation type
                case (operation_code)
                    OP_ADD, OP_SUB, OP_TRANS: begin
                        col_index <= col_index + 1;
                        if (col_index >= max_col) begin
                            col_index <= 6'd0;
                            row_index <= row_index + 1;
                        end
                    end

                    OP_MUL: begin
                        dot_index <= dot_index + 1;
                        if (dot_index >= matrix_a_cols) begin
                            dot_index <= 6'd0;
                            col_index <= col_index + 1;
                            if (col_index >= matrix_b_cols) begin
                                col_index <= 6'd0;
                                row_index <= row_index + 1;
                            end
                        end
                    end
                endcase
            end

            DONE: begin
                operation_done <= 1'b1;
            end

            ERROR: begin
                operation_error <= 1'b1;
            end
        endcase
    end
end

// Address calculation function
function [ADDR_WIDTH-1:0] calculate_address;
    input [5:0] row, col, num_cols;
    begin
        calculate_address = row * num_cols + col;
    end
endfunction

// Get arithmetic operation code
function [2:0] get_arithmetic_op_code;
    input [7:0] op_code;
    begin
        case (op_code)
            OP_ADD: get_arithmetic_op_code = ARITH_ADD;
            OP_SUB: get_arithmetic_op_code = ARITH_SUB;
            OP_MUL: get_arithmetic_op_code = ARITH_DOT;
            OP_TRANS: get_arithmetic_op_code = ARITH_ADD; // Just pass through
            default: get_arithmetic_op_code = ARITH_ADD;
        endcase
    end
endfunction

// Base address setup
always @(posedge clk) begin
    if (reset) begin
        a_base_addr <= 0;
        b_base_addr <= 0;
        result_base_addr <= 0;
    end else if (current_state == IDLE && start_operation) begin
        // These would come from the memory module in real implementation
        a_base_addr <= 0; // matrix_a_start_addr
        b_base_addr <= 16; // matrix_b_start_addr (example)
        result_base_addr <= 32; // matrix_result_start_addr (example)
    end
end

endmodule