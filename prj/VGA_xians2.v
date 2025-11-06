module VGA_xians2( 
    input clk,                   // 主时钟
    input rst,                   // 复位
    input [9:0] x_pos,           // 当前像素X坐标
    input [9:0] y_pos,           // 当前像素Y坐标
    input display_en,            // 显示使能
    input [13:0] adc_data,       // 14位ADC数据
    input data_valid,            // 数据有效信号
    input [1:0] display_mode,    // 显示模式：0=静态，1=滚动，2=刷新，3=缩放
    input scroll_enable,         // 滚动使能
    input [2:0] scroll_speed,    // 滚动速度控制
    output reg [11:0] vga_rgb    // VGA RGB输出
);

/*
// ========== 参数定义 ==========
// 12位颜色定义
parameter GRID_COLOR  = 12'h444;    // 深灰色网格
parameter WAVE_COLOR  = 12'hF00;    // 红色波形
parameter AXIS_COLOR  = 12'h888;    // 灰色坐标轴
parameter BG_COLOR    = 12'h000;    // 黑色背景
parameter TRIG_COLOR  = 12'h0F0;    // 绿色触发线
parameter CURSOR_COLOR = 12'hFF0;   // 黄色光标

// 显示参数
parameter GRID_SPACING = 20;
parameter V_CENTER = 240;
parameter H_CENTER = 320;
parameter SCREEN_WIDTH = 640;
parameter SCREEN_HEIGHT = 480;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 滚动速度参数
parameter SCROLL_SLOW =    1000000;  // 慢速滚动
parameter SCROLL_MEDIUM = 500000;    // 中速滚动
parameter SCROLL_FAST =      100000; // 快速滚动

// ========== 信号声明 ==========
// 双波形数据存储
reg [13:0] waveform_ram0 [0:1023];  // RAM0，扩展到1024点
reg [13:0] waveform_ram1 [0:1023];  // RAM1，扩展到1024点
reg [9:0] write_ptr;                // 写指针
reg ram_select_write;               // 写RAM选择
reg ram_select_display;             // 显示RAM选择
reg frame_complete;                 // 帧完成标志

// 动态显示控制
reg [9:0] display_start_ptr;        // 显示起始指针（用于滚动）
reg [19:0] scroll_counter;          // 滚动计数器

// 数据有效边沿检测
reg data_valid_prev;                // 上一个周期的data_valid
wire data_valid_rise;               // data_valid上升沿

// 同步控制
reg display_ready;                  // 显示就绪标志
reg [9:0] stable_write_ptr;         // 稳定的写指针

// 流水线寄存器
reg [9:0] x_pos_d1, x_pos_d2;
reg [9:0] y_pos_d1, y_pos_d2;
reg display_en_d1, display_en_d2;

// 波形读取相关
reg [9:0] current_read_ptr;
reg [13:0] current_adc;
reg [9:0] current_wave_y;
reg [9:0] prev_read_ptr;
reg [9:0] next_read_ptr;
reg [13:0] prev_adc;
reg [13:0] next_adc;
reg [9:0] prev_wave_y;
reg [9:0] next_wave_y;

// ========== 输入信号同步 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        x_pos_d1 <= 0; x_pos_d2 <= 0;
        y_pos_d1 <= 0; y_pos_d2 <= 0;
        display_en_d1 <= 0; display_en_d2 <= 0;
        data_valid_prev <= 0;
    end else begin
        // 两级同步消除亚稳态
        x_pos_d1 <= x_pos; x_pos_d2 <= x_pos_d1;
        y_pos_d1 <= y_pos; y_pos_d2 <= y_pos_d1;
        display_en_d1 <= display_en; display_en_d2 <= display_en_d1;
        data_valid_prev <= data_valid;
    end
end

// ========== 数据有效上升沿检测 ==========
assign data_valid_rise = data_valid && !data_valid_prev;

// ========== 写入ADC数据到双RAM ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        write_ptr <= 0;
        ram_select_write <= 0;
        frame_complete <= 0;
        stable_write_ptr <= 0;
        display_ready <= 0;
    end else begin
        // 写入数据到当前选择的RAM
        if (data_valid) begin
            if (ram_select_write == 0) begin
                waveform_ram0[write_ptr] <= adc_data;
            end else begin
                waveform_ram1[write_ptr] <= adc_data;
            end
            
            // 更新写指针
            if (write_ptr == 1023) begin
                write_ptr <= 0;
                frame_complete <= 1;
                // 在帧完成时切换写RAM
                ram_select_write <= ~ram_select_write;
            end else begin
                write_ptr <= write_ptr + 1;
                frame_complete <= 0;
            end
            
            // 更新稳定的写指针
            stable_write_ptr <= write_ptr;
        end
        
        // 显示就绪控制：当有足够数据时显示就绪
        if (stable_write_ptr >= SCREEN_WIDTH) begin
            display_ready <= 1;
        end
        
        // 在data_valid上升沿时切换显示RAM
        if (data_valid_rise) begin
            ram_select_display <= ram_select_write;
        end
    end
end

// ========== 显示控制和滚动逻辑 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        display_start_ptr <= 0;
        scroll_counter <= 0;
    end else if (display_ready) begin
        // 滚动控制
        if (scroll_enable) begin
            scroll_counter <= scroll_counter + 1;
            
            // 根据滚动速度更新显示起始指针
            case (scroll_speed)
                3'b000: begin if (scroll_counter == SCROLL_SLOW) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b001: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b010: begin if (scroll_counter == SCROLL_FAST) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                default: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
            endcase
            
            // 循环显示起始指针
            if (display_start_ptr > 1023 - SCREEN_WIDTH) begin
                display_start_ptr <= 0;
            end
        end else begin
            // 非滚动模式，显示最新的数据
            if (stable_write_ptr >= SCREEN_WIDTH) begin
                display_start_ptr <= stable_write_ptr - SCREEN_WIDTH;
            end else begin
                display_start_ptr <= 1024 - (SCREEN_WIDTH - stable_write_ptr);
            end
        end
    end
end

// ========== 波形数据读取和计算 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        current_read_ptr <= 0;
        prev_read_ptr <= 0;
        next_read_ptr <= 0;
        current_adc <= 0;
        prev_adc <= 0;
        next_adc <= 0;
        current_wave_y <= 0;
        prev_wave_y <= 0;
        next_wave_y <= 0;
    end else if (display_ready && display_en_d2) begin
        // 计算当前读取指针
        if (display_mode == 2'b01) begin // 滚动模式
            current_read_ptr <= display_start_ptr + x_pos_d2;
            if (current_read_ptr >= 1024) begin
                current_read_ptr <= current_read_ptr - 1024;
            end
        end else begin // 静态模式
            if (stable_write_ptr >= SCREEN_WIDTH) begin
                current_read_ptr <= stable_write_ptr - SCREEN_WIDTH + x_pos_d2;
            end else begin
                current_read_ptr <= 1024 - (SCREEN_WIDTH - stable_write_ptr) + x_pos_d2;
                if (current_read_ptr >= 1024) begin
                    current_read_ptr <= current_read_ptr - 1024;
                end
            end
        end
        
        // 计算相邻点指针
        prev_read_ptr <= get_prev_addr(current_read_ptr);
        next_read_ptr <= get_next_addr(current_read_ptr);
        
        // 根据显示RAM选择读取数据
        if (ram_select_display == 0) begin
            current_adc <= waveform_ram0[current_read_ptr];
            prev_adc <= waveform_ram0[prev_read_ptr];
            next_adc <= waveform_ram0[next_read_ptr];
        end else begin
            current_adc <= waveform_ram1[current_read_ptr];
            prev_adc <= waveform_ram1[prev_read_ptr];
            next_adc <= waveform_ram1[next_read_ptr];
        end
        
        // 计算Y坐标
        current_wave_y <= calc_wave_y(current_adc);
        prev_wave_y <= calc_wave_y(prev_adc);
        next_wave_y <= calc_wave_y(next_adc);
    end
end

// ========== 主显示逻辑 ==========
always @(posedge clk) begin
    if (!display_en_d2) begin
        vga_rgb <= BG_COLOR;
    end else if (!display_ready) begin
        // 显示未就绪时显示等待图案
        if ((x_pos_d2[4:0] == 0) && (y_pos_d2[4:0] == 0)) begin
            vga_rgb <= 12'h008; // 蓝色点阵
        end else begin
            vga_rgb <= BG_COLOR;
        end
    end else begin
        // 绘制网格和坐标轴（使用同步后的坐标）
        if ((x_pos_d2 % GRID_SPACING == 0) || (y_pos_d2 % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;
        end 
        else if (y_pos_d2 == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        else if (x_pos_d2 == H_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        // 绘制触发线
        else if (y_pos_d2 == calc_wave_y(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;
        end
        // 绘制垂直光标（在屏幕中央）
        else if (x_pos_d2 == H_CENTER && (y_pos_d2 % 10 < 5)) begin
            vga_rgb <= CURSOR_COLOR;
        end
        // 绘制波形点
        else if (y_pos_d2 == current_wave_y) begin
            vga_rgb <= WAVE_COLOR;
        end
        // 绘制波形连线（与前一点的连线）
        else if ((y_pos_d2 >= current_wave_y && y_pos_d2 <= prev_wave_y) ||
                 (y_pos_d2 <= current_wave_y && y_pos_d2 >= prev_wave_y)) begin
            if (abs_diff(current_wave_y, prev_wave_y) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        // 绘制波形连线（与后一点的连线）
        else if ((y_pos_d2 >= current_wave_y && y_pos_d2 <= next_wave_y) ||
                 (y_pos_d2 <= current_wave_y && y_pos_d2 >= next_wave_y)) begin
            if (abs_diff(current_wave_y, next_wave_y) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        else begin
            vga_rgb <= BG_COLOR;
        end
    end
end

// ========== 辅助函数 ==========

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
        // 转换为有符号并缩放
        scaled_value = (adc_value - ADC_CENTER + 14'd4096) * 240 / 8192;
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

// 计算相邻点地址
function [9:0] get_prev_addr;
    input [9:0] addr;
    begin
        if (addr == 0)
            get_prev_addr = 1023;
        else
            get_prev_addr = addr - 1;
    end
endfunction

function [9:0] get_next_addr;
    input [9:0] addr;
    begin
        if (addr == 1023)
            get_next_addr = 0;
        else
            get_next_addr = addr + 1;
    end
endfunction

// 辅助函数：计算绝对差值
function [9:0] abs_diff;
    input [9:0] a, b;
    begin
        if (a > b)
            abs_diff = a - b;
        else
            abs_diff = b - a;
    end
endfunction


*/

