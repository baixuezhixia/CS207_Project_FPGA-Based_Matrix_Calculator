/*******************************************************************************
* Generic Memory Pool
* Description: A generic, single-port memory block for data storage.
* It operates on absolute addresses, managed by an external controller.
*******************************************************************************/
module matrix_memory #(
    parameter DATA_WIDTH = 8,
    parameter MEMORY_DEPTH = 256, // 总存储深度，例如 128 �?? 8-bit �??
    // 计算地址位宽: $clog2(MEMORY_DEPTH)
    parameter ADDRESS_WIDTH = 8  // log2(128) = 7
)(
    // Clock and reset
    input wire clk,
    input wire reset,
    input wire clear_mem,

    // Simplified Interface
    input wire write_enable,
    input wire read_enable,
    input [ADDRESS_WIDTH-1:0] address, // 直接使用绝对地址
    input wire [DATA_WIDTH-1:0] data_in,

    // Data output
    output reg [DATA_WIDTH-1:0] data_out,
    output wire xiele
);

    // Memory array
    reg [DATA_WIDTH-1:0] memory [0:MEMORY_DEPTH-1];

    // // Memory write operation
    // always @(posedge clk) begin
    //     if (write_enable) begin
    //         memory[address] <= data_in;
    //     end
    // end
    integer i;
    always @(posedge clk) begin
        // 优先级 1: 清零
        if (clear_mem) begin
            for (i = 0; i < MEMORY_DEPTH; i = i + 1) begin
                memory[i] <= {DATA_WIDTH{1'b0}};
            end
        end 
        // 优先级 2: 写入 (只有在不清零时才执行)
        else if (write_enable) begin
            memory[address] <= data_in;
        end
    end

    // Memory read operation (Synchronous Read)
    always @(posedge clk) begin
        if (reset) begin
            data_out <= {DATA_WIDTH{1'b0}};
        end else if (read_enable) begin
            data_out <= memory[address];
        end
    end

    // // Memory clear operation
    // integer i;
    // always @(posedge clk) begin
    //     if (clear_mem) begin
    //         for (i = 0; i < MEMORY_DEPTH; i = i + 1) begin
    //             memory[i] <= {DATA_WIDTH{1'b0}};
    //         end
    //     end
    // end



    reg [ADDRESS_WIDTH-1:0] scan_ptr;
    reg xiele_flag;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            scan_ptr <= 0;
            xiele_flag <= 1'b0;
        end else begin
            // 每周期扫描一个位�?
            if (memory[scan_ptr] != {DATA_WIDTH{1'b0}})
                xiele_flag <= 1'b1;
            else if (scan_ptr == MEMORY_DEPTH-1)
                xiele_flag <= 1'b0; // 扫完�?轮且全为0则清�?

            // 指针递增
            if (scan_ptr == MEMORY_DEPTH-1)
                scan_ptr <= 0;
            else
                scan_ptr <= scan_ptr + 1;
        end
    end

    assign xiele = xiele_flag;

endmodule