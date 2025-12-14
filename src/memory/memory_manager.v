// 矩阵内存管理器：4 个物理 mem pool，每个尺寸最多存 4 个矩阵
module matrix_memory_manager #(
    parameter MAX_SLOT_NUM = 4          // 物理最多 4 个槽位（4 个 mem pool）
)(
    // System Signals
    input  wire        clk,
    input  wire        rst_n,          // Active-low reset
    input  wire        clear_all_data, // 1 时清空所有 mem pool
    input  wire [1:0]  active_slot_num,// 当前允许的最大槽位 ID（0~3），实际可用槽位数 = active_slot_num+1

    // --- Write Interface ---
    input  wire        wr_en,
    input  wire [2:0]  wr_height,  // Height of the matrix to write (1-5)
    input  wire [2:0]  wr_width,   // Width of the matrix to write (1-5)
    input  wire [2:0]  wr_row,     // Row of the element to write
    input  wire [2:0]  wr_col,     // Column of the element to write
    input  wire [7:0]  wr_data,    // Data to write

    // --- Read Interface ---
    input  wire        rd_en,
    input  wire [2:0]  rd_height,  // Height of the matrix to read (1-5)
    input  wire [2:0]  rd_width,   // Width of the matrix to read (1-5)
    input  wire [1:0]  rd_id,      // ID within the size group (0~3)
    input  wire [2:0]  rd_row,     // Row of the element to read
    input  wire [2:0]  rd_col,     // Column of the element to read
    output wire [7:0]  rd_data,    // Data read from memory

    input  wire [2:0]  search_height,
    input  wire [2:0]  search_width,
    output wire [3:0]  search_result, 

    // --- Control Signals ---
    input  wire        wr_matrix_done,  // 写完一个矩阵拉高一拍
    input  wire [2:0]  wr_done_height,  // 刚写完的矩阵尺寸
    input  wire [2:0]  wr_done_width
);

    //================================================================
    // 1. Memory Pool Instantiation & Layout Calculation
    //================================================================
    // 每个 mem pool 只存每个尺寸的 1 份矩阵：
    // Sum_{h=1..5, w=1..5} (h * w) = 225
    localparam BANK_DEPTH = 225;
    localparam ADDR_WIDTH = 8;   // $clog2(225) ≈ 8

    // 4 个物理 mem pool
    wire [7:0] mem_rd_data [0:3];
    reg  [ADDR_WIDTH-1:0] mem_address [0:3];
    reg  mem_wr_en [0:3];

    genvar bi;
    generate
        for (bi = 0; bi < 4; bi = bi + 1) begin : GEN_MEM_POOL
            matrix_memory #(
                .DATA_WIDTH   (8),
                .MEMORY_DEPTH (BANK_DEPTH),
                .ADDRESS_WIDTH(ADDR_WIDTH)
            ) mem_pool_i (
                .clk        (clk),
                .reset      (~rst_n),
                .clear_mem  (clear_all_data),
                .address    (mem_address[bi]),
                .data_in    (wr_data),
                .data_out   (mem_rd_data[bi]),
                .write_enable(mem_wr_en[bi]),
                .read_enable(1'b1)          // 我们让 RAM 每拍都按 address 读
            );
        end
    endgenerate

    //================================================================
    // 2. 尺寸组内偏移计算（每个 mem pool 一份布局）
    //================================================================
    // 对于给定 (h,w)，返回该尺寸组在“单个 bank 内”的基地址
    function [ADDR_WIDTH-1:0] get_group_base_addr;
        input [2:0] h, w;
        integer i, j;
        reg [ADDR_WIDTH-1:0] base;
        begin
            base = 0;
            for (i = 1; i <= 5; i = i + 1) begin
                for (j = 1; j <= 5; j = j + 1) begin
                    if ((i < h) || (i == h && j < w)) begin
                        base = base + (i * j);
                    end
                end
            end
            get_group_base_addr = base;
        end
    endfunction

    //================================================================
    // 3. 写指针：为每个尺寸 (h,w) 维护要写入的 bank ID (0~3)
    //================================================================
    reg [1:0] fifo_ptr [0:4][0:4]; // 2 bit，可表示 0~3

    reg [3:0] valid_matrix [0:4][0:4]; // 记录每个尺寸组内已存矩阵数（0~4）
    reg [3:0] slot_written_flag [0:4][0:4];

    integer ii, jj;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (ii = 0; ii < 5; ii = ii + 1) begin
                for (jj = 0; jj < 5; jj = jj + 1) begin
                    fifo_ptr[ii][jj] <= 2'd0;
                    valid_matrix[ii][jj] <= 4'd0;
                    slot_written_flag[ii][jj] <= 4'd0;
                end
            end
        end else if (clear_all_data) begin
            for (ii = 0; ii < 5; ii = ii + 1) begin
                for (jj = 0; jj < 5; jj = jj + 1) begin
                    fifo_ptr[ii][jj] <= 2'd0;
                    valid_matrix[ii][jj] <= 4'd0;
                    slot_written_flag[ii][jj] <= 4'd0;
                end
            end
        end else begin
            // --- 1. 处理写数据 (Update Valid Matrix) ---
            if (wr_en) begin
                if (wr_height > 0 && wr_height <= 5 && 
                    wr_width > 0 && wr_width <= 5) begin
                    
                    // 检查当前 Slot 是否是本轮第一次写入
                    if (slot_written_flag[wr_height-1][wr_width-1][fifo_ptr[wr_height-1][wr_width-1]] == 1'b0) begin
                        // 第一次写入：覆盖旧状态 (Reset & Set)
                        valid_matrix[wr_height-1][wr_width-1][fifo_ptr[wr_height-1][wr_width-1]] 
                            <= (wr_data != 8'd0);
                        // 标记为已写入
                        slot_written_flag[wr_height-1][wr_width-1][fifo_ptr[wr_height-1][wr_width-1]] 
                            <= 1'b1;
                    end else begin
                        // 后续写入：累积状态 (Accumulate / OR)
                        if (wr_data != 8'd0)
                            valid_matrix[wr_height-1][wr_width-1][fifo_ptr[wr_height-1][wr_width-1]] 
                                <= 1'b1;
                    end
                end
            end

            // --- 2. 处理矩阵写完成 (Update FIFO Ptr & Clear Next Slot) ---
            if (wr_matrix_done) begin
                if (wr_done_height > 0 && wr_done_height <= 5 &&
                    wr_done_width  > 0 && wr_done_width  <= 5) begin
                    
                    // 更新指针，并清除“下一个”Slot 的 written_flag，使其准备好接收新矩阵
                    if (fifo_ptr[wr_done_height-1][wr_done_width-1] == active_slot_num) begin
                        fifo_ptr[wr_done_height-1][wr_done_width-1] <= 2'd0;
                        slot_written_flag[wr_done_height-1][wr_done_width-1][0] <= 1'b0;
                    end else begin
                        fifo_ptr[wr_done_height-1][wr_done_width-1] 
                            <= fifo_ptr[wr_done_height-1][wr_done_width-1] + 2'd1;
                        slot_written_flag[wr_done_height-1][wr_done_width-1][fifo_ptr[wr_done_height-1][wr_done_width-1] + 1] <= 1'b0;
                    end
                end
            end
        end
    end



    // --- Search Output Logic ---
    // 组合逻辑输出查询结果
    assign search_result = (search_height > 0 && search_height <= 5 && 
                            search_width  > 0 && search_width  <= 5) ? 
                            valid_matrix[search_height-1][search_width-1] : 4'b0;

    //================================================================
    // 4. 地址计算（读 / 写）
    //================================================================
    reg [ADDR_WIDTH-1:0] wr_base_addr;
    reg [ADDR_WIDTH-1:0] rd_base_addr;
    reg [2:0]            current_wr_h, current_wr_w;
    reg [2:0]            current_rd_h, current_rd_w;

    integer k;
    always @(*) begin
        // 默认：不写，地址为 0
        for (k = 0; k < 4; k = k + 1) begin
            mem_wr_en[k]    = 1'b0;
            mem_address[k]  = {ADDR_WIDTH{1'b0}};
        end

        // 归一化尺寸
        current_wr_h = (wr_height  > 0 && wr_height  <= 5) ? wr_height  : 3'd1;
        current_wr_w = (wr_width   > 0 && wr_width   <= 5) ? wr_width   : 3'd1;
        current_rd_h = (rd_height  > 0 && rd_height  <= 5) ? rd_height  : 3'd1;
        current_rd_w = (rd_width   > 0 && rd_width   <= 5) ? rd_width   : 3'd1;

        // 写地址
        if (wr_en) begin
            wr_base_addr = get_group_base_addr(current_wr_h, current_wr_w);
            // 行列偏移
            wr_base_addr = wr_base_addr + (wr_row * current_wr_w) + wr_col;
            // 选择写入的 bank
            case (fifo_ptr[current_wr_h-1][current_wr_w-1])
                2'd0: begin mem_address[0] = wr_base_addr; mem_wr_en[0] = 1'b1; end
                2'd1: begin mem_address[1] = wr_base_addr; mem_wr_en[1] = 1'b1; end
                2'd2: begin mem_address[2] = wr_base_addr; mem_wr_en[2] = 1'b1; end
                2'd3: begin mem_address[3] = wr_base_addr; mem_wr_en[3] = 1'b1; end
            endcase
        end
        // 读地址
        else if (rd_en) begin
            rd_base_addr = get_group_base_addr(current_rd_h, current_rd_w);
            rd_base_addr = rd_base_addr + (rd_row * current_rd_w) + rd_col;

            // 根据 rd_id 选择要读的 bank，但如果 rd_id > active_slot_num，则不访问
            if (rd_id <= active_slot_num) begin
                case (rd_id)
                    2'd0: mem_address[0] = rd_base_addr;
                    2'd1: mem_address[1] = rd_base_addr;
                    2'd2: mem_address[2] = rd_base_addr;
                    2'd3: mem_address[3] = rd_base_addr;
                endcase
            end
            // 否则地址保持默认 0（rd_data 逻辑里会返回 0）
        end
        // 其他情况（既不读也不写）：保持默认
    end

    //================================================================
    // 5. 读数据选择（ID 越界时返回 0）
    //================================================================
    reg [7:0] rd_data_mux;

    always @(*) begin
        if (rd_id > active_slot_num) begin
            rd_data_mux = 8'd0;
        end else begin
            case (rd_id)
                2'd0: rd_data_mux = mem_rd_data[0];
                2'd1: rd_data_mux = mem_rd_data[1];
                2'd2: rd_data_mux = mem_rd_data[2];
                2'd3: rd_data_mux = mem_rd_data[3];
                default: rd_data_mux = 8'd0;
            endcase
        end
    end

    assign rd_data = rd_data_mux;

endmodule