module VGA_xians4( 
    // 系统信号
    input wire clk,                    // 系统时钟
    input wire rst,                    // 系统复位（低电平有效）
    
    // ADC数据输入
    input wire data_valid,             // 数据有效信号
    input wire [13:0] adc_data,        // 14位ADC数据
    
    // VGA显示坐标输入
    input wire [9:0] x_pos,            // VGA X坐标 (0-639)
    input wire [9:0] y_pos,            // VGA Y坐标 (0-479)
    input wire display_en,             // 显示使能（在有效显示区域内）
    
    // 控制信号
    input wire [1:0] display_mode,     // 显示模式控制
    
    //最大电压输入
    input wire [13:0] max_voltage_data,
    input wire [13:0] min_voltage_data,
    
    // VGA输出
    output reg [11:0] vga_rgb          // 12位RGB输出
);

// ========== 参数定义 ==========
// 12位颜色定义
parameter GRID_COLOR  = 12'h444;    // 深灰色网格
parameter WAVE_COLOR  = 12'hF00;    // 红色波形
parameter AXIS_COLOR  = 12'h888;    // 灰色坐标轴
parameter BG_COLOR    = 12'h000;    // 黑色背景
parameter TRIG_COLOR  = 12'h0F0;    // 绿色触发线
parameter CURSOR_COLOR = 12'hFF0;   // 黄色光标
parameter GOLDEN      = 12'hFD0;    // 金色文字
parameter VOLT_COLOR  = 12'h0FF;    // 青色电压值

// 显示参数
parameter GRID_SPACING = 20;
parameter V_CENTER = 240;
parameter H_CENTER = 320;
parameter SCREEN_WIDTH = 640;
parameter SCREEN_HEIGHT = 480;

// 14位ADC参数
parameter ADC_MAX = 14'd16383;
parameter ADC_CENTER = 14'd8192;

// 波形数据参数
parameter WAVEFORM_LENGTH = 1024;   // 每次采集1024个点
parameter DISPLAY_POINTS = 640;     // 只显示前640个点

// 状态定义
localparam IDLE = 2'b00;
localparam ACQUIRING = 2'b01;
localparam COMPLETE = 2'b10;

// ========== 信号声明 ==========
// 双波形数据存储
reg [13:0] waveform_ram0 [0:WAVEFORM_LENGTH-1];
reg [13:0] waveform_ram1 [0:WAVEFORM_LENGTH-1];
reg [9:0] write_ptr;
reg ram_select_write;
reg ram_select_display;
reg frame_complete;

// 采集控制
reg [9:0] sample_counter;
reg acquisition_complete;
reg [1:0] acquisition_state;

// 数据有效边沿检测
reg data_valid_prev;
wire data_valid_rise;

// 同步控制
reg display_ready;
reg display_ready_sync;
reg [1:0] display_ready_delay;

// 流水线寄存器
reg [9:0] x_pos_d1, x_pos_d2, x_pos_d3;
reg [9:0] y_pos_d1, y_pos_d2, y_pos_d3;
reg display_en_d1, display_en_d2, display_en_d3;

// 波形读取相关
reg [9:0] current_read_ptr, current_read_ptr_d1;
reg [13:0] current_adc, current_adc_d1;
reg [9:0] current_wave_y, current_wave_y_d1;
reg [9:0] prev_read_ptr, prev_read_ptr_d1;
reg [13:0] prev_adc, prev_adc_d1;
reg [9:0] prev_wave_y, prev_wave_y_d1;

// 字符显示参数
parameter CHAR_COUNT = 6;

parameter [9:0] CHAR_BASE_X [6] = '{10'd10, 10'd330, 10'd10, 10'd330, 10'd10, 10'd330};
parameter [9:0] CHAR_BASE_Y [0:5] = '{10'd248, 10'd248, 10'd304, 10'd304, 10'd360, 10'd360};
parameter [9:0] CHAR_WIDTH [0:5] = '{10'd168, 10'd168, 10'd168, 10'd168, 10'd168, 10'd168};
parameter [9:0] CHAR_HEIGHT [0:5] = '{10'd56, 10'd56, 10'd56, 10'd56, 10'd56, 10'd56};

// 字符显示信号
wire [9:0] char_x [0:5];
wire [9:0] char_y [0:5];
wire char_display_en [0:5];
reg [168:0] char_rom [0:5] [0:55];

// 电压显示参数
parameter VOLT_X = 10'd498;             // 电压显示X坐标
parameter VOLT_Y = 10'd316;             // 电压显示Y坐标
parameter VOLT_X1 = 10'd258;            // 电压显示X坐标
parameter VOLT_Y1 = 10'd316;            // 电压显示Y坐标
parameter DIGIT_WIDTH = 10'd16;         // 数字宽度16像素
parameter DIGIT_HEIGHT = 10'd32;        // 数字高度32像素
parameter CHAR_SPACING = 10'd2;         // 字符间距

// 电压计算相关
reg [3:0] voltage_int;                 // 整数部分
reg [3:0] voltage_frac [0:1];          // 小数部分
reg [3:0] voltage_sign;                // 符号位

reg [3:0] voltage_int1;                // 整数部分
reg [3:0] voltage_frac1 [0:1];         // 小数部分
reg [3:0] voltage_sign1;               // 符号位

// 电压显示相关信号
wire [9:0] volt_display_x [0:5];
wire [9:0] volt_display_y [0:5];
wire [9:0] volt_display_x1 [0:5];
wire [9:0] volt_display_y1 [0:5];
wire volt_display_en [0:5];
wire volt_display_en1 [0:5];

// 数字字符ROM
reg [15:0] digit_rom [0:13] [0:31];    // 10个数字+符号+小数点+V，每个32行×16列

// ========== 字符显示使能计算 ==========
genvar i;
generate
    for (i = 0; i < CHAR_COUNT; i = i + 1) begin : char_display_gen
        assign char_display_en[i] = ((x_pos >= CHAR_BASE_X[i]) && 
                                   (x_pos < (CHAR_BASE_X[i] + CHAR_WIDTH[i])) &&
                                   (y_pos >= CHAR_BASE_Y[i]) && 
                                   (y_pos < (CHAR_BASE_Y[i] + CHAR_HEIGHT[i])));
        
        assign char_x[i] = char_display_en[i] ? (x_pos - CHAR_BASE_X[i]) : 10'h3ff;
        assign char_y[i] = char_display_en[i] ? (y_pos - CHAR_BASE_Y[i]) : 10'h3ff;
    end
endgenerate

// ========== 电压显示使能计算 ==========
generate
    for (i = 0; i < 6; i = i + 1) begin : volt_display_gen
        assign volt_display_en[i] = ((x_pos >= (VOLT_X + i * (DIGIT_WIDTH + CHAR_SPACING))) && 
                                   (x_pos < (VOLT_X + (i + 1) * (DIGIT_WIDTH + CHAR_SPACING) - CHAR_SPACING)) &&
                                   (y_pos >= VOLT_Y) && 
                                   (y_pos < (VOLT_Y + DIGIT_HEIGHT)));
        
        assign volt_display_x[i] = volt_display_en[i] ? (x_pos - VOLT_X - i * (DIGIT_WIDTH + CHAR_SPACING)) : 10'h3ff;
        assign volt_display_y[i] = volt_display_en[i] ? (y_pos - VOLT_Y) : 10'h3ff;
        
        assign volt_display_en1[i] = ((x_pos >= (VOLT_X1 + i * (DIGIT_WIDTH + CHAR_SPACING))) && 
                                    (x_pos < (VOLT_X1 + (i + 1) * (DIGIT_WIDTH + CHAR_SPACING) - CHAR_SPACING)) &&
                                    (y_pos >= VOLT_Y1) && 
                                    (y_pos < (VOLT_Y1 + DIGIT_HEIGHT)));
        
        assign volt_display_x1[i] = volt_display_en1[i] ? (x_pos - VOLT_X1 - i * (DIGIT_WIDTH + CHAR_SPACING)) : 10'h3ff;
        assign volt_display_y1[i] = volt_display_en1[i] ? (y_pos - VOLT_Y1) : 10'h3ff;
    end
endgenerate