/*
// ========== 参数定义 ==========
// 12位颜色定义
parameter GRID_COLOR  = 12'h444;    // 深灰色网格
parameter WAVE_COLOR  = 12'hF00;    // 红色波形
parameter AXIS_COLOR  = 12'h888;    // 灰色坐标轴
parameter BG_COLOR    = 12'h000;    // 黑色背景
parameter TRIG_COLOR  = 12'h0F0;    // 绿色触发线
parameter CURSOR_COLOR = 12'hFF0;   // 黄色光标

// 显示参数
parameter GRID_SPACING = 20;
parameter V_CENTER = 240;
parameter H_CENTER = 320;
parameter SCREEN_WIDTH = 640;
parameter SCREEN_HEIGHT = 480;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 滚动速度参数
parameter SCROLL_SLOW =    1000000;  // 慢速滚动
parameter SCROLL_MEDIUM = 500000;    // 中速滚动
parameter SCROLL_FAST =      100000; // 快速滚动

// ========== 信号声明 ==========
// 双波形数据存储
reg [13:0] waveform_ram0 [0:1023];  // RAM0，扩展到1024点
reg [13:0] waveform_ram1 [0:1023];  // RAM1，扩展到1024点
reg [9:0] write_ptr;                // 写指针
reg ram_select_write;               // 写RAM选择
reg ram_select_display;             // 显示RAM选择
reg frame_complete;                 // 帧完成标志

// 动态显示控制
reg [9:0] display_start_ptr;        // 显示起始指针（用于滚动）
reg [19:0] scroll_counter;          // 滚动计数器
reg [9:0] current_read_ptr;         // 当前读取指针
reg [13:0] current_adc;             // 当前ADC数据
reg [9:0] current_wave_y;           // 当前波形Y坐标

// 同步控制信号
reg [9:0] stable_write_ptr;         // 稳定的写指针（用于显示）
reg display_ready;                  // 显示就绪标志
reg [1:0] sync_state;               // 同步状态机

// 同步状态定义
parameter SYNC_IDLE = 2'b00;
parameter SYNC_WAITING = 2'b01;
parameter SYNC_READY = 2'b10;

// 流水线寄存器
reg [9:0] x_pos_d1, x_pos_d2;
reg [9:0] y_pos_d1, y_pos_d2;
reg display_en_d1, display_en_d2;

// ========== 输入信号同步 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        x_pos_d1 <= 0; x_pos_d2 <= 0;
        y_pos_d1 <= 0; y_pos_d2 <= 0;
        display_en_d1 <= 0; display_en_d2 <= 0;
    end else begin
        // 两级同步消除亚稳态
        x_pos_d1 <= x_pos; x_pos_d2 <= x_pos_d1;
        y_pos_d1 <= y_pos; y_pos_d2 <= y_pos_d1;
        display_en_d1 <= display_en; display_en_d2 <= display_en_d1;
    end
end

// ========== 写入ADC数据到双RAM ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        write_ptr <= 0;
        ram_select_write <= 0;
        frame_complete <= 0;
        stable_write_ptr <= 0;
    end else if (data_valid) begin
        // 根据当前选择的RAM写入数据
        if (ram_select_write == 0) begin
            waveform_ram0[write_ptr] <= adc_data;
        end else begin
            waveform_ram1[write_ptr] <= adc_data;
        end
        
        // 更新写指针
        if (write_ptr == 1023) begin
            write_ptr <= 0;
            frame_complete <= 1;
            ram_select_write <= ~ram_select_write;
            // 在帧完成时更新稳定的写指针
            stable_write_ptr <= 1023;
        end else begin
            write_ptr <= write_ptr + 1;
            frame_complete <= 0;
            // 实时更新稳定写指针（用于显示）
            stable_write_ptr <= write_ptr;
        end
    end
end

// ========== 显示同步控制 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        sync_state <= SYNC_IDLE;
        display_ready <= 0;
        ram_select_display <= 0;
    end else begin
        case (sync_state)
            SYNC_IDLE: begin
                // 等待数据开始写入
                if (data_valid) begin
                    sync_state <= SYNC_WAITING;
                    display_ready <= 0;
                end
            end
            
            SYNC_WAITING: begin
                // 等待至少收集一屏幕的数据
                if (stable_write_ptr >= SCREEN_WIDTH) begin
                    sync_state <= SYNC_READY;
                    display_ready <= 1;
                    // 切换到当前写入的RAM（延迟一帧确保数据稳定）
                    ram_select_display <= ram_select_write;
                end
            end
            
            SYNC_READY: begin
                // 持续显示，在帧完成时更新显示RAM
                if (frame_complete) begin
                    ram_select_display <= ram_select_write;
                end
                display_ready <= 1;
            end
        endcase
    end
end

// ========== 显示RAM选择和滚动控制 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        display_start_ptr <= 0;
        scroll_counter <= 0;
    end else if (display_ready) begin
        // 滚动控制
        if (scroll_enable) begin
            scroll_counter <= scroll_counter + 1;
            
            // 根据滚动速度更新显示起始指针
            case (scroll_speed)
                3'b000: begin if (scroll_counter == SCROLL_SLOW) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b001: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b010: begin if (scroll_counter == SCROLL_FAST) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                default: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
            endcase
            
            // 循环显示起始指针
            if (display_start_ptr > 1023 - SCREEN_WIDTH) begin
                display_start_ptr <= 0;
            end
        end else begin
            // 非滚动模式，显示最新的数据
            // 使用稳定的写指针确保显示一致性
            if (stable_write_ptr >= SCREEN_WIDTH) begin
                display_start_ptr <= stable_write_ptr - SCREEN_WIDTH;
            end else begin
                display_start_ptr <= 1024 - (SCREEN_WIDTH - stable_write_ptr);
            end
        end
    end
end

// ========== 计算当前读取指针 ==========
reg [9:0] prev_read_ptr;
reg [9:0] next_read_ptr;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        current_read_ptr <= 0;
        prev_read_ptr <= 0;
        next_read_ptr <= 0;
    end else if (display_ready && display_en_d2) begin
        // 使用同步后的坐标计算读取指针
        if (display_mode == 2'b01) begin // 滚动模式
            current_read_ptr <= display_start_ptr + x_pos_d2;
            if (current_read_ptr >= 1024) begin
                current_read_ptr <= current_read_ptr - 1024;
            end
        end else begin // 静态模式
            if (stable_write_ptr >= SCREEN_WIDTH) begin
                current_read_ptr <= stable_write_ptr - SCREEN_WIDTH + x_pos_d2;
            end else begin
                current_read_ptr <= 1024 - (SCREEN_WIDTH - stable_write_ptr) + x_pos_d2;
                if (current_read_ptr >= 1024) begin
                    current_read_ptr <= current_read_ptr - 1024;
                end
            end
        end
        
        // 计算相邻点指针
        prev_read_ptr <= get_prev_addr(current_read_ptr);
        next_read_ptr <= get_next_addr(current_read_ptr);
    end
end

// ========== 波形数据处理 ==========
reg [13:0] prev_adc;
reg [13:0] next_adc;
reg [9:0] prev_wave_y;
reg [9:0] next_wave_y;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        current_adc <= 0;
        prev_adc <= 0;
        next_adc <= 0;
        current_wave_y <= 0;
        prev_wave_y <= 0;
        next_wave_y <= 0;
    end else if (display_ready) begin
        // 根据显示RAM选择读取数据
        if (ram_select_display == 0) begin
            current_adc <= waveform_ram0[current_read_ptr];
            prev_adc <= waveform_ram0[prev_read_ptr];
            next_adc <= waveform_ram0[next_read_ptr];
        end else begin
            current_adc <= waveform_ram1[current_read_ptr];
            prev_adc <= waveform_ram1[prev_read_ptr];
            next_adc <= waveform_ram1[next_read_ptr];
        end
        
        // 计算Y坐标
        current_wave_y <= calc_wave_y(current_adc);
        prev_wave_y <= calc_wave_y(prev_adc);
        next_wave_y <= calc_wave_y(next_adc);
    end
end

// ========== 主显示逻辑 ==========
always @(posedge clk) begin
    if (!display_en_d2) begin
        vga_rgb <= BG_COLOR;
    end else if (!display_ready) begin
        // 显示未就绪时显示等待图案
        if ((x_pos_d2[4:0] == 0) && (y_pos_d2[4:0] == 0)) begin
            vga_rgb <= 12'h008; // 蓝色点阵
        end else begin
            vga_rgb <= BG_COLOR;
        end
    end else begin
        // 绘制网格和坐标轴（使用同步后的坐标）
        if ((x_pos_d2 % GRID_SPACING == 0) || (y_pos_d2 % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;
        end 
        else if (y_pos_d2 == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        else if (x_pos_d2 == H_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        // 绘制触发线
        else if (y_pos_d2 == calc_wave_y(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;
        end
        // 绘制垂直光标（在屏幕中央）
        else if (x_pos_d2 == H_CENTER && (y_pos_d2 % 10 < 5)) begin
            vga_rgb <= CURSOR_COLOR;
        end
        // 绘制波形点
        else if (y_pos_d2 == current_wave_y) begin
            vga_rgb <= WAVE_COLOR;
        end
        // 绘制波形连线（与前一点的连线）
        else if ((y_pos_d2 >= current_wave_y && y_pos_d2 <= prev_wave_y) ||
                 (y_pos_d2 <= current_wave_y && y_pos_d2 >= prev_wave_y)) begin
            if (abs_diff(current_wave_y, prev_wave_y) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        // 绘制波形连线（与后一点的连线）
        else if ((y_pos_d2 >= current_wave_y && y_pos_d2 <= next_wave_y) ||
                 (y_pos_d2 <= current_wave_y && y_pos_d2 >= next_wave_y)) begin
            if (abs_diff(current_wave_y, next_wave_y) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        else begin
            vga_rgb <= BG_COLOR;
        end
    end
end

// ========== 辅助函数 ==========

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
        // 转换为有符号并缩放
        scaled_value = (adc_value - ADC_CENTER + 14'd4096) * 240 / 8192;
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

// 计算相邻点地址
function [9:0] get_prev_addr;
    input [9:0] addr;
    begin
        if (addr == 0)
            get_prev_addr = 1023;
        else
            get_prev_addr = addr - 1;
    end
endfunction

function [9:0] get_next_addr;
    input [9:0] addr;
    begin
        if (addr == 1023)
            get_next_addr = 0;
        else
            get_next_addr = addr + 1;
    end
endfunction

// 辅助函数：计算绝对差值
function [9:0] abs_diff;
    input [9:0] a, b;
    begin
        if (a > b)
            abs_diff = a - b;
        else
            abs_diff = b - a;
    end
endfunction

*/










