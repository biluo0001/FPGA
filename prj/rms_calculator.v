//有效值计算
module rms_calculator(
    input clk,                                 //输入时钟
    input reset,                              //复位有效信号
    input [13:0] adc_data,              // 14位ADC采样数据
    input data_valid,                     // 数据有效标志
    output reg [15:0] rms_value, // RMS计算结果
    output reg rms_valid           // 结果有效标志
);

    // 参数定义
    parameter SAMPLE_COUNT = 1024;  // 采样点数
    parameter DATA_WIDTH = 14;      // 输入数据位宽
    parameter ACC_WIDTH = 32;       // 累加器位宽
    
    // 内部寄存器
    reg [ACC_WIDTH-1:0] sum_squares;
    reg [10:0] sample_counter;
    reg [DATA_WIDTH-1:0] data_squared;
    reg calculating;
    
    // 平方计算
    always @(*) begin
        data_squared = adc_data * adc_data;  // 直接乘法
    end
    
    // RMS计算状态机
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            sum_squares <= 0;
            sample_counter <= 0;
            rms_value <= 0;
            rms_valid <= 0;
            calculating <= 0;
        end else begin
            rms_valid <= 0;
            
            if (data_valid) begin
                if (sample_counter < SAMPLE_COUNT-1) begin
                    // 累加平方和
                    sum_squares <= sum_squares + data_squared;
                    sample_counter <= sample_counter + 1;
                    calculating <= 1;
                end 
                else begin
                    // 完成一个周期的采样，计算RMS
                    sum_squares <= sum_squares + data_squared;
                    
                    // 计算平均值并开方 (使用近似方法)
                    rms_value <= approximate_sqrt(sum_squares / SAMPLE_COUNT);
                    rms_valid <= 1;
                    
                    // 重置计数器
                    sum_squares <= 0;
                    sample_counter <= 0;
                    calculating <= 0;
                end
            end
        end
    end
    
    // 近似开方函数 - 使用查找表或线性近似
    function [15:0] approximate_sqrt;
        input [ACC_WIDTH-1:0] value;
        reg [15:0] result;
        integer i;
        begin
            // 简单的逐位逼近算法
            result = 0;
            for (i = (ACC_WIDTH/2)-1; i >= 0; i = i-1) begin
                if ((result | (1 << i)) * (result | (1 << i)) <= value) begin
                    result = result | (1 << i);
                end
            end
            approximate_sqrt = result;
        end
    endfunction

endmodule

/*
//流水线优化版本
module pipelined_rms (
    input clk,
    input reset,
    input [13:0] adc_data,
    input data_valid,
    output reg [15:0] rms_value,
    output reg rms_valid
);

    parameter SAMPLE_COUNT = 1024;
    
    // 流水线寄存器
    reg [13:0] stage1_data;
    reg stage1_valid;
    
    reg [27:0] stage2_squared;  // 14位 * 14位 = 28位
    reg stage2_valid;
    
    reg [37:0] stage3_accum;    // 累加器，足够存储1024个28位数的和
    reg [9:0] stage3_counter;
    reg stage3_valid;
    
    reg [15:0] stage4_avg;
    reg stage4_valid;
    
    // 阶段1: 数据同步
    always @(posedge clk) begin
        stage1_data <= adc_data;
        stage1_valid <= data_valid;
    end
    
    // 阶段2: 平方计算
    always @(posedge clk) begin
        stage2_squared <= stage1_data * stage1_data;
        stage2_valid <= stage1_valid;
    end
    
    // 阶段3: 累加
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            stage3_accum <= 0;
            stage3_counter <= 0;
            stage3_valid <= 0;
        end else if (stage2_valid) begin
            if (stage3_counter == SAMPLE_COUNT-1) begin
                stage3_accum <= stage2_squared;  // 重新开始
                stage3_counter <= 0;
                stage3_valid <= 1;
            end else begin
                stage3_accum <= stage3_accum + stage2_squared;
                stage3_counter <= stage3_counter + 1;
                stage3_valid <= 0;
            end
        end else begin
            stage3_valid <= 0;
        end
    end
    
    // 阶段4: 求平均和开方
    always @(posedge clk) begin
        stage4_avg <= stage3_accum / SAMPLE_COUNT;  // 除法
        stage4_valid <= stage3_valid;
    end
    
    // 阶段5: 最终结果
    always @(posedge clk) begin
        if (stage4_valid) begin
            rms_value <= sqrt_lut(stage4_avg);  // 使用查找表开方
            rms_valid <= 1;
        end else begin
            rms_valid <= 0;
        end
    end
    
    // 查找表开方实现
    function [15:0] sqrt_lut;
        input [15:0] x;
        // 这里可以实例化一个预计算的查找表ROM
        // 或者使用更复杂的算法
        reg [15:0] y;
        begin
            // 简化的线性近似
            if (x < 256) y = x / 16;
            else if (x < 4096) y = x / 8;
            else y = x / 4;
            sqrt_lut = y;
        end
    endfunction

endmodule

*/