// ========== 输入信号同步 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        {x_pos_d1, x_pos_d2, x_pos_d3} <= {30{10'b0}};
        {y_pos_d1, y_pos_d2, y_pos_d3} <= {30{10'b0}};
        {display_en_d1, display_en_d2, display_en_d3} <= 3'b0;
        data_valid_prev <= 0;
        display_ready_delay <= 0;
        display_ready_sync <= 0;
    end else begin
        // 三级同步消除亚稳态
        {x_pos_d3, x_pos_d2, x_pos_d1} <= {x_pos_d2, x_pos_d1, x_pos};
        {y_pos_d3, y_pos_d2, y_pos_d1} <= {y_pos_d2, y_pos_d1, y_pos};
        {display_en_d3, display_en_d2, display_en_d1} <= {display_en_d2, display_en_d1, display_en};
        data_valid_prev <= data_valid;
        
        // 显示就绪信号同步
        display_ready_delay <= {display_ready_delay[0], display_ready};
        display_ready_sync <= &display_ready_delay;
    end
end

// ========== 数据有效上升沿检测 ==========
assign data_valid_rise = data_valid && !data_valid_prev;

// ========== 采集控制状态机 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        acquisition_state <= IDLE;
        sample_counter <= 0;
        acquisition_complete <= 0;
        write_ptr <= 0;
        ram_select_write <= 0;
        frame_complete <= 0;
    end else begin
        case (acquisition_state)
            IDLE: begin
                sample_counter <= 0;
                acquisition_complete <= 0;
                frame_complete <= 0;
                if (data_valid_rise) begin
                    acquisition_state <= ACQUIRING;
                    ram_select_write <= ~ram_select_write;
                end
            end
            
            ACQUIRING: begin
                if (data_valid) begin
                    // 双缓冲写入
                    if (ram_select_write == 0) begin
                        waveform_ram0[sample_counter] <= adc_data;
                    end else begin
                        waveform_ram1[sample_counter] <= adc_data;
                    end
                    
                    sample_counter <= sample_counter + 1;
                    
                    if (sample_counter == WAVEFORM_LENGTH - 1) begin
                        acquisition_state <= COMPLETE;
                        acquisition_complete <= 1;
                        frame_complete <= 1;
                    end else begin
                        frame_complete <= 0;
                    end
                end
            end
            
            COMPLETE: begin
                frame_complete <= 0;
                if (data_valid_rise) begin
                    acquisition_state <= ACQUIRING;
                    sample_counter <= 0;
                    acquisition_complete <= 0;
                    ram_select_write <= ~ram_select_write;
                end
            end
            
            default: acquisition_state <= IDLE;
        endcase
        
        write_ptr <= sample_counter;
    end
end

// ========== 显示控制逻辑 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        display_ready <= 0;
        ram_select_display <= 0;
    end else begin
        if (acquisition_complete) begin
            ram_select_display <= ~ram_select_write;
            display_ready <= 1;
        end
        
        if (!rst) begin
            display_ready <= 0;
        end
    end
end

// ========== 波形数据读取和计算 ==========
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        {current_read_ptr, current_read_ptr_d1} <= {20{1'b0}};
        {prev_read_ptr, prev_read_ptr_d1} <= {20{1'b0}};
        {current_adc, current_adc_d1} <= {28{1'b0}};
        {prev_adc, prev_adc_d1} <= {28{1'b0}};
        {current_wave_y, current_wave_y_d1} <= {20{V_CENTER}};
        {prev_wave_y, prev_wave_y_d1} <= {20{V_CENTER}};
    end else if (display_ready_sync && display_en_d2) begin
        // 阶段1：地址计算
        current_read_ptr <= (x_pos_d2 < DISPLAY_POINTS) ? x_pos_d2 : (DISPLAY_POINTS - 1);
        prev_read_ptr <= (x_pos_d2 == 0) ? 0 : ((x_pos_d2 < DISPLAY_POINTS) ? (x_pos_d2 - 1) : (DISPLAY_POINTS - 1));
        
        current_read_ptr_d1 <= current_read_ptr;
        prev_read_ptr_d1 <= prev_read_ptr;
        
        // 阶段2：RAM读取
        if (ram_select_display == 0) begin
            current_adc <= waveform_ram0[current_read_ptr_d1];
            prev_adc <= waveform_ram0[prev_read_ptr_d1];
        end else begin
            current_adc <= waveform_ram1[current_read_ptr_d1];
            prev_adc <= waveform_ram1[prev_read_ptr_d1];
        end
        
        current_adc_d1 <= current_adc;
        prev_adc_d1 <= prev_adc;
        
        // 阶段3：Y坐标计算
        current_wave_y <= calc_wave_y(current_adc_d1);
        prev_wave_y <= calc_wave_y(prev_adc_d1);
        
        current_wave_y_d1 <= current_wave_y;
        prev_wave_y_d1 <= prev_wave_y;
    end
end

// ========== 电压计算逻辑优化 ==========
always @(posedge clk or negedge rst) begin
    if (~rst) begin
        voltage_int <= 0;
        voltage_frac <= '{0, 0};
        voltage_sign <= 0;
        voltage_int1 <= 0;
        voltage_frac1 <= '{0, 0};
        voltage_sign1 <= 0;
    end else begin
        // 符号位计算
        voltage_sign <= (max_voltage_data >= 14'd8192) ? 4'd13 : 4'd10;
        voltage_sign1 <= (min_voltage_data >= 14'd8192) ? 4'd13 : 4'd10;
        
        // 整数部分计算
        voltage_int <= calc_voltage_int(max_voltage_data);
        voltage_int1 <= calc_voltage_int(min_voltage_data);
        
        // 小数部分计算
        voltage_frac[0] <= calc_voltage_frac(max_voltage_data, voltage_int);
        voltage_frac1[0] <= calc_voltage_frac(min_voltage_data, voltage_int1);
        
        // 第二位小数暂时设为0，可根据需要扩展
        voltage_frac[1] <= 0;
        voltage_frac1[1] <= 0;
    end
end

// ========== 主显示逻辑 ==========
always @(posedge clk) begin
    if (!display_en_d3) begin
        vga_rgb <= BG_COLOR;
    end else if (!display_ready_sync) begin
        // 显示等待图案
        vga_rgb <= ((x_pos_d3[5:0] == 0) && (y_pos_d3[5:0] == 0)) ? 12'h008 : BG_COLOR;
    end else begin
        // 默认背景
        vga_rgb <= BG_COLOR;
        
        // 网格显示
        if ((x_pos_d3 % GRID_SPACING == 0) || (y_pos_d3 % GRID_SPACING == 0)) begin
            vga_rgb <= GRID_COLOR;
        end 
        
        // 坐标轴显示
        if (y_pos_d3 == V_CENTER) begin
            vga_rgb <= AXIS_COLOR;
        end
        
        // 触发线显示
        if (y_pos_d3 == calc_wave_y_static(ADC_CENTER)) begin
            vga_rgb <= TRIG_COLOR;
        end
        
        // 光标显示
        if (x_pos_d3 == H_CENTER && (y_pos_d3 % 10 < 4) && (y_pos_d3 <= 240)) begin
            vga_rgb <= CURSOR_COLOR;
        end
        
        // 字符显示
        display_characters();
        
        // 电压显示
        display_voltage_values();
        
        // 波形显示（最高优先级）
        display_waveform();
    end
end

// ========== 字符显示任务 ==========
task display_characters;
    integer i;
    begin
        for (i = 0; i < CHAR_COUNT; i = i + 1) begin
            if (char_display_en[i] && char_y[i] < 56 && char_x[i] < 169) begin
                if (char_rom[i][char_y[i]][168 - char_x[i]]) begin
                    vga_rgb <= GOLDEN;
                end
            end
        end
    end
endtask

// ========== 电压显示任务 ==========
task display_voltage_values;
    integer i;
    reg [3:0] digit_index;
    begin
        // 最大电压显示
        for (i = 0; i < 6; i = i + 1) begin
            if (volt_display_en[i] && volt_display_y[i] < 32 && volt_display_x[i] < 16) begin
                case(i)
                    0: digit_index = voltage_sign;
                    1: digit_index = voltage_int;
                    2: digit_index = 4'd11; // 小数点
                    3: digit_index = voltage_frac[0];
                    4: digit_index = voltage_frac[1];
                    5: digit_index = 4'd12; // 单位V
                    default: digit_index = 4'd0;
                endcase
                
                if (digit_rom[digit_index][volt_display_y[i]][15 - volt_display_x[i]]) begin
                    vga_rgb <= GOLDEN;
                end
            end
        end
        
        // 最小电压显示
        for (i = 0; i < 6; i = i + 1) begin
            if (volt_display_en1[i] && volt_display_y1[i] < 32 && volt_display_x1[i] < 16) begin
                case(i)
                    0: digit_index = voltage_sign1;
                    1: digit_index = voltage_int1;
                    2: digit_index = 4'd11; // 小数点
                    3: digit_index = voltage_frac1[0];
                    4: digit_index = voltage_frac1[1];
                    5: digit_index = 4'd12; // 单位V
                    default: digit_index = 4'd0;
                endcase
                
                if (digit_rom[digit_index][volt_display_y1[i]][15 - volt_display_x1[i]]) begin
                    vga_rgb <= GOLDEN;
                end
            end
        end
    end
endtask

// ========== 波形显示任务 ==========
task display_waveform;
    begin
        if (x_pos_d3 < DISPLAY_POINTS) begin
            // 波形点
            if (y_pos_d3 == current_wave_y_d1) begin
                vga_rgb <= WAVE_COLOR;
            end
            // 波形连线
            else if (x_pos_d3 > 0 && abs_diff(current_wave_y_d1, prev_wave_y_d1) <= 2) begin
                if ((y_pos_d3 >= current_wave_y_d1 && y_pos_d3 <= prev_wave_y_d1) ||
                    (y_pos_d3 <= current_wave_y_d1 && y_pos_d3 >= prev_wave_y_d1)) begin
                    vga_rgb <= WAVE_COLOR;
                end
            end
        end
    end
endtask

// ========== 辅助函数 ==========

// 静态Y坐标计算
function [9:0] calc_wave_y_static;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
        scaled_value = (adc_value - ADC_CENTER + 14'd4096) * (SCREEN_HEIGHT/2) / 8192;
        screen_y = V_CENTER - scaled_value;
        calc_wave_y_static = (screen_y >= SCREEN_HEIGHT) ? (SCREEN_HEIGHT - 1) : 
                            ((screen_y < 0) ? 0 : screen_y[9:0]);
    end
endfunction

// 动态Y坐标计算
function [9:0] calc_wave_y;
    input [13:0] adc_value;
    integer scaled_value;
    integer screen_y;
    begin
        scaled_value = adc_value * (SCREEN_HEIGHT/4) / 8192;
        screen_y = V_CENTER - scaled_value;
        calc_wave_y = (screen_y >= SCREEN_HEIGHT) ? (SCREEN_HEIGHT - 1) : 
                     ((screen_y < 0) ? 0 : screen_y[9:0]);
    end
endfunction

// 电压整数部分计算函数
function [3:0] calc_voltage_int;
    input [13:0] voltage_data;
    begin
        if (voltage_data >= 14'd8192 - 2*10'd819 && voltage_data <= 14'd8192 + 2*10'd819)
            calc_voltage_int = 0;
        else if ((voltage_data > 14'd8192 + 2*10'd819 && voltage_data <= 14'd8192 + 4*10'd819) || 
                (voltage_data < 14'd8192 - 2*10'd819 && voltage_data >= 14'd8192 - 4*10'd819))
            calc_voltage_int = 1;
        else if ((voltage_data > 14'd8192 + 4*10'd819 && voltage_data <= 14'd8192 + 6*10'd819) || 
                (voltage_data < 14'd8192 - 4*10'd819 && voltage_data >= 14'd8192 - 6*10'd819))
            calc_voltage_int = 2;
        else if ((voltage_data > 14'd8192 + 6*10'd819 && voltage_data <= 14'd8192 + 8*10'd819) || 
                (voltage_data < 14'd8192 - 6*10'd819 && voltage_data >= 14'd8192 - 8*10'd819))
            calc_voltage_int = 3;
        else
            calc_voltage_int = 4;
    end
endfunction

// 电压小数部分计算函数
function [3:0] calc_voltage_frac;
    input [13:0] voltage_data;
    input [3:0] int_part;
    reg [13:0] base_value;
    reg [13:0] offset;
    begin
        // 根据整数部分确定基准值
        case(int_part)
            0: base_value = 14'd8192;
            1: base_value = (voltage_data > 14'd8192) ? (14'd8192 + 2*10'd819) : (14'd8192 - 2*10'd819);
            2: base_value = (voltage_data > 14'd8192) ? (14'd8192 + 4*10'd819) : (14'd8192 - 4*10'd819);
            3: base_value = (voltage_data > 14'd8192) ? (14'd8192 + 6*10'd819) : (14'd8192 - 6*10'd819);
            4: base_value = (voltage_data > 14'd8192) ? (14'd8192 + 8*10'd819) : (14'd8192 - 8*10'd819);
            default: base_value = 14'd8192;
        endcase
        
        // 计算相对于基准值的偏移量
        offset = (voltage_data > base_value) ? (voltage_data - base_value) : (base_value - voltage_data);
        calc_voltage_frac = (offset * 10) / 164;
        if (calc_voltage_frac > 9) calc_voltage_frac = 9;
    end
endfunction

// 绝对差值计算
function [9:0] abs_diff;
    input [9:0] a, b;
    begin
        abs_diff = (a > b) ? (a - b) : (b - a);
    end
endfunction

// ========== 状态输出 ==========
wire acquisition_active = (acquisition_state == ACQUIRING);
wire display_active = display_ready_sync;

// ========== ROM初始化 ==========
initial begin
    // 初始化字符ROM数据
char [0] = 168'h000000000000000000000000000000000000000000;
char [1] = 168'h000000000000000000000000000000000000000000;
char [2] = 168'h000000000000000000000000000000000000000000;
char [3] = 168'h000000000000000000000000000000000800000000;
char [4] = 168'h000000003000000000000000000000000F00000000;
char [5] = 168'h0000001FFE00000000000000000000000F00000000;
char [6] = 168'h003C1FFFFF80000000000000000000000700000000;
char [7] = 168'h001FFFFFFF800000000000000000000E0700000000;
char [8] = 168'h001FFFE01F800000000000000000000F0700000000;
char [9] = 168'h001F01F01F80000000000000000000060600000000;
char [10] = 168'h001F01E00F0000000000000000000006066007C000;
char [11] = 168'h000F01E00F00000000000000000000060FF3FFE000;
char [12] = 168'h000F01E00F0000000000000000000006FFE3C1E000;
char [13] = 168'h000F01FF0F000000000000000000007FFE0180E000;
char [15] = 168'h000F7FFF8F00000000000000000000FE060180E000;
char [15] = 168'h000F7FFE0F0000000000000000000006060180E000;
char [16] = 168'h000F1FE00F0000000000000000000006060180C000;
char [17] = 168'h001F01E00F0000000000000000000006060180C000;
char [18] = 168'h001F01C00F0000000000000000000007F60180C000;
char [19] = 168'h001F01DF8F0000000000000000000007C60180C000;
char [20] = 168'h001E0FFFCF00000000000000000000060601BEC000;
char [21] = 168'h001FFFFFCF00000000000000000000060601FCE000;
char [22] = 168'h001EFFF00F0000000000000000000006060180E000;
char [23] = 168'h001E38000F0000000000000000000007F60180E000;
char [24] = 168'h001E00000F0000000000000000000007860180E000;
char [25] = 168'h001E001F0F0000000000000000000006060180E000;
char [26] = 168'h001E60FFCF0000000000000000000006060380E000;
char [27] = 168'h001E7FFFCF0000000000000000000006060380E000;
char [28] = 168'h003E7F0FCF00000000000000000000061FF3FEE000;
char [29] = 168'h003C3C0F8F000000000000000000000FFF03F8E000;
char [30] = 168'h003C3C0F8F0000000000000000000FFF800300E000;
char [31] = 168'h003C3C0F0F0000000000000000001FF8000300E000;
char [32] = 168'h003C3C0F0F0000000000000000000F84100700E000;
char [33] = 168'h00783C7E0F000000000000000000000F1C0700E000;
char [34] = 168'h00783FFF0F000000000000000000000F0E0600E000;
char [35] = 168'h00F83FFE0F000000000000000000001E070600E000;
char [36] = 168'h00F03C000F000000000000000000001C070E00E000;
char [37] = 168'h00F018000F0000000000000000000038030C00E000;
char [38] = 168'h01E000000F0000000000000000000060001C00E000;
char [39] = 168'h03E000001F00000000000000000000C0001810E000;
char [40] = 168'h03C00003FF000000000000000000018000300FE000;
char [41] = 168'h07800001FF0000000000000000000200007007E000;
char [42] = 168'h0F000000FF000000000000000000000000E003C000;
char [43] = 168'h1E0000007E000000000000000000000000C003C000;
char [44] = 168'h180000003E00000000000000000000000100018000;
char [45] = 168'h000000003C00000000000000000000000200018000;
char [46] = 168'h000000001000000000000000000000000400000000;
char [47] = 168'h000000000000000000000000000000000000000000;
char [48] = 168'h000000000000000000000000000000000000000000;
char [49] = 168'h000000000000000000000000000000000000000000;
char [50] = 168'h000000000000000000000000000000000000000000;
char [51] = 168'h000000000000000000000000000000000000000000;
char [52] = 168'h000000000000000000000000000000000000000000;
char [53] = 168'h000000000000000000000000000000000000000000;
char [54] = 168'h000000000000000000000000000000000000000000;
char [55] = 168'h000000000000000000000000000000000000000000;//周期

char1 [0] = 168'h000000000000000000000000000000000000000000;
char1 [1] = 168'h000000000000000000000000000000000000000000;
char1 [2] = 168'h000000000000000000000000000000000000000000;
char1 [3] = 168'h000000000000000000000000000000000700000000;
char1 [4] = 168'h0000000000000000000000000000000003C0000000;
char1 [5] = 168'h0003800000000000000000000000000001C0000000;
char1 [6] = 168'h0003E00000000000000000000000000000CF800000;
char1 [7] = 168'h0001F0000FF800000000000000000000007F800000;
char1 [8] = 168'h0001F000FFF8000000000000000000003FF8000000;
char1 [9] = 168'h0001E0FFFFF000000000000000000001FE00000000;
char1 [10] = 168'h0001E2FFC00000000000000000000000C600380000;
char1 [11] = 168'h0000FFB3E000000000000000000000000F203C0000;
char1 [12] = 168'h0000FF03E000000000000000000000000E383C0000;
char1 [13] = 168'h00F0FC03C000000000000000000000601C78700000;
char1 [14] = 168'h00F8E0038000000000000000000000381870C00000;
char1 [15] = 168'h0078E007BF000000000000000000003C30E0800000;
char1 [16] = 168'h0078E047FFC00000000000000000001C7FC0000000;
char1 [17] = 168'h0078FF7FFFC00000000000000000000879C1800000;
char1 [18] = 168'h003FFFFC07C0000000000000000000006380E00000;
char1 [19] = 168'h01FFF87807C0000000000000000000020760F80000;
char1 [20] = 168'h1FFFC07B87800000000000000000000C06387C0000;
char1 [21] = 168'h1FF3C079E380000000000000000000380C3C1C0000;
char1 [22] = 168'h0703DC79F380000000000000000000F018FC0C0000;
char1 [23] = 168'h0063DF79E380000000000000000000E07FEC000000;
char1 [24] = 168'h00E3DF79E38000000000000000000060FF0C000000;
char1 [25] = 168'h00E3DF79E3C000000000000000000000F3C0000000;
char1 [26] = 168'h01E3FE79E3C00000000000000000000041C0000000;
char1 [27] = 168'h01E3FC79E3C00000000000000000000001C0000000;
char1 [28] = 168'h03E3FC79E3C00000000000000000000001C01FF000;
char1 [29] = 168'h03C3F879E3C00000000000000000000001FFFFF800;
char1 [30] = 168'h01C3F073C3C000000000000000000003FFFFFFF000;
char1 [31] = 168'h0001F073C3C000000000000000000FFFFD80000000;
char1 [32] = 168'h0003E073C380000000000000000007FC0180000000;
char1 [33] = 168'h0003C037F380000000000000000000000180000000;
char1 [34] = 168'h00078007BD00000000000000000000000180000000;
char1 [35] = 168'h000F000FBF00000000000000000000000180000000;
char1 [36] = 168'h001E000F1F80000000000000000000000180000000;
char1 [37] = 168'h003C001E0FC0000000000000000000000180000000;
char1 [38] = 168'h0078007C07C0000000000000000000000180000000;
char1 [39] = 168'h01F000F803E0000000000000000000000180000000;
char1 [40] = 168'h03C003F003E0000000000000000000000180000000;
char1 [41] = 168'h0F0007C001E0000000000000000000000180000000;
char1 [42] = 168'h08001F0000E0000000000000000000000180000000;
char1 [43] = 168'h0000100000E0000000000000000000000180000000;
char1 [44] = 168'h000000000000000000000000000000000180000000;
char1 [45] = 168'h000000000000000000000000000000000100000000;
char1 [46] = 168'h000000000000000000000000000000000100000000;
char1 [47] = 168'h000000000000000000000000000000000000000000;
char1 [48] = 168'h000000000000000000000000000000000000000000;
char1 [49] = 168'h000000000000000000000000000000000000000000;
char1 [50] = 168'h000000000000000000000000000000000000000000;
char1 [51] = 168'h000000000000000000000000000000000000000000;
char1 [52] = 168'h000000000000000000000000000000000000000000;
char1 [53] = 168'h000000000000000000000000000000000000000000;
char1 [54] = 168'h000000000000000000000000000000000000000000;
char1 [55] = 168'h000000000000000000000000000000000000000000;//频率







char2 [0] = 168'h000000000000000000000000000000000000000000;
char2 [1] = 168'h000000000000000000000000000000000000000000;
char2 [2] = 168'h000000000000000000000000000000000000000000;
char2 [3] = 168'h000000010000000000000000000000000000000000;
char2 [4] = 168'h0000001FC00000000000000000000002000E000000;
char2 [5] = 168'h000707FFF00000000000000000000007000F000000;
char2 [6] = 168'h0007FFF3F80000000007000000000003800F000000;
char2 [7] = 168'h0003FC01F80000000003C00000000007C00E000000;
char2 [8] = 168'h0003E003F00000000003C00000000007800E000000;
char2 [9] = 168'h0001E7F3E00000000003C00000000007000E000000;
char2 [10] = 168'h0001FFF3E00000000003C0000000000F000E1E0000;
char2 [11] = 168'h0001FF83C00000000001C0000000000E000DFF0000;
char2 [12] = 168'h0001E007C00000000001C0000000000E003FFE0000;
char2 [13] = 168'h0000E00780000000000180000000001C0FFFC00000;
char2 [14] = 168'h0000F1FF00000000000180000000001C07EC000000;
char2 [15] = 168'h0000FFFF000000000001800000000038001C000000;
char2 [16] = 168'h00007F060000000000018000000000380018000000;
char2 [17] = 168'h000070007F00000000018000000000700018200000;
char2 [18] = 168'h0000000FFF80000000018000000000780018F80000;
char2 [19] = 168'h000003FFFF00000000018060000000F8001FFE0000;
char2 [20] = 168'h0000FFFFE000000010018038000001D807F83C0000;
char2 [21] = 168'h007FFFF0000000001001803E000001D803803C0000;
char2 [22] = 168'h0FFFFE00000000001001801F0000039803801C0000;
char2 [23] = 168'h07FE3E00800000003001800F8000071803801C0000;
char2 [24] = 168'h013C1E03E000000030018007C000061801BF1C0000;
char2 [25] = 168'h003E1E3FF000000070018007C0000C1801F8180000;
char2 [26] = 168'h003FFFFFF0000000F0018003C00018180180180000;
char2 [27] = 168'h001FFEF9E0000000F001C001E00030180180180000;
char2 [28] = 168'h001FDEC1E0000001E001C001C00000180187180000;
char2 [29] = 168'h001E1EF3C0000001E001C000C000001801FF180000;
char2 [30] = 168'h001EDE7BC0000003C001C0004000001801F0180000;
char2 [31] = 168'h001FFE3BC0000003C001C000000000180180180000;
char2 [32] = 168'h001FDE1FC00000018001C000000000180180180000;
char2 [33] = 168'h001E1E1F800000000001C000000000180187180000;
char2 [34] = 168'h001E1FCF800000000001C0000000001801FF180000;
char2 [35] = 168'h001E1F8FC00000000001C0000000001801F0180000;
char2 [36] = 168'h001EFE0FE00000000001C000000000180180180000;
char2 [37] = 168'h001FFE1FF00000000073C000000000380180180000;
char2 [38] = 168'h00FFFE7DFC000000003F80000000003801801BF800;
char2 [39] = 168'h07FF1EF8FF000000001F800000000038019FFFFC00;
char2 [40] = 168'h03F81FE07FE00000000F8000000000383FFFFFFE00;
char2 [41] = 168'h01E01E003FFC00000007000000000039FFE0000000;
char2 [42] = 168'h00001E001FF8000000070000000000387800000000;
char2 [43] = 168'h00001E000000000000000000000000180000000000;
char2 [44] = 168'h00001C000000000000000000000000180000000000;
char2 [45] = 168'h00001C000000000000000000000000000000000000;
char2 [46] = 168'h00001C000000000000000000000000000000000000;
char2 [47] = 168'h000008000000000000000000000000000000000000;
char2 [48] = 168'h000000000000000000000000000000000000000000;
char2 [49] = 168'h000000000000000000000000000000000000000000;
char2 [50] = 168'h000000000000000000000000000000000000000000;
char2 [51] = 168'h000000000000000000000000000000000000000000;
char2 [52] = 168'h000000000000000000000000000000000000000000;
char2 [53] = 168'h000000000000000000000000000000000000000000;
char2 [54] = 168'h000000000000000000000000000000000000000000;
char2 [55] = 168'h000000000000000000000000000000000000000000;//最小值

char3 [0] = 168'h000000000000000000000000000000000000000000;
char3 [1] = 168'h000000000000000000000000000000000000000000;
char3 [2] = 168'h000000000000000000000000000000000000000000;
char3 [3] = 168'h000000010000000000000000000000000000000000;
char3 [4] = 168'h0000001FC0000000000C000000000002000E000000;
char3 [5] = 168'h000707FFF0000000000F000000000007000F000000;
char3 [6] = 168'h0007FFF3F80000000007800000000003800F000000;
char3 [7] = 168'h0003FC01F80000000007800000000007C00E000000;
char3 [8] = 168'h0003E003F00000000007800000000007800E000000;
char3 [9] = 168'h0001E7F3E00000000007000000000007000E000000;
char3 [10] = 168'h0001FFF3E0000000000700000000000F000E1E0000;
char3 [11] = 168'h0001FF83C0000000000700000000000E000DFF0000;
char3 [12] = 168'h0001E007C0000000000700000000000E003FFE0000;
char3 [13] = 168'h0000E00780000000000700000000001C0FFFC00000;
char3 [14] = 168'h0000F1FF00000000000700000000001C07EC000000;
char3 [15] = 168'h0000FFFF000000000007000000000038001C000000;
char3 [16] = 168'h00007F060000000000070000000000380018000000;
char3 [17] = 168'h000070007F00000000070038000000700018200000;
char3 [18] = 168'h0000000FFF800000000707FC000000780018F80000;
char3 [19] = 168'h000003FFFF0000000007FFFE000000F8001FFE0000;
char3 [20] = 168'h0000FFFFE000000000FFFF00000001D807F83C0000;
char3 [21] = 168'h007FFFF0000000007FFF0000000001D803803C0000;
char3 [22] = 168'h0FFFFE00000000003FC700000000039803801C0000;
char3 [23] = 168'h07FE3E0080000000000600000000071803801C0000;
char3 [24] = 168'h013C1E03E0000000000600000000061801BF1C0000;
char3 [25] = 168'h003E1E3FF00000000007000000000C1801F8180000;
char3 [26] = 168'h003FFFFFF0000000000F0000000018180180180000;
char3 [27] = 168'h001FFEF9E0000000000F8000000030180180180000;
char3 [28] = 168'h001FDEC1E0000000000EC000000000180187180000;
char3 [29] = 168'h001E1EF3C0000000000CC0000000001801FF180000;
char3 [30] = 168'h001EDE7BC0000000001C60000000001801F0180000;
char3 [31] = 168'h001FFE3BC0000000001C7000000000180180180000;
char3 [32] = 168'h001FDE1FC000000000383800000000180180180000;
char3 [33] = 168'h001E1E1F8000000000381C00000000180187180000;
char3 [34] = 168'h001E1FCF8000000000701E000000001801FF180000;
char3 [35] = 168'h001E1F8FC000000000700F000000001801F0180000;
char3 [36] = 168'h001EFE0FE000000000E00F80000000180180180000;
char3 [37] = 168'h001FFE1FF000000001C007C0000000380180180000;
char3 [38] = 168'h00FFFE7DFC00000003C003E00000003801801BF800;
char3 [39] = 168'h07FF1EF8FF000000070003F800000038019FFFFC00;
char3 [40] = 168'h03F81FE07FE000000E0001FE000000383FFFFFFE00;
char3 [41] = 168'h01E01E003FFC00001C0000FFC0000039FFE0000000;
char3 [42] = 168'h00001E001FF800007000007FF00000387800000000;
char3 [43] = 168'h00001E000000000080000003F00000180000000000;
char3 [44] = 168'h00001C000000000000000000000000180000000000;
char3 [45] = 168'h00001C000000000000000000000000000000000000;
char3 [46] = 168'h00001C000000000000000000000000000000000000;
char3 [47] = 168'h000008000000000000000000000000000000000000;
char3 [48] = 168'h000000000000000000000000000000000000000000;
char3 [49] = 168'h000000000000000000000000000000000000000000;
char3 [50] = 168'h000000000000000000000000000000000000000000;
char3 [51] = 168'h000000000000000000000000000000000000000000;
char3 [52] = 168'h000000000000000000000000000000000000000000;
char3 [53] = 168'h000000000000000000000000000000000000000000;
char3 [54] = 168'h000000000000000000000000000000000000000000;
char3 [55] = 168'h000000000000000000000000000000000000000000;//最大值



char4 [0] = 168'h000000000000000000000000000000000000000000;
char4 [1] = 168'h000000000000000000000000000000000000000000;
char4 [2] = 168'h000007000000000000000000000000000000000000;
char4 [3] = 168'h000007C00000000000000000000000000000000000;
char4 [4] = 168'h000003E0000000000000020000000002000E000000;
char4 [5] = 168'h000003E0000000000000038000000007000F000000;
char4 [6] = 168'h000003C000000000000003C000000003800F000000;
char4 [7] = 168'h000007C000000000038003C000000007C00E000000;
char4 [8] = 168'h000007800000000003E003C000000007800E000000;
char4 [9] = 168'h00000780FFE0000001F0038000000007000E000000;
char4 [10] = 168'h00000FFFFFF8000000F003800000000F000E1E0000;
char4 [11] = 168'h00007FFFFFF80000007003000000000E000DFF0000;
char4 [12] = 168'h03FFFFFF00000000000003000000000E003FFE0000;
char4 [13] = 168'h07FFFF0000000000000007000000001C0FFFC00000;
char4 [14] = 168'h03FC1E0000000000000386000000001C07EC000000;
char4 [15] = 168'h00003E0000000000003F860000000038001C000000;
char4 [16] = 168'h00003C000000000001FF0C01800000380018000000;
char4 [17] = 168'h00007C00000000001FF80C0FC00000700018200000;
char4 [18] = 168'h0000783F80000003FF001C3F800000780018F80000;
char4 [19] = 168'h0000FBFFC0000000C00019FE000000F8001FFE0000;
char4 [20] = 168'h0001FFFFE000000000001FF0000001D807F83C0000;
char4 [21] = 168'h0001F807E0000000183C30E0000001D803803C0000;
char4 [22] = 168'h0003F807C00000001C3E60F00000039803801C0000;
char4 [23] = 168'h0007F803C00000001C1E40F00000071803801C0000;
char4 [24] = 168'h0007B803C00000003C0680E00000061801BF1C0000;
char4 [25] = 168'h000F39FBC0000000380060E000000C1801F8180000;
char4 [26] = 168'h001E3FFBC0000000702030E0000018180180180000;
char4 [27] = 168'h003C3FE3C0000000E03838E0000030180180180000;
char4 [28] = 168'h00787803C0000000C03818C0000000180187180000;
char4 [29] = 168'h00F07803C000000180380CC00000001801FF180000;
char4 [30] = 168'h01E07803C00000020C700FC00000001801F0180000;
char4 [31] = 168'h03C07873C000000407600780000000180180180000;
char4 [32] = 168'h07007FFBC000000003E00780000000180180180000;
char4 [33] = 168'h0E007FFBC000000001C00380000000180187180000;
char4 [34] = 168'h00007F83C000000001E007C00000001801FF180000;
char4 [35] = 168'h00007003C000000003F00EE00000001801F0180000;
char4 [36] = 168'h0000F003E000000007380EE0000000180180180000;
char4 [37] = 168'h0000F003E00000000E181C78000000380180180000;
char4 [38] = 168'h0000F003E00000001C08783C0000003801801BF800;
char4 [39] = 168'h0001F003E00000003800E03F00000038019FFFFC00;
char4 [40] = 168'h0001F033E00000007003801F800000383FFFFFFE00;
char4 [41] = 168'h0001E03FE0000000C000000FF0000039FFE0000000;
char4 [42] = 168'h0001E01FC000000300000007FC0000387800000000;
char4 [43] = 168'h0000C00FC000000000000000E00000180000000000;
char4 [44] = 168'h0000000FC000000000000000000000180000000000;
char4 [45] = 168'h000000078000000000000000000000000000000000;
char4 [46] = 168'h000000070000000000000000000000000000000000;
char4 [47] = 168'h000000000000000000000000000000000000000000;
char4 [48] = 168'h000000000000000000000000000000000000000000;
char4 [49] = 168'h000000000000000000000000000000000000000000;
char4 [50] = 168'h000000000000000000000000000000000000000000;
char4 [51] = 168'h000000000000000000000000000000000000000000;
char4 [52] = 168'h000000000000000000000000000000000000000000;
char4 [53] = 168'h000000000000000000000000000000000000000000;
char4 [54] = 168'h000000000000000000000000000000000000000000;
char4 [55] = 168'h000000000000000000000000000000000000000000;//有效值

char5 [0] = 168'h000000000000000000000000000000000000000000;
char5 [1] = 168'h000000000000000000000000000000000000000000;
char5 [2] = 168'h000000000000000000000000000000000000000000;
char5 [3] = 168'h000000000000000000000000000000000000000000;
char5 [4] = 168'h00001F8000000000000E0000000000000000000000;
char5 [5] = 168'h00000FC000000000000F8000000000000100000000;
char5 [6] = 168'h00000FE0000000000007C0000000000001E0000000;
char5 [7] = 168'h000007E0000000000003C0000000000000F0000000;
char5 [8] = 168'h000007E0000000000001C0000000000000F0000000;
char5 [9] = 168'h000007C000000000000000000000000000F0000000;
char5 [10] = 168'h000007C000000000000000780000000000E0000000;
char5 [11] = 168'h000007C000000000200007FE0000000000E0000000;
char5 [12] = 168'h000007C0780000003003FFFF000000C000E0000000;
char5 [13] = 168'h000003C3FC00000073FFC00F800000F000E0180000;
char5 [14] = 168'h000003FFFC0000007F80001FC00000F000E01E0000;
char5 [15] = 168'h000003FFF8000000F000001FE000007000E03F0000;
char5 [16] = 168'h000003FF80000001E000003E0000007000E03F0000;
char5 [17] = 168'h000003C000000001E00000300000007000E0FC0000;
char5 [18] = 168'h000003C000000001C0E078400000007000E1F00000;
char5 [19] = 168'h000003C00000000180F03E000000007000E3C00000;
char5 [20] = 168'h000003C00000000180F01F800000007020CF000000;
char5 [21] = 168'h000003C00000000001E00FC000000061F0FC000000;
char5 [22] = 168'h000003C00000000001C007C000000067E0F0000000;
char5 [23] = 168'h000003C000000000038003C00000007FC0C0000000;
char5 [24] = 168'h000003C000000000070001C00000006C00C0000000;
char5 [25] = 168'h000003C0FC0000000E0000400000006000C0000000;
char5 [26] = 168'h000003CFFF0000000C0000000000006000C0000000;
char5 [27] = 168'h000003FFFF800000180000000000006000C0000000;
char5 [28] = 168'h00FC7FFFFF80000020003F000000006000C0004000;
char5 [29] = 168'h007FFFC07F8000000007FF000000006000C0004000;
char5 [30] = 168'h007FE0007F00000000FFF8000000006000C0004000;
char5 [31] = 168'h003E00007E000000007F00000000006020C0004000;
char5 [32] = 168'h003E00007E0000000003800000000060C0C0006000;
char5 [33] = 168'h001F00007C00000000038000000000E380C0006000;
char5 [34] = 168'h001F00007C00000000038000000000EF00E000E000;
char5 [35] = 168'h001F00007800000000038000000000FE00E001F000;
char5 [36] = 168'h001F00007800000000038000000001FC007003F000;
char5 [37] = 168'h000F00007800000000038000000003F0007FFFF000;
char5 [38] = 168'h000F0003F800000000030000000003E0003FFFE000;
char5 [39] = 168'h000F01FFFC00000000031FFF000001C0001FFF8000;
char5 [40] = 168'h000FFFFFFC000000007FFFFF800001800001FC0000;
char5 [41] = 168'h000FFFFC00000001FFFFF0FF800000000000000000;
char5 [42] = 168'h0007F80000000000FFC00000000000000000000000;
char5 [43] = 168'h000700000000000000000000000000000000000000;
char5 [44] = 168'h000700000000000000000000000000000000000000;
char5 [45] = 168'h000000000000000000000000000000000000000000;
char5 [46] = 168'h000000000000000000000000000000000000000000;
char5 [47] = 168'h000000000000000000000000000000000000000000;
char5 [48] = 168'h000000000000000000000000000000000000000000;
char5 [49] = 168'h000000000000000000000000000000000000000000;
char5 [50] = 168'h000000000000000000000000000000000000000000;
char5 [51] = 168'h000000000000000000000000000000000000000000;
char5 [52] = 168'h000000000000000000000000000000000000000000;
char5 [53] = 168'h000000000000000000000000000000000000000000;
char5 [54] = 168'h000000000000000000000000000000000000000000;
char5 [55] = 168'h000000000000000000000000000000000000000000;//占空比
    
    // 初始化数字ROM
 // 数字0
    digit_rom[0][0] = 16'b0000001111000000;
    digit_rom[0][1] = 16'b0000111111110000;
    digit_rom[0][2] = 16'b0001111001111000;
    digit_rom[0][3] = 16'b0011100000111100;
    digit_rom[0][4] = 16'b0111000000011100;
    digit_rom[0][5] = 16'b0111000000011100;
    digit_rom[0][6] = 16'b1110000000001110;
    digit_rom[0][7] = 16'b1110000000001110;
    digit_rom[0][8] = 16'b1110000000001110;
    digit_rom[0][9] = 16'b1110000000001110;
    digit_rom[0][10] = 16'b1110000000001110;
    digit_rom[0][11] = 16'b1110000000001110;
    digit_rom[0][12] = 16'b1110000000001110;
    digit_rom[0][13] = 16'b1110000000001110;
    digit_rom[0][14] = 16'b1110000000001110;
    digit_rom[0][15] = 16'b1110000000001110;
    digit_rom[0][16] = 16'b1110000000001110;
    digit_rom[0][17] = 16'b1110000000001110;
    digit_rom[0][18] = 16'b1110000000001110;
    digit_rom[0][19] = 16'b1110000000001110;
    digit_rom[0][20] = 16'b1110000000001110;
    digit_rom[0][21] = 16'b1110000000001110;
    digit_rom[0][22] = 16'b1110000000001110;
    digit_rom[0][23] = 16'b1110000000001110;
    digit_rom[0][24] = 16'b0111000000011100;
    digit_rom[0][25] = 16'b0111000000011100;
    digit_rom[0][26] = 16'b0011100000111100;
    digit_rom[0][27] = 16'b0001111001111000;
    digit_rom[0][28] = 16'b0000111111110000;
    digit_rom[0][29] = 16'b0000001111000000;
    digit_rom[0][30] = 16'b0000000000000000;
    digit_rom[0][31] = 16'b0000000000000000;

    // 数字1
    digit_rom[1][0] = 16'b0000000110000000;
    digit_rom[1][1] = 16'b0000011110000000;
    digit_rom[1][2] = 16'b0001111110000000;
    digit_rom[1][3] = 16'b0011111110000000;
    digit_rom[1][4] = 16'b0011101110000000;
    digit_rom[1][5] = 16'b0010001110000000;
    digit_rom[1][6] = 16'b0000001110000000;
    digit_rom[1][7] = 16'b0000001110000000;
    digit_rom[1][8] = 16'b0000001110000000;
    digit_rom[1][9] = 16'b0000001110000000;
    digit_rom[1][10] = 16'b0000001110000000;
    digit_rom[1][11] = 16'b0000001110000000;
    digit_rom[1][12] = 16'b0000001110000000;
    digit_rom[1][13] = 16'b0000001110000000;
    digit_rom[1][14] = 16'b0000001110000000;
    digit_rom[1][15] = 16'b0000001110000000;
    digit_rom[1][16] = 16'b0000001110000000;
    digit_rom[1][17] = 16'b0000001110000000;
    digit_rom[1][18] = 16'b0000001110000000;
    digit_rom[1][19] = 16'b0000001110000000;
    digit_rom[1][20] = 16'b0000001110000000;
    digit_rom[1][21] = 16'b0000001110000000;
    digit_rom[1][22] = 16'b0000001110000000;
    digit_rom[1][23] = 16'b0000001110000000;
    digit_rom[1][24] = 16'b0000001110000000;
    digit_rom[1][25] = 16'b0000001110000000;
    digit_rom[1][26] = 16'b0011111111111100;
    digit_rom[1][27] = 16'b0011111111111100;
    digit_rom[1][28] = 16'b0011111111111100;
    digit_rom[1][29] = 16'b0011111111111100;
    digit_rom[1][30] = 16'b0000000000000000;
    digit_rom[1][31] = 16'b0000000000000000;

    // 数字2
    digit_rom[2][0] = 16'b0000011111100000;
    digit_rom[2][1] = 16'b0001111111111000;
    digit_rom[2][2] = 16'b0011110001111100;
    digit_rom[2][3] = 16'b0111000000011100;
    digit_rom[2][4] = 16'b0110000000001110;
    digit_rom[2][5] = 16'b0000000000001110;
    digit_rom[2][6] = 16'b0000000000001110;
    digit_rom[2][7] = 16'b0000000000001110;
    digit_rom[2][8] = 16'b0000000000011100;
    digit_rom[2][9] = 16'b0000000000111000;
    digit_rom[2][10] = 16'b0000000001110000;
    digit_rom[2][11] = 16'b0000000011100000;
    digit_rom[2][12] = 16'b0000000111000000;
    digit_rom[2][13] = 16'b0000001110000000;
    digit_rom[2][14] = 16'b0000011100000000;
    digit_rom[2][15] = 16'b0000111000000000;
    digit_rom[2][16] = 16'b0001110000000000;
    digit_rom[2][17] = 16'b0011100000000000;
    digit_rom[2][18] = 16'b0111000000000000;
    digit_rom[2][19] = 16'b1110000000000000;
    digit_rom[2][20] = 16'b1110000000000000;
    digit_rom[2][21] = 16'b1110000000000000;
    digit_rom[2][22] = 16'b1110000000000000;
    digit_rom[2][23] = 16'b1111111111111110;
    digit_rom[2][24] = 16'b1111111111111110;
    digit_rom[2][25] = 16'b1111111111111110;
    digit_rom[2][26] = 16'b1111111111111110;
    digit_rom[2][27] = 16'b1111111111111110;
    digit_rom[2][28] = 16'b0000000000000000;
    digit_rom[2][29] = 16'b0000000000000000;
    digit_rom[2][30] = 16'b0000000000000000;
    digit_rom[2][31] = 16'b0000000000000000;

    // 数字3
    digit_rom[3][0] = 16'b0000011111100000;
    digit_rom[3][1] = 16'b0001111111111000;
    digit_rom[3][2] = 16'b0011110001111100;
    digit_rom[3][3] = 16'b0111000000011100;
    digit_rom[3][4] = 16'b0110000000001110;
    digit_rom[3][5] = 16'b0000000000001110;
    digit_rom[3][6] = 16'b0000000000001110;
    digit_rom[3][7] = 16'b0000000000011100;
    digit_rom[3][8] = 16'b0000000000111000;
    digit_rom[3][9] = 16'b0000000111110000;
    digit_rom[3][10] = 16'b0000000111110000;
    digit_rom[3][11] = 16'b0000000000111000;
    digit_rom[3][12] = 16'b0000000000011100;
    digit_rom[3][13] = 16'b0000000000001110;
    digit_rom[3][14] = 16'b0000000000001110;
    digit_rom[3][15] = 16'b0000000000001110;
    digit_rom[3][16] = 16'b0000000000001110;
    digit_rom[3][17] = 16'b0000000000001110;
    digit_rom[3][18] = 16'b0110000000001110;
    digit_rom[3][19] = 16'b0111000000011100;
    digit_rom[3][20] = 16'b0011110001111100;
    digit_rom[3][21] = 16'b0001111111111000;
    digit_rom[3][22] = 16'b0000011111100000;
    digit_rom[3][23] = 16'b0000000000000000;
    digit_rom[3][24] = 16'b0000000000000000;
    digit_rom[3][25] = 16'b0000000000000000;
    digit_rom[3][26] = 16'b0000000000000000;
    digit_rom[3][27] = 16'b0000000000000000;
    digit_rom[3][28] = 16'b0000000000000000;
    digit_rom[3][29] = 16'b0000000000000000;
    digit_rom[3][30] = 16'b0000000000000000;
    digit_rom[3][31] = 16'b0000000000000000;

    // 数字4
    digit_rom[4][0] = 16'b0000000000111000;
    digit_rom[4][1] = 16'b0000000001111000;
    digit_rom[4][2] = 16'b0000000011111000;
    digit_rom[4][3] = 16'b0000000111111000;
    digit_rom[4][4] = 16'b0000001110111000;
    digit_rom[4][5] = 16'b0000011100111000;
    digit_rom[4][6] = 16'b0000111000111000;
    digit_rom[4][7] = 16'b0001110000111000;
    digit_rom[4][8] = 16'b0011100000111000;
    digit_rom[4][9] = 16'b0111000000111000;
    digit_rom[4][10] = 16'b1110000000111000;
    digit_rom[4][11] = 16'b1110000000111000;
    digit_rom[4][12] = 16'b1111111111111110;
    digit_rom[4][13] = 16'b1111111111111110;
    digit_rom[4][14] = 16'b1111111111111110;
    digit_rom[4][15] = 16'b1111111111111110;
    digit_rom[4][16] = 16'b0000000000111000;
    digit_rom[4][17] = 16'b0000000000111000;
    digit_rom[4][18] = 16'b0000000000111000;
    digit_rom[4][19] = 16'b0000000000111000;
    digit_rom[4][20] = 16'b0000000000111000;
    digit_rom[4][21] = 16'b0000000000111000;
    digit_rom[4][22] = 16'b0000000000111000;
    digit_rom[4][23] = 16'b0000000000111000;
    digit_rom[4][24] = 16'b0000000000111000;
    digit_rom[4][25] = 16'b0000000000111000;
    digit_rom[4][26] = 16'b0000000000000000;
    digit_rom[4][27] = 16'b0000000000000000;
    digit_rom[4][28] = 16'b0000000000000000;
    digit_rom[4][29] = 16'b0000000000000000;
    digit_rom[4][30] = 16'b0000000000000000;
    digit_rom[4][31] = 16'b0000000000000000;

    // 数字5
    digit_rom[5][0] = 16'b0111111111111100;
    digit_rom[5][1] = 16'b0111111111111100;
    digit_rom[5][2] = 16'b0111111111111100;
    digit_rom[5][3] = 16'b0111000000000000;
    digit_rom[5][4] = 16'b0111000000000000;
    digit_rom[5][5] = 16'b0111000000000000;
    digit_rom[5][6] = 16'b0111000000000000;
    digit_rom[5][7] = 16'b0111000000000000;
    digit_rom[5][8] = 16'b0111011111100000;
    digit_rom[5][9] = 16'b0111111111111000;
    digit_rom[5][10] = 16'b0111110011111100;
    digit_rom[5][11] = 16'b0111000000111110;
    digit_rom[5][12] = 16'b0000000000011110;
    digit_rom[5][13] = 16'b0000000000001110;
    digit_rom[5][14] = 16'b0000000000001110;
    digit_rom[5][15] = 16'b0000000000001110;
    digit_rom[5][16] = 16'b0000000000001110;
    digit_rom[5][17] = 16'b0000000000001110;
    digit_rom[5][18] = 16'b0110000000001110;
    digit_rom[5][19] = 16'b0111000000011100;
    digit_rom[5][20] = 16'b0011110001111100;
    digit_rom[5][21] = 16'b0001111111111000;
    digit_rom[5][22] = 16'b0000011111100000;
    digit_rom[5][23] = 16'b0000000000000000;
    digit_rom[5][24] = 16'b0000000000000000;
    digit_rom[5][25] = 16'b0000000000000000;
    digit_rom[5][26] = 16'b0000000000000000;
    digit_rom[5][27] = 16'b0000000000000000;
    digit_rom[5][28] = 16'b0000000000000000;
    digit_rom[5][29] = 16'b0000000000000000;
    digit_rom[5][30] = 16'b0000000000000000;
    digit_rom[5][31] = 16'b0000000000000000;

    // 数字6
    digit_rom[6][0] = 16'b0000001111100000;
    digit_rom[6][1] = 16'b0000111111111000;
    digit_rom[6][2] = 16'b0001111001111100;
    digit_rom[6][3] = 16'b0011100000011100;
    digit_rom[6][4] = 16'b0111000000001110;
    digit_rom[6][5] = 16'b0110000000000000;
    digit_rom[6][6] = 16'b1110000000000000;
    digit_rom[6][7] = 16'b1110000000000000;
    digit_rom[6][8] = 16'b1110011111100000;
    digit_rom[6][9] = 16'b1110111111111000;
    digit_rom[6][10] = 16'b1111110001111100;
    digit_rom[6][11] = 16'b1111100000011110;
    digit_rom[6][12] = 16'b1111000000001110;
    digit_rom[6][13] = 16'b1110000000001110;
    digit_rom[6][14] = 16'b1110000000001110;
    digit_rom[6][15] = 16'b1110000000001110;
    digit_rom[6][16] = 16'b1110000000001110;
    digit_rom[6][17] = 16'b1110000000001110;
    digit_rom[6][18] = 16'b0111000000001110;
    digit_rom[6][19] = 16'b0111000000011100;
    digit_rom[6][20] = 16'b0011110001111100;
    digit_rom[6][21] = 16'b0001111111111000;
    digit_rom[6][22] = 16'b0000011111100000;
    digit_rom[6][23] = 16'b0000000000000000;
    digit_rom[6][24] = 16'b0000000000000000;
    digit_rom[6][25] = 16'b0000000000000000;
    digit_rom[6][26] = 16'b0000000000000000;
    digit_rom[6][27] = 16'b0000000000000000;
    digit_rom[6][28] = 16'b0000000000000000;
    digit_rom[6][29] = 16'b0000000000000000;
    digit_rom[6][30] = 16'b0000000000000000;
    digit_rom[6][31] = 16'b0000000000000000;

    // 数字7
    digit_rom[7][0] = 16'b1111111111111110;
    digit_rom[7][1] = 16'b1111111111111110;
    digit_rom[7][2] = 16'b1111111111111110;
    digit_rom[7][3] = 16'b0000000000001110;
    digit_rom[7][4] = 16'b0000000000011100;
    digit_rom[7][5] = 16'b0000000000111000;
    digit_rom[7][6] = 16'b0000000001110000;
    digit_rom[7][7] = 16'b0000000011100000;
    digit_rom[7][8] = 16'b0000000111000000;
    digit_rom[7][9] = 16'b0000001110000000;
    digit_rom[7][10] = 16'b0000011100000000;
    digit_rom[7][11] = 16'b0000111000000000;
    digit_rom[7][12] = 16'b0001110000000000;
    digit_rom[7][13] = 16'b0011100000000000;
    digit_rom[7][14] = 16'b0111000000000000;
    digit_rom[7][15] = 16'b0111000000000000;
    digit_rom[7][16] = 16'b1110000000000000;
    digit_rom[7][17] = 16'b1110000000000000;
    digit_rom[7][18] = 16'b1110000000000000;
    digit_rom[7][19] = 16'b1110000000000000;
    digit_rom[7][20] = 16'b1110000000000000;
    digit_rom[7][21] = 16'b1110000000000000;
    digit_rom[7][22] = 16'b1110000000000000;
    digit_rom[7][23] = 16'b1110000000000000;
    digit_rom[7][24] = 16'b1110000000000000;
    digit_rom[7][25] = 16'b1110000000000000;
    digit_rom[7][26] = 16'b0000000000000000;
    digit_rom[7][27] = 16'b0000000000000000;
    digit_rom[7][28] = 16'b0000000000000000;
    digit_rom[7][29] = 16'b0000000000000000;
    digit_rom[7][30] = 16'b0000000000000000;
    digit_rom[7][31] = 16'b0000000000000000;

    // 数字8
    digit_rom[8][0] = 16'b0000011111100000;
    digit_rom[8][1] = 16'b0001111111111000;
    digit_rom[8][2] = 16'b0011110001111100;
    digit_rom[8][3] = 16'b0111000000011100;
    digit_rom[8][4] = 16'b0111000000011100;
    digit_rom[8][5] = 16'b0111000000011100;
    digit_rom[8][6] = 16'b0111000000011100;
    digit_rom[8][7] = 16'b0011100000111000;
    digit_rom[8][8] = 16'b0001111111110000;
    digit_rom[8][9] = 16'b0000111111100000;
    digit_rom[8][10] = 16'b0001111111110000;
    digit_rom[8][11] = 16'b0011100000111000;
    digit_rom[8][12] = 16'b0111000000011100;
    digit_rom[8][13] = 16'b1110000000001110;
    digit_rom[8][14] = 16'b1110000000001110;
    digit_rom[8][15] = 16'b1110000000001110;
    digit_rom[8][16] = 16'b1110000000001110;
    digit_rom[8][17] = 16'b1110000000001110;
    digit_rom[8][18] = 16'b1110000000001110;
    digit_rom[8][19] = 16'b0111000000011100;
    digit_rom[8][20] = 16'b0111100000111100;
    digit_rom[8][21] = 16'b0011111011111000;
    digit_rom[8][22] = 16'b0001111111110000;
    digit_rom[8][23] = 16'b0000011111000000;
    digit_rom[8][24] = 16'b0000000000000000;
    digit_rom[8][25] = 16'b0000000000000000;
    digit_rom[8][26] = 16'b0000000000000000;
    digit_rom[8][27] = 16'b0000000000000000;
    digit_rom[8][28] = 16'b0000000000000000;
    digit_rom[8][29] = 16'b0000000000000000;
    digit_rom[8][30] = 16'b0000000000000000;
    digit_rom[8][31] = 16'b0000000000000000;

    // 数字9
    digit_rom[9][0] = 16'b0000011111100000;
    digit_rom[9][1] = 16'b0001111111111000;
    digit_rom[9][2] = 16'b0011110001111100;
    digit_rom[9][3] = 16'b0111000000011100;
    digit_rom[9][4] = 16'b1110000000001110;
    digit_rom[9][5] = 16'b1110000000001110;
    digit_rom[9][6] = 16'b1110000000001110;
    digit_rom[9][7] = 16'b1110000000001110;
    digit_rom[9][8] = 16'b1110000000001110;
    digit_rom[9][9] = 16'b1110000000001110;
    digit_rom[9][10] = 16'b1111000000011110;
    digit_rom[9][11] = 16'b0111100000111110;
    digit_rom[9][12] = 16'b0011111011111110;
    digit_rom[9][13] = 16'b0001111111001110;
    digit_rom[9][14] = 16'b0000011110001110;
    digit_rom[9][15] = 16'b0000000000001110;
    digit_rom[9][16] = 16'b0000000000001110;
    digit_rom[9][17] = 16'b0000000000011100;
    digit_rom[9][18] = 16'b0110000000011100;
    digit_rom[9][19] = 16'b0111000000111000;
    digit_rom[9][20] = 16'b0011110011111000;
    digit_rom[9][21] = 16'b0001111111110000;
    digit_rom[9][22] = 16'b0000011111000000;
    digit_rom[9][23] = 16'b0000000000000000;
    digit_rom[9][24] = 16'b0000000000000000;
    digit_rom[9][25] = 16'b0000000000000000;
    digit_rom[9][26] = 16'b0000000000000000;
    digit_rom[9][27] = 16'b0000000000000000;
    digit_rom[9][28] = 16'b0000000000000000;
    digit_rom[9][29] = 16'b0000000000000000;
    digit_rom[9][30] = 16'b0000000000000000;
    digit_rom[9][31] = 16'b0000000000000000;

    // 负号 (10)
    digit_rom[10][0] = 16'b0000000000000000;
    digit_rom[10][1] = 16'b0000000000000000;
    digit_rom[10][2] = 16'b0000000000000000;
    digit_rom[10][3] = 16'b0000000000000000;
    digit_rom[10][4] = 16'b0000000000000000;
    digit_rom[10][5] = 16'b0000000000000000;
    digit_rom[10][6] = 16'b0000000000000000;
    digit_rom[10][7] = 16'b0000000000000000;
    digit_rom[10][8] = 16'b0000000000000000;
    digit_rom[10][9] = 16'b0000000000000000;
    digit_rom[10][10] = 16'b0000000000000000;
    digit_rom[10][11] = 16'b1111111111111111;
    digit_rom[10][12] = 16'b1111111111111111;
    digit_rom[10][13] = 16'b1111111111111111;
    digit_rom[10][14] = 16'b1111111111111111;
    digit_rom[10][15] = 16'b0000000000000000;
    digit_rom[10][16] = 16'b0000000000000000;
    digit_rom[10][17] = 16'b0000000000000000;
    digit_rom[10][18] = 16'b0000000000000000;
    digit_rom[10][19] = 16'b0000000000000000;
    digit_rom[10][20] = 16'b0000000000000000;
    digit_rom[10][21] = 16'b0000000000000000;
    digit_rom[10][22] = 16'b0000000000000000;
    digit_rom[10][23] = 16'b0000000000000000;
    digit_rom[10][24] = 16'b0000000000000000;
    digit_rom[10][25] = 16'b0000000000000000;
    digit_rom[10][26] = 16'b0000000000000000;
    digit_rom[10][27] = 16'b0000000000000000;
    digit_rom[10][28] = 16'b0000000000000000;
    digit_rom[10][29] = 16'b0000000000000000;
    digit_rom[10][30] = 16'b0000000000000000;
    digit_rom[10][31] = 16'b0000000000000000;

    // 小数点 (11)
    digit_rom[11][0] = 16'b0000000000000000;
    digit_rom[11][1] = 16'b0000000000000000;
    digit_rom[11][2] = 16'b0000000000000000;
    digit_rom[11][3] = 16'b0000000000000000;
    digit_rom[11][4] = 16'b0000000000000000;
    digit_rom[11][5] = 16'b0000000000000000;
    digit_rom[11][6] = 16'b0000000000000000;
    digit_rom[11][7] = 16'b0000000000000000;
    digit_rom[11][8] = 16'b0000000000000000;
    digit_rom[11][9] = 16'b0000000000000000;
    digit_rom[11][10] = 16'b0000000000000000;
    digit_rom[11][11] = 16'b0000000000000000;
    digit_rom[11][12] = 16'b0000000000000000;
    digit_rom[11][13] = 16'b0000000000000000;
    digit_rom[11][14] = 16'b0000000000000000;
    digit_rom[11][15] = 16'b0000000000000000;
    digit_rom[11][16] = 16'b0000000000000000;
    digit_rom[11][17] = 16'b0000000000000000;
    digit_rom[11][18] = 16'b0000000000000000;
    digit_rom[11][19] = 16'b0000000000000000;
    digit_rom[11][20] = 16'b0000000000000000;
    digit_rom[11][21] = 16'b0000000000000000;
    digit_rom[11][22] = 16'b0000001111000000;
    digit_rom[11][23] = 16'b0000001111000000;
    digit_rom[11][24] = 16'b0000001111000000;
    digit_rom[11][25] = 16'b0000001111000000;
    digit_rom[11][26] = 16'b0000000000000000;
    digit_rom[11][27] = 16'b0000000000000000;
    digit_rom[11][28] = 16'b0000000000000000;
    digit_rom[11][29] = 16'b0000000000000000;
    digit_rom[11][30] = 16'b0000000000000000;
    digit_rom[11][31] = 16'b0000000000000000;

    // 字母V (12)
    digit_rom[12][0] = 16'b1100000000000011;
    digit_rom[12][1] = 16'b1100000000000011;
    digit_rom[12][2] = 16'b1110000000000111;
    digit_rom[12][3] = 16'b0110000000000110;
    digit_rom[12][4] = 16'b0111000000001110;
    digit_rom[12][5] = 16'b0011000000001100;
    digit_rom[12][6] = 16'b0011100000011100;
    digit_rom[12][7] = 16'b0001100000011000;
    digit_rom[12][8] = 16'b0001110000111000;
    digit_rom[12][9] = 16'b0000110000110000;
    digit_rom[12][10] = 16'b0000111001110000;
    digit_rom[12][11] = 16'b0000011001100000;
    digit_rom[12][12] = 16'b0000011111100000;
    digit_rom[12][13] = 16'b0000001111000000;
    digit_rom[12][14] = 16'b0000001111000000;
    digit_rom[12][15] = 16'b0000000110000000;
    digit_rom[12][16] = 16'b0000000110000000;
    digit_rom[12][17] = 16'b0000000000000000;
    digit_rom[12][18] = 16'b0000000000000000;
    digit_rom[12][19] = 16'b0000000000000000;
    digit_rom[12][20] = 16'b0000000000000000;
    digit_rom[12][21] = 16'b0000000000000000;
    digit_rom[12][22] = 16'b0000000000000000;
    digit_rom[12][23] = 16'b0000000000000000;
    digit_rom[12][24] = 16'b0000000000000000;
    digit_rom[12][25] = 16'b0000000000000000;
    digit_rom[12][26] = 16'b0000000000000000;
    digit_rom[12][27] = 16'b0000000000000000;
    digit_rom[12][28] = 16'b0000000000000000;
    digit_rom[12][29] = 16'b0000000000000000;
    digit_rom[12][30] = 16'b0000000000000000;
    digit_rom[12][31] = 16'b0000000000000000;
    
    /*
     digit_rom[13][0] = 16'b0000000000000000;
    digit_rom[13][1] = 16'b0000000000000000;
    digit_rom[13][2] = 16'b0000000000000000;
    digit_rom[13][3] = 16'b0000000000000000;
    digit_rom[13][4] = 16'b0000000000000000;
    digit_rom[13][5] = 16'b0000000000000000;
    digit_rom[13][6] = 16'b0000000000000000;
    digit_rom[13][7] = 16'b0000000000000000;
    digit_rom[13][8] = 16'b0000000000000000;
    digit_rom[13][9] = 16'b0000000000000000;
    digit_rom[13][10] = 16'b0000000000000000;
    digit_rom[13][11] = 16'b0000000000000000;
    digit_rom[13][12] = 16'b0000000000000000;
    digit_rom[13][13] = 16'b0000000000000000;
    digit_rom[13][14] = 16'b0000000000000000;
    digit_rom[13][15] = 16'b0000000000000000;
    digit_rom[13][16] = 16'b0000000000000000;
    digit_rom[13][17] = 16'b0000000000000000;
    digit_rom[13][18] = 16'b0000000000000000;
    digit_rom[13][19] = 16'b0000000000000000;
    digit_rom[13][20] = 16'b0000000000000000;
    digit_rom[13][21] = 16'b0000000000000000;
    digit_rom[13][22] = 16'b0000000000000000;
    digit_rom[13][23] = 16'b0000000000000000;
    digit_rom[13][24] = 16'b0000000000000000;
    digit_rom[13][25] = 16'b0000000000000000;
    digit_rom[13][26] = 16'b0000000000000000;
    digit_rom[13][27] = 16'b0000000000000000;
    digit_rom[13][28] = 16'b0000000000000000;
    digit_rom[13][29] = 16'b0000000000000000;
    digit_rom[13][30] = 16'b0000000000000000;
    digit_rom[13][31] = 16'b0000000000000000;
    */
    // 空白字符 (13)
    digit_rom[13] = '{32{16'b0}};
end


endmodule
