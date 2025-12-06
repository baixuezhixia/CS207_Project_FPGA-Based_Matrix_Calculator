/*******************************************************************************
* Scalar Multiplication Unit
* Description: Implements scalar multiplication of a matrix
* Supports configurable matrix dimensions and data widths
*******************************************************************************/
module scalar_multiplication #(
    parameter MAX_ROWS = 32,
    parameter MAX_COLS = 32,
    parameter DATA_WIDTH = 4,  // Current: 4-bit, Future: 32-bit fixed-point
    parameter SCALAR_WIDTH = 4  // Scalar value width
)(
    // System signals
    input wire clk,
    input wire rst_n,

    // Control signals
    input wire start,
    output reg done,
    output reg error,

    // Matrix dimensions
    input wire [5:0] rows_a,
    input wire [5:0] cols_a,
    input wire [5:0] rows_b,
    input wire [5:0] cols_b,

    // Matrix data interfaces
    input wire [DATA_WIDTH-1:0] matrix_a_data,
    input wire [DATA_WIDTH-1:0] matrix_b_data,  // Scalar value
    output reg [DATA_WIDTH-1:0] result_data,

    // Memory addressing
    output reg [5:0] read_row,
    output reg [5:0] read_col,
    output reg [5:0] write_row,
    output reg [5:0] write_col,
    output reg write_enable
);

    // Internal state registers
    reg [5:0] current_row, current_col;
    reg [5:0] total_elements;
    reg [5:0] element_counter;
    reg operation_active;

    // Validate dimensions - for scalar multiplication, output should match input
    wire valid_dimensions = (rows_b == 1) && (cols_b == 1);  // Scalar is 1x1

    // Calculate total elements to process
    always @(*) begin
        total_elements = rows_a * cols_a;
    end

    // Operation state machine
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Reset all signals
            done <= 1'b0;
            error <= 1'b0;
            result_data <= {DATA_WIDTH{1'b0}};
            read_row <= 6'd0;
            read_col <= 6'd0;
            write_row <= 6'd0;
            write_col <= 6'd0;
            write_enable <= 1'b0;

            current_row <= 6'd0;
            current_col <= 6'd0;
            element_counter <= 6'd0;
            operation_active <= 1'b0;
        end else begin
            // Default signal values
            done <= 1'b0;
            write_enable <= 1'b0;

            if (start && !operation_active) begin
                // Start operation
                if (!valid_dimensions) begin
                    error <= 1'b1;
                end else begin
                    operation_active <= 1'b1;
                    current_row <= 6'd0;
                    current_col <= 6'd0;
                    element_counter <= 6'd0;
                    error <= 1'b0;
                end
            end else if (operation_active) begin
                // Process one element per cycle
                if (element_counter < total_elements) begin
                    // Read from matrix A and scalar value
                    read_row <= current_row;
                    read_col <= current_col;

                    // Write result to same position
                    write_row <= current_row;
                    write_col <= current_col;

                    // Perform scalar multiplication
                    result_data <= matrix_a_data * matrix_b_data;
                    write_enable <= 1'b1;

                    // Update counters
                    element_counter <= element_counter + 1'b1;

                    // Move to next element
                    if (current_col == cols_a - 1'b1) begin
                        current_col <= 6'd0;
                        current_row <= current_row + 1'b1;
                    end else begin
                        current_col <= current_col + 1'b1;
                    end
                end else begin
                    // Operation complete
                    operation_active <= 1'b0;
                    done <= 1'b1;
                end
            end
        end
    end

endmodule