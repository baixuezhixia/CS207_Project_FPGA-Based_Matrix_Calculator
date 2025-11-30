/*******************************************************************************
* Matrix Convolution Unit
* Description: Implements 2D convolution operation for bonus feature
* Hardcoded 10x12 input image, 3x3 kernel, produces 8x10 output
*******************************************************************************/
module matrix_convolution #(
    parameter DATA_WIDTH = 4,          // 4-bit pixel values (0-9)
    parameter KERNEL_SIZE = 3,         // 3x3 kernel
    parameter INPUT_ROWS = 10,         // Hardcoded input dimensions
    parameter INPUT_COLS = 12,
    parameter OUTPUT_ROWS = 8,         // Output dimensions with stride=1
    parameter OUTPUT_COLS = 10,
    parameter ACCUM_WIDTH = 12         // Accumulator for convolution sum
)(
    // System signals
    input wire clk,
    input wire rst_n,

    // Control signals
    input wire start,
    output reg done,
    output reg error,

    // Matrix dimensions (for compatibility with standard interface)
    input wire [5:0] rows_a,
    input wire [5:0] cols_a,
    input wire [5:0] rows_b,
    input wire [5:0] cols_b,

    // Matrix data interfaces
    input wire [DATA_WIDTH-1:0] matrix_a_data,  // Input image pixel
    input wire [DATA_WIDTH-1:0] matrix_b_data,  // Kernel value
    output reg [DATA_WIDTH-1:0] result_data,

    // Memory addressing
    output reg [5:0] read_row,
    output reg [5:0] read_col,
    output reg [5:0] write_row,
    output reg [5:0] write_col,
    output reg write_enable,

    // Performance monitoring
    output reg [31:0] cycle_count,
    output reg counting_active
);

    // Input image ROM - hardcoded 10x12 matrix
    reg [DATA_WIDTH-1:0] input_image [0:INPUT_ROWS-1][0:INPUT_COLS-1];

    // Kernel storage - 3x3 matrix
    reg [DATA_WIDTH-1:0] kernel [0:KERNEL_SIZE-1][0:KERNEL_SIZE-1];

    // Internal state registers
    reg [5:0] output_row, output_col;
    reg [5:0] kernel_row, kernel_col;
    reg [ACCUM_WIDTH-1:0] convolution_sum;
    reg [5:0] elements_processed;
    reg operation_active;
    reg loading_kernel;
    reg processing_convolution;

    // Validate dimensions
    wire valid_dimensions = (rows_a == 1) && (cols_a == 1) &&
                           (rows_b == KERNEL_SIZE) && (cols_b == KERNEL_SIZE);

    // Initialize hardcoded input image (same as project specification)
    initial begin
        // Row 1: 372905184632
        input_image[0][0] = 4'd3; input_image[0][1] = 4'd7; input_image[0][2] = 4'd2;
        input_image[0][3] = 4'd9; input_image[0][4] = 4'd0; input_image[0][5] = 4'd5;
        input_image[0][6] = 4'd1; input_image[0][7] = 4'd8; input_image[0][8] = 4'd4;
        input_image[0][9] = 4'd6; input_image[0][10] = 4'd3; input_image[0][11] = 4'd2;

        // Row 2: 816473905281
        input_image[1][0] = 4'd8; input_image[1][1] = 4'd1; input_image[1][2] = 4'd6;
        input_image[1][3] = 4'd4; input_image[1][4] = 4'd7; input_image[1][5] = 4'd3;
        input_image[1][6] = 4'd9; input_image[1][7] = 4'd0; input_image[1][8] = 4'd5;
        input_image[1][9] = 4'd2; input_image[1][10] = 4'd8; input_image[1][11] = 4'd1;

        // Row 3: 490268357149
        input_image[2][0] = 4'd4; input_image[2][1] = 4'd9; input_image[2][2] = 4'd0;
        input_image[2][3] = 4'd2; input_image[2][4] = 4'd6; input_image[2][5] = 4'd8;
        input_image[2][6] = 4'd3; input_image[2][7] = 4'd5; input_image[2][8] = 4'd7;
        input_image[2][9] = 4'd1; input_image[2][10] = 4'd4; input_image[2][11] = 4'd9;

        // Row 4: 738514920673
        input_image[3][0] = 4'd7; input_image[3][1] = 4'd3; input_image[3][2] = 4'd8;
        input_image[3][3] = 4'd5; input_image[3][4] = 4'd1; input_image[3][5] = 4'd4;
        input_image[3][6] = 4'd9; input_image[3][7] = 4'd2; input_image[3][8] = 4'd0;
        input_image[3][9] = 4'd6; input_image[3][10] = 4'd7; input_image[3][11] = 4'd3;

        // Row 5: 264087531924
        input_image[4][0] = 4'd2; input_image[4][1] = 4'd6; input_image[4][2] = 4'd4;
        input_image[4][3] = 4'd0; input_image[4][4] = 4'd8; input_image[4][5] = 4'd7;
        input_image[4][6] = 4'd5; input_image[4][7] = 4'd3; input_image[4][8] = 4'd1;
        input_image[4][9] = 4'd9; input_image[4][10] = 4'd2; input_image[4][11] = 4'd4;

        // Row 6: 907352864190
        input_image[5][0] = 4'd9; input_image[5][1] = 4'd0; input_image[5][2] = 4'd7;
        input_image[5][3] = 4'd3; input_image[5][4] = 4'd5; input_image[5][5] = 4'd2;
        input_image[5][6] = 4'd8; input_image[5][7] = 4'd6; input_image[5][8] = 4'd4;
        input_image[5][9] = 4'd1; input_image[5][10] = 4'd9; input_image[5][11] = 4'd0;

        // Row 7: 581649273058
        input_image[6][0] = 4'd5; input_image[6][1] = 4'd8; input_image[6][2] = 4'd1;
        input_image[6][3] = 4'd6; input_image[6][4] = 4'd4; input_image[6][5] = 4'd9;
        input_image[6][6] = 4'd2; input_image[6][7] = 4'd7; input_image[6][8] = 4'd3;
        input_image[6][9] = 4'd0; input_image[6][10] = 4'd5; input_image[6][11] = 4'd8;

        // Row 8: 149270685314
        input_image[7][0] = 4'd1; input_image[7][1] = 4'd4; input_image[7][2] = 4'd9;
        input_image[7][3] = 4'd2; input_image[7][4] = 4'd7; input_image[7][5] = 4'd0;
        input_image[7][6] = 4'd6; input_image[7][7] = 4'd8; input_image[7][8] = 4'd5;
        input_image[7][9] = 4'd3; input_image[7][10] = 4'd1; input_image[7][11] = 4'd4;

        // Row 9: 625831749062
        input_image[8][0] = 4'd6; input_image[8][1] = 4'd2; input_image[8][2] = 4'd5;
        input_image[8][3] = 4'd8; input_image[8][4] = 4'd3; input_image[8][5] = 4'd1;
        input_image[8][6] = 4'd7; input_image[8][7] = 4'd4; input_image[8][8] = 4'd9;
        input_image[8][9] = 4'd0; input_image[8][10] = 4'd6; input_image[8][11] = 4'd2;

        // Row 10: 073956418207
        input_image[9][0] = 4'd0; input_image[9][1] = 4'd7; input_image[9][2] = 4'd3;
        input_image[9][3] = 4'd9; input_image[9][4] = 4'd5; input_image[9][5] = 4'd6;
        input_image[9][6] = 4'd4; input_image[9][7] = 4'd1; input_image[9][8] = 4'd8;
        input_image[9][9] = 4'd2; input_image[9][10] = 4'd0; input_image[9][11] = 4'd7;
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

            output_row <= 6'd0;
            output_col <= 6'd0;
            kernel_row <= 6'd0;
            kernel_col <= 6'd0;
            convolution_sum <= {ACCUM_WIDTH{1'b0}};
            elements_processed <= 6'd0;
            operation_active <= 1'b0;
            loading_kernel <= 1'b0;
            processing_convolution <= 1'b0;

            cycle_count <= 32'd0;
            counting_active <= 1'b0;
        end else begin
            // Default signal values
            done <= 1'b0;
            write_enable <= 1'b0;

            // Cycle counting for performance measurement
            if (counting_active) begin
                cycle_count <= cycle_count + 1'b1;
            end

            if (start && !operation_active) begin
                // Start operation
                if (!valid_dimensions) begin
                    error <= 1'b1;
                end else begin
                    operation_active <= 1'b1;
                    loading_kernel <= 1'b1;
                    processing_convolution <= 1'b0;
                    output_row <= 6'd0;
                    output_col <= 6'd0;
                    kernel_row <= 6'd0;
                    kernel_col <= 6'd0;
                    convolution_sum <= {ACCUM_WIDTH{1'b0}};
                    elements_processed <= 6'd0;
                    error <= 1'b0;
                    cycle_count <= 32'd0;
                    counting_active <= 1'b1;
                end
            end else if (operation_active) begin
                if (loading_kernel) begin
                    // Load kernel values from input interface
                    read_row <= kernel_row;
                    read_col <= kernel_col;

                    // Store kernel value
                    kernel[kernel_row][kernel_col] <= matrix_b_data;

                    // Move to next kernel element
                    if (kernel_col < KERNEL_SIZE - 1'b1) begin
                        kernel_col <= kernel_col + 1'b1;
                    end else if (kernel_row < KERNEL_SIZE - 1'b1) begin
                        kernel_col <= 6'd0;
                        kernel_row <= kernel_row + 1'b1;
                    end else begin
                        // Kernel loading complete, start convolution
                        loading_kernel <= 1'b0;
                        processing_convolution <= 1'b1;
                        output_row <= 6'd0;
                        output_col <= 6'd0;
                    end
                end else if (processing_convolution) begin
                    // Process convolution for current output position
                    if (output_row < OUTPUT_ROWS) begin
                        if (output_col < OUTPUT_COLS) begin
                            // Process kernel application
                            if (kernel_row < KERNEL_SIZE) begin
                                if (kernel_col < KERNEL_SIZE) begin
                                    // Read input image pixel
                                    read_row <= output_row + kernel_row;
                                    read_col <= output_col + kernel_col;

                                    // Accumulate convolution sum
                                    convolution_sum <= convolution_sum +
                                        (input_image[read_row][read_col] * kernel[kernel_row][kernel_col]);

                                    kernel_col <= kernel_col + 1'b1;
                                end else begin
                                    // Move to next kernel row
                                    kernel_col <= 6'd0;
                                    kernel_row <= kernel_row + 1'b1;
                                end
                            end else begin
                                // Kernel application complete for this position
                                write_row <= output_row;
                                write_col <= output_col;
                                result_data <= convolution_sum[DATA_WIDTH-1:0];  // Truncate
                                write_enable <= 1'b1;

                                // Move to next output position
                                output_col <= output_col + 1'b1;
                                kernel_row <= 6'd0;
                                kernel_col <= 6'd0;
                                convolution_sum <= {ACCUM_WIDTH{1'b0}};
                                elements_processed <= elements_processed + 1'b1;
                            end
                        end else begin
                            // Move to next row
                            output_row <= output_row + 1'b1;
                            output_col <= 6'd0;
                        end
                    end else begin
                        // Convolution complete
                        processing_convolution <= 1'b0;
                        operation_active <= 1'b0;
                        done <= 1'b1;
                        counting_active <= 1'b0;
                    end
                end
            end
        end
    end

endmodule