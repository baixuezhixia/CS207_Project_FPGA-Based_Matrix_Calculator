/*******************************************************************************
* Matrix Arithmetic Units
* Description: Arithmetic operations for matrix calculations
* Supports: Addition, Subtraction, Multiplication, Dot product accumulation
*******************************************************************************/

module matrix_arithmetic #(
    parameter DATA_WIDTH = 32,
    parameter FRACTIONAL_BITS = 16  // Fixed point format: 16.16
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    // Control interface
    input wire enable,
    input wire [2:0] operation_code,  // 000=ADD, 001=SUB, 010=MUL, 011=DOT
    output reg done,

    // Data interface
    input wire [DATA_WIDTH-1:0] operand_a,
    input wire [DATA_WIDTH-1:0] operand_b,
    output reg [DATA_WIDTH-1:0] result,

    // Dot product accumulation
    input wire dot_product_mode,      // 1=accumulate dot product
    input wire dot_product_reset,     // Reset accumulator
    output reg [DATA_WIDTH-1:0] dot_product_accumulator,

    // Status signals
    output reg overflow,
    output reg underflow
);

// Operation codes
localparam ARITH_ADD = 3'b000;
localparam ARITH_SUB = 3'b001;
localparam ARITH_MUL = 3'b010;
localparam ARITH_DOT = 3'b011;

// Internal signals
reg [DATA_WIDTH-1:0] add_result;
reg [DATA_WIDTH-1:0] sub_result;
reg [2*DATA_WIDTH-1:0] mul_result_full;
reg [DATA_WIDTH-1:0] mul_result;

// Pipeline registers
reg [2:0] operation_pipe;
reg [DATA_WIDTH-1:0] operand_a_pipe, operand_b_pipe;
reg enable_pipe;

// Overflow/underflow detection
wire add_overflow, add_underflow;
wire sub_overflow, sub_underflow;
wire mul_overflow, mul_underflow;

// Integer part width
localparam INTEGER_BITS = DATA_WIDTH - FRACTIONAL_BITS;

// Addition result with overflow detection
assign add_result = operand_a + operand_b;
assign add_overflow = (operand_a[DATA_WIDTH-1] == operand_b[DATA_WIDTH-1]) &&
                      (add_result[DATA_WIDTH-1] != operand_a[DATA_WIDTH-1]);
assign add_underflow = 0; // Underflow not possible in addition

// Subtraction result with overflow detection
assign sub_result = operand_a - operand_b;
assign sub_overflow = (operand_a[DATA_WIDTH-1] != operand_b[DATA_WIDTH-1]) &&
                      (sub_result[DATA_WIDTH-1] != operand_a[DATA_WIDTH-1]);
assign sub_underflow = 0; // Underflow not possible in subtraction

// Multiplication result (fixed-point)
assign mul_result_full = $signed(operand_a) * $signed(operand_b);
assign mul_result = mul_result_full[DATA_WIDTH+FRACTIONAL_BITS-1:FRACTIONAL_BITS]; // Take middle bits
assign mul_overflow = (mul_result_full[2*DATA_WIDTH-1:DATA_WIDTH+FRACTIONAL_BITS] != 0) ||
                      (mul_result_full[FRACTIONAL_BITS-1:0] != 0); // Check for precision loss
assign mul_underflow = 0;

// Pipeline stage 1: Register inputs
always @(posedge clk) begin
    if (reset) begin
        operation_pipe <= 3'b000;
        operand_a_pipe <= 32'h0;
        operand_b_pipe <= 32'h0;
        enable_pipe <= 1'b0;
    end else begin
        operation_pipe <= operation_code;
        operand_a_pipe <= operand_a;
        operand_b_pipe <= operand_b;
        enable_pipe <= enable;
    end
end