/*
// ========== 参数定义 ==========
// 12位颜色定义
parameter GRID_COLOR  = 12'h444;    // 深灰色网格
parameter WAVE_COLOR  = 12'hF00;    // 红色波形
parameter AXIS_COLOR  = 12'h888;    // 灰色坐标轴
parameter BG_COLOR    = 12'h000;    // 黑色背景
parameter TRIG_COLOR  = 12'h0F0;    // 绿色触发线
parameter CURSOR_COLOR = 12'hFF0;   // 黄色光标

// 显示参数
parameter GRID_SPACING = 20;
parameter V_CENTER = 240;
parameter H_CENTER = 320;
parameter SCREEN_WIDTH = 640;
parameter SCREEN_HEIGHT = 480;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 滚动速度参数
parameter SCROLL_SLOW =    1000000;  // 慢速滚动
parameter SCROLL_MEDIUM = 500000;    // 中速滚动
parameter SCROLL_FAST =      100000; // 快速滚动

// 缓存参数
parameter BUFFER_SIZE = 512;         // 数据缓存大小
parameter BUFFER_ALMOST_FULL = 400;  // 缓存接近满阈值

// ========== 信号声明 ==========
// 双波形数据存储
reg [13:0] waveform_ram0 [0:1023];
reg [13:0] waveform_ram1 [0:1023];
reg [9:0] write_ptr;
reg ram_select_write;
reg ram_select_display;
reg frame_complete;

// 动态显示控制
reg [9:0] display_start_ptr;
reg [19:0] scroll_counter;
reg [9:0] current_read_ptr;
reg [13:0] current_adc;
reg [9:0] current_wave_y;

// 同步流水线寄存器
reg [9:0] x_pos_d1, x_pos_d2;
reg [9:0] y_pos_d1, y_pos_d2;
reg display_en_d1, display_en_d2;
reg ram_select_display_d1;
reg [9:0] display_start_ptr_d1;
reg writing_active;

// 采样率控制
reg [15:0] sample_counter;
reg [7:0] sample_divider;
reg data_valid_sampled;
reg [13:0] adc_data_sampled;

// 智能数据缓存
reg [13:0] data_buffer [0:BUFFER_SIZE-1];
reg [8:0] buffer_write_ptr;
reg [8:0] buffer_read_ptr;
reg buffer_almost_full;
reg buffer_transfer_enable;
reg [9:0] write_ptr_safe;

// 时序指针计算
reg [9:0] current_read_ptr_reg;
reg [9:0] prev_read_ptr_reg;
reg [9:0] next_read_ptr_reg;

// 波形数据处理
reg [13:0] current_adc_reg;
reg [13:0] prev_adc_reg;
reg [13:0] next_adc_reg;
reg [9:0] current_wave_y_reg;
reg [9:0] prev_wave_y_reg;
reg [9:0] next_wave_y_reg;

// 帧同步控制
reg frame_write_enable;
reg [19:0] frame_write_counter;
reg [2:0] vga_state;

// VGA状态定义
parameter VGA_IDLE = 3'b000;
parameter VGA_ACTIVE = 3'b001;
parameter VGA_FRONT_PORCH = 3'b010;
parameter VGA_SYNC = 3'b011;
parameter VGA_BACK_PORCH = 3'b100;

// ========== 输入信号同步 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        x_pos_d1 <= 0; x_pos_d2 <= 0;
        y_pos_d1 <= 0; y_pos_d2 <= 0;
        display_en_d1 <= 0; display_en_d2 <= 0;
        ram_select_display_d1 <= 0;
        display_start_ptr_d1 <= 0;
    end else begin
        // 两级同步消除亚稳态
        x_pos_d1 <= x_pos; x_pos_d2 <= x_pos_d1;
        y_pos_d1 <= y_pos; y_pos_d2 <= y_pos_d1;
        display_en_d1 <= display_en; display_en_d2 <= display_en_d1;
        ram_select_display_d1 <= ram_select_display;
        display_start_ptr_d1 <= display_start_ptr;
    end
end

// ========== 采样率控制 ==========
always @(*) begin
    case (display_mode)
        2'b00: sample_divider = 8'd50;  // 静态模式：较低采样率
        2'b01: sample_divider = 8'd10;  // 滚动模式：中等采样率  
        2'b10: sample_divider = 8'd5;   // 刷新模式：较高采样率
        2'b11: sample_divider = 8'd20;  // 缩放模式：低采样率
        default: sample_divider = 8'd10;
    endcase
end

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        sample_counter <= 0;
        data_valid_sampled <= 0;
        adc_data_sampled <= 0;
    end else if (data_valid) begin
        if (sample_counter >= sample_divider) begin
            sample_counter <= 0;
            data_valid_sampled <= 1;
            adc_data_sampled <= adc_data;
        end else begin
            sample_counter <= sample_counter + 1;
            data_valid_sampled <= 0;
        end
    end else begin
        data_valid_sampled <= 0;
    end
end

// ========== 智能数据缓存系统 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        buffer_write_ptr <= 0;
        buffer_read_ptr <= 0;
        buffer_almost_full <= 0;
        buffer_transfer_enable <= 0;
        writing_active <= 0;
    end else begin
        // 写入缓存（使用降采样后的数据）
        if (data_valid_sampled) begin
            data_buffer[buffer_write_ptr] <= adc_data_sampled;
            buffer_write_ptr <= buffer_write_ptr + 1;
            
            // 检测缓存接近满
            if ((buffer_write_ptr - buffer_read_ptr) >= BUFFER_ALMOST_FULL) begin
                buffer_almost_full <= 1;
            end
        end
        
        // 在显示消隐期从缓存传输到显示RAM
        if (buffer_transfer_enable && !buffer_empty) begin
            writing_active <= 1;
            
            // 传输数据到显示RAM
            if (ram_select_write == 0) begin
                waveform_ram0[write_ptr_safe] <= data_buffer[buffer_read_ptr];
            end else begin
                waveform_ram1[write_ptr_safe] <= data_buffer[buffer_read_ptr];
            end
            
            buffer_read_ptr <= buffer_read_ptr + 1;
            write_ptr_safe <= write_ptr_safe + 1;
            
            if (write_ptr_safe == 1023) begin
                write_ptr_safe <= 0;
                frame_complete <= 1;
                ram_select_write <= ~ram_select_write;
                buffer_transfer_enable <= 0;
            end
            
            writing_active <= 0;
        end
        
        // 在每帧开始时启用传输
        if (frame_complete_delayed) begin
            buffer_transfer_enable <= 1;
        end
    end
end

// 缓存状态检测
wire buffer_empty = (buffer_write_ptr == buffer_read_ptr);
wire [8:0] buffer_used = buffer_write_ptr - buffer_read_ptr;

// 帧完成信号延迟
reg frame_complete_delayed;
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        frame_complete_delayed <= 0;
    end else begin
        frame_complete_delayed <= frame_complete;
    end
end

// ========== 显示RAM选择和滚动控制 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        ram_select_display <= 0;
        display_start_ptr <= 0;
        scroll_counter <= 0;
        write_ptr <= 0;
    end else begin
        // 在帧完成时切换显示RAM（延迟一周期确保数据稳定）
        if (frame_complete) begin
            ram_select_display <= ram_select_write;
            write_ptr <= write_ptr_safe; // 更新显示用指针
        end
        
        // 滚动控制
        if (scroll_enable) begin
            scroll_counter <= scroll_counter + 1;
            
            // 根据滚动速度更新显示起始指针
            case (scroll_speed)
                3'b000: begin if (scroll_counter == SCROLL_SLOW) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b001: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b010: begin if (scroll_counter == SCROLL_FAST) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                default: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
            endcase
            
            // 循环显示起始指针
            if (display_start_ptr > 1023 - SCREEN_WIDTH) begin
                display_start_ptr <= 0;
            end
        end else begin
            // 非滚动模式，显示最新的数据（使用延迟后的write_ptr）
            if (write_ptr >= SCREEN_WIDTH) begin
                display_start_ptr <= write_ptr - SCREEN_WIDTH;
            end else begin
                display_start_ptr <= 1024 - (SCREEN_WIDTH - write_ptr);
            end
        end
    end
end

// ========== 时序指针计算 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        current_read_ptr_reg <= 0;
        prev_read_ptr_reg <= 0;
        next_read_ptr_reg <= 0;
    end else begin
        // 计算当前读取指针（使用同步后的显示起始指针）
        if (display_mode == 2'b01) begin // 滚动模式
            current_read_ptr_reg <= display_start_ptr_d1 + x_pos_d2;
            if ((display_start_ptr_d1 + x_pos_d2) >= 1024) begin
                current_read_ptr_reg <= (display_start_ptr_d1 + x_pos_d2) - 1024;
            end
        end else begin // 静态模式
            if (write_ptr >= SCREEN_WIDTH) begin
                current_read_ptr_reg <= write_ptr - SCREEN_WIDTH + x_pos_d2;
            end else begin
                current_read_ptr_reg <= 1024 - (SCREEN_WIDTH - write_ptr) + x_pos_d2;
                if (current_read_ptr_reg >= 1024) begin
                    current_read_ptr_reg <= current_read_ptr_reg - 1024;
                end
            end
        end
        
        // 计算相邻点指针
        prev_read_ptr_reg <= get_prev_addr(current_read_ptr_reg);
        next_read_ptr_reg <= get_next_addr(current_read_ptr_reg);
    end
end

// ========== 波形数据处理 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        current_adc_reg <= 0;
        prev_adc_reg <= 0;
        next_adc_reg <= 0;
        current_wave_y_reg <= 0;
        prev_wave_y_reg <= 0;
        next_wave_y_reg <= 0;
    end else begin
        // 检查读写冲突，避免同时读写同一地址
        if (writing_active && (current_read_ptr_reg == write_ptr_safe)) begin
            // 如果冲突，使用前一个有效数据
            current_adc_reg <= prev_adc_reg;
        end else begin
            // 正常读取数据
            if (ram_select_display_d1 == 0) begin
                current_adc_reg <= waveform_ram0[current_read_ptr_reg];
                prev_adc_reg <= waveform_ram0[prev_read_ptr_reg];
                next_adc_reg <= waveform_ram0[next_read_ptr_reg];
            end else begin
                current_adc_reg <= waveform_ram1[current_read_ptr_reg];
                prev_adc_reg <= waveform_ram1[prev_read_ptr_reg];
                next_adc_reg <= waveform_ram1[next_read_ptr_reg];
            end
        end
        
        // 计算Y坐标
        current_wave_y_reg <= calc_wave_y(current_adc_reg);
        prev_wave_y_reg <= calc_wave_y(prev_adc_reg);
        next_wave_y_reg <= calc_wave_y(next_adc_reg);
    end
end

// ========== 帧同步控制 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        vga_state <= VGA_IDLE;
        frame_write_enable <= 0;
        frame_write_counter <= 0;
    end else begin
        case (vga_state)
            VGA_IDLE: begin
                if (display_en) vga_state <= VGA_ACTIVE;
            end
            VGA_ACTIVE: begin
                if (x_pos == 639 && y_pos == 479) begin
                    vga_state <= VGA_FRONT_PORCH;
                    frame_write_enable <= 1;  // 在消隐期允许写入
                end
            end
            VGA_FRONT_PORCH: begin
                frame_write_counter <= frame_write_counter + 1;
                if (frame_write_counter > 10000) begin  // 消隐期写入窗口
                    frame_write_enable <= 0;
                    vga_state <= VGA_SYNC;
                    frame_write_counter <= 0;
                end
            end
            VGA_SYNC: begin
                // 同步脉冲期间
                if (frame_write_counter > 5000) begin
                    vga_state <= VGA_BACK_PORCH;
                    frame_write_counter <= 0;
                end else begin
                    frame_write_counter <= frame_write_counter + 1;
                end
            end
            VGA_BACK_PORCH: begin
                if (!display_en) vga_state <= VGA_IDLE;
            end
        endcase
    end
end

// ========== 主显示逻辑 ==========
always @(posedge clk) begin
    if (!display_en_d2) begin
        vga_rgb <= BG_COLOR;
    end else begin
        // 绘制网格和坐标轴（使用同步后的坐标）
        if ((x_pos_d2 % GRID_SPACING == 0) || (y_pos_d2 % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;
        end 
        else if (y_pos_d2 == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        else if (x_pos_d2 == H_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        // 绘制触发线
        else if (y_pos_d2 == calc_wave_y(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;
        end
        // 绘制垂直光标（在屏幕中央）
        else if (x_pos_d2 == H_CENTER && (y_pos_d2 % 10 < 5)) begin
            vga_rgb <= CURSOR_COLOR;
        end
        // 绘制波形点
        else if (y_pos_d2 == current_wave_y_reg) begin
            vga_rgb <= WAVE_COLOR;
        end
        // 绘制波形连线（与前一点的连线）
        else if ((y_pos_d2 >= current_wave_y_reg && y_pos_d2 <= prev_wave_y_reg) ||
                 (y_pos_d2 <= current_wave_y_reg && y_pos_d2 >= prev_wave_y_reg)) begin
            if (abs_diff(current_wave_y_reg, prev_wave_y_reg) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        // 绘制波形连线（与后一点的连线）
        else if ((y_pos_d2 >= current_wave_y_reg && y_pos_d2 <= next_wave_y_reg) ||
                 (y_pos_d2 <= current_wave_y_reg && y_pos_d2 >= next_wave_y_reg)) begin
            if (abs_diff(current_wave_y_reg, next_wave_y_reg) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        else begin
            vga_rgb <= BG_COLOR;
        end
    end
end

// ========== 辅助函数 ==========

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
        // 转换为有符号并缩放
        scaled_value = (adc_value - ADC_CENTER + 14'd4096) * 240 / 8192;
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

// 计算相邻点地址
function [9:0] get_prev_addr;
    input [9:0] addr;
    begin
        if (addr == 0)
            get_prev_addr = 1023;
        else
            get_prev_addr = addr - 1;
    end
endfunction

function [9:0] get_next_addr;
    input [9:0] addr;
    begin
        if (addr == 1023)
            get_next_addr = 0;
        else
            get_next_addr = addr + 1;
    end
endfunction

// 辅助函数：计算绝对差值
function [9:0] abs_diff;
    input [9:0] a, b;
    begin
        if (a > b)
            abs_diff = a - b;
        else
            abs_diff = b - a;
    end
endfunction

// 实时信息显示（可选：在屏幕上显示模式信息）
reg [11:0] info_color;
always @(*) begin
    if (x_pos_d2 > 500 && x_pos_d2 < 600 && y_pos_d2 > 400 && y_pos_d2 < 450) begin
        if (scroll_enable) 
            info_color = 12'h0F0; // 绿色表示滚动中
        else
            info_color = 12'hF00; // 红色表示静态
    end else begin
        info_color = BG_COLOR;
    end
end
*/

