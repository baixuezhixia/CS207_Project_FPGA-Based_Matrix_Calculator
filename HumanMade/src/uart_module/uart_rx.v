/*******************************************************************************
* UART Receiver Module
* Description: UART serial data reception with oversampling
* Features: 115200 baud, 8 data bits, 1 start bit, 1 stop bit
* Author: FPGA Learning Platform
* Version: 1.0
*******************************************************************************/

/*******************************************************************************
* UART Receiver Module
* Description: UART serial data reception with oversampling
* Features:
*   - Configurable clock frequency and baud rate
*   - 8-bit data reception with start/stop bits
*   - Oversampling for reliable data capture
*   - Synchronization for asynchronous input
*
* Operation:
*   1. Detects start bit (falling edge on RX line)
*   2. Samples data bits at bit center (oversampling)
*   3. Assembles 8-bit data byte
*   4. Signals completion when stop bit received
*
* Parameters:
*   CLK_FREQ - System clock frequency (Hz)
*   UART_BPS - UART baud rate (bps)
*
* Ports:
*   clk        - System clock input
*   rst_n      - Active-low reset
*   uart_rxd   - UART receive pin (serial input)
*   uart_rx_done - Reception complete flag (1 cycle pulse)
*   uart_rx_data - Received 8-bit data
*******************************************************************************/
module uart_rx(
    input               clk,           // System clock
    input               rst_n,         // Active-low reset

    input               uart_rxd,      // UART receive pin
    output  reg         uart_rx_done,  // Reception complete flag
    output  reg  [7:0]  uart_rx_data   // Received data byte
    );

// Parameters
parameter CLK_FREQ = 50000000;               // System clock frequency (50MHz default)
parameter UART_BPS = 115200;                 // UART baud rate (115200 bps)
localparam BAUD_CNT_MAX = CLK_FREQ/UART_BPS; // Baud rate counter max value for bit timing

// Internal registers
reg          uart_rxd_d0;
reg          uart_rxd_d1;
reg          uart_rxd_d2;
reg          rx_flag;      // Reception active flag
reg  [3:0 ]  rx_cnt;       // Bit counter (0-9 for start + 8 data + stop)
reg  [15:0]  baud_cnt;     // Baud rate counter for bit timing
reg  [7:0 ]  rx_data_t;    // Temporary data register

// Internal wires
wire        start_en;

// Main logic

// Detect start bit (falling edge on RX line when not already receiving)
assign start_en = uart_rxd_d2 & (~uart_rxd_d1) & (~rx_flag);

// Synchronize asynchronous RX input through flip-flop chain
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        uart_rxd_d0 <= 1'b0;
        uart_rxd_d1 <= 1'b0;
        uart_rxd_d2 <= 1'b0;
    end
    else begin
        uart_rxd_d0 <= uart_rxd;
        uart_rxd_d1 <= uart_rxd_d0;
        uart_rxd_d2 <= uart_rxd_d1;
    end
end

// Reception state control
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        rx_flag <= 1'b0;
    else if(start_en)                    // Detect start bit
        rx_flag <= 1'b1;                 // Start reception
    else if((rx_cnt == 4'd9) && (baud_cnt == BAUD_CNT_MAX/2 - 1'b1))
        rx_flag <= 1'b0;                 // End after stop bit
    else
        rx_flag <= rx_flag;
end

// Baud rate counter
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        baud_cnt <= 16'd0;
    else if(rx_flag) begin                // Count during reception
        if(baud_cnt < BAUD_CNT_MAX - 1'b1)
            baud_cnt <= baud_cnt + 16'b1;
        else
            baud_cnt <= 16'd0;              // Reset at baud rate
    end
    else
        baud_cnt <= 16'd0;                  // Reset when idle
end

// Bit counter
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        rx_cnt <= 4'd0;
    else if(rx_flag) begin                // Count during reception
        if(baud_cnt == BAUD_CNT_MAX - 1'b1)
            rx_cnt <= rx_cnt + 1'b1;        // Increment at each bit
        else
            rx_cnt <= rx_cnt;
    end
    else
        rx_cnt <= 4'd0;                     // Reset when idle
end

// Data bit sampling
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        rx_data_t <= 8'b0;
    else if(rx_flag) begin                           // During reception
        if(baud_cnt == BAUD_CNT_MAX/2 - 1'b1) begin  // Sample at bit center
           case(rx_cnt)
               4'd1 : rx_data_t[0] <= uart_rxd_d2;   // LSB (bit 0)
               4'd2 : rx_data_t[1] <= uart_rxd_d2;   // Bit 1
               4'd3 : rx_data_t[2] <= uart_rxd_d2;   // Bit 2
               4'd4 : rx_data_t[3] <= uart_rxd_d2;   // Bit 3
               4'd5 : rx_data_t[4] <= uart_rxd_d2;   // Bit 4
               4'd6 : rx_data_t[5] <= uart_rxd_d2;   // Bit 5
               4'd7 : rx_data_t[6] <= uart_rxd_d2;   // Bit 6
               4'd8 : rx_data_t[7] <= uart_rxd_d2;   // MSB (bit 7)
               default : ;
            endcase
        end
        else
            rx_data_t <= rx_data_t;
    end
    else
        rx_data_t <= 8'b0;
end

// Output data and completion flag
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        uart_rx_done <= 1'b0;
        uart_rx_data <= 8'b0;
    end
    // Set done flag when stop bit is sampled
    else if(rx_cnt == 4'd9 && baud_cnt == BAUD_CNT_MAX/2 - 1'b1) begin
        uart_rx_done <= 1'b1;                 // Reception complete
        uart_rx_data <= rx_data_t;            // Output received data
    end
    else begin
        uart_rx_done <= 1'b0;
        uart_rx_data <= uart_rx_data;
    end
end

endmodule