// Pipeline stage 2: Execute operations
always @(posedge clk) begin
    if (reset) begin
        result <= 32'h0;
        done <= 1'b0;
        overflow <= 1'b0;
        underflow <= 1'b0;
        dot_product_accumulator <= 32'h0;
    end else begin
        done <= 1'b0;

        if (enable_pipe) begin
            // Reset overflow/underflow flags
            overflow <= 1'b0;
            underflow <= 1'b0;

            case (operation_pipe)
                ARITH_ADD: begin
                    result <= add_result;
                    overflow <= add_overflow;
                    underflow <= add_underflow;
                    done <= 1'b1;
                end

                ARITH_SUB: begin
                    result <= sub_result;
                    overflow <= sub_overflow;
                    underflow <= sub_underflow;
                    done <= 1'b1;
                end

                ARITH_MUL: begin
                    result <= mul_result;
                    overflow <= mul_overflow;
                    underflow <= mul_underflow;
                    done <= 1'b1;
                end

                ARITH_DOT: begin
                    // Dot product accumulation
                    if (dot_product_reset) begin
                        dot_product_accumulator <= operand_a_pipe; // Start with first element
                    end else if (dot_product_mode) begin
                        dot_product_accumulator <= dot_product_accumulator + mul_result;
                    end else begin
                        dot_product_accumulator <= mul_result; // First multiplication
                    end
                    result <= dot_product_accumulator;
                    overflow <= mul_overflow;
                    underflow <= mul_underflow;
                    done <= dot_product_mode ? 1'b0 : 1'b1; // Done after first multiplication
                end

                default: begin
                    result <= 32'h0;
                    done <= 1'b1;
                end
            endcase
        end
    end
end

// Saturation logic for overflow protection
always @(*) begin
    if (overflow) begin
        case (operation_pipe)
            ARITH_ADD: begin
                if (operand_a_pipe[DATA_WIDTH-1] == 1'b0) begin
                    // Positive overflow
                    result = {1'b0, {(DATA_WIDTH-1){1'b1}}}; // Max positive value
                end else begin
                    // Negative overflow
                    result = {1'b1, {(DATA_WIDTH-1){1'b0}}}; // Max negative value
                end
            end

            ARITH_SUB: begin
                if (operand_a_pipe[DATA_WIDTH-1] == 1'b0) begin
                    // Positive overflow
                    result = {1'b0, {(DATA_WIDTH-1){1'b1}}}; // Max positive value
                end else begin
                    // Negative overflow
                    result = {1'b1, {(DATA_WIDTH-1){1'b0}}}; // Max negative value
                end
            end

            ARITH_MUL, ARITH_DOT: begin
                // For multiplication, saturate to max/min values
                if (mul_result_full[2*DATA_WIDTH-1] == 1'b0) begin
                    result = {1'b0, {(DATA_WIDTH-1){1'b1}}}; // Max positive value
                end else begin
                    result = {1'b1, {(DATA_WIDTH-1){1'b0}}}; // Max negative value
                end
            end

            default: result = 32'h0;
        endcase
    end
end

endmodule

/*******************************************************************************
* Fixed Point Arithmetic Helper Functions
*******************************************************************************/

// Convert integer to fixed-point format
function [31:0] int_to_fixed;
    input [15:0] integer_value;
    begin
        int_to_fixed = {integer_value, 16'h0000}; // Shift left by 16 bits
    end
endfunction

// Convert fixed-point to integer (truncate)
function [15:0] fixed_to_int;
    input [31:0] fixed_value;
    begin
        fixed_to_int = fixed_value[31:16]; // Take upper 16 bits
    end
endfunction

// Convert float to fixed-point (simplified)
function [31:0] float_to_fixed;
    input real float_value;
    begin
        float_to_fixed = $rtoi(float_value * 65536.0); // Multiply by 2^16
    end
endfunction

// Convert fixed-point to float (simplified)
function real fixed_to_float;
    input [31:0] fixed_value;
    begin
        fixed_to_float = $itor(fixed_value) / 65536.0; // Divide by 2^16
    end
endfunction