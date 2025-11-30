/*******************************************************************************
* UART Host Interface
* Description: UART communication interface for matrix calculator
* Baud rate: 115200, 8 data bits, 1 stop bit, no parity
*******************************************************************************/

module uart_interface #(
    parameter CLK_FREQ = 100_000_000,  // 100MHz
    parameter BAUD_RATE = 115_200,
    parameter DATA_BITS = 8,
    parameter FIFO_DEPTH = 16,
    parameter FIFO_ADDR_WIDTH = 4
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    // UART signals
    input wire rx,
    output wire tx,

    // Command interface
    output reg [7:0] command_operation,
    output reg [5:0] command_matrix_a_rows,
    output reg [5:0] command_matrix_a_cols,
    output reg [5:0] command_matrix_b_rows,
    output reg [5:0] command_matrix_b_cols,
    output reg [7:0] command_data_type,
    output reg command_valid,
    input wire command_ready,

    // Response interface
    input wire [7:0] response_status,
    input wire response_valid,
    output reg response_ready,

    // Status signals
    output wire rx_active,
    output wire tx_active,
    output wire rx_error,
    output wire tx_error,
    output wire [7:0] rx_byte_counter,
    output wire [7:0] tx_byte_counter
);

// UART parameters
localparam CLK_PER_BIT = CLK_FREQ / BAUD_RATE;
localparam BIT_COUNTER_WIDTH = $clog2(CLK_PER_BIT);
localparam BIT_INDEX_WIDTH = $clog2(DATA_BITS + 2); // data + start + stop

// Internal signals for RX
reg rx_sync, rx_sync2;
reg [BIT_COUNTER_WIDTH-1:0] rx_bit_counter;
reg [BIT_INDEX_WIDTH-1:0] rx_bit_index;
reg [DATA_BITS-1:0] rx_shift_reg;
reg rx_active_reg, rx_done;
reg rx_error_reg;

// Internal signals for TX
reg [BIT_COUNTER_WIDTH-1:0] tx_bit_counter;
reg [BIT_INDEX_WIDTH-1:0] tx_bit_index;
reg [DATA_BITS-1:0] tx_shift_reg;
reg tx_active_reg, tx_done;
reg tx_error_reg;
reg tx_start;

// FIFO signals
reg [DATA_BITS-1:0] rx_fifo [0:FIFO_DEPTH-1];
reg [FIFO_ADDR_WIDTH-1:0] rx_fifo_head, rx_fifo_tail;
reg rx_fifo_full, rx_fifo_empty;

reg [DATA_BITS-1:0] tx_fifo [0:FIFO_DEPTH-1];
reg [FIFO_ADDR_WIDTH-1:0] tx_fifo_head, tx_fifo_tail;
reg tx_fifo_full, tx_fifo_empty;

// Command parser state machine
reg [3:0] command_state;
reg [7:0] command_byte_counter;
reg [7:0] command_buffer [0:7];

// Response formatter state machine
reg [3:0] response_state;
reg [7:0] response_byte_counter;

// RX synchronization and edge detection
always @(posedge clk) begin
    if (reset) begin
        rx_sync <= 1'b1;
        rx_sync2 <= 1'b1;
    end else begin
        rx_sync <= rx;
        rx_sync2 <= rx_sync;
    end
end

