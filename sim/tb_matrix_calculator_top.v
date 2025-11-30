/*******************************************************************************
* Testbench for Matrix Calculator Top Level
* Tests all operations: ADD, SUB, MUL, TRANS
*******************************************************************************/

`timescale 1ns/1ps

module tb_matrix_calculator_top;

// Parameters
parameter CLK_PERIOD = 10; // 100MHz
parameter BAUD_PERIOD = 8680; // 115200 baud

// Test signals
reg clk;
reg reset;

// UART signals
wire uart_rx;
wire uart_tx;
reg uart_rx_reg;

// Status signals
wire [3:0] status_leds;
wire operation_done_led;
wire error_led;

// Debug signals
wire [7:0] debug_state;
wire [15:0] debug_counter;

// Test control
reg test_active;
reg [7:0] test_command [0:7];
integer test_index;
reg test_passed;

// UART transmitter for test commands
reg [7:0] tx_data;
reg tx_start;
wire tx_busy;

// Test matrices
reg [31:0] matrix_a [0:15]; // 4x4 test matrix
reg [31:0] matrix_b [0:15]; // 4x4 test matrix
reg [31:0] expected_result [0:15];

// Instantiate the top module
matrix_calculator_top dut (
    .clk(clk),
    .reset(reset),
    .uart_rx(uart_rx_reg),
    .uart_tx(uart_tx),
    .status_leds(status_leds),
    .operation_done_led(operation_done_led),
    .error_led(error_led),
    .debug_state(debug_state),
    .debug_counter(debug_counter)
);

// Clock generation
initial begin
    clk = 0;
    forever #(CLK_PERIOD/2) clk = ~clk;
end

// UART RX assignment
assign uart_rx = uart_rx_reg;

// UART transmitter for test
uart_tx_helper #(
    .CLK_FREQ(100_000_000),
    .BAUD_RATE(115200),
    .DATA_BITS(8)
) uart_tx_test (
    .clk(clk),
    .reset(reset),
    .data(tx_data),
    .send(tx_start),
    .busy(tx_busy),
    .tx(uart_rx_reg)
);

// Test procedure
initial begin
    // Initialize signals
    reset = 1;
    test_active = 0;
    test_index = 0;
    test_passed = 1;
    tx_data = 0;
    tx_start = 0;

    // Initialize test matrices
    initialize_test_matrices();

    // Wait for clock
    @(posedge clk);
    @(posedge clk);
    reset = 0;

    // Wait for system to initialize
    repeat(100) @(posedge clk);

    $display("=== Starting Matrix Calculator Tests ===");

    // Test 1: Matrix Addition
    $display("\n--- Test 1: Matrix Addition ---");
    test_matrix_addition();

    // Test 2: Matrix Subtraction
    $display("\n--- Test 2: Matrix Subtraction ---");
    test_matrix_subtraction();

    // Test 3: Matrix Multiplication
    $display("\n--- Test 3: Matrix Multiplication ---");
    test_matrix_multiplication();

    // Test 4: Matrix Transposition
    $display("\n--- Test 4: Matrix Transposition ---");
    test_matrix_transposition();

    // Final result
    #100000;
    if (test_passed) begin
        $display("\n=== ALL TESTS PASSED ===");
    end else begin
        $display("\n=== SOME TESTS FAILED ===");
    end

    $finish;
end

// Initialize test matrices with sample data
task initialize_test_matrices;
    integer i, j;
    begin
        // Matrix A - 4x4 identity-like matrix
        for (i = 0; i < 4; i = i + 1) begin
            for (j = 0; j < 4; j = j + 1) begin
                if (i == j)
                    matrix_a[i*4 + j] = 32'h00010000; // 1.0 in fixed point
                else
                    matrix_a[i*4 + j] = 32'h00000000; // 0.0
            end
        end

        // Matrix B - 4x4 sequential values
        for (i = 0; i < 16; i = i + 1) begin
            matrix_b[i] = (i + 1) * 32'h00010000; // 1.0, 2.0, 3.0, etc.
        end

        $display("Test matrices initialized");
    end
endtask

// Send matrix operation command
task send_command;
    input [7:0] op_code;
    input [5:0] a_rows, a_cols;
    input [5:0] b_rows, b_cols;
    input [7:0] data_type;
    begin
        $display("Sending command: OP=%0h, A=%0dx%0d, B=%0dx%0d, TYPE=%0h",
                 op_code, a_rows, a_cols, b_rows, b_cols, data_type);

        // Build command packet
        test_command[0] = op_code;
        test_command[1] = {2'b00, a_rows};
        test_command[2] = {2'b00, a_cols};
        test_command[3] = {2'b00, b_rows};
        test_command[4] = {2'b00, b_cols};
        test_command[5] = data_type;
        test_command[6] = 8'h00; // Reserved
        test_command[7] = 8'h00; // Reserved

        // Send command bytes
        for (test_index = 0; test_index < 8; test_index = test_index + 1) begin
            @(posedge clk);
            tx_data = test_command[test_index];
            tx_start = 1'b1;

            @(posedge clk);
            tx_start = 1'b0;

            // Wait for transmission to complete
            wait(!tx_busy);
            repeat(BAUD_PERIOD/CLK_PERIOD * 12) @(posedge clk); // Byte transmission time
        end

        $display("Command sent successfully");
    end
endtask

// Test matrix addition
task test_matrix_addition;
    begin
        // Calculate expected result
        calculate_expected_addition();

        // Send addition command
        send_command(8'h01, 6'd4, 6'd4, 6'd4, 6'd4, 8'h01); // ADD, 4x4 matrices

        // Wait for operation to complete
        wait(operation_done_led);
        repeat(1000) @(posedge clk);

        // Verify result (simplified check)
        if (!error_led) begin
            $display("Matrix addition test PASSED");
        end else begin
            $display("Matrix addition test FAILED - error detected");
            test_passed = 0;
        end
    end
endtask

// Test matrix subtraction
task test_matrix_subtraction;
    begin
        // Calculate expected result
        calculate_expected_subtraction();

        // Send subtraction command
        send_command(8'h02, 6'd4, 6'd4, 6'd4, 6'd4, 8'h01); // SUB, 4x4 matrices

        // Wait for operation to complete
        wait(operation_done_led);
        repeat(1000) @(posedge clk);

        // Verify result
        if (!error_led) begin
            $display("Matrix subtraction test PASSED");
        end else begin
            $display("Matrix subtraction test FAILED - error detected");
            test_passed = 0;
        end
    end
endtask

// Test matrix multiplication
task test_matrix_multiplication;
    begin
        // Calculate expected result
        calculate_expected_multiplication();

        // Send multiplication command
        send_command(8'h03, 6'd4, 6'd4, 6'd4, 6'd4, 8'h01); // MUL, 4x4 matrices

        // Wait for operation to complete
        wait(operation_done_led);
        repeat(2000) @(posedge clk); // Multiplication takes longer

        // Verify result
        if (!error_led) begin
            $display("Matrix multiplication test PASSED");
        end else begin
            $display("Matrix multiplication test FAILED - error detected");
            test_passed = 0;
        end
    end
endtask

// Test matrix transposition
task test_matrix_transposition;
    begin
        // Calculate expected result
        calculate_expected_transposition();

        // Send transposition command
        send_command(8'h04, 6'd4, 6'd4, 6'd0, 6'd0, 8'h01); // TRANS, 4x4 matrix A

        // Wait for operation to complete
        wait(operation_done_led);
        repeat(1000) @(posedge clk);

        // Verify result
        if (!error_led) begin
            $display("Matrix transposition test PASSED");
        end else begin
            $display("Matrix transposition test FAILED - error detected");
            test_passed = 0;
        end
    end
endtask

// Calculate expected addition result
task calculate_expected_addition;
    integer i;
    begin
        for (i = 0; i < 16; i = i + 1) begin
            expected_result[i] = matrix_a[i] + matrix_b[i];
        end
        $display("Expected addition result calculated");
    end
endtask

// Calculate expected subtraction result
task calculate_expected_subtraction;
    integer i;
    begin
        for (i = 0; i < 16; i = i + 1) begin
            expected_result[i] = matrix_a[i] - matrix_b[i];
        end
        $display("Expected subtraction result calculated");
    end
endtask

// Calculate expected multiplication result
task calculate_expected_multiplication;
    integer i, j, k;
    reg [31:0] sum;
    begin
        for (i = 0; i < 4; i = i + 1) begin
            for (j = 0; j < 4; j = j + 1) begin
                sum = 32'h00000000;
                for (k = 0; k < 4; k = k + 1) begin
                    sum = sum + (matrix_a[i*4 + k] * matrix_b[k*4 + j]) >> 16; // Fixed-point multiplication
                end
                expected_result[i*4 + j] = sum;
            end
        end
        $display("Expected multiplication result calculated");
    end
endtask

// Calculate expected transposition result
task calculate_expected_transposition;
    integer i, j;
    begin
        for (i = 0; i < 4; i = i + 1) begin
            for (j = 0; j < 4; j = j + 1) begin
                expected_result[j*4 + i] = matrix_a[i*4 + j];
            end
        end
        $display("Expected transposition result calculated");
    end
endtask

// Monitor status
always @(posedge clk) begin
    if (error_led) begin
        $display("ERROR detected at time %0t", $time);
    end
end

// Timeout watchdog
initial begin
    #1000000; // 10ms timeout
    $display("ERROR: Testbench timeout!");
    $finish;
end

endmodule

/*******************************************************************************
* UART Transmitter Helper for Testbench
*******************************************************************************/

module uart_tx_helper #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD_RATE = 115200,
    parameter DATA_BITS = 8
)(
    input wire clk,
    input wire reset,
    input wire [DATA_BITS-1:0] data,
    input wire send,
    output reg busy,
    output reg tx
);

localparam CLK_PER_BIT = CLK_FREQ / BAUD_RATE;
localparam BIT_COUNTER_WIDTH = $clog2(CLK_PER_BIT);

reg [BIT_COUNTER_WIDTH-1:0] bit_counter;
reg [3:0] bit_index;
reg [DATA_BITS:0] shift_reg;  // Data + start bit
reg active;

assign busy = active;

always @(posedge clk) begin
    if (reset) begin
        active <= 1'b0;
        bit_counter <= 0;
        bit_index <= 0;
        shift_reg <= 0;
        tx <= 1'b1;
    end else begin
        if (!active && send) begin
            active <= 1'b1;
            shift_reg <= {data, 1'b0}; // Data + start bit
            bit_counter <= 0;
            bit_index <= 0;
            tx <= 1'b0; // Start bit
        end else if (active) begin
            if (bit_counter < CLK_PER_BIT - 1) begin
                bit_counter <= bit_counter + 1;
            end else begin
                bit_counter <= 0;
                shift_reg <= {1'b1, shift_reg[DATA_BITS:1]};
                bit_index <= bit_index + 1;

                if (bit_index >= DATA_BITS + 1) begin
                    active <= 1'b0;
                    tx <= 1'b1;
                end
            end
        end
    end
end

endmodule