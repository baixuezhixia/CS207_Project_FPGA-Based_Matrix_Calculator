/*******************************************************************************
* Matrix Memory Unit (Contiguous Storage Version)
* Description: Unified memory for matrix operations using contiguous storage
* Supports FSM-based control without calculation logic
* 
* This version stores matrices in contiguous memory blocks rather than 2D arrays.
* Each matrix occupies a contiguous block of memory, with elements stored in
* row-major order.
*******************************************************************************/

// 需要指定综合的时候是bram，否则综合的时候会是dram
module matrix_memory #(
    parameter MATRIX_HEIGHT = 5,        // Maximum matrix height
    parameter MATRIX_WIDTH = 4,         // Maximum matrix width
    parameter DATA_WIDTH = 8,           // Data width in bits
    // 4bit的位宽可能不够，所以修改成了8
    parameter MATRIX_COUNT = 4,         // Number of matrices supported
    parameter ADDRESS_WIDTH = 8         // Width of memory address bus
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    input wire write_enable,
    input wire read_enable,

    input wire [DATA_WIDTH-1:0] data,
    // 这里的data就是加法和乘法得到的resultdata
    input wire [1:0] matrix_id,         // Selects which matrix (0-3)
    input wire [3:0] row,               // Row index within matrix
    input wire [3:0] col,               // Column index within matrix

    // Data output
    output reg [DATA_WIDTH-1:0] matrix_data_out
);

// Calculate the size of each matrix in memory
localparam MATRIX_SIZE = MATRIX_HEIGHT * MATRIX_WIDTH;

// Calculate total memory size needed
localparam TOTAL_MEMORY_SIZE = MATRIX_COUNT * MATRIX_SIZE;

// Memory array using contiguous storage
// Each matrix occupies a contiguous block:
// Matrix 0: addresses 0 to (MATRIX_SIZE-1)
// Matrix 1: addresses MATRIX_SIZE to (2*MATRIX_SIZE-1)
// Matrix 2: addresses 2*MATRIX_SIZE to (3*MATRIX_SIZE-1)
// Matrix 3: addresses 3*MATRIX_SIZE to (4*MATRIX_SIZE-1)
reg [DATA_WIDTH-1:0] memory [0:TOTAL_MEMORY_SIZE-1];

// Calculate linear address from matrix_id, row, and col
// Formula: base_address + (row * MATRIX_WIDTH) + col
// Where base_address = matrix_id * MATRIX_SIZE
function [ADDRESS_WIDTH-1:0] calculate_address;
    input [1:0] matrix_id;
    input [3:0] row;
    input [3:0] col;
    begin
        // Calculate base address for the selected matrix
        // matrix_id * MATRIX_SIZE gives us the starting address of the matrix
        // Then we add the offset within the matrix (row * width + col)
        calculate_address = (matrix_id * MATRIX_SIZE) + (row * MATRIX_WIDTH) + col;
    end
endfunction

// Validate address parameters to prevent out-of-bounds access
function validate_address;
    input [1:0] matrix_id;
    input [3:0] row;
    input [3:0] col;
    begin
        // Check if matrix_id is valid (0-3)
        // Check if row and col are within matrix bounds
        validate_address = (matrix_id < MATRIX_COUNT) && 
                          (row < MATRIX_HEIGHT) && 
                          (col < MATRIX_WIDTH);
    end
    // 检查地址的合法性
endfunction

// Address for current operation
reg [ADDRESS_WIDTH-1:0] current_address;
reg address_valid;

// Calculate address whenever inputs change
always @(*) begin
    current_address = 0;
    address_valid = 1'b0;
    
    if (validate_address(matrix_id, row, col)) begin
        current_address = calculate_address(matrix_id, row, col);
        address_valid = 1'b1;
    end else begin
        current_address = 0; // Default to address 0 if invalid
        address_valid = 1'b0;
    end
end

// Memory write operation
always @(posedge clk) begin
    if (reset) begin
        // Initialize memory to zero on reset
        integer i;
        for (i = 0; i < TOTAL_MEMORY_SIZE; i = i + 1) begin
            memory[i] <= {DATA_WIDTH{1'b0}};
        end
    end else if (write_enable && address_valid) begin
        // Write data to calculated address
        memory[current_address] <= data;
    end
end

// Memory read operation
always @(posedge clk) begin
    if (reset) begin
        matrix_data_out <= {DATA_WIDTH{1'b0}};
        // 使用datawidth重复多个0高效赋值
    end else if (read_enable && address_valid) begin
        // Read data from calculated address
        matrix_data_out <= memory[current_address];
    end else begin
        matrix_data_out <= {DATA_WIDTH{1'b0}};
    end
end

// Debug outputs (optional - can be removed or connected to debugging interface)
// These show the internal state for verification purposes
/*
wire [ADDRESS_WIDTH-1:0] debug_current_address = current_address;
wire debug_address_valid = address_valid;
wire [DATA_WIDTH-1:0] debug_memory_content = (address_valid) ? memory[current_address] : {DATA_WIDTH{1'b0}};
*/

endmodule