/*
// 双波形数据存储
reg [13:0] waveform_ram0 [0:1023];  // RAM0，扩展到1024点
reg [13:0] waveform_ram1 [0:1023];  // RAM1，扩展到1024点
reg [9:0] write_ptr;                // 写指针
reg ram_select_write;               // 写RAM选择
reg ram_select_display;             // 显示RAM选择
reg frame_complete;                 // 帧完成标志

// 动态显示控制
reg [9:0] display_start_ptr;        // 显示起始指针（用于滚动）
reg [19:0] scroll_counter;          // 滚动计数器
reg [9:0] current_read_ptr;         // 当前读取指针
reg [13:0] current_adc;             // 当前ADC数据
reg [9:0] current_wave_y;           // 当前波形Y坐标

// 12位颜色定义
parameter GRID_COLOR  = 12'h444;    // 深灰色网格
parameter WAVE_COLOR  = 12'hF00;    // 红色波形
parameter AXIS_COLOR  = 12'h888;    // 灰色坐标轴
parameter BG_COLOR    = 12'h000;    // 黑色背景
parameter TRIG_COLOR  = 12'h0F0;    // 绿色触发线
parameter CURSOR_COLOR = 12'hFF0;   // 黄色光标

// 显示参数
parameter GRID_SPACING = 20;
parameter V_CENTER = 240;
parameter H_CENTER = 320;
parameter SCREEN_WIDTH = 640;
parameter SCREEN_HEIGHT = 480;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 滚动速度参数
parameter SCROLL_SLOW =    1000000;  // 慢速滚动
parameter SCROLL_MEDIUM = 500000; // 中速滚动
parameter SCROLL_FAST =      100000;   // 快速滚动

// 写入ADC数据到双RAM
always @(posedge clk or negedge rst) begin
    if (rst == 1'b0) begin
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
        if (write_ptr == 1023) begin
            write_ptr <= 0;
            frame_complete <= 1;
            ram_select_write <= ~ram_select_write;
        end else begin
            write_ptr <= write_ptr + 1;
            frame_complete <= 0;
        end
    end
end

// 显示RAM选择和滚动控制
always @(posedge clk or negedge rst) begin
    if (rst == 1'b0) begin
        ram_select_display <= 0;
        display_start_ptr <= 0;
        scroll_counter <= 0;
    end else begin
        // 在帧完成时切换显示RAM
        if (frame_complete) begin
            ram_select_display <= ram_select_write;
        end
        
        // 滚动控制
        if (scroll_enable) begin
            scroll_counter <= scroll_counter + 1;
            
            // 根据滚动速度更新显示起始指针
            case (scroll_speed)
                3'b000: begin if (scroll_counter == SCROLL_SLOW) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b001: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                3'b010: begin if (scroll_counter == SCROLL_FAST) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
                default: begin if (scroll_counter == SCROLL_MEDIUM) begin
                    display_start_ptr <= display_start_ptr + 1;
                    scroll_counter <= 0;
                end end
            endcase
            
            // 循环显示起始指针
            if (display_start_ptr > 1023 - SCREEN_WIDTH) begin
                display_start_ptr <= 0;
            end
        end else begin
            // 非滚动模式，显示最新的数据
            if (write_ptr >= SCREEN_WIDTH) begin
                display_start_ptr <= write_ptr - SCREEN_WIDTH;
            end else begin
                display_start_ptr <= 1024 - (SCREEN_WIDTH - write_ptr);
            end
        end
    end
end

// 计算当前读取指针（滚动）
always @(*) begin
    if (display_mode == 2'b01) begin // 滚动模式
        current_read_ptr = display_start_ptr + x_pos;
        if (current_read_ptr >= 1024) begin
            current_read_ptr = current_read_ptr - 1024;
        end
    end else begin // 静态模式
        if (write_ptr >= SCREEN_WIDTH) begin
            current_read_ptr = write_ptr - SCREEN_WIDTH + x_pos;
        end else begin
            current_read_ptr = 1024 - (SCREEN_WIDTH - write_ptr) + x_pos;
            if (current_read_ptr >= 1024) begin
                current_read_ptr = current_read_ptr - 1024;
            end
        end
    end
end

// 计算波形Y坐标函数
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
        // 转换为有符号并缩放
        scaled_value = (adc_value - ADC_CENTER+14'd4096) * 240 / 8192;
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

// 计算相邻点地址
function [9:0] get_prev_addr;
    input [9:0] addr;
    begin
        if (addr == 0)
            get_prev_addr = 1023;
        else
            get_prev_addr = addr - 1;
    end
endfunction

function [9:0] get_next_addr;
    input [9:0] addr;
    begin
        if (addr == 1023)
            get_next_addr = 0;
        else
            get_next_addr = addr + 1;
    end
endfunction

reg [9:0] prev_wave_y;
reg [9:0] next_wave_y;
reg [13:0] prev_adc;
reg [13:0] next_adc;

// 主显示逻辑
always @(posedge clk) begin
    if (!display_en) begin
        vga_rgb <= BG_COLOR;
    end else begin
        // 根据显示RAM选择读取数据
        if (ram_select_display == 0) begin
            current_adc = waveform_ram0[current_read_ptr];
            prev_adc = waveform_ram0[get_prev_addr(current_read_ptr)];
            next_adc = waveform_ram0[get_next_addr(current_read_ptr)];
        end else begin
            current_adc = waveform_ram1[current_read_ptr];
            prev_adc = waveform_ram1[get_prev_addr(current_read_ptr)];
            next_adc = waveform_ram1[get_next_addr(current_read_ptr)];
        end
        
        current_wave_y = calc_wave_y(current_adc);
        prev_wave_y = calc_wave_y(prev_adc);
        next_wave_y = calc_wave_y(next_adc);
        
        // 绘制网格和坐标轴
        if ((x_pos % GRID_SPACING == 0) || (y_pos % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;
        end 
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
        // 绘制垂直光标（在屏幕中央）
        else if (x_pos == H_CENTER && (y_pos % 10 < 5)) begin
            vga_rgb <= CURSOR_COLOR;
        end
        // 绘制波形点
        else if (y_pos == current_wave_y) begin
            vga_rgb <= WAVE_COLOR;
        end
        // 绘制波形连线（与前一点的连线）
        else if ((y_pos >= current_wave_y && y_pos <= prev_wave_y) ||
                 (y_pos <= current_wave_y && y_pos >= prev_wave_y)) begin
            if (abs_diff(current_wave_y, prev_wave_y) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        // 绘制波形连线（与后一点的连线）
        else if ((y_pos >= current_wave_y && y_pos <= next_wave_y) ||
                 (y_pos <= current_wave_y && y_pos >= next_wave_y)) begin
            if (abs_diff(current_wave_y, next_wave_y) <= 2) begin
                vga_rgb <= WAVE_COLOR;
            end else begin
                vga_rgb <= BG_COLOR;
            end
        end
        else begin
            vga_rgb <= BG_COLOR;
        end
    end
end

// 辅助函数：计算绝对差值
function [9:0] abs_diff;
    input [9:0] a, b;
    begin
        if (a > b)
            abs_diff = a - b;
        else
            abs_diff = b - a;
    end
endfunction

// 实时信息显示（可选：在屏幕上显示模式信息）
reg [11:0] info_color;
always @(*) begin
    if (x_pos > 500 && x_pos < 600 && y_pos > 400 && y_pos < 450) begin
        if (scroll_enable) 
            info_color = 12'h0F0; // 绿色表示滚动中
        else
            info_color = 12'hF00; // 红色表示静态
    end else begin
        info_color = BG_COLOR;
    end
end

*/

endmodule
