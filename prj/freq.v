module freq( 
    input wire clk,
    input wire rst_n,
    input wire [13:0] adc_data,    // 无符号数字信号输入
    input wire data_valid,
    input wire enable,
    output reg [28:0] freq_hz,
    output reg valid
);

    // 内部信号
    reg [13:0] adc_data_d1;
    reg [31:0] sample_counter;
    reg [31:0] period_sum;
    reg [3:0] period_count;
    reg [31:0] avg_period_samples;
    
    // 动态阈值相关
    reg [13:0] signal_max;
    reg [13:0] signal_min;
    reg [13:0] dynamic_threshold;
    
    // 阈值穿越检测
    wire positive_threshold;
    wire negative_threshold;
    wire threshold_crossing;
    
    // 状态机
    localparam IDLE = 0,
               WAIT_FIRST_CROSS = 1,
               MEASURE_PERIOD = 2,
               CALCULATE_FREQ = 3,
               UPDATE_RESULT = 4;
    reg [2:0] state;
    
    parameter ADC_SAMPLING_FREQ = 50_000_000;
    
    // 信号同步
    always @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            adc_data_d1 <= 0;
        end else begin
            adc_data_d1 <= adc_data;
        end
    end
    
    // 动态阈值计算
    always @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            signal_max <= 0;
            signal_min <= 16383;
            dynamic_threshold <= 8192;
        end else if (data_valid) begin
            // 更新极值（可添加衰减因子避免长期漂移）
            if (adc_data > signal_max)
                signal_max <= adc_data;
            if (adc_data < signal_min)
                signal_min <= adc_data;
                
            // 计算动态阈值
          
           //dynamic_threshold <= (signal_max + signal_min) / 2;
        end
    end
    
    // 阈值穿越检测
    assign positive_threshold = (adc_data_d1 < dynamic_threshold) && 
                               (adc_data >= dynamic_threshold);
    assign negative_threshold = (adc_data_d1 > dynamic_threshold) && 
                               (adc_data <= dynamic_threshold);
    assign threshold_crossing = positive_threshold || negative_threshold;
    
    // 主状态机（逻辑与之前类似，但使用threshold_crossing替代zero_crossing）
    always @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            sample_counter <= 0;
            period_sum <= 0;
            period_count <= 0;
            avg_period_samples <= 0;
            freq_hz <= 0;
            valid <= 0;
            state <= IDLE;
        end else begin
            case (state)
                IDLE: begin
                    sample_counter <= 0;
                    period_sum <= 0;
                    period_count <= 0;
                    valid <= 0;
                    
                    if (enable && data_valid) begin
                        state <= WAIT_FIRST_CROSS;
                    end
                end
                
                WAIT_FIRST_CROSS: begin
                    sample_counter <= sample_counter + 1;
                    
                    if (threshold_crossing && data_valid) begin
                        sample_counter <= 1;
                        state <= MEASURE_PERIOD;
                    end
                end
                
                MEASURE_PERIOD: begin
                    sample_counter <= sample_counter + 1;
                    
                    if (threshold_crossing && data_valid) begin
                        period_sum <= period_sum + sample_counter;
                        period_count <= period_count + 1;
                        sample_counter <= 1;
                        
                        if (period_count == 4) begin  // 测量4个穿越点 = 2个完整周期
                            avg_period_samples <= (period_sum / 4) * 2;
                            state <= CALCULATE_FREQ;
                        end
                    end
                end
                
                CALCULATE_FREQ: begin
                    if (avg_period_samples > 0) begin
                        freq_hz <= ADC_SAMPLING_FREQ  / avg_period_samples;
                    end else begin
                        freq_hz <= 0;
                    end
                    state <= UPDATE_RESULT;
                end
                
                UPDATE_RESULT: begin
                    valid <= 1;
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end


endmodule
