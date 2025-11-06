module VGA_xianshi(
    input clk,
    input rst,
    input [9:0] x_pos,
    input [9:0] y_pos,
    input display_en,
    input [13:0] adc_data,       // 14位ADC数据
    input data_valid,               // 数据有效信号
   output reg [11:0] vga_rgb
);

// 波形数据存储
reg [13:0] waveform_ram [0:639];
reg [9:0] write_ptr;

// 波形数据存储
reg [13:0] waveform_ram [0:639];
reg [9:0] write_ptr;

// 12位颜色定义
parameter GRID_COLOR  = 12'h444;  // 深灰色网格 R=4, G=4, B=4
parameter WAVE_COLOR  = 12'hF00;  // 红色波形   R=F, G=0, B=0  
parameter AXIS_COLOR  = 12'h888;  // 灰色坐标轴 R=8, G=8, B=8
parameter BG_COLOR    = 12'h000;  // 黑色背景   R=0, G=0, B=0
parameter TRIG_COLOR  = 12'h0F0;  // 绿色触发线 R=0, G=F, B=0

// 显示参数
parameter GRID_SPACING = 40;
parameter V_CENTER = 240;
parameter H_CENTER = 320;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 写入ADC数据到RAM
always @(posedge clk or posedge rst) begin
    if (rst) begin
        write_ptr <= 0;
    end else if (data_valid) begin
        waveform_ram[write_ptr] <= adc_data;
        write_ptr <= (write_ptr == 639) ? 0 : write_ptr + 1;
    end
end

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    begin
        integer scaled_value;
        integer screen_y;
        
        // 转换为有符号并缩放
        scaled_value = (adc_value - ADC_CENTER) * 240 / 8192;
        screen_y = V_CENTER - scaled_value;
        
        // 钳位到有效范围
        if (screen_y > 479) 
            calc_wave_y = 10'd479;
        else if (screen_y < 0)
            calc_wave_y = 10'd0;
        else
            calc_wave_y = screen_y[9:0];
    end
endfunction

