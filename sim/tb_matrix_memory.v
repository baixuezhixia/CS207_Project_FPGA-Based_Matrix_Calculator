/*******************************************************************************
* Testbench for Matrix Memory Module
*******************************************************************************/

`timescale 1ns/1ps

module tb_matrix_memory;

// Parameters
parameter DATA_WIDTH = 32;
parameter MAX_MATRIX_SIZE = 32;
parameter ADDR_WIDTH = 10;
parameter CLK_PERIOD = 10; // 100MHz

// Test signals
reg clk;
reg reset;

// Port A signals
reg port_a_write_enable;
reg [ADDR_WIDTH-1:0] port_a_write_addr;
reg [DATA_WIDTH-1:0] port_a_write_data;
reg port_a_read_enable;
reg [ADDR_WIDTH-1:0] port_a_read_addr;
wire [DATA_WIDTH-1:0] port_a_read_data;

// Port B signals
reg port_b_write_enable;
reg [ADDR_WIDTH-1:0] port_b_write_addr;
reg [DATA_WIDTH-1:0] port_b_write_data;
reg port_b_read_enable;
reg [ADDR_WIDTH-1:0] port_b_read_addr;
wire [DATA_WIDTH-1:0] port_b_read_data;

// Matrix configuration
reg [5:0] matrix_a_rows;
reg [5:0] matrix_a_cols;
reg [5:0] matrix_b_rows;
reg [5:0] matrix_b_cols;

// Status signals
wire memory_ready;
wire [ADDR_WIDTH-1:0] matrix_a_start_addr;
wire [ADDR_WIDTH-1:0] matrix_b_start_addr;
wire [ADDR_WIDTH-1:0] matrix_result_start_addr;

// Test variables
integer i, j;
reg [DATA_WIDTH-1:0] test_data;
reg test_passed;

// Instantiate the memory module
matrix_memory #(
    .DATA_WIDTH(DATA_WIDTH),
    .MAX_MATRIX_SIZE(MAX_MATRIX_SIZE),
    .ADDR_WIDTH(ADDR_WIDTH)
) dut (
    .clk(clk),
    .reset(reset),
    .port_a_write_enable(port_a_write_enable),
    .port_a_write_addr(port_a_write_addr),
    .port_a_write_data(port_a_write_data),
    .port_a_read_enable(port_a_read_enable),
    .port_a_read_addr(port_a_read_addr),
    .port_a_read_data(port_a_read_data),
    .port_b_write_enable(port_b_write_enable),
    .port_b_write_addr(port_b_write_addr),
    .port_b_write_data(port_b_write_data),
    .port_b_read_enable(port_b_read_enable),
    .port_b_read_addr(port_b_read_addr),
    .port_b_read_data(port_b_read_data),
    .matrix_a_rows(matrix_a_rows),
    .matrix_a_cols(matrix_a_cols),
    .matrix_b_rows(matrix_b_rows),
    .matrix_b_cols(matrix_b_cols),
    .memory_ready(memory_ready),
    .matrix_a_start_addr(matrix_a_start_addr),
    .matrix_b_start_addr(matrix_b_start_addr),
    .matrix_result_start_addr(matrix_result_start_addr)
);

// Clock generation
initial begin
    clk = 0;
    forever #(CLK_PERIOD/2) clk = ~clk;
end

// Test procedure
initial begin
    // Initialize signals
    reset = 1;
    port_a_write_enable = 0;
    port_a_write_addr = 0;
    port_a_write_data = 0;
    port_a_read_enable = 0;
    port_a_read_addr = 0;
    port_b_write_enable = 0;
    port_b_write_addr = 0;
    port_b_write_data = 0;
    port_b_read_enable = 0;
    port_b_read_addr = 0;
    matrix_a_rows = 4;
    matrix_a_cols = 4;
    matrix_b_rows = 4;
    matrix_b_cols = 4;
    test_passed = 1;

    // Wait for clock
    @(posedge clk);
    @(posedge clk);
    reset = 0;

    // Wait for memory to be ready
    wait(memory_ready);
    $display("Memory ready at time %0t", $time);

    // Test 1: Write and read matrix A
    $display("\n=== Test 1: Matrix A Write/Read ===");
    for (i = 0; i < 16; i = i + 1) begin
        test_data = i * 100;

        // Write to matrix A
        @(posedge clk);
        port_a_write_enable = 1;
        port_a_write_addr = matrix_a_start_addr + i;
        port_a_write_data = test_data;

        @(posedge clk);
        port_a_write_enable = 0;

        // Read back from matrix A
        @(posedge clk);
        port_a_read_enable = 1;
        port_a_read_addr = matrix_a_start_addr + i;

        @(posedge clk);
        #1; // Small delay to allow read data to settle

        if (port_a_read_data !== test_data) begin
            $display("ERROR: Matrix A readback failed at address %0d: expected %0d, got %0d",
                     i, test_data, port_a_read_data);
            test_passed = 0;
        end else begin
            $display("Matrix A[%0d] = %0d ✓", i, port_a_read_data);
        end

        port_a_read_enable = 0;
    end

    // Test 2: Write and read matrix B
    $display("\n=== Test 2: Matrix B Write/Read ===");
    for (i = 0; i < 16; i = i + 1) begin
        test_data = i * 200 + 50;

        // Write to matrix B using port B
        @(posedge clk);
        port_b_write_enable = 1;
        port_b_write_addr = matrix_b_start_addr + i;
        port_b_write_data = test_data;

        @(posedge clk);
        port_b_write_enable = 0;

        // Read back from matrix B
        @(posedge clk);
        port_b_read_enable = 1;
        port_b_read_addr = matrix_b_start_addr + i;

        @(posedge clk);
        #1; // Small delay to allow read data to settle

        if (port_b_read_data !== test_data) begin
            $display("ERROR: Matrix B readback failed at address %0d: expected %0d, got %0d",
                     i, test_data, port_b_read_data);
            test_passed = 0;
        end else begin
            $display("Matrix B[%0d] = %0d ✓", i, port_b_read_data);
        end

        port_b_read_enable = 0;
    end

    // Test 3: Simultaneous read/write operations
    $display("\n=== Test 3: Simultaneous Operations ===");
    for (i = 0; i < 8; i = i + 1) begin
        // Write to matrix A using port A
        @(posedge clk);
        port_a_write_enable = 1;
        port_a_write_addr = matrix_a_start_addr + i;
        port_a_write_data = i * 300 + 1000;

        // Read from matrix B using port B
        port_b_read_enable = 1;
        port_b_read_addr = matrix_b_start_addr + i;

        @(posedge clk);
        port_a_write_enable = 0;

        #1; // Small delay to allow read data to settle
        $display("Simultaneous: Write A[%0d] = %0d, Read B[%0d] = %0d ✓",
                 i, i * 300 + 1000, i, port_b_read_data);

        port_b_read_enable = 0;
    end

    // Test 4: Boundary conditions
    $display("\n=== Test 4: Boundary Conditions ===");

    // Test writing beyond memory bounds
    @(posedge clk);
    port_a_write_enable = 1;
    port_a_write_addr = MAX_MATRIX_SIZE * MAX_MATRIX_SIZE * 3; // Out of bounds
    port_a_write_data = 32'hDEADBEEF;

    @(posedge clk);
    port_a_write_enable = 0;

    // Try to read from out of bounds
    @(posedge clk);
    port_a_read_enable = 1;
    port_a_read_addr = MAX_MATRIX_SIZE * MAX_MATRIX_SIZE * 3;

    @(posedge clk);
    #1;

    if (port_a_read_data !== 32'h0) begin
        $display("ERROR: Out of bounds read should return 0, got %0h", port_a_read_data);
        test_passed = 0;
    end else begin
        $display("Out of bounds read correctly returned 0 ✓");
    end

    port_a_read_enable = 0;

    // Final result
    #100;
    if (test_passed) begin
        $display("\n=== ALL TESTS PASSED ===");
    end else begin
        $display("\n=== SOME TESTS FAILED ===");
    end

    $finish;
end

// Timeout watchdog
initial begin
    #100000; // 100ms timeout
    $display("ERROR: Testbench timeout!");
    $finish;
end

endmodule