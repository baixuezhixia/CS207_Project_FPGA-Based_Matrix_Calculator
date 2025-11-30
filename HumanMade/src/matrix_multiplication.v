/*******************************************************************************
* Matrix Multiplication Unit
* Description: Implements matrix multiplication operation
* Supports configurable matrix dimensions and data widths
*******************************************************************************/
module matrix_multiplication #(
    parameter MAX_ROWS = 32,
    parameter MAX_COLS = 32,
    parameter DATA_WIDTH = 4,  // Current: 4-bit, Future: 32-bit fixed-point
    parameter ACCUM_WIDTH = 8  // Accumulator width for intermediate results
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
    input wire [DATA_WIDTH-1:0] matrix_b_data,
    output reg [DATA_WIDTH-1:0] result_data,

    // Memory addressing
    output reg [5:0] read_row,
    output reg [5:0] read_col,
    output reg [5:0] write_row,
    output reg [5:0] write_col,
    output reg write_enable
);

    // Internal state registers
    reg [5:0] current_row, current_col, current_k;
    reg [5:0] result_rows, result_cols, common_dim;
    reg [ACCUM_WIDTH-1:0] accumulator;
    reg [5:0] element_counter;
    reg operation_active;
    reg reading_matrix_a, reading_matrix_b;

    // Validate dimensions - inner dimensions must match
    wire valid_dimensions = (cols_a == rows_b);

    // Calculate result matrix dimensions
    always @(*) begin
        result_rows = rows_a;
        result_cols = cols_b;
        common_dim = cols_a;  // == rows_b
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
            current_k <= 6'd0;
            accumulator <= {ACCUM_WIDTH{1'b0}};
            element_counter <= 6'd0;
            operation_active <= 1'b0;
            reading_matrix_a <= 1'b0;
            reading_matrix_b <= 1'b0;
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
                    current_k <= 6'd0;
                    accumulator <= {ACCUM_WIDTH{1'b0}};
                    element_counter <= 6'd0;
                    reading_matrix_a <= 1'b1;
                    reading_matrix_b <= 1'b0;
                    error <= 1'b0;
                end
            end else if (operation_active) begin
                // State machine for matrix multiplication
                if (current_row < result_rows) begin
                    if (current_col < result_cols) begin
                        if (current_k < common_dim) begin
                            // Read elements A[row][k] and B[k][col]
                            if (reading_matrix_a) begin
                                read_row <= current_row;
                                read_col <= current_k;
                                reading_matrix_a <= 1'b0;
                                reading_matrix_b <= 1'b1;
                            end else if (reading_matrix_b) begin
                                read_row <= current_k;
                                read_col <= current_col;
                                reading_matrix_b <= 1'b0;

                                // Accumulate multiplication result
                                accumulator <= accumulator + (matrix_a_data * matrix_b_data);
                                current_k <= current_k + 1'b1;

                                // Prepare for next iteration
                                if (current_k < common_dim - 1'b1) begin
                                    reading_matrix_a <= 1'b1;
                                end
                            end
                        end else begin
                            // Finished accumulating for this result element
                            write_row <= current_row;
                            write_col <= current_col;
                            result_data <= accumulator[DATA_WIDTH-1:0];  // Truncate to output width
                            write_enable <= 1'b1;

                            // Move to next column
                            current_col <= current_col + 1'b1;
                            current_k <= 6'd0;
                            accumulator <= {ACCUM_WIDTH{1'b0}};
                            reading_matrix_a <= 1'b1;

                            element_counter <= element_counter + 1'b1;
                        end
                    end else begin
                        // Move to next row
                        current_row <= current_row + 1'b1;
                        current_col <= 6'd0;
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