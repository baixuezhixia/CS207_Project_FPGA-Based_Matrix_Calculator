OP_SELECT: begin // 在op select阶段下，再次对operation type开启操作
                    case(op_ui_state)
                        OP_SHOW_ALL_INFO: begin
                            case(info_step)
                                0: begin // Init
                                    info_h <= 1;
                                    info_w <= 1;
                                    total_matrices <= 0;
                                    info_step <= 1;
                                end
                                1: begin // Set search params
                                    search_height <= info_h;
                                    search_width <= info_w;
                                    info_step <= 2;
                                end
                                2: begin // Accumulate total
                                    total_matrices <= total_matrices + dim_count_wire;
                                    if (info_w == 5) begin
                                        info_w <= 1;
                                        if (info_h == 5) begin
                                            info_step <= 3; 
                                        end else begin
                                            info_h <= info_h + 1;
                                            info_step <= 1;
                                        end
                                    end else begin
                                        info_w <= info_w + 1;
                                        info_step <= 1;
                                    end
                                end
                                3: begin // Print Total Count
                                    tx_fifo_wr_en <= 1;
                                    if (total_matrices >= 10) begin
                                        tx_fifo_wr_data <= (total_matrices / 10) + 8'h30;
                                        info_step <= 20;
                                    end else begin
                                        tx_fifo_wr_data <= total_matrices + 8'h30;
                                        info_step <= 4;
                                    end
                                end
                                20: begin
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= (total_matrices % 10) + 8'h30;
                                    info_step <= 4;
                                end
                                4: begin // Print Newline
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h0A;
                                    info_h <= 1;
                                    info_w <= 1;
                                    info_step <= 5;
                                end
                                5: begin // Set search params for details
                                    search_height <= info_h;
                                    search_width <= info_w;
                                    info_step <= 6;
                                end
                                6: begin // Check and Print
                                    if (dim_count_wire > 0) begin
                                        // Print m
                                        tx_fifo_wr_en <= 1;
                                        tx_fifo_wr_data <= info_h + 8'h30;
                                        info_step <= 7;
                                    end else begin
                                        info_step <= 12; // Skip
                                    end
                                end
                                7: begin // *
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h2A; 
                                    info_step <= 8;
                                end
                                8: begin // n
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= info_w + 8'h30;
                                    info_step <= 9;
                                end
                                9: begin // *
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h2A;
                                    info_step <= 10;
                                end
                                10: begin // x
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= dim_count_wire + 8'h30;
                                    info_step <= 11;
                                end
                                11: begin // Space
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h20;
                                    info_step <= 12;
                                end
                                12: begin // Loop control
                                    tx_fifo_wr_en <= 0;
                                    if (info_w == 5) begin
                                        info_w <= 1;
                                        if (info_h == 5) begin
                                            info_step <= 13;
                                        end else begin
                                            info_h <= info_h + 1;
                                            info_step <= 5;
                                        end
                                    end else begin
                                        info_w <= info_w + 1;
                                        info_step <= 5;
                                    end
                                end
                                13: begin // Finish
                                    tx_fifo_wr_en <= 1;
                                    tx_fifo_wr_data <= 8'h0A; // Final newline
                                    op_ui_state <= OP_WAIT_DIM_INPUT; // Changed from OP_READY_TO_CALC
                                    dim_input_step <= 0;
                                end
                            endcase
                        end

                        // --- 1. Input Dimensions for Matrix 1 ---
                        OP_WAIT_DIM_INPUT: begin
                            case(dim_input_step)
                                0: begin // Request height
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        dim_input_step <= 1;
                                    end
                                end
                                1: begin read_fifo <= 0; dim_input_step <= 2; end
                                2: begin 
                                    matrix1_h <= fifo_out_data[2:0]; 
                                    dim_input_step <= 3; 
                                end
                                3: begin // Request width
                                    if (!fifo_empty) begin
                                        read_fifo <= 1;
                                        dim_input_step <= 4;
                                    end
                                end
                                4: begin read_fifo <= 0; dim_input_step <= 5; end
                                5: begin 
                                    matrix1_w <= fifo_out_data[2:0]; 
                                    dim_input_step <= 0;
                                    op_ui_state <= OP_SHOW_MATCH_LIST;
                                    match_list_step <= 0;
                                end
                            endcase
                        end

                        // --- 2. Show List & Select Matrix 1 ---
                        OP_SHOW_MATCH_LIST: begin
                            case (match_list_step)
                                0: begin
                                    search_height <= matrix1_h;
                                    search_width  <= matrix1_w;
                                    check_id_iter <= 0;
                                    match_list_step <= 1;
                                end
                                1: begin // Check if ID exists
                                    if (search_result[check_id_iter] == 1'b1) begin
                                        tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h49; // 'I'
                                        match_list_step <= 2;
                                    end else begin
                                        match_list_step <= 10; // Next ID
                                    end
                                end
                                2: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h44; match_list_step <= 3; end // 'D'
                                3: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20; match_list_step <= 4; end // ' '
                                4: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= check_id_iter + 8'h30; match_list_step <= 5; end
                                5: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3A; match_list_step <= 6; end // ':'
                                6: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; match_list_step <= 7; end // '\n'
                                7: begin print_r <= 0; print_c <= 0; match_list_step <= 8; end
                                8: begin // Read Memory
                                    manager_rd_en <= 1;
                                    manager_rd_id <= check_id_iter;
                                    manager_rd_h  <= search_height;
                                    manager_rd_w  <= search_width;
                                    manager_rd_row <= print_r;
                                    manager_rd_col <= print_c;
                                    match_list_step <= 12;
                                end
                                12: begin manager_rd_en <= 0; match_list_step <= 9; end
                                9: begin // Print Data
                                    tx_fifo_wr_en <= 1;
                                    if (manager_rd_data < 10) tx_fifo_wr_data <= manager_rd_data + 8'h30;
                                    else tx_fifo_wr_data <= 8'h41 + (manager_rd_data - 10);
                                    match_list_step <= 13;
                                end
                                13: begin // Loop
                                    tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20;
                                    if (print_c == search_width - 1) begin
                                        tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A;
                                        print_c <= 0;
                                        if (print_r == search_height - 1) match_list_step <= 10;
                                        else begin print_r <= print_r + 1; match_list_step <= 8; end
                                    end else begin
                                        print_c <= print_c + 1; match_list_step <= 8;
                                    end
                                end
                                10: begin // Next ID
                                    tx_fifo_wr_en <= 0;
                                    if (check_id_iter == 3) match_list_step <= 15;
                                    else begin check_id_iter <= check_id_iter + 1; match_list_step <= 1; end
                                end
                                15: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h53; match_list_step <= 16; end // S
                                16: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h45; match_list_step <= 17; end // E
                                17: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4C; match_list_step <= 18; end // L
                                18: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; match_list_step <= 19; end // >
                                19: begin
                                    tx_fifo_wr_en <= 0;
                                    if (!fifo_empty) begin read_fifo <= 1; match_list_step <= 20; end
                                end
                                20: begin read_fifo <= 0; match_list_step <= 21; end
                                21: begin
                                    if (fifo_out_data <= 3 && search_result[fifo_out_data] == 1'b1) begin
                                        selected_matrix_id1 <= fifo_out_data[1:0];
                                        // Decide next step based on Op
                                        if (operation_type == OP_ADD || operation_type == OP_MATRIX_MUL) begin
                                            op_ui_state <= OP_WAIT_DIM_INPUT2;
                                            dim_input_step <= 0;
                                        end else begin
                                            op_ui_state <= OP_CONFIRMATION;
                                            confirm_step <= 0;
                                        end
                                        match_list_step <= 0;
                                    end else begin
                                        match_list_step <= 15; // Retry
                                    end
                                end
                            endcase
                        end

                        // --- 3. Input Dimensions for Matrix 2 (Binary Ops) ---
                        OP_WAIT_DIM_INPUT2: begin
                            case(dim_input_step)
                                0: begin if (!fifo_empty) begin read_fifo <= 1; dim_input_step <= 1; end end
                                1: begin read_fifo <= 0; dim_input_step <= 2; end
                                2: begin matrix2_h <= fifo_out_data[2:0]; dim_input_step <= 3; end
                                3: begin if (!fifo_empty) begin read_fifo <= 1; dim_input_step <= 4; end end
                                4: begin read_fifo <= 0; dim_input_step <= 5; end
                                5: begin 
                                    matrix2_w <= fifo_out_data[2:0]; 
                                    dim_input_step <= 0;
                                    op_ui_state <= OP_SHOW_MATCH_LIST2;
                                    match_list_step <= 0;
                                end
                            endcase
                        end

                        // --- 4. Show List & Select Matrix 2 ---
                        OP_SHOW_MATCH_LIST2: begin
                            // Reuse logic structure, just different storage
                            case (match_list_step)
                                0: begin
                                    search_height <= matrix2_h;
                                    search_width  <= matrix2_w;
                                    check_id_iter <= 0;
                                    match_list_step <= 1;
                                end
                                1: begin if (search_result[check_id_iter] == 1'b1) begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h49; match_list_step <= 2; end else match_list_step <= 10; end
                                2: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h44; match_list_step <= 3; end
                                3: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20; match_list_step <= 4; end
                                4: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= check_id_iter + 8'h30; match_list_step <= 5; end
                                5: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3A; match_list_step <= 6; end
                                6: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; match_list_step <= 7; end
                                7: begin print_r <= 0; print_c <= 0; match_list_step <= 8; end
                                8: begin manager_rd_en <= 1; manager_rd_id <= check_id_iter; manager_rd_h <= search_height; manager_rd_w <= search_width; manager_rd_row <= print_r; manager_rd_col <= print_c; match_list_step <= 12; end
                                12: begin manager_rd_en <= 0; match_list_step <= 9; end
                                9: begin tx_fifo_wr_en <= 1; if (manager_rd_data < 10) tx_fifo_wr_data <= manager_rd_data + 8'h30; else tx_fifo_wr_data <= 8'h41 + (manager_rd_data - 10); match_list_step <= 13; end
                                13: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h20; if (print_c == search_width - 1) begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h0A; print_c <= 0; if (print_r == search_height - 1) match_list_step <= 10; else begin print_r <= print_r + 1; match_list_step <= 8; end end else begin print_c <= print_c + 1; match_list_step <= 8; end end
                                10: begin tx_fifo_wr_en <= 0; if (check_id_iter == 3) match_list_step <= 15; else begin check_id_iter <= check_id_iter + 1; match_list_step <= 1; end end
                                15: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h53; match_list_step <= 16; end
                                16: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h45; match_list_step <= 17; end
                                17: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h4C; match_list_step <= 18; end
                                18: begin tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3E; match_list_step <= 19; end
                                19: begin tx_fifo_wr_en <= 0; if (!fifo_empty) begin read_fifo <= 1; match_list_step <= 20; end end
                                20: begin read_fifo <= 0; match_list_step <= 21; end
                                21: begin
                                    if (fifo_out_data <= 3 && search_result[fifo_out_data] == 1'b1) begin
                                        selected_matrix_id2 <= fifo_out_data[1:0];
                                        op_ui_state <= OP_CONFIRMATION;
                                        confirm_step <= 0;
                                        match_list_step <= 0;
                                    end else begin
                                        match_list_step <= 15;
                                    end
                                end
                            endcase
                        end

                        // --- 5. Confirmation ---
                        OP_CONFIRMATION: begin // Replaced OP_VALIDATE with Confirmation first
                            if (confirm_step == 0) begin
                                timer_load <= 1; timer_en <= 0; confirm_step <= 1;
                                tx_fifo_wr_en <= 1; tx_fifo_wr_data <= 8'h3F; // '?'
                            end else begin
                                timer_load <= 0; timer_en <= 1;
                                if (is_timeout) begin
                                    op_ui_state <= OP_SHOW_ALL_INFO; // Timeout reset
                                    timer_en <= 0;
                                end else if (confirm_btn) begin
                                    op_ui_state <= OP_VALIDATE;
                                    timer_en <= 0;
                                end
                            end
                        end

                        // --- 6. Validate ---
                        OP_VALIDATE: begin
                            // Simple validation
                            if (operation_type == OP_MATRIX_MUL) begin
                                if (matrix1_w != matrix2_h) begin
                                    // Error
                                    op_ui_state <= OP_SHOW_ALL_INFO; 
                                end else begin
                                    op_ui_state <= OP_READY_TO_CALC;
                                end
                            end else begin
                                op_ui_state <= OP_READY_TO_CALC;
                            end
                        end

                        OP_READY_TO_CALC: begin
                            case(operation_type) // This starts the calculation procedure, some prior steps are needed.
                                OP_ADD: begin
                                    case(calc_step)
                                        // Simplified OP_ADD using pre-selected IDs
                                        0: begin // Read first operand
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id1;
                                            manager_rd_h <= matrix1_h;
                                            manager_rd_w <= matrix1_w;
                                            manager_rd_row <= add_row_count;
                                            manager_rd_col <= add_col_count;
                                            calc_step <= 1;
                                        end
                                        1: begin manager_rd_en <= 0; calc_step <= 2; end
                                        2: begin 
                                            add_operand_a <= manager_rd_data;
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id2;
                                            manager_rd_h <= matrix1_h; // Add requires same dims
                                            manager_rd_w <= matrix1_w;
                                            manager_rd_row <= add_row_count;
                                            manager_rd_col <= add_col_count;
                                            calc_step <= 3;
                                        end
                                        3: begin manager_rd_en <= 0; calc_step <= 4; end
                                        4: begin 
                                            add_operand_b <= manager_rd_data;
                                            manager_wr_en <= 1;
                                            manager_wr_data <= add_operand_a + add_operand_b;
                                            manager_wr_h <= matrix1_h;
                                            manager_wr_w <= matrix1_w;
                                            manager_wr_row <= add_row_count;
                                            manager_wr_col <= add_col_count;
                                            calc_step <= 5;
                                        end
                                        5: begin 
                                            manager_wr_en <= 0;
                                            if (add_col_count == matrix1_w - 1) begin
                                                add_col_count <= 0;
                                                if (add_row_count == matrix1_h - 1) begin
                                                    manager_wr_matrix_done <= 1;
                                                    manager_wr_done_h <= matrix1_h;
                                                    manager_wr_done_w <= matrix1_w;
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO; // Done
                                                end else begin
                                                    add_row_count <= add_row_count + 1;
                                                    calc_step <= 0;
                                                end
                                            end else begin
                                                add_col_count <= add_col_count + 1;
                                                calc_step <= 0;
                                            end
                                        end
                                    endcase
                                end
                                OP_MATRIX_MUL: begin 
                                    // Simplified OP_MATRIX_MUL using pre-selected IDs
                                    case(calc_step)
                                        0: begin // Init
                                            mm_row <= 0; mm_col <= 0; mm_k <= 0; mm_acc <= 0;
                                            calc_step <= 20;
                                        end
                                        20: begin // Read A
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id1;
                                            manager_rd_h <= matrix1_h;
                                            manager_rd_w <= matrix1_w;
                                            manager_rd_row <= mm_row;
                                            manager_rd_col <= mm_k;
                                            calc_step <= 21;
                                        end
                                        21: begin manager_rd_en <= 0; calc_step <= 22; end
                                        22: begin 
                                            mm_a <= manager_rd_data;
                                            manager_rd_en <= 1;
                                            manager_rd_id <= selected_matrix_id2;
                                            manager_rd_h <= matrix2_h;
                                            manager_rd_w <= matrix2_w;
                                            manager_rd_row <= mm_k;
                                            manager_rd_col <= mm_col;
                                            calc_step <= 23;
                                        end
                                        23: begin manager_rd_en <= 0; calc_step <= 24; end
                                        24: begin 
                                            mm_b <= manager_rd_data;
                                            mm_acc <= mm_acc + mm_a * manager_rd_data;
                                            if (mm_k == matrix1_w - 1) calc_step <= 25;
                                            else begin mm_k <= mm_k + 1; calc_step <= 20; end
                                        end
                                        25: begin 
                                            manager_wr_en <= 1;
                                            manager_wr_data <= mm_acc[7:0];
                                            manager_wr_h <= matrix1_h;
                                            manager_wr_w <= matrix2_w;
                                            manager_wr_row <= mm_row;
                                            manager_wr_col <= mm_col;
                                            calc_step <= 26;
                                        end
                                        26: begin 
                                            manager_wr_en <= 0;
                                            mm_acc <= 0; mm_k <= 0;
                                            if (mm_col == matrix2_w - 1) begin
                                                mm_col <= 0;
                                                if (mm_row == matrix1_h - 1) begin
                                                    manager_wr_matrix_done <= 1;
                                                    manager_wr_done_h <= matrix1_h;
                                                    manager_wr_done_w <= matrix2_w;
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO;
                                                end else begin
                                                    mm_row <= mm_row + 1;
                                                    calc_step <= 20;
                                                end
                                            end else begin
                                                mm_col <= mm_col + 1;
                                                calc_step <= 20;
                                            end
                                        end
                                    endcase
                                end
                                OP_SCALAR_MUL: begin // I want an int input, then id, height, width
                                    case(calc_step)
                                        // 0-11: 读取参数 (Scalar, ID, H, W)
                                        0: begin // 读取标量值
                                            if (!fifo_empty) begin
                                                read_fifo <= 1;
                                                calc_step <= 1;
                                            end
                                        end
                                        1: begin
                                            read_fifo <= 0;
                                            calc_step <= 2;
                                        end
                                        2: begin
                                            scalar_val <= fifo_out_data;
                                            calc_step <= 3;
                                        end
                                        3: begin // 读取矩阵ID
                                            if (!fifo_empty) begin
                                                read_fifo <= 1;
                                                calc_step <= 4;
                                            end
                                        end
                                        4: begin
                                            read_fifo <= 0;
                                            calc_step <= 5;
                                        end
                                        5: begin
                                            scalar_matrix_id <= fifo_out_data[2:0];
                                            calc_step <= 6;
                                        end
                                        6: begin // 读取高度
                                            if (!fifo_empty) begin
                                                read_fifo <= 1;
                                                calc_step <= 7;
                                            end
                                        end
                                        7: begin
                                            read_fifo <= 0;
                                            calc_step <= 8;
                                        end
                                        8: begin
                                            scalar_matrix_h <= fifo_out_data[2:0];
                                            calc_step <= 9;
                                        end
                                        9: begin // 读取宽度
                                            if (!fifo_empty) begin
                                                read_fifo <= 1;
                                                calc_step <= 10;
                                            end
                                        end
                                        10: begin
                                            read_fifo <= 0;
                                            calc_step <= 11;
                                        end
                                        11: begin
                                            scalar_matrix_w <= fifo_out_data[2:0];
                                            scalar_row <= 0;
                                            scalar_col <= 0;
                                            calc_step <= 12;
                                        end

                                        // 12+: 遍历矩阵进行乘法
                                        12: begin // 读源矩阵
                                            manager_rd_en <= 1;
                                            manager_rd_id <= scalar_matrix_id;
                                            manager_rd_h <= scalar_matrix_h;
                                            manager_rd_w <= scalar_matrix_w;
                                            manager_rd_row <= scalar_row;
                                            manager_rd_col <= scalar_col;
                                            calc_step <= 13;
                                        end
                                        13: begin // 等待数据
                                            manager_rd_en <= 0;
                                            calc_step <= 14;
                                        end
                                        14: begin // 计算并写入结果
                                            manager_wr_en <= 1;
                                            manager_wr_data <= manager_rd_data * scalar_val; // 截断取低8位
                                            manager_wr_h <= scalar_matrix_h;
                                            manager_wr_w <= scalar_matrix_w;
                                            manager_wr_row <= scalar_row;
                                            manager_wr_col <= scalar_col;
                                            calc_step <= 15;
                                        end
                                        15: begin // 循环控制
                                            manager_wr_en <= 0;
                                            if (scalar_col == scalar_matrix_w - 1) begin
                                                scalar_col <= 0;
                                                if (scalar_row == scalar_matrix_h - 1) begin
                                                    // 完成
                                                    manager_wr_matrix_done <= 1;
                                                    manager_wr_done_h <= scalar_matrix_h;
                                                    manager_wr_done_w <= scalar_matrix_w;
                                                    calc_step <= 0;
                                                end else begin
                                                    scalar_row <= scalar_row + 1;
                                                    calc_step <= 12;
                                                end
                                            end else begin
                                                scalar_col <= scalar_col + 1;
                                                calc_step <= 12;
                                            end
                                        end
                                    endcase
                                end
                                OP_TRANSPOSE: begin // I want id, height, width
                                    case(calc_step)
                                        0: begin // Use selected ID
                                            trans_matrix_id <= selected_matrix_id1;
                                            trans_matrix_h <= matrix1_h;
                                            trans_matrix_w <= matrix1_w;
                                            trans_row <= 0; trans_col <= 0;
                                            calc_step <= 9;
                                        end
                                        // ...existing code...
                                        9: begin // 读源矩阵 (r, c)
                                            manager_rd_en <= 1;
                                            manager_rd_id <= trans_matrix_id;
                                            manager_rd_h <= trans_matrix_h;
                                            manager_rd_w <= trans_matrix_w;
                                            manager_rd_row <= trans_row;
                                            manager_rd_col <= trans_col;
                                            calc_step <= 10;
                                        end
                                        // ...existing code...
                                        12: begin // 循环控制 (遍历源矩阵的维度)
                                            manager_wr_en <= 0;
                                            if (trans_col == trans_matrix_w - 1) begin
                                                trans_col <= 0;
                                                if (trans_row == trans_matrix_h - 1) begin
                                                    // 完成
                                                    manager_wr_matrix_done <= 1;
                                                    manager_wr_done_h <= trans_matrix_w; // 结果尺寸
                                                    manager_wr_done_w <= trans_matrix_h;
                                                    calc_step <= 0;
                                                    op_ui_state <= OP_SHOW_ALL_INFO;
                                                end else begin
                                                    trans_row <= trans_row + 1;
                                                    calc_step <= 9;
                                                end
                                            end else begin
                                                trans_col <= trans_col + 1;
                                                calc_step <= 9;
                                            end
                                        end
                                    endcase
                                end
                                OP_CONV: begin
                                    // 卷积
                                end
                                default: begin
                                    // 啥事也别干
                                end
                            endcase
                        end
                    endcase
                end
