/*******************************************************************************
* UART Transmitter Module
* Description: UART serial data transmission
* Features: 115200 baud, 8 data bits, 1 start bit, 1 stop bit
* Author: FPGA Learning Platform
* Version: 1.0
*******************************************************************************/

/*******************************************************************************
* UART Transmitter Module
* Description: UART serial data transmission
* Features:
*   - Configurable clock frequency and baud rate
*   - 8-bit data transmission with start/stop bits
*   - Busy signal for transmission status
*   - Simple enable/data interface
*
* Operation:
*   1. Load data when transmit enable asserted
*   2. Transmit start bit, 8 data bits (LSB first), stop bit
*   3. Assert busy signal during transmission
*   4. Ready for next transmission when complete
*
* Parameters:
*   CLK_FREQ - System clock frequency (Hz)
*   UART_BPS - UART baud rate (bps)
*
* Ports:
*   clk          - System clock input
*   rst_n        - Active-low reset
*   uart_tx_en   - Transmit enable (1 cycle pulse)
*   uart_tx_data - 8-bit data to transmit
*   uart_txd     - UART transmit pin (serial output)
*   uart_tx_busy - Transmission busy flag
*******************************************************************************/
module uart_tx(
    input               clk,           // System clock
    input               rst_n,         // Active-low reset
    input               uart_tx_en,    // Transmit enable
    input     [7:0]     uart_tx_data,  // Data to transmit
    output  reg         uart_txd,      // UART transmit pin
    output  reg         uart_tx_busy   // Transmission busy flag
    );

// Parameters
parameter CLK_FREQ = 50000000;               // System clock frequency (50MHz default)
parameter UART_BPS = 115200;                 // UART baud rate (115200 bps)
localparam BAUD_CNT_MAX = CLK_FREQ/UART_BPS; // Baud rate counter max value for bit timing

// Internal registers
reg  [7:0]  tx_data_t;  // Data register for transmission
reg  [3:0]  tx_cnt;     // Bit counter (0-9 for start + 8 data + stop)
reg  [15:0] baud_cnt;   // Baud rate counter for bit timing

// Main logic

// Load data and start transmission
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        tx_data_t <= 8'b0;
        uart_tx_busy <= 1'b0;
    end
    else if(uart_tx_en) begin                // Load data when enable asserted
        tx_data_t <= uart_tx_data;
        uart_tx_busy <= 1'b1;                // Set busy flag
    end
    else if(tx_cnt == 4'd9 && baud_cnt == BAUD_CNT_MAX - 1) begin
        tx_data_t <= 8'b0;                   // Clear data register
        uart_tx_busy <= 1'b0;                // Clear busy flag
    end
    else begin
        tx_data_t <= tx_data_t;
        uart_tx_busy <= uart_tx_busy;
    end
end

// Baud rate counter
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        baud_cnt <= 16'd0;
    else if(uart_tx_en)
        baud_cnt <= 16'd0;                   // Reset when starting
    else if(uart_tx_busy) begin              // Count during transmission
        if(baud_cnt < BAUD_CNT_MAX - 1'b1)
            baud_cnt <= baud_cnt + 16'b1;
        else
            baud_cnt <= 16'd0;               // Reset at baud rate
    end
    else
        baud_cnt <= 16'd0;                   // Reset when idle
end

// Bit counter
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        tx_cnt <= 4'd0;
    else if(uart_tx_en)
        tx_cnt <= 4'd0;                      // Reset when starting
    else if(uart_tx_busy) begin              // Count during transmission
        if(baud_cnt == BAUD_CNT_MAX - 1'b1)
            tx_cnt <= tx_cnt + 1'b1;         // Increment at each bit
        else
            tx_cnt <= tx_cnt;
    end
    else
        tx_cnt <= 4'd0;                      // Reset when idle
end

// Serial output generation
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        uart_txd <= 1'b1;                     // Idle high
    else if(uart_tx_busy) begin              // During transmission
        case(tx_cnt)
            4'd0 : uart_txd <= 1'b0;           // Start bit
            4'd1 : uart_txd <= tx_data_t[0];   // LSB (bit 0)
            4'd2 : uart_txd <= tx_data_t[1];   // Bit 1
            4'd3 : uart_txd <= tx_data_t[2];   // Bit 2
            4'd4 : uart_txd <= tx_data_t[3];   // Bit 3
            4'd5 : uart_txd <= tx_data_t[4];   // Bit 4
            4'd6 : uart_txd <= tx_data_t[5];   // Bit 5
            4'd7 : uart_txd <= tx_data_t[6];   // Bit 6
            4'd8 : uart_txd <= tx_data_t[7];   // MSB (bit 7)
            4'd9 : uart_txd <= 1'b1;           // Stop bit
            default : uart_txd <= 1'b1;
        endcase
    end
    else
        uart_txd <= 1'b1;                     // Idle high
end

endmodule