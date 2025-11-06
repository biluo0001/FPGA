//波形显示模块(暂时未用)
module waveform_display_14bit(
    input clk,
    input rst,
    input [9:0] x_pos,
    input [9:0] y_pos,
    input display_en,
    input [13:0] adc_data,     // 14位ADC数据
    input data_valid,
    input [2:0] vertical_scale, // 垂直缩放控制
    input [2:0] vertical_offset, // 垂直偏移控制
    output reg [3:0] vga_r,
    output reg [3:0] vga_g,
    output reg [3:0] vga_b
);

// 波形数据存储 - 使用14位存储
reg [13:0] waveform_ram [0:639];
reg [9:0] write_ptr;
reg [13:0] current_adc_value;

// 颜色定义
parameter GRID_R = 4'h4, GRID_G = 4'h4, GRID_B = 4'h4;     // 网格颜色
parameter WAVE_R = 4'hF, WAVE_G = 4'h0, WAVE_B = 4'h0;     // 波形颜色
parameter AXIS_R = 4'h6, AXIS_G = 4'h6, AXIS_B = 4'h6;     // 坐标轴颜色
parameter BG_R = 4'h0, BG_G = 4'h0, BG_B = 4'h0;           // 背景颜色
parameter MEASURE_R = 4'h0, MEASURE_G = 4'hF, MEASURE_B = 4'h0; // 测量线颜色

// 显示参数
parameter GRID_SPACING = 40;
parameter V_CENTER = 240;
parameter H_CENTER = 320;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;  // 2^14 - 1
parameter ADC_CENTER = 14'd8192; // 中间值

// 写入ADC数据到RAM
always @(posedge clk or posedge rst) begin
    if (rst) begin
        write_ptr <= 0;
    end else if (data_valid) begin
        waveform_ram[write_ptr] <= adc_data;
        write_ptr <= (write_ptr == 639) ? 0 : write_ptr + 1;
    end
end

// 从RAM读取当前X位置的ADC值
always @(posedge clk) begin
    current_adc_value <= waveform_ram[x_pos];
end

// 计算波形在屏幕上的Y坐标 - 适应14位数据
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    input [2:0] v_scale;
    input [2:0] v_offset;
    begin
        integer scaled_value;
        integer offset_value;
        integer final_value;
        
        // 应用垂直偏移（先进行偏移）
        offset_value = adc_value + (v_offset * 512) - ADC_CENTER;
        
        // 应用垂直缩放
        case(v_scale)
            3'b000: scaled_value = offset_value;                    // 1:1
            3'b001: scaled_value = offset_value >> 1;              // 1:2
            3'b010: scaled_value = offset_value >> 2;              // 1:4
            3'b011: scaled_value = offset_value >> 3;              // 1:8
            3'b100: scaled_value = offset_value >> 4;              // 1:16
            3'b101: scaled_value = offset_value >> 5;              // 1:32
            3'b110: scaled_value = offset_value >> 6;              // 1:64
            3'b111: scaled_value = offset_value >> 7;              // 1:128
        endcase
        
        // 映射到屏幕坐标 (0-479)
        // 将缩放后的值限制在合理范围内，然后映射到屏幕高度
        if (scaled_value > 2400) scaled_value = 2400;
        if (scaled_value < -2400) scaled_value = -2400;
        
        final_value = V_CENTER - (scaled_value * 240) / 2400;
        
        // 钳位到有效范围
        if (final_value > 479) 
            calc_wave_y = 10'd479;
        else if (final_value < 0)
            calc_wave_y = 10'd0;
        else
            calc_wave_y = final_value[9:0];
    end
endfunction

// 绘制网格函数
function [11:0] draw_grid;
    input [9:0] x;
    input [9:0] y;
    begin
        if ((x % GRID_SPACING == 0) || (y % GRID_SPACING == 0)) begin
            draw_grid = {GRID_R, GRID_G, GRID_B};
        end else if (y == V_CENTER) begin
            draw_grid = {AXIS_R, AXIS_G, AXIS_B};
        end else if (x == H_CENTER) begin
            draw_grid = {AXIS_R, AXIS_G, AXIS_B};
        end else begin
            draw_grid = {BG_R, BG_G, BG_B};
        end
    end
endfunction

// 主显示逻辑
always @(posedge clk) begin
    if (!display_en) begin
        {vga_r, vga_g, vga_b} <= 12'h000;
    end else begin
        integer wave_y;
        integer prev_wave_y;
        integer next_wave_y;
        
        // 计算当前点、前一点和后一点的波形Y坐标
        wave_y = calc_wave_y(current_adc_value, vertical_scale, vertical_offset);
        
        // 为了绘制连续波形，也计算相邻点的位置
        if (x_pos > 0) begin
            prev_wave_y = calc_wave_y(waveform_ram[x_pos - 1], vertical_scale, vertical_offset);
        end else begin
            prev_wave_y = wave_y;
        end
        
        if (x_pos < 639) begin
            next_wave_y = calc_wave_y(waveform_ram[x_pos + 1], vertical_scale, vertical_offset);
        end else begin
            next_wave_y = wave_y;
        end
        
        // 检查当前像素是否在波形线上
        // 使用线性插值来绘制连续波形
        if ((y_pos >= (wave_y < prev_wave_y ? wave_y : prev_wave_y)) && 
            (y_pos <= (wave_y > prev_wave_y ? wave_y : prev_wave_y)) &&
            (x_pos > 0)) begin
            // 在前一点和当前点之间的线段上
            {vga_r, vga_g, vga_b} <= {WAVE_R, WAVE_G, WAVE_B};
        end else if ((y_pos >= (wave_y < next_wave_y ? wave_y : next_wave_y)) && 
                   (y_pos <= (wave_y > next_wave_y ? wave_y : next_wave_y)) &&
                   (x_pos < 639)) begin
            // 在当前点和后一点之间的线段上
            {vga_r, vga_g, vga_b} <= {WAVE_R, WAVE_G, WAVE_B};
        end else if (y_pos == wave_y) begin
            // 正好在波形点上
            {vga_r, vga_g, vga_b} <= {WAVE_R, WAVE_G, WAVE_B};
        end else begin
            // 绘制网格和背景
            {vga_r, vga_g, vga_b} <= draw_grid(x_pos, y_pos);
        end
    end
end

endmodule
