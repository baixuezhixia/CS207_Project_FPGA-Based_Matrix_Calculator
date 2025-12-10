// ### 如何使用这个模块
//
// 1.  **写入�?个完整的矩阵**:
//     *   �? `wr_height` �? `wr_width` 设置为你要写入的矩阵尺寸（例�? 3 x 2）�??
//     *   使用循环，依次将 `wr_row`、`wr_col` �? `wr_data` 设置为每个元素的值，并在每个时钟周期拉高 `wr_en`�?
//     *   当整个矩阵（例如 3x2=6 个元素）写入完毕后，在下�?个时钟周期将 `wr_matrix_done` 拉高，同时把 `wr_done_height` �? `wr_done_width` 设置为刚写入的矩阵尺寸（3 x 2）�?�这会翻转对应尺寸组的内部写指针，准备覆盖最旧的矩阵�?
//
// 2.  **读取�?个元�?**:
//     *   �? `rd_height` �? `rd_width` 设置为目标矩阵的尺寸�?
//     *   �? `rd_id` 设置为你要读取的矩阵在该尺寸组内�? ID�?0 代表第一个，1 代表第二个）�?
//     *   �? `rd_row` �? `rd_col` 设置为目标元素的行列�?
//     *   拉高 `rd_en`，下�?个时钟周�? `rd_data` 端口就会输出读取到的数据�?
//
// 这个设计将所有复杂的管理逻辑都封装好了，对外提供了清晰易用的接口，完美满足了你的�?求�??


