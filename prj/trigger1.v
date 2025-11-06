module trigger1(
    input wire clk,               // 时钟信号
    input wire reset,             // 复位信号（高电平有效）
    input wire [13:0] data_in,    // 14位输入数据
    input wire [13:0] threshold,  // 触发阈值
    input wire trigger_enable,    // 触发使能
    output reg trigger_output,    // 触发输出
    output reg [9:0] sample_count, // 采样计数
    output reg trigger_condition
);

    // 内部寄存器
    reg [13:0] data_prev;         // 前一个时钟周期的数据
    reg [9:0] counter;            // 10位计数器（0-1023）
    reg triggered_state;          // 触发状态标志
//    reg [13:0] threshold;    
    
    // 触发条件：上升沿穿越阈值
    // 前一个值 <= 阈值 且 当前值 > 阈值
    //assign trigger_condition =(data_prev <= threshold) && (data_in > threshold)  ;
    
    // 主状态机
    always @(posedge clk or negedge reset) begin
        if (reset == 1'b0) begin
            // 复位所有信号
            data_prev <= 14'd0;
            counter <= 10'd0;
            trigger_output <= 1'b0;
            triggered_state <= 1'b0;
            sample_count <= 10'd0;
        end else begin
            // 保存前一个数据值
             data_prev <=data_in;
trigger_condition <= (data_prev <= threshold) && (data_in >= threshold);
           
            
            if (~triggered_state) begin
                // 等待触发状态
                trigger_output <= 1'b0;
                counter <= 10'd0;
                sample_count <= 10'd0;
                
                // 检查触发条件
                if (trigger_enable && trigger_condition) begin
                    triggered_state <= 1'b1;
                    trigger_output <= 1'b1;
                    counter <= 10'd1;
                    sample_count <= 10'd1;
                end
            end 
            else begin
                // 已触发状态，正在计数
                if (counter == 10'd1023) begin
                    // 计数达到1024，结束输出
                    counter <= 10'd0;
                    trigger_output <= 1'b0;
                    triggered_state <= 1'b0;
                    sample_count <= 10'd0;
                end else begin
                    // 继续计数
                    counter <= counter + 10'd1;
                    sample_count <= counter + 10'd1;
                    trigger_output <= 1'b1;  // 保持输出为高
                end
            end
        end
    end



endmodule
