/*******************************************************************************
* Matrix Memory Module
* Description: Dual-port block RAM interface for matrix storage
* Supports configurable matrix dimensions up to 32x32
* Data width: 32-bit fixed point
*******************************************************************************/

module matrix_memory #(
    parameter DATA_WIDTH = 32,
    parameter MAX_MATRIX_SIZE = 32,
    parameter ADDR_WIDTH = 10  // log2(32*32) = 10
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    // Port A - Write interface
    input wire port_a_write_enable,
    input wire [ADDR_WIDTH-1:0] port_a_write_addr,
    input wire [DATA_WIDTH-1:0] port_a_write_data,

    // Port A - Read interface
    input wire port_a_read_enable,
    input wire [ADDR_WIDTH-1:0] port_a_read_addr,
    output reg [DATA_WIDTH-1:0] port_a_read_data,

    // Port B - Write interface
    input wire port_b_write_enable,
    input wire [ADDR_WIDTH-1:0] port_b_write_addr,
    input wire [DATA_WIDTH-1:0] port_b_write_data,

    // Port B - Read interface
    input wire port_b_read_enable,
    input wire [ADDR_WIDTH-1:0] port_b_read_addr,
    output reg [DATA_WIDTH-1:0] port_b_read_data,

    // Matrix configuration
    input wire [5:0] matrix_a_rows,  // Up to 32 rows
    input wire [5:0] matrix_a_cols,  // Up to 32 columns
    input wire [5:0] matrix_b_rows,
    input wire [5:0] matrix_b_cols,

    // Status signals
    output wire memory_ready,
    output wire [ADDR_WIDTH-1:0] matrix_a_start_addr,
    output wire [ADDR_WIDTH-1:0] matrix_b_start_addr,
    output wire [ADDR_WIDTH-1:0] matrix_result_start_addr
);

// Memory array - dual port block RAM
reg [DATA_WIDTH-1:0] memory_array [0:(MAX_MATRIX_SIZE*MAX_MATRIX_SIZE*3)-1];

// Address calculation signals
wire [ADDR_WIDTH-1:0] matrix_a_size;
wire [ADDR_WIDTH-1:0] matrix_b_size;
wire [ADDR_WIDTH-1:0] matrix_result_size;

// Calculate matrix sizes
assign matrix_a_size = matrix_a_rows * matrix_a_cols;
assign matrix_b_size = matrix_b_rows * matrix_b_cols;
assign matrix_result_size = (matrix_a_rows * matrix_b_cols); // For multiplication

// Memory layout:
// Matrix A: addresses 0 to matrix_a_size-1
// Matrix B: addresses matrix_a_size to matrix_a_size+matrix_b_size-1
// Result: addresses matrix_a_size+matrix_b_size to end
assign matrix_a_start_addr = 0;
assign matrix_b_start_addr = matrix_a_size;
assign matrix_result_start_addr = matrix_a_size + matrix_b_size;

// Memory ready signal
assign memory_ready = (matrix_a_size > 0) && (matrix_a_size < (MAX_MATRIX_SIZE*MAX_MATRIX_SIZE)) &&
                      (matrix_b_size > 0) && (matrix_b_size < (MAX_MATRIX_SIZE*MAX_MATRIX_SIZE));

// Port A read operation
always @(posedge clk) begin
    if (port_a_read_enable) begin
        if (port_a_read_addr < (MAX_MATRIX_SIZE*MAX_MATRIX_SIZE*3)) begin
            port_a_read_data <= memory_array[port_a_read_addr];
        end else begin
            port_a_read_data <= 32'h0;
        end
    end
end

// Port A write operation
always @(posedge clk) begin
    if (port_a_write_enable) begin
        if (port_a_write_addr < (MAX_MATRIX_SIZE*MAX_MATRIX_SIZE*3)) begin
            memory_array[port_a_write_addr] <= port_a_write_data;
        end
    end
end

// Port B read operation
always @(posedge clk) begin
    if (port_b_read_enable) begin
        if (port_b_read_addr < (MAX_MATRIX_SIZE*MAX_MATRIX_SIZE*3)) begin
            port_b_read_data <= memory_array[port_b_read_addr];
        end else begin
            port_b_read_data <= 32'h0;
        end
    end
end

// Port B write operation
always @(posedge clk) begin
    if (port_b_write_enable) begin
        if (port_b_write_addr < (MAX_MATRIX_SIZE*MAX_MATRIX_SIZE*3)) begin
            memory_array[port_b_write_addr] <= port_b_write_data;
        end
    end
end

// Reset behavior
always @(posedge clk) begin
    if (reset) begin
        port_a_read_data <= 32'h0;
        port_b_read_data <= 32'h0;
    end
end

endmodule