// 主显示逻辑
always @(posedge clk) begin
    if (!display_en) begin
        vga_rgb <= BG_COLOR;  // 非显示区域显示黑色
    end else begin
        // 获取当前波形数据
        reg [13:0] current_adc = waveform_ram[x_pos];
        reg [9:0] current_wave_y = calc_wave_y(current_adc);
        
        // 计算相邻点用于连线
        reg [9:0] prev_wave_y, next_wave_y;
        
        if (x_pos > 0)
            prev_wave_y = calc_wave_y(waveform_ram[x_pos - 1]);
        else
            prev_wave_y = current_wave_y;
            
        if (x_pos < 639)
            next_wave_y = calc_wave_y(waveform_ram[x_pos + 1]);
        else
            next_wave_y = current_wave_y;
        
        // 绘制逻辑
        if ((x_pos % GRID_SPACING == 0) || (y_pos % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;     // 绘制网格
        end 
        else if (y_pos == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;     // 水平坐标轴
        end
        else if (x_pos == H_CENTER) begin
            vga_rgb <= AXIS_COLOR;     // 垂直坐标轴
        end
        // 绘制触发线（在ADC中间值处）
        else if (y_pos == calc_wave_y(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;     // 绿色触发线
        end
        // 绘制波形点
        else if (y_pos == current_wave_y) begin
            vga_rgb <= WAVE_COLOR;     // 红色波形点
        end
        // 绘制波形连线（与前一点的连线）
        else if ((x_pos > 0) && 
                 ((y_pos >= current_wave_y && y_pos <= prev_wave_y) ||
                  (y_pos <= current_wave_y && y_pos >= prev_wave_y)) &&
                 (current_wave_y - prev_wave_y <= 3) && (prev_wave_y - current_wave_y <= 3)) begin
            vga_rgb <= WAVE_COLOR;     // 红色波形连线
        end
        // 绘制波形连线（与后一点的连线）
        else if ((x_pos < 639) && 
                 ((y_pos >= current_wave_y && y_pos <= next_wave_y) ||
                  (y_pos <= current_wave_y && y_pos >= next_wave_y)) &&
                 (current_wave_y - next_wave_y <= 3) && (next_wave_y - current_wave_y <= 3)) begin
            vga_rgb <= WAVE_COLOR;     // 红色波形连线
        end
        else begin
            vga_rgb <= BG_COLOR;       // 黑色背景
        end
    end
end

endmodule







/*
// 波形数据存储
reg [13:0] waveform_ram [0:639];
reg [9:0] write_ptr;

// 波形数据存储
reg [13:0] waveform_ram [0:639];
reg [9:0] write_ptr;

// 12位颜色定义
parameter GRID_COLOR  = 12'h444;  // 深灰色网格 R=4, G=4, B=4
parameter WAVE_COLOR  = 12'hF00;  // 红色波形   R=F, G=0, B=0  
parameter AXIS_COLOR  = 12'h888;  // 灰色坐标轴 R=8, G=8, B=8
parameter BG_COLOR    = 12'h000;  // 黑色背景   R=0, G=0, B=0
parameter TRIG_COLOR  = 12'h0F0;  // 绿色触发线 R=0, G=F, B=0

// 显示参数
parameter GRID_SPACING = 40;
parameter V_CENTER = 240;
parameter H_CENTER = 320;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 写入ADC数据到RAM
always @(posedge clk or posedge rst) begin
    if (rst) begin
        write_ptr <= 0;
    end else if (data_valid) begin
        waveform_ram[write_ptr] <= adc_data;
        write_ptr <= (write_ptr == 639) ? 0 : write_ptr + 1;
    end
end

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    begin
        // 使用有符号计算
        reg signed [13:0] signed_adc;
        reg signed [9:0] scaled_value;
        reg [9:0] screen_y;
        
        signed_adc = adc_value - ADC_CENTER;  // 转换为有符号，范围-8192到8191
        scaled_value = (signed_adc * 240) / 8192;  // 缩放至-240到239
        screen_y = V_CENTER - scaled_value;   // 转换为屏幕坐标
        
        // 钳位到有效范围
        if (screen_y > 479) 
            calc_wave_y = 10'd479;
        else if (screen_y < 0)
            calc_wave_y = 10'd0;
        else
            calc_wave_y = screen_y;
    end
endfunction

// 声明中间变量
reg [13:0] current_adc;
reg [9:0] current_wave_y;
reg [9:0] prev_wave_y;
reg [9:0] next_wave_y;

// 计算当前点、前一点、后一点的Y坐标
always @(*) begin
    current_adc = waveform_ram[x_pos];
    current_wave_y = calc_wave_y(current_adc);
    
    if (x_pos > 0)
        prev_wave_y = calc_wave_y(waveform_ram[x_pos - 1]);
    else
        prev_wave_y = current_wave_y;
        
    if (x_pos < 639)
        next_wave_y = calc_wave_y(waveform_ram[x_pos + 1]);
    else
        next_wave_y = current_wave_y;
end

// 主显示逻辑
always @(posedge clk) begin
    if (!display_en) begin
        vga_rgb <= BG_COLOR;  // 非显示区域显示黑色
    end else begin
        // 绘制网格
        if ((x_pos % GRID_SPACING == 0) || (y_pos % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;
        end 
        // 绘制坐标轴
        else if (y_pos == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        else if (x_pos == H_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        // 绘制触发线
        else if (y_pos == calc_wave_y(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;
        end
        // 绘制波形点
        else if (y_pos == current_wave_y) begin
            vga_rgb <= WAVE_COLOR;
        end
        // 绘制波形连线（与前一点的连线）
        else if ((x_pos > 0) && 
                 ((y_pos >= current_wave_y && y_pos <= prev_wave_y) ||
                  (y_pos <= current_wave_y && y_pos >= prev_wave_y)) &&
                 (current_wave_y != prev_wave_y)) begin  // 去掉斜率限制，只要两点不同就尝试连线
            // 计算连线上的所有点：使用直线方程
            // 但由于逐点判断，我们只判断当前y_pos是否在两点之间（包括端点）
            // 注意：这里我们假设两点之间是直线，所以只要y_pos在两点之间，我们就绘制
            // 但是这样会绘制一条实线，可能会覆盖网格和坐标轴，所以我们将连线判断放在网格和坐标轴之后
            vga_rgb <= WAVE_COLOR;
        end
        // 绘制波形连线（与后一点的连线）
        else if ((x_pos < 639) && 
                 ((y_pos >= current_wave_y && y_pos <= next_wave_y) ||
                  (y_pos <= current_wave_y && y_pos >= next_wave_y)) &&
                 (current_wave_y != next_wave_y)) begin
            vga_rgb <= WAVE_COLOR;
        end
        else begin
            vga_rgb <= BG_COLOR;
        end
    end
end

endmodule


