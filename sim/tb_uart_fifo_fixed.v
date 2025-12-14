`timescale 1ns / 1ps

// Testbench for the fixed UART FIFO design
// Tests long string transmission to verify the timing fixes

module tb_uart_fifo_fixed;

    // Clock and reset
    reg clk;
    reg uart_tx_rst_n, uart_rx_rst_n, fifo_rst_n;

    // UART signals
    wire uart_tx;
    reg uart_rx;
    wire [7:0] led;
    wire uart_tx_work, uart_rx_work;

    // Test control
    reg [7:0] key;
    reg send_one;

    // Test data for long string simulation
    reg [7:0] test_string [0:39];
    integer char_index;
    reg test_active;

    // Instantiate the fixed top module
    top dut (
        .clk(clk),
        .key(key),
        .uart_rx(uart_rx),
        .uart_tx(uart_tx),
        .led(led),
        .uart_tx_rst_n(uart_tx_rst_n),
        .uart_rx_rst_n(uart_rx_rst_n),
        .fifo_rst_n(fifo_rst_n),
        .send_one(send_one),
        .uart_tx_work(uart_tx_work),
        .uart_rx_work(uart_rx_work)
    );

    // Clock generation - 100MHz
    initial begin
        clk = 0;
        forever #5 clk = ~clk;  // 10ns period = 100MHz
    end

    // Initialize test string (long sequence of digits)
    initial begin
        // "1234567890" repeated 4 times = 40 characters
        test_string[0]  = 8'h31;  // '1'
        test_string[1]  = 8'h32;  // '2'
        test_string[2]  = 8'h33;  // '3'
        test_string[3]  = 8'h34;  // '4'
        test_string[4]  = 8'h35;  // '5'
        test_string[5]  = 8'h36;  // '6'
        test_string[6]  = 8'h37;  // '7'
        test_string[7]  = 8'h38;  // '8'
        test_string[8]  = 8'h39;  // '9'
        test_string[9]  = 8'h30;  // '0'

        test_string[10] = 8'h31;  // '1'
        test_string[11] = 8'h32;  // '2'
        test_string[12] = 8'h33;  // '3'
        test_string[13] = 8'h34;  // '4'
        test_string[14] = 8'h35;  // '5'
        test_string[15] = 8'h36;  // '6'
        test_string[16] = 8'h37;  // '7'
        test_string[17] = 8'h38;  // '8'
        test_string[18] = 8'h39;  // '9'
        test_string[19] = 8'h30;  // '0'

        test_string[20] = 8'h31;  // '1'
        test_string[21] = 8'h32;  // '2'
        test_string[22] = 8'h33;  // '3'
        test_string[23] = 8'h34;  // '4'
        test_string[24] = 8'h35;  // '5'
        test_string[25] = 8'h36;  // '6'
        test_string[26] = 8'h37;  // '7'
        test_string[27] = 8'h38;  // '8'
        test_string[28] = 8'h39;  // '9'
        test_string[29] = 8'h30;  // '0'

        test_string[30] = 8'h31;  // '1'
        test_string[31] = 8'h32;  // '2'
        test_string[32] = 8'h33;  // '3'
        test_string[33] = 8'h34;  // '4'
        test_string[34] = 8'h35;  // '5'
        test_string[35] = 8'h36;  // '6'
        test_string[36] = 8'h37;  // '7'
        test_string[37] = 8'h38;  // '8'
        test_string[38] = 8'h39;  // '9'
        test_string[39] = 8'h30;  // '0'
    end

    // Test stimulus
    initial begin
        // Initialize signals
        uart_tx_rst_n = 1'b1;
        uart_rx_rst_n = 1'b1;
        fifo_rst_n = 1'b1;
        key = 8'h00;
        send_one = 1'b0;
        uart_rx = 1'b1;
        char_index = 0;
        test_active = 1'b0;

        // Reset sequence
        #100;
        uart_tx_rst_n = 1'b0;
        uart_rx_rst_n = 1'b0;
        fifo_rst_n = 1'b0;
        #100;
        uart_tx_rst_n = 1'b1;
        uart_rx_rst_n = 1'b1;
        fifo_rst_n = 1'b1;

        // Wait for system to stabilize
        #1000;

        // Send long string rapidly (simulating UART assistant)
        $display("Starting long string test - sending 40 digits rapidly");
        test_active = 1'b1;

        for (char_index = 0; char_index < 40; char_index = char_index + 1) begin
            send_uart_char(test_string[char_index]);
            #100;  // Small delay between characters
        end

        test_active = 1'b0;
        $display("Test string transmission complete - waiting for loopback");

        // Wait for transmission to complete
        #100000;

        $display("Test completed - check waveforms for proper loopback");
        $finish;
    end

    // UART character transmission task
    task send_uart_char;
        input [7:0] data;
        begin
            // Start bit
            uart_rx = 1'b0;
            #8680;  // 1/115200 = 8680ns

            // Data bits (LSB first)
            uart_rx = data[0]; #8680;
            uart_rx = data[1]; #8680;
            uart_rx = data[2]; #8680;
            uart_rx = data[3]; #8680;
            uart_rx = data[4]; #8680;
            uart_rx = data[5]; #8680;
            uart_rx = data[6]; #8680;
            uart_rx = data[7]; #8680;

            // Stop bit
            uart_rx = 1'b1;
            #8680;
        end
    endtask

    // Monitor important signals
    always @(posedge clk) begin
        if (test_active) begin
            if (led[7]) $display("WARNING: FIFO FULL detected at time %t", $time);
            if (led[6]) $display("INFO: FIFO EMPTY at time %t", $time);
        end
    end

endmodule