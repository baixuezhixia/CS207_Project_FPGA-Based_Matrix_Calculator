/*******************************************************************************
* UART Loopback Module
* Description: Simple UART loopback implementation for testing
* Features: Automatically retransmits received data
* Author: FPGA Learning Platform
* Version: 1.0
*******************************************************************************/

/*******************************************************************************
* UART Loopback Module
* Description: Simple UART loopback implementation for testing
* Features: Automatically retransmits received data
*
* Operation:
*   1. Instantiates UART receiver and transmitter modules
*   2. Connects receiver output directly to transmitter input
*   3. Automatically echoes any received data back out
*
* Parameters:
*   CLK_FREQ - System clock frequency (Hz)
*   UART_BPS - UART baud rate (bps)
*
* Ports:
*   sys_clk   - System clock input
*   sys_rst_n - Active-low reset
*   uart_rxd  - UART receive pin (serial input)
*   uart_txd  - UART transmit pin (serial output)
*******************************************************************************/
module uart_loopback(
    input            sys_clk,      // System clock
    input            sys_rst_n,    // Active-low reset

    // UART ports
    input            uart_rxd,     // UART receive pin
    output           uart_txd      // UART transmit pin
    );

// Parameters
parameter CLK_FREQ = 100000000;    // System clock frequency (100MHz for EGO1 board)
parameter UART_BPS = 115200;       // UART baud rate

// Internal signals
wire         uart_rx_done;    // Reception complete flag
wire  [7:0]  uart_rx_data;    // Received data byte

// Main logic

// UART receiver instantiation
uart_rx #(
    .CLK_FREQ  (CLK_FREQ),
    .UART_BPS  (UART_BPS)
) u_uart_rx (
    .clk           (sys_clk     ),
    .rst_n         (sys_rst_n   ),
    .uart_rxd      (uart_rxd    ),
    .uart_rx_done  (uart_rx_done),
    .uart_rx_data  (uart_rx_data)
);

// UART transmitter instantiation
uart_tx #(
    .CLK_FREQ  (CLK_FREQ),
    .UART_BPS  (UART_BPS)
) u_uart_tx (
    .clk          (sys_clk     ),
    .rst_n        (sys_rst_n   ),
    .uart_tx_en   (uart_rx_done),
    .uart_tx_data (uart_rx_data),
    .uart_txd     (uart_txd    ),
    .uart_tx_busy (            )
);
    
endmodule
