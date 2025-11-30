/*******************************************************************************
* Data Path Controller
* Description: Manages data routing and pipeline control for matrix operations
* Controls multiplexers, pipeline registers, and data alignment
*******************************************************************************/

module data_path #(
    parameter DATA_WIDTH = 32,
    parameter MAX_MATRIX_SIZE = 32,
    parameter ADDR_WIDTH = 10,
    parameter PIPELINE_STAGES = 3
)(
    // Clock and reset
    input wire clk,
    input wire reset,

    // Control interface
    input wire [2:0] operation_type,      // Current operation
    input wire data_path_enable,
    input wire pipeline_stall,
    output reg data_path_ready,

    // Memory interface
    input wire [DATA_WIDTH-1:0] memory_data_a,
    input wire [DATA_WIDTH-1:0] memory_data_b,
    input wire [DATA_WIDTH-1:0] memory_data_result,
    output reg [DATA_WIDTH-1:0] memory_write_data,

    // Arithmetic unit interface
    input wire [DATA_WIDTH-1:0] arithmetic_result,
    output reg [DATA_WIDTH-1:0] arithmetic_operand_a,
    output reg [DATA_WIDTH-1:0] arithmetic_operand_b,

    // Address generation interface
    input wire [ADDR_WIDTH-1:0] addr_a,
    input wire [ADDR_WIDTH-1:0] addr_b,
    input wire [ADDR_WIDTH-1:0] addr_result,
    output reg [ADDR_WIDTH-1:0] memory_read_addr,
    output reg [ADDR_WIDTH-1:0] memory_write_addr,

    // Status and control
    input wire [5:0] matrix_a_rows,
    input wire [5:0] matrix_a_cols,
    input wire [5:0] matrix_b_rows,
    input wire [5:0] matrix_b_cols,
    output reg [3:0] pipeline_stage,
    output reg [15:0] data_counter
);

// Operation types
localparam OP_ADD   = 3'b000;
localparam OP_SUB   = 3'b001;
localparam OP_MUL   = 3'b010;
localparam OP_TRANS = 3'b011;

// Data path control signals
reg select_operand_a;
reg select_operand_b;
reg select_write_source;
reg load_pipeline_reg;

// Multiplexer outputs
wire [DATA_WIDTH-1:0] mux_out_a;
wire [DATA_WIDTH-1:0] mux_out_b;
wire [DATA_WIDTH-1:0] mux_out_write;

// Pipeline registers
reg [DATA_WIDTH-1:0] pipeline_reg_a [0:PIPELINE_STAGES-1];
reg [DATA_WIDTH-1:0] pipeline_reg_b [0:PIPELINE_STAGES-1];
reg [ADDR_WIDTH-1:0] pipeline_addr [0:PIPELINE_STAGES-1];
reg [2:0] pipeline_op [0:PIPELINE_STAGES-1];

// Data alignment and formatting
reg [DATA_WIDTH-1:0] aligned_data_a, aligned_data_b;
reg [ADDR_WIDTH-1:0] aligned_addr_a, aligned_addr_b;

// Operand A multiplexer
assign mux_out_a = select_operand_a ? memory_data_a : aligned_data_a;

// Operand B multiplexer
assign mux_out_b = select_operand_b ? memory_data_b : aligned_data_b;

// Write data multiplexer
assign mux_out_write = select_write_source ? arithmetic_result : memory_data_result;

// Data alignment logic (for different matrix operations)
always @(*) begin
    aligned_data_a = memory_data_a;
    aligned_data_b = memory_data_b;
    aligned_addr_a = addr_a;
    aligned_addr_b = addr_b;

    case (operation_type)
        OP_ADD, OP_SUB: begin
            // Element-wise operations - direct mapping
            aligned_data_a = memory_data_a;
            aligned_data_b = memory_data_b;
        end

        OP_MUL: begin
            // Matrix multiplication - row/column indexing
            // Address calculation is handled by the controller
            aligned_data_a = memory_data_a;
            aligned_data_b = memory_data_b;
        end

        OP_TRANS: begin
            // Matrix transposition - swap row/column indices
            // This is handled by address generation in the controller
            aligned_data_a = memory_data_a;
            aligned_data_b = memory_data_a; // Same data for transpose
        end

        default: begin
            aligned_data_a = memory_data_a;
            aligned_data_b = memory_data_b;
        end
    endcase