module matrix_memory_manager #(
    parameter MAX_MATRIX_NUM = 4 // 每个尺寸组内存储矩阵的数量
)(
    // System Signals
    input wire clk,
    input wire rst_n, // Active-low reset
    input wire clear_all_data, // Signal to wipe the entire memory
    input wire [1:0] active_slot_num,

    // --- Write Interface ---
    input wire wr_en,
    input wire [2:0] wr_height, // Height of the matrix to write (1-5)
    input wire [2:0] wr_width,  // Width of the matrix to write (1-5)
    input wire [2:0] wr_row,    // Row of the element to write
    input wire [2:0] wr_col,    // Column of the element to write
    input wire [7:0] wr_data,   // Data to write

    // --- Read Interface ---
    input wire rd_en,
    input wire [2:0] rd_height, // Height of the matrix to read (1-5)
    input wire [2:0] rd_width,  // Width of the matrix to read (1-5)
    input wire [1:0] rd_id,     // ID within the size group (0 or 1)
    input wire [2:0] rd_row,    // Row of the element to read
    input wire [2:0] rd_col,    // Column of the element to read
    output wire [7:0] rd_data,  // Data read from memory

    // --- Control Signals ---
    // Signal to advance the write pointer for a given size group after a matrix is fully written
    input wire wr_matrix_done, 
    input wire [2:0] wr_done_height,
    input wire [2:0] wr_done_width
);
    //================================================================
    // 1. Memory Pool Instantiation & Layout Calculation
    //================================================================

    // Total memory calculation: Sum of (2 * H * W) for all H,W from 1 to 5.
    // This is a fixed, pre-calculated value.
    // Sum_{h=1 to 5, w=1 to 5} (2 * h * w) = 2 * (Sum h) * (Sum w) = 2 * 15 * 15 = 450
    localparam TOTAL_MEM_DEPTH = 900;
    localparam ADDR_WIDTH = 10; // $clog2(450) = 9
    

    wire [7:0] mem_rd_data;
    reg  [ADDR_WIDTH-1:0] mem_address;
    reg  mem_wr_en;

    matrix_memory #(
        .DATA_WIDTH(8),
        .MEMORY_DEPTH(TOTAL_MEM_DEPTH),
        .ADDRESS_WIDTH(ADDR_WIDTH)
    ) mem_pool (
        .clk(clk),
        .reset(~rst_n), // Assuming matrix_memory has active-high reset
        .clear_mem(clear_all_data),
        .address(mem_address),
        .data_in(wr_data),
        .data_out(mem_rd_data),
        .write_enable(mem_wr_en),
        .read_enable(rd_en)
    );

    assign rd_data = mem_rd_data;

    // Function to get the base address for a given size group
    function [ADDR_WIDTH-1:0] get_group_base_addr;
        input [2:0] h, w;
        integer i, j;
        reg [ADDR_WIDTH-1:0] base;
        begin
            base = 0;
            // Sum the sizes of all preceding groups
            for (i = 1; i <= 5; i = i + 1) begin
                for (j = 1; j <= 5; j = j + 1) begin
                    if ((i < h) || (i == h && j < w)) begin
                        base = base + ((MAX_MATRIX_NUM) * i * j); // Each group stores 2 matrices
                    end
                end
            end
            get_group_base_addr = base;
        end
    endfunction

    //================================================================
    // 2. Metadata and FIFO Pointer Management
    //================================================================

    // For each of the 25 possible sizes (1x1 to 5x5), we need a 1-bit write pointer.
    // fifo_ptr[h-1][w-1] points to the slot (0 or 1) to be written next.
    reg [1:0] fifo_ptr [0:4][0:4];
    
    integer ii, j;
    // When wr_matrix_done is asserted for a specific size, flip its pointer.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Reset does not clear data, but should reset pointers
            
            for (ii = 0; ii < 5; ii = ii + 1) begin
                for (j = 0; j < 5; j = j + 1) begin
                    fifo_ptr[ii][j] <= 1'b0;
                end
            end
        end else if (wr_matrix_done) begin
            // When a matrix of size (wr_done_height, wr_done_width) is finished,
            // advance the corresponding pointer to implement FIFO overwrite.
            if (wr_done_height > 0 && wr_done_height <= 5 && wr_done_width > 0 && wr_done_width <= 5) begin
                if (fifo_ptr[wr_done_height-1][wr_done_width-1] == active_slot_num)
                    fifo_ptr[wr_done_height-1][wr_done_width-1] <= 0;
                else
                    fifo_ptr[wr_done_height-1][wr_done_width-1] <=
                        fifo_ptr[wr_done_height-1][wr_done_width-1] + 1'b1;
            end
        end
    end

    //================================================================
    // 3. Address Calculation for Read and Write
    //================================================================
    
    reg [ADDR_WIDTH-1:0] wr_base_addr;
    reg [ADDR_WIDTH-1:0] rd_base_addr;
    reg [2:0] current_wr_h, current_wr_w;
    reg [2:0] current_rd_h, current_rd_w;
    
    always @(*) begin
        // --- Write Address Calculation ---
        mem_wr_en = 1'b0;
        wr_base_addr = 0;
        current_wr_h = (wr_height > 0 && wr_height <= 5) ? wr_height : 1;
        current_wr_w = (wr_width > 0 && wr_width <= 5) ? wr_width : 1;

        if (wr_en) begin
            // 1. Get the base address of the size group
            wr_base_addr = get_group_base_addr( current_wr_h, current_wr_w);
            
            // 2. Add offset for the slot selected by the FIFO pointer
            wr_base_addr = wr_base_addr + (fifo_ptr[current_wr_h-1][current_wr_w-1] * current_wr_h * current_wr_w);
            
            // 3. Add final offset for the specific element (row, col)
            mem_address = wr_base_addr + (wr_row * current_wr_w) + wr_col;
            mem_wr_en = 1'b1;
        end
        
        // --- Read Address Calculation ---
        // (This part is combinational and directly drives the read address when not writing)
        else if (rd_en) begin
            rd_base_addr = 0;
            current_rd_h = (rd_height > 0 && rd_height <= 5) ? rd_height : 1;
            current_rd_w = (rd_width > 0 && rd_width <= 5) ? rd_width : 1;

            // 1. Get base address of the size group
            rd_base_addr = get_group_base_addr(current_rd_h, current_rd_w);
            
            // 2. Add offset for the requested ID (0 or 1)
            rd_base_addr = rd_base_addr + (rd_id * current_rd_h * current_rd_w);
            
            // 3. Add final offset for the element
            mem_address = rd_base_addr + (rd_row * current_rd_w) + rd_col;
        end else begin
            mem_address = 0; // Default address
        end
    end

endmodule