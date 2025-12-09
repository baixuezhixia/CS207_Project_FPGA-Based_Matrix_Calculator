/*******************************************************************************
* Matrix Addition Unit
* Description: Implements matrix addition operation
* Supports configurable matrix dimensions and data widths
*******************************************************************************/
module matrix_addition #(
    parameter MAX_ROWS = 32,
    parameter MAX_COLS = 32,
    parameter DATA_WIDTH = 8  // Current: 4-bit, Future: 32-bit fixed-point
)(
    // System signals
    input wire clk, 
    input wire rst_n,

    // Control signals
    input wire start,
    output reg done,
    output reg error,

   
    input wire [5:0] rows_a,
    input wire [5:0] cols_a,
    input wire [5:0] rows_b,
    input wire [5:0] cols_b,
    //matrix dimensions 虽然没啥用但可以验证两个矩阵是否大小相等，注意矩阵最大大小限制
     



    // 新的input和output
    input wire [1:0] matrix_id, // select which matrix
    input wire [3:0] row,
    input wire[3:0] col,
    
    // Matrix data interfaces
    input wire [DATA_WIDTH-1:0] matrix_a_data,
    input wire [DATA_WIDTH-1:0] matrix_b_data,
    output reg [DATA_WIDTH-1:0] result_data,
    // resultdata的位宽肯定只是对应了其中一个元素的大小

    

    // // Memory addressing
    // output reg [5:0] read_row,
    // output reg [5:0] read_col,
    // output reg [5:0] write_row,
    // output reg [5:0] write_col,
    // 使用连续的内存之后需要更改input的内容
   output reg [1:0] matrix_a_id,      // Matrix A ID for memory access
    output reg [1:0] matrix_b_id,      // Matrix B ID for memory access
    output reg [1:0] result_matrix_id, // Result matrix ID for memory access
   output reg [5:0] read_row,         // Current row for reading (6位以支持最大32行)
    output reg [5:0] read_col,         // Current column for reading (6位以支持最大32列)
    output reg [5:0] write_row,        // Current row for writing
    output reg [5:0] write_col,
    output reg write_enable
    
);

    // // Internal state registers
    reg [5:0] current_row, current_col;
    reg [5:0] total_elements;
    reg [5:0] element_counter;
    reg operation_active;

    // Validate dimensions - matrices must have identical dimensions
    wire valid_dimensions = (rows_a == rows_b) && (cols_a == cols_b);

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
          
            write_enable <= 1'b0;

            current_row <= 6'd0;
            current_col <= 6'd0;
            element_counter <= 6'd0;
            operation_active <= 1'b0;

                // 初始化内存访问信号
            matrix_a_id <= 2'd0;
            matrix_b_id <= 2'd1;
            result_matrix_id <= 2'd2;
            read_row <= 6'd0;
            read_col <= 6'd0;
            write_row <= 6'd0;
            write_col <= 6'd0;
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
                    // 这里修改了read和write的row，把他们都初始化为0
                    read_row <= 6'd0;
                    read_col <= 6'd0;
                    write_row <= 6'd0;
                    write_col <= 6'd0;

                    matrix_a_id <= 2'd0;
                    matrix_b_id <= 2'd1;
                    result_matrix_id <= 2'd2;

                end
            end else if (operation_active) begin
                // Process one element per cycle
                if (element_counter < total_elements) begin

                    read_row <= current_row;
                    read_col <= current_col;
                    write_row <= current_row;
                    write_col <= current_col;

                    result_data <= matrix_a_data + matrix_b_data;
                    write_enable <= 1'b1;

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