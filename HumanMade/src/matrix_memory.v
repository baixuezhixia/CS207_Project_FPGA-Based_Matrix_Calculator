// /*******************************************************************************
// * Matrix Memory Unit
// * Description: Simple unified memory for matrix operations
// * Supports FSM-based control without calculation logic
// *******************************************************************************/
// // Max 4 matrics
// module matrix_memory #(                       
//     parameter MATRIX_HEIGHT = 5,                     // Maximum 5x5 matrices
//     parameter MATRIX_WIDTH = 4,
// )(
//     // Clock and reset
//     input wire clk,
//     input wire reset,

//     input wire write_enable, 
//     input wire read_enable,

//     input wire [3:0] data,
//     input wire [1:0] matrix_id, // 00, 01, 10, 11.
//     input wire [3:0] row,
//     input wire [3:0] col,

//     // Data output
//     output reg [3:0] matrix_data_out,
// );

// // Here we have 4 matrics pre claimed.
// reg [3:0] matrix_a [0:MATRIX_HEIGHT-1][0:MATRIX_WIDTH-1];
// reg [3:0] matrix_b [0:MATRIX_HEIGHT-1][0:MATRIX_WIDTH-1];
// reg [3:0] matrix_c [0:MATRIX_HEIGHT-1][0:MATRIX_WIDTH-1];
// reg [3:0] matrix_d [0:MATRIX_HEIGHT-1][0:MATRIX_WIDTH-1];

// // The four matrices are all initialized with 0 here.
// task init_matrices;
//     integer r, c;
//     begin
//         r = 0;
//         repeat (MATRIX_HEIGHT) begin
//             c = 0;
//             repeat (MATRIX_WIDTH) begin
//                 matrix_a[r][c] = 4'd0;
//                 matrix_b[r][c] = 4'd0;
//                 matrix_c[r][c] = 4'd0;
//                 matrix_d[r][c] = 4'd0;
//                 c = c + 1;
//             end
//             r = r + 1;
//         end
//     end
// endtask

// initial begin
//     init_matrices();
// end

// // Write operation
// always @(posedge clk) begin
//     if (reset) begin
//         init_matrices();
//     end else if (write_enable) begin
//         case (matrix_id)
//             2'b00: matrix_a[row][col] <= data;
//             2'b01: matrix_b[row][col] <= data;
//             2'b10: matrix_c[row][col] <= data;
//             2'b11: matrix_d[row][col] <= data;
//             default: ;
//         endcase
//     end else if (read_enable) begin
//         case (matrix_id)
//             2'b00: matrix_data_out <= matrix_a[row][col];
//             2'b01: matrix_data_out <= matrix_b[row][col];
//             2'b10: matrix_data_out <= matrix_c[row][col];
//             2'b11: matrix_data_out <= matrix_d[row][col];
//             default: matrix_data_out <= 4'd0;
//         endcase
//     end else begin
//         matrix_data_out <= 4'd0;
//     end
// end



// endmodule