//触发检测
module trigger( 
    input wire clk,
    input wire rst_n,
    input wire [13:0] adc_data,
    input wire trig_type, // 0: rising, 1: falling
    input wire arm,
    output reg trig_out
);

  assign  trig_level = 14'd128;
    // 寄存器用来缓存上一个时钟周期的信号状态
    reg adc_above_level_prev;

    // 组合逻辑：判断当前ADC数据是否在触发电平之上
    wire adc_above_level_curr = (adc_data >= trig_level);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            adc_above_level_prev <= 1'b0;
            trig_out <= 1'b0;
        end else begin
            // 默认情况下，触发输出为0
            trig_out <= 1'b0;

            // 只有在触发使能(arm)有效时才进行检测
            if (arm) begin
                // 缓存上一个周期的状态
                adc_above_level_prev <= adc_above_level_curr;

                // 检测边沿
                case (trig_type)
                    // --- 上升沿触发 ---
                    1'b0: begin
                        // 之前低于电平，现在高于电平 => 检测到上升沿
                        if ((!adc_above_level_prev) && adc_above_level_curr) begin
                            trig_out <= 1'b1; // 产生触发脉冲
                        end
                    end
                    // --- 下降沿触发 ---
                    1'b1: begin
                        // 之前高于电平，现在低于电平 => 检测到下降沿
                        if (adc_above_level_prev && (!adc_above_level_curr)) begin
                            trig_out <= 1'b1; // 产生触发脉冲
                        end
                    end
                endcase
            end else begin
                // 如果未使能，重置之前的状态，防止一使能就误触发
                adc_above_level_prev <= 1'b0;
            end
        end
    end


endmodule