end

// Pipeline control logic
always @(posedge clk) begin
    if (reset) begin
        // Reset pipeline registers
        for (integer i = 0; i < PIPELINE_STAGES; i = i + 1) begin
            pipeline_reg_a[i] <= 32'h0;
            pipeline_reg_b[i] <= 32'h0;
            pipeline_addr[i] <= 0;
            pipeline_op[i] <= OP_ADD;
        end
        pipeline_stage <= 4'd0;
        data_counter <= 16'd0;
    end else if (data_path_enable && !pipeline_stall) begin
        // Shift pipeline registers
        for (integer i = PIPELINE_STAGES-1; i > 0; i = i - 1) begin
            pipeline_reg_a[i] <= pipeline_reg_a[i-1];
            pipeline_reg_b[i] <= pipeline_reg_b[i-1];
            pipeline_addr[i] <= pipeline_addr[i-1];
            pipeline_op[i] <= pipeline_op[i-1];
        end

        // Load new data into first stage
        pipeline_reg_a[0] <= mux_out_a;
        pipeline_reg_b[0] <= mux_out_b;
        pipeline_addr[0] <= addr_result;
        pipeline_op[0] <= operation_type;

        // Update pipeline stage counter
        if (pipeline_stage < PIPELINE_STAGES) begin
            pipeline_stage <= pipeline_stage + 1;
        end

        // Update data counter
        data_counter <= data_counter + 1;
    end
end

// Output assignment logic
always @(*) begin
    // Default assignments
    arithmetic_operand_a = pipeline_reg_a[PIPELINE_STAGES-1];
    arithmetic_operand_b = pipeline_reg_b[PIPELINE_STAGES-1];
    memory_write_data = mux_out_write;
    memory_read_addr = aligned_addr_a;
    memory_write_addr = pipeline_addr[PIPELINE_STAGES-1];
    data_path_ready = (pipeline_stage >= PIPELINE_STAGES);

    // Dynamic assignments based on operation
    case (operation_type)
        OP_ADD, OP_SUB: begin
            arithmetic_operand_a = pipeline_reg_a[PIPELINE_STAGES-1];
            arithmetic_operand_b = pipeline_reg_b[PIPELINE_STAGES-1];
            memory_read_addr = aligned_addr_a;
            memory_write_addr = pipeline_addr[PIPELINE_STAGES-1];
        end

        OP_MUL: begin
            // For multiplication, we need to handle dot product accumulation
            arithmetic_operand_a = pipeline_reg_a[PIPELINE_STAGES-1];
            arithmetic_operand_b = pipeline_reg_b[PIPELINE_STAGES-1];
            memory_read_addr = (data_counter % 2 == 0) ? aligned_addr_a : aligned_addr_b;
            memory_write_addr = pipeline_addr[PIPELINE_STAGES-1];
        end

        OP_TRANS: begin
            arithmetic_operand_a = pipeline_reg_a[PIPELINE_STAGES-1];
            arithmetic_operand_b = pipeline_reg_a[PIPELINE_STAGES-1]; // Same operand
            memory_read_addr = aligned_addr_a;
            memory_write_addr = pipeline_addr[PIPELINE_STAGES-1];
        end
    endcase
end

// Multiplexer control logic
always @(*) begin
    // Default multiplexer selections
    select_operand_a = 1'b0;
    select_operand_b = 1'b0;
    select_write_source = 1'b1; // Default to arithmetic result
    load_pipeline_reg = data_path_enable && !pipeline_stall;

    case (operation_type)
        OP_ADD, OP_SUB: begin
            select_operand_a = 1'b1; // Use memory data directly
            select_operand_b = 1'b1;
            select_write_source = 1'b1; // Write arithmetic result
            load_pipeline_reg = data_path_enable && !pipeline_stall;
        end

        OP_MUL: begin
            select_operand_a = 1'b1;
            select_operand_b = 1'b1;
            select_write_source = 1'b1;
            load_pipeline_reg = data_path_enable && !pipeline_stall;
        end

        OP_TRANS: begin
            select_operand_a = 1'b1;
            select_operand_b = 1'b1;
            select_write_source = 1'b1;
            load_pipeline_reg = data_path_enable && !pipeline_stall;
        end

        default: begin
            select_operand_a = 1'b0;
            select_operand_b = 1'b0;
            select_write_source = 1'b1;
            load_pipeline_reg = 1'b0;
        end
    endcase
