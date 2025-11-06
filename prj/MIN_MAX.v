module MIN_MAX( 
   input clk,
    input rst_n,
    input [13:0] adc_data,
    input data_valid,
    input [28:0] window_size,   // 窗口大小（采样点数）
    output reg [13:0] max_value,
    output reg [13:0] min_value,
    output reg [13:0] VPP,
    output reg window_ready     // 窗口完成标志
);



reg [13:0] current_max;
reg [13:0] current_min;
reg [28:0] sample_count;



always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        current_max <= 14'h0000;
        current_min <= 14'h3FFF;
        max_value <= 14'h3000;
        min_value <= 14'h3FFF;
        sample_count <= 0;
        window_ready <= 0;
    end else if (data_valid) begin
        if (sample_count == 0) begin
            // 新窗口开始
            current_max <= adc_data;
            current_min <= adc_data;
            window_ready <= 0;
        end else begin
            // 更新极值
            if (adc_data > current_max) begin
                current_max <= adc_data;
            end
            if (adc_data < current_min) begin
                current_min <= adc_data;
            end
        end
        // 采样计数
        if (sample_count == window_size - 1) begin
            sample_count <= 0;
            max_value <= current_max;
            min_value <= current_min;
            VPP <= current_max -current_min;
            window_ready <= 1;  // 标志窗口完成
        end else begin
            sample_count <= sample_count + 1;
            window_ready <= 0;
        end
    end else begin
        window_ready <= 0;
    end

end



endmodule
