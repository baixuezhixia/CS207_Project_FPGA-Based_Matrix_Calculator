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
    input wire [3:0] fsm_state,
    input wire [3:0] operation_type,
    output reg operation_done,
    output reg system_error,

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

    // Internal state registers
    reg operation_active;
    reg [1:0] current_matrix_a;
    reg [1:0] current_matrix_b;
    reg [1:0] current_result;
    reg [3:0] current_operation;
    reg error_flag;

    // Matrix selection logic (configurable through external inputs or fixed)
    wire [1:0] ext_matrix_a_select = 2'b00;  // Matrix A
    wire [1:0] ext_matrix_b_select = 2'b01;  // Matrix B
    wire [1:0] ext_result_select   = 2'b10;  // Matrix C (for results)

    // Operation type definitions (match FSM encoding)
    localparam OP_TRANSPOSE   = 4'd0;
    localparam OP_ADD         = 4'd1;
    localparam OP_SCALAR_MUL  = 4'd2;
    localparam OP_MATRIX_MUL  = 4'd3;
    localparam OP_CONV        = 4'd4;

    // Calculate result for scalar multiplication
    wire [DATA_WIDTH-1:0] scalar_result = scalar_value;  // Simple pass-through

    // Status outputs
    assign calc_active = operation_active;
    assign error_state = error_flag;

    // Main control logic - minimal integration
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Reset all signals
            operation_done <= 1'b0;
            system_error <= 1'b0;
            matrix_a_id <= 2'b00;
            matrix_b_id <= 2'b00;
            result_matrix_id <= 2'b00;
            memory_read_en <= 1'b0;
            memory_write_en <= 1'b0;
            op_start <= 1'b0;
            op_select <= 4'd0;
            operation_active <= 1'b0;
            error_flag <= 1'b0;
            current_matrix_a <= 2'b00;
            current_matrix_b <= 2'b00;
            current_result <= 2'b00;
            current_operation <= 4'd0;
        end else begin
            // Default signal values
            operation_done <= 1'b0;
            system_error <= 1'b0;
            op_start <= 1'b0;
            memory_read_en <= 1'b0;
            memory_write_en <= 1'b0;

            // Simple state-based operation control
            case (fsm_state)
                4'd7: begin  // CALC state from FSM
                    if (!operation_active) begin
                        // Start new operation
                        operation_active <= 1'b1;
                        current_operation <= operation_type;
                        op_select <= operation_type;

                        // Select matrices based on operation type
                        case (operation_type)
                            OP_TRANSPOSE: begin
                                // Transpose: A -> B
                                current_matrix_a <= ext_matrix_a_select;
                                current_matrix_b <= ext_matrix_b_select;  // Not used
                                current_result <= ext_result_select;
                            end
                            OP_ADD: begin
                                // Addition: A + B -> C
                                current_matrix_a <= ext_matrix_a_select;
                                current_matrix_b <= ext_matrix_b_select;
                                current_result <= ext_result_select;
                            end
                            OP_SCALAR_MUL: begin
                                // Scalar multiplication: k * A -> B
                                current_matrix_a <= ext_matrix_a_select;
                                current_matrix_b <= ext_matrix_b_select;  // Scalar value
                                current_result <= ext_result_select;
                            end
                            OP_MATRIX_MUL: begin
                                // Matrix multiplication: A * B -> C
                                current_matrix_a <= ext_matrix_a_select;
                                current_matrix_b <= ext_matrix_b_select;
                                current_result <= ext_result_select;
                            end
                            OP_CONV: begin
                                // Convolution: Image * Kernel -> Result
                                current_matrix_a <= ext_matrix_a_select;  // Image
                                current_matrix_b <= ext_matrix_b_select;  // Kernel
                                current_result <= ext_result_select;
                            end
                            default: begin
                                // Invalid operation
                                error_flag <= 1'b1;
                                operation_active <= 1'b0;
                            end
                        endcase

                        // Set matrix IDs
                        matrix_a_id <= current_matrix_a;
                        matrix_b_id <= current_matrix_b;
                        result_matrix_id <= current_result;

                        // Start operation
                        op_start <= 1'b1;
                    end else begin
                        // Wait for operation completion
                        if (op_done) begin
                            operation_active <= 1'b0;
                            operation_done <= 1'b1;
                            op_start <= 1'b0;
                        end
                    end
                end

                4'd8: begin  // ERROR_STATE
                    error_flag <= 1'b1;
                    system_error <= 1'b1;
                end

                default: begin
                    // Idle or other states - reset operation signals
                    operation_active <= 1'b0;
                    error_flag <= 1'b0;
                    op_start <= 1'b0;
                end
            endcase
        end
    end

    // Memory control logic
    always @(*) begin
        // Default memory control signals
        memory_read_en = 1'b0;
        memory_write_en = 1'b0;

        if (operation_active) begin
            case (current_operation)
                OP_TRANSPOSE, OP_ADD, OP_SCALAR_MUL, OP_MATRIX_MUL, OP_CONV: begin
                    // Enable memory operations during calculation
                    // Actual read/write control comes from operation units
                    memory_read_en = 1'b1;  // Always reading during operations
                    memory_write_en = op_done;  // Write when operation completes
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