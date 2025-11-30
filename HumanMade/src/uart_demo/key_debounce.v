`timescale 1ns / 1ps
module key_debounce(
    input  wire clk,
    input  wire rst_n,
    input  wire key_in,
    output wire key_pulse // 按下那一瞬间产生一个高电平脉冲
);
    reg [19:0] cnt;
    reg key_reg;
    reg key_reg_d;

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            cnt <= 0;
            key_reg <= 1; // 假设按键平时是高电平
        end else begin
            if(key_reg != key_in) begin
                if(cnt < 20'd1_000_000) cnt <= cnt + 1; // 10ms 消抖
                else begin
                    cnt <= 0;
                    key_reg <= key_in;
                end
            end else begin
                cnt <= 0;
            end
        end
    end

    always @(posedge clk) key_reg_d <= key_reg;
    
    // 如果按键按下是变低电平 (High -> Low)，检测下降沿
    assign key_pulse = (~key_reg) & key_reg_d; 
endmodule