end

// Data path status and monitoring
reg [31:0] cycle_counter;
reg [15:0] stall_counter;

always @(posedge clk) begin
    if (reset) begin
        cycle_counter <= 32'd0;
        stall_counter <= 16'd0;
    end else begin
        cycle_counter <= cycle_counter + 1;

        if (pipeline_stall) begin
            stall_counter <= stall_counter + 1;
        end
    end
end

// Performance monitoring outputs (can be connected to debug interface)
wire [31:0] performance_cycle_count = cycle_counter;
wire [15:0] performance_stall_count = stall_counter;
wire [15:0] performance_data_count = data_counter;

endmodule

/*******************************************************************************
* Address Generator Module
* Helper module for generating matrix addresses
*******************************************************************************/

module address_generator #(
    parameter MAX_MATRIX_SIZE = 32,
    parameter ADDR_WIDTH = 10
)(
    input wire [5:0] row,
    input wire [5:0] col,
    input wire [5:0] num_cols,
    input wire [2:0] operation_type,
    input wire [ADDR_WIDTH-1:0] base_addr,

    output reg [ADDR_WIDTH-1:0] linear_addr,
    output reg valid
);

// Operation types
localparam OP_ADD   = 3'b000;
localparam OP_SUB   = 3'b001;
localparam OP_MUL   = 3'b010;
localparam OP_TRANS = 3'b011;

always @(*) begin
    valid = 1'b0;
    linear_addr = 0;

    if (row < MAX_MATRIX_SIZE && col < MAX_MATRIX_SIZE && num_cols > 0) begin
        valid = 1'b1;

        case (operation_type)
            OP_TRANS: begin
                // For transpose: swap row and column
                linear_addr = base_addr + (col * num_cols + row);
            end

            default: begin
                // Normal row-major order
                linear_addr = base_addr + (row * num_cols + col);
            end
        endcase
    end
end

endmodule

/*******************************************************************************
* Pipeline Controller Module
* Manages pipeline stalls and data hazards
*******************************************************************************/

module pipeline_controller #(
    parameter PIPELINE_DEPTH = 3
)(
    input wire clk,
    input wire reset,

    // Pipeline status
    input wire [PIPELINE_DEPTH-1:0] stage_valid,
    input wire [PIPELINE_DEPTH-1:0] stage_stall_request,

    // Control outputs
    output reg pipeline_stall,
    output reg pipeline_flush,
    output reg [PIPELINE_DEPTH-1:0] stage_enable
);

// Pipeline control logic
always @(*) begin
    // Default values
    pipeline_stall = 1'b0;
    pipeline_flush = 1'b0;
    stage_enable = {PIPELINE_DEPTH{1'b1}};

    // Check for stall conditions
    for (integer i = 0; i < PIPELINE_DEPTH; i = i + 1) begin
        if (stage_stall_request[i]) begin
            pipeline_stall = 1'b1;
            // Disable stages after stall point
            for (integer j = i; j < PIPELINE_DEPTH; j = j + 1) begin
                stage_enable[j] = 1'b0;
            end
        end
    end

    // Flush pipeline if needed
    if (pipeline_flush) begin
        stage_enable = {PIPELINE_DEPTH{1'b0}};
    end
end

// Hazard detection (placeholder for more sophisticated logic)
reg hazard_detected;

always @(posedge clk) begin
    if (reset) begin
        hazard_detected <= 1'b0;
    end else begin
        // Simple hazard detection - can be expanded
        hazard_detected <= |stage_stall_request;
    end
end

endmodule