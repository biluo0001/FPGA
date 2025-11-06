module VGA_xians1
(
     input clk,
    input rst,
    input [9:0] x_pos,
    input [9:0] y_pos,
    input display_en,
    input [13:0] adc_data,       // 14位ADC数据
    input data_valid,               // 数据有效信号
   output reg [11:0] vga_rgb

 );
/*
// 波形数据存储
reg [13:0] waveform_ram [0:639];
reg [9:0] write_ptr;

reg [13:0]current_adc;
reg [9:0] current_wave_y;


// 12位颜色定义
parameter GRID_COLOR  = 12'h444;  // 深灰色网格 R=4, G=4, B=4
parameter WAVE_COLOR  = 12'hF00;  // 红色波形   R=F, G=0, B=0  
parameter AXIS_COLOR  = 12'h888;  // 灰色坐标轴 R=8, G=8, B=8
parameter BG_COLOR    = 12'h000;  // 黑色背景   R=0, G=0, B=0
parameter TRIG_COLOR  = 12'h0F0;  // 绿色触发线 R=0, G=F, B=0

// 显示参数
parameter GRID_SPACING = 20;//单元格的长与宽度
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

        integer scaled_value;
        integer screen_y;
// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    begin

        
        // 转换为有符号并缩放
        scaled_value = (adc_value - ADC_CENTER) * 240 / 8192;
        screen_y = V_CENTER - scaled_value ;
        
        // 钳位到有效范围
        if (screen_y > 479) 
            calc_wave_y = 10'd479;
        else if (screen_y < 0)
            calc_wave_y = 10'd0;
        else
            calc_wave_y = screen_y[9:0];
    end
endfunction




       reg [9:0] prev_wave_y;
       reg [9:0] next_wave_y;
// 主显示逻辑
always @(posedge clk) begin
    if (!display_en) begin
        vga_rgb <= BG_COLOR;  // 非显示区域显示黑色
    end else begin
        // 获取当前波形数据
        current_adc  =  waveform_ram[x_pos];
         current_wave_y  =  calc_wave_y(current_adc);
        
        // 计算相邻点用于连线
 
        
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
        else if (y_pos == ADC_CENTER) begin
            vga_rgb <= TRIG_COLOR;     // 绿色触发线
        end
        
        else if (y_pos == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;     // 水平坐标轴
        end
        else if (x_pos == H_CENTER) begin
            vga_rgb <= AXIS_COLOR;     // 垂直坐标轴
        end
        // 绘制触发线（在ADC中间值处）
        /*
        else if (y_pos == calc_wave_y(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;     // 绿色触发线
        end
      */
      
        /*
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
*/

// 双波形数据存储
reg [13:0] waveform_ram0 [0:1023];  // RAM0
reg [13:0] waveform_ram1 [0:1023];  // RAM1
reg [9:0] write_ptr;               // 写指针
reg ram_select_write;              // 写RAM选择 (0=RAM0, 1=RAM1)
reg ram_select_display;            // 显示RAM选择 (0=RAM0, 1=RAM1)
reg frame_complete;                // 帧完成标志

// 当前读取的RAM数据
reg [13:0] current_adc;
reg [9:0] current_wave_y;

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

// 写入ADC数据到双RAM（交替写入）
always @(posedge clk or negedge rst) begin
    if (~rst) begin
        write_ptr <= 0;
        ram_select_write <= 0;
        frame_complete <= 0;
    end else if (data_valid) begin
        // 根据当前选择的RAM写入数据
        if (ram_select_write == 0) begin
            waveform_ram0[write_ptr] <= adc_data;
        end else begin
            waveform_ram1[write_ptr] <= adc_data;
        end
        
        // 更新写指针
        if (write_ptr == 1023 && data_valid == 1'b1) begin
            write_ptr <= 0;
            frame_complete <= 1;  // 标记一帧完成
            // 完成一帧后切换写RAM
            ram_select_write <= ~ram_select_write;
        end else begin
            write_ptr <= write_ptr + 1;
            frame_complete <= 0;
        end
    end
end

// 显示RAM选择逻辑（在帧完成时切换显示RAM）
always @(posedge clk or posedge data_valid) begin
    if (data_valid) begin
        ram_select_display <= 0;
    end else if (frame_complete) begin
        // 当一帧数据采集完成时，切换到另一个RAM进行显示
        ram_select_display <= ram_select_write;  // 显示刚刚完成写入的RAM
    end
end

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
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

reg [9:0] prev_wave_y;
reg [9:0] next_wave_y;

// 主显示逻辑
always @(posedge clk) begin
    if (!display_en) begin
        vga_rgb <= BG_COLOR;  // 非显示区域显示黑色
    end else begin
        // 根据显示RAM选择读取数据
        if (ram_select_display == 0) begin
            current_adc = waveform_ram0[x_pos];
        end else begin
            current_adc = waveform_ram1[x_pos];
        end
        
        current_wave_y = calc_wave_y(current_adc);
        
        // 计算相邻点用于连线
        if (x_pos > 0) begin
            if (ram_select_display == 0)
                prev_wave_y = calc_wave_y(waveform_ram0[x_pos - 1]);
            else
                prev_wave_y = calc_wave_y(waveform_ram1[x_pos - 1]);
        end else begin
            prev_wave_y = current_wave_y;
        end
            
        if (x_pos < 639) begin
            if (ram_select_display == 0)
                next_wave_y = calc_wave_y(waveform_ram0[x_pos + 1]);
            else
                next_wave_y = calc_wave_y(waveform_ram1[x_pos + 1]);
        end else begin
            next_wave_y = current_wave_y;
        end
        
        // 绘制逻辑（保持不变）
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