// UART Receiver
always @(posedge clk) begin
    if (reset) begin
        rx_bit_counter <= 0;
        rx_bit_index <= 0;
        rx_shift_reg <= 0;
        rx_active_reg <= 1'b0;
        rx_done <= 1'b0;
        rx_error_reg <= 1'b0;
    end else begin
        rx_done <= 1'b0;
        rx_error_reg <= 1'b0;

        if (!rx_active_reg && (rx_sync2 == 1'b0)) begin
            // Start bit detected
            rx_active_reg <= 1'b1;
            rx_bit_counter <= CLK_PER_BIT / 2; // Sample in middle of bit
            rx_bit_index <= 0;
        end else if (rx_active_reg) begin
            if (rx_bit_counter < CLK_PER_BIT - 1) begin
                rx_bit_counter <= rx_bit_counter + 1;
            end else begin
                rx_bit_counter <= 0;

                if (rx_bit_index == 0) begin
                    // Start bit
                    if (rx_sync2 != 1'b0) begin
                        rx_error_reg <= 1'b1;
                        rx_active_reg <= 1'b0;
                    end else begin
                        rx_bit_index <= rx_bit_index + 1;
                    end
                end else if (rx_bit_index <= DATA_BITS) begin
                    // Data bits
                    rx_shift_reg <= {rx_sync2, rx_shift_reg[DATA_BITS-1:1]};
                    rx_bit_index <= rx_bit_index + 1;
                end else if (rx_bit_index == DATA_BITS + 1) begin
                    // Stop bit
                    if (rx_sync2 != 1'b1) begin
                        rx_error_reg <= 1'b1;
                    end else begin
                        rx_done <= 1'b1;
                    end
                    rx_active_reg <= 1'b0;
                end
            end
        end
    end
end

// RX FIFO
always @(posedge clk) begin
    if (reset) begin
        rx_fifo_head <= 0;
        rx_fifo_tail <= 0;
    end else if (rx_done && !rx_fifo_full) begin
        rx_fifo[rx_fifo_head] <= rx_shift_reg;
        rx_fifo_head <= rx_fifo_head + 1;
    end
end

assign rx_fifo_full = ((rx_fifo_head + 1) == rx_fifo_tail);
assign rx_fifo_empty = (rx_fifo_head == rx_fifo_tail);

// UART Transmitter
assign tx = tx_active_reg ? tx_shift_reg[0] : 1'b1;

always @(posedge clk) begin
    if (reset) begin
        tx_bit_counter <= 0;
        tx_bit_index <= 0;
        tx_shift_reg <= 0;
        tx_active_reg <= 1'b0;
        tx_done <= 1'b0;
        tx_error_reg <= 1'b0;
        tx_start <= 1'b0;
    end else begin
        tx_done <= 1'b0;
        tx_start <= 1'b0;

        if (!tx_active_reg && !tx_fifo_empty) begin
            // Start transmission
            tx_active_reg <= 1'b1;
            tx_shift_reg <= {1'b1, tx_fifo[tx_fifo_tail], 1'b0}; // Stop + data + start
            tx_bit_counter <= 0;
            tx_bit_index <= 0;
            tx_fifo_tail <= tx_fifo_tail + 1;
        end else if (tx_active_reg) begin
            if (tx_bit_counter < CLK_PER_BIT - 1) begin
                tx_bit_counter <= tx_bit_counter + 1;
            end else begin
                tx_bit_counter <= 0;
                tx_shift_reg <= {1'b1, tx_shift_reg[DATA_BITS:1]};
                tx_bit_index <= tx_bit_index + 1;

                if (tx_bit_index >= DATA_BITS + 2) begin
                    tx_active_reg <= 1'b0;
                    tx_done <= 1'b1;
                end
            end
        end
    end
end

// TX FIFO
assign tx_fifo_full = ((tx_fifo_head + 1) == tx_fifo_tail);
assign tx_fifo_empty = (tx_fifo_head == tx_fifo_tail);

// Command parser FSM
localparam CMD_IDLE = 4'd0;
localparam CMD_RECEIVE = 4'd1;
localparam CMD_PROCESS = 4'd2;

always @(posedge clk) begin
    if (reset) begin
        command_state <= CMD_IDLE;
        command_byte_counter <= 0;
        command_valid <= 1'b0;
    end else begin
        command_valid <= 1'b0;

        case (command_state)
            CMD_IDLE: begin
                if (!rx_fifo_empty) begin
                    command_state <= CMD_RECEIVE;
                    command_byte_counter <= 0;
                end
            end

            CMD_RECEIVE: begin
                if (!rx_fifo_empty && command_byte_counter < 8) begin
                    command_buffer[command_byte_counter] <= rx_fifo[rx_fifo_tail];
                    rx_fifo_tail <= rx_fifo_tail + 1;
                    command_byte_counter <= command_byte_counter + 1;

                    if (command_byte_counter == 7) begin
                        command_state <= CMD_PROCESS;
                    end
                end
            end

            CMD_PROCESS: begin
                // Extract command fields
                command_operation <= command_buffer[0];
                command_matrix_a_rows <= command_buffer[1][5:0];
                command_matrix_a_cols <= command_buffer[2][5:0];
                command_matrix_b_rows <= command_buffer[3][5:0];
                command_matrix_b_cols <= command_buffer[4][5:0];
                command_data_type <= command_buffer[5];
                command_valid <= 1'b1;

                if (command_ready) begin
                    command_state <= CMD_IDLE;
                end
            end
        endcase
    end
end

// Response formatter
localparam RESP_IDLE = 4'd0;
localparam RESP_SEND_STATUS = 4'd1;
localparam RESP_SEND_DATA = 4'd2;

always @(posedge clk) begin
    if (reset) begin
        response_state <= RESP_IDLE;
        response_byte_counter <= 0;
        response_ready <= 1'b0;
    end else begin
        response_ready <= 1'b0;

        case (response_state)
            RESP_IDLE: begin
                if (response_valid) begin
                    response_state <= RESP_SEND_STATUS;
                    response_byte_counter <= 0;
                end
            end

            RESP_SEND_STATUS: begin
                if (!tx_fifo_full) begin
                    tx_fifo[tx_fifo_head] <= response_status;
                    tx_fifo_head <= tx_fifo_head + 1;
                    response_state <= RESP_SEND_DATA;
                    response_byte_counter <= 1;
                end
            end

            RESP_SEND_DATA: begin
                // Send additional response data (placeholder)
                if (!tx_fifo_full && response_byte_counter < 4) begin
                    tx_fifo[tx_fifo_head] <= 8'h00; // Placeholder data
                    tx_fifo_head <= tx_fifo_head + 1;
                    response_byte_counter <= response_byte_counter + 1;

                    if (response_byte_counter == 3) begin
                        response_state <= RESP_IDLE;
                        response_ready <= 1'b1;
                    end
                end
            end
        endcase
    end
end

// Status assignments
assign rx_active = rx_active_reg;
assign tx_active = tx_active_reg;
assign rx_error = rx_error_reg;
assign tx_error = tx_error_reg;
assign rx_byte_counter = rx_fifo_head - rx_fifo_tail;
assign tx_byte_counter = tx_fifo_head - tx_fifo_tail;

endmodule

/*******************************************************************************
* UART Transmitter Helper Module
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
    output wire busy,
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
                bit_index <= bit_index + 1;

                if (bit_index <= DATA_BITS) begin
                    tx <= shift_reg[0];
                    shift_reg <= {1'b1, shift_reg[DATA_BITS:1]};
                end else begin
                    active <= 1'b0;
                    tx <= 1'b1;
                end
            end
        end
    end
end

endmodule