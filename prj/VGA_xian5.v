module VGA_xians5( 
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
    input wire key1,
    // 控制信号
    input wire [1:0] display_mode,     // 显示模式控制
    
    //最大电压输入
    input wire [13:0] max_voltage_data,
    input wire [13:0] min_voltage_data,
    input wire [13:0] vpp_in_data,
    input wire [27:0] zhouqi_data,
    input wire [27:0] duty_cycle,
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
// parameter GRID_SPACING = 24;
parameter V_CENTER = 240;
parameter H_CENTER = 320;
parameter SCREEN_WIDTH = 640;
parameter SCREEN_HEIGHT = 480;

reg [7:0] GRID_SPACING;
reg [3:0] fangda;
reg beishu;
always@(posedge key1 or negedge rst)
if(!rst)begin
 GRID_SPACING <= 12;
 fangda <=4;
 beishu<=0;
end else begin
 GRID_SPACING <= 2*12;
 fangda<=2;
 beishu <=1;
end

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



reg [9:0] CHAR_BASE_X[0:5];
reg [9:0] CHAR_BASE_Y[0:5];
reg [9:0] CHAR_WIDTH [0:5];
reg [9:0] CHAR_HEIGHT [0:5];


// 字符显示信号
wire [9:0] char_x [0:5];
wire [9:0] char_y [0:5];
wire char_display_en [0:5];
//reg [167:0] char_rom [0:5] [0:55];

// 电压显示参数
parameter VOLT_X = 10'd498;             // 电压显示X坐标
parameter VOLT_Y = 10'd316;             // 电压显示Y坐标
parameter VOLT_X1 = 10'd178;            // 电压显示X坐标
parameter VOLT_Y1 = 10'd316;            // 电压显示Y坐标
parameter VPP_X = 10'd178;
parameter VPP_Y = 10'd372;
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

reg [3:0] voltage_int2;                // 整数部分
reg [3:0] voltage_frac2 [0:1];         // 小数部分
// 电压显示相关信号
wire [9:0] volt_display_x [0:5];
wire [9:0] volt_display_y [0:5];
wire [9:0] volt_display_x1 [0:5];
wire [9:0] volt_display_y1 [0:5];
wire [9:0] volt_display_x2 [0:5];
wire [9:0] volt_display_y2 [0:5];
wire volt_display_en [0:5];
wire volt_display_en1 [0:5];
wire volt_display_en2 [0:5];

//周期、频率显示参数
parameter zouqi_x = 10'd178;
parameter zouqi_y = 10'd260;

parameter zouqi1_x = 10'd498;
parameter zouqi1_y = 10'd260;

parameter duty_x = 10'd498;
parameter duty_y = 10'd372;
//周期’频率计算相关参数
reg [3:0] zhouqi_int;
reg [3:0] zhouqi_int1;
reg [3:0] zhouqi_int2;
reg [3:0] zhouqi_int3;
reg [3:0] zhouqi_int4;
reg [3:0] zhouqi_int5;

reg [3:0] duty_int;
reg [3:0] duty_int1;
//周期、频率显示相关信号
wire [9:0] volt_display_x3 [0:5];
wire [9:0] volt_display_y3 [0:5];
wire volt_display_en3 [0:5];

wire [9:0] volt_display_x4 [0:5];
wire [9:0] volt_display_y4 [0:5];
wire volt_display_en4 [0:5];

wire [9:0] volt_display_x5 [0:5];
wire [9:0] volt_display_y5 [0:5];
wire volt_display_en5 [0:5];

// 数字字符ROM
//reg [15:0] digit_rom [0:13] [0:31];    // 10个数字+符号+小数点+V，每个32行×16列

/* ROM查表正弦波数据 */
wire [15:0]Vga_data_o;
reg [5:0]volt_x_o;
reg [8:0] Rom_VGA_Addr;		// ROM地址
ROM_VGA u_Rom_VGA(
	.clka		( clk	),
	.addra	    ( Rom_VGA_Addr),
	.doa		( Vga_data_o)
);

wire [167:0]Word_data_o;
reg [8:0] Rom_Word_Addr;		// ROM地址
ROM_Word u_Rom_Word(
    .clka       (clk),
    .addra      (Rom_Word_Addr),
    .doa        (Word_data_o)
);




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
        
         assign volt_display_en2[i] = ((x_pos >= (VPP_X + i * (DIGIT_WIDTH + CHAR_SPACING))) && 
                                    (x_pos < (VPP_X + (i + 1) * (DIGIT_WIDTH + CHAR_SPACING) - CHAR_SPACING)) &&
                                    (y_pos >= VPP_Y) && 
                                    (y_pos < (VPP_Y + DIGIT_HEIGHT)));
        
        assign volt_display_x2[i] = volt_display_en2[i] ? (x_pos - VPP_X - i * (DIGIT_WIDTH + CHAR_SPACING)) : 10'h3ff;
        assign volt_display_y2[i] = volt_display_en2[i] ? (y_pos - VPP_Y) : 10'h3ff;
        
        assign volt_display_en3[i] = ((x_pos >= (zouqi_x + i * (DIGIT_WIDTH + CHAR_SPACING))) && 
                                    (x_pos < (zouqi_x + (i + 1) * (DIGIT_WIDTH + CHAR_SPACING) - CHAR_SPACING)) &&
                                    (y_pos >= zouqi_y) && 
                                    (y_pos < (zouqi_y + DIGIT_HEIGHT)));
        
        assign volt_display_x3[i] = volt_display_en3[i] ? (x_pos - zouqi_x - i * (DIGIT_WIDTH + CHAR_SPACING)) : 10'h3ff;
        assign volt_display_y3[i] = volt_display_en3[i] ? (y_pos - zouqi_y) : 10'h3ff;
    
        assign volt_display_en4[i] = ((x_pos >= (zouqi1_x + i * (DIGIT_WIDTH + CHAR_SPACING))) && 
                                    (x_pos < (zouqi1_x + (i + 1) * (DIGIT_WIDTH + CHAR_SPACING) - CHAR_SPACING)) &&
                                    (y_pos >= zouqi1_y) && 
                                    (y_pos < (zouqi1_y + DIGIT_HEIGHT)));
        
        assign volt_display_x4[i] = volt_display_en4[i] ? (x_pos - zouqi1_x - i * (DIGIT_WIDTH + CHAR_SPACING)) : 10'h3ff;
        assign volt_display_y4[i] = volt_display_en4[i] ? (y_pos - zouqi1_y) : 10'h3ff;
        
        
        assign volt_display_en5[i] = ((x_pos >= (duty_x + i * (DIGIT_WIDTH + CHAR_SPACING))) && 
                                    (x_pos < (duty_x + (i + 1) * (DIGIT_WIDTH + CHAR_SPACING) - CHAR_SPACING)) &&
                                    (y_pos >= duty_y) && 
                                    (y_pos < (duty_y + DIGIT_HEIGHT)));
        
        assign volt_display_x5[i] = volt_display_en5[i] ? (x_pos - duty_x - i * (DIGIT_WIDTH + CHAR_SPACING)) : 10'h3ff;
        assign volt_display_y5[i] = volt_display_en5[i] ? (y_pos - duty_y) : 10'h3ff;
        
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
      CHAR_BASE_X[0] = 10'd10;
CHAR_BASE_X[1] <= 10'd330;
CHAR_BASE_X [2] <= 10'd10;
CHAR_BASE_X [3] <= 10'd330;
CHAR_BASE_X [4] <= 10'd10;
CHAR_BASE_X [5] <= 10'd330;

CHAR_BASE_Y[0] <=10'd248;
CHAR_BASE_Y[1] <=10'd248;
CHAR_BASE_Y[2] <=10'd304;
CHAR_BASE_Y[3] <=10'd304;
CHAR_BASE_Y[4] <=10'd360;
CHAR_BASE_Y[5] <=10'd360;

CHAR_WIDTH [0] <=10'd168;
CHAR_WIDTH [1] <=10'd168;
CHAR_WIDTH [2] <=10'd168;
CHAR_WIDTH [3] <=10'd168;
CHAR_WIDTH [4] <=10'd168;
CHAR_WIDTH [5] <=10'd168;

CHAR_HEIGHT [0]<=10'd56;
CHAR_HEIGHT [1]<=10'd56;
CHAR_HEIGHT [2]<=10'd56;
CHAR_HEIGHT [3]<=10'd56;
CHAR_HEIGHT [4]<=10'd56;
CHAR_HEIGHT [5]<=10'd56;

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
        voltage_frac[0] <= 0;
        voltage_frac[1] <= 0;
        voltage_sign <= 0;
        voltage_int1 <= 0;
        voltage_frac1[0] <= 0;
        voltage_frac1[1] <= 0;
        voltage_sign1 <= 0;
        voltage_int2 <= 0;
        voltage_frac2[0] <= 0;
        voltage_frac2[1] <= 0;
        zhouqi_int <=0;
        zhouqi_int1 <=0;
        zhouqi_int2 <=0;
        zhouqi_int3 <=0;
        duty_int <=0;
        duty_int1<=0;
        
    end else begin
        // 符号位计算
        voltage_sign <= (max_voltage_data >= 14'd8192) ? 4'd13 : 4'd10;
        voltage_sign1 <= (min_voltage_data >= 14'd8192) ? 4'd13 : 4'd10;
        
        
        // 整数部分计算
        voltage_int <= calc_voltage_int(max_voltage_data);
        voltage_int1 <= calc_voltage_int(min_voltage_data);
        voltage_int2<= VPP_int (vpp_in_data);
        
        zhouqi_int <=zhouqi_voltage_int(zhouqi_data);
        zhouqi_int1 <=zhouqi_voltage_int1(zhouqi_data);
        zhouqi_int2 <=zhouqi_voltage_int2(zhouqi_data);
        zhouqi_int3 <=zhouqi_voltage_int3(zhouqi_data);
        
        duty_int <= duty_voltage_int(duty_cycle);
         duty_int1 <= duty_voltage_int1(duty_cycle);
        // 小数部分计算
        voltage_frac[0] <= calc_voltage_frac(max_voltage_data, voltage_int);
        voltage_frac1[0] <= calc_voltage_frac(min_voltage_data, voltage_int1);
         voltage_frac2[0] <= VPP_frac(vpp_in_data, voltage_int2);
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
                   Rom_Word_Addr<=i*56+char_y[i];
                   if(Word_data_o[168 - char_x[i]])
                         vga_rgb <= GOLDEN;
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
                volt_x_o<=15 - volt_display_x[i];
                Rom_VGA_Addr<=digit_index*13'd32+volt_display_y[i];
                if(Vga_data_o[volt_x_o]==1)
                    vga_rgb<=GOLDEN;
//                if (digit_rom[digit_index][volt_display_y[i]][15 - volt_display_x[i]]) begin
//                    vga_rgb <= GOLDEN;
//                end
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
                volt_x_o<=15 - volt_display_x1[i];
                Rom_VGA_Addr<=digit_index*13'd32+volt_display_y1[i];
                if(Vga_data_o[volt_x_o]==1)
                    vga_rgb<=GOLDEN;
//                if (digit_rom[digit_index][volt_display_y1[i]][15 - volt_display_x1[i]]) begin
//                    vga_rgb <= GOLDEN;
//                end
            end
        end
        
                // 有效电压显示
        for (i = 0; i < 6; i = i + 1) begin
            if (volt_display_en2[i] && volt_display_y2[i] < 32 && volt_display_x2[i] < 16) begin
                case(i)
                    0: digit_index = 14'd13;
                    1: digit_index = voltage_int2;
                    2: digit_index = 4'd11; // 小数点
                    3: digit_index = voltage_frac2[0];
                    4: digit_index = voltage_frac2[1];
                    5: digit_index = 4'd12; // 单位V
                    default: digit_index = 4'd0;
                endcase
                volt_x_o<=15 - volt_display_x2[i];
                Rom_VGA_Addr<=digit_index*13'd32+volt_display_y2[i];
                if(Vga_data_o[volt_x_o]==1)
                    vga_rgb<=GOLDEN;
//                if (digit_rom[digit_index][volt_display_y2[i]][15 - volt_display_x2[i]]) begin
//                    vga_rgb <= GOLDEN;
//                end
            end
        end
        
        // 频率显示
        for (i = 0; i < 6; i = i + 1) begin
            if (volt_display_en4[i] && volt_display_y4[i] < 32 && volt_display_x4[i] < 16) begin
                case(i)
                    0: digit_index = 14'd13;
                    1: digit_index = zhouqi_int;
                    2: digit_index = zhouqi_int1; // 小数点
                    3: digit_index = zhouqi_int2;
                    4: digit_index = zhouqi_int3;
                    5: digit_index = 4'd13; // 单位V
                    default: digit_index = 4'd0;
                endcase
                volt_x_o<=15 - volt_display_x4[i];
                Rom_VGA_Addr<=digit_index*13'd32+volt_display_y4[i];
                if(Vga_data_o[volt_x_o]==1)
                    vga_rgb<=GOLDEN;
//                if (digit_rom[digit_index][volt_display_y4[i]][15 - volt_display_x4[i]]) begin
//                    vga_rgb <= GOLDEN;
//                end
            end
        end
        
        
                for (i = 0; i < 6; i = i + 1) begin
            if (volt_display_en5[i] && volt_display_y5[i] < 32 && volt_display_x5[i] < 16) begin
                case(i)
                    0: digit_index = 14'd13;
                    1: digit_index = 14'd13;
                    2: digit_index = 14'd13; // 小数点
                    3: digit_index = duty_int;
                    4: digit_index = duty_int1;
                    5: digit_index = 4'd13; // 单位V
                    default: digit_index = 4'd0;
                endcase
                volt_x_o<=15 - volt_display_x5[i];
                Rom_VGA_Addr<=digit_index*13'd32+volt_display_y5[i];
                if(Vga_data_o[volt_x_o]==1)
                    vga_rgb<=GOLDEN;
//                if (digit_rom[digit_index][volt_display_y4[i]][15 - volt_display_x4[i]]) begin
//                    vga_rgb <= GOLDEN;
//                end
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
        scaled_value = adc_value * (SCREEN_HEIGHT/fangda) / 8192;
        screen_y =  V_CENTER+beishu*120 - scaled_value;
        calc_wave_y = (screen_y >= 240) ? (SCREEN_HEIGHT - 1) : 
                     ((screen_y < 0) ? 0 : screen_y[9:0]);
    end
endfunction
//有效值整数计算
function [13:0] VPP_int;
 input [13:0] voltage_data;
 begin
        if(voltage_data >= 14'd0 && voltage_data <= 14'd1638)
              VPP_int = 0;
        else if(voltage_data >14'd1638 && voltage_data <= 2*14'd1638)
               VPP_int = 1;
        else if(voltage_data > 2*14'd1638 && voltage_data <= 3*14'd1638)
               VPP_int = 2;
         else if(voltage_data >3*14'd1638 && voltage_data <= 4*14'd1638)
               VPP_int = 3;
         else if(voltage_data >4*14'd1638 && voltage_data <= 5*14'd1638)
               VPP_int = 4;
         else if(voltage_data >5*14'd1638 && voltage_data <= 6*14'd1638)
               VPP_int = 5;
          else if(voltage_data >6*14'd1638 && voltage_data <= 7*14'd1638)
               VPP_int = 6;
          else if(voltage_data >7*14'd1638 && voltage_data <= 8*14'd1638)
               VPP_int = 7;
          else if(voltage_data >8*14'd1638 && voltage_data <= 9*14'd1638)
               VPP_int = 8;
           else 
                VPP_int = 9;          
 end
 endfunction
//有效值小数部分计算函数
function [13:0] VPP_frac;
     input [13:0] voltage_data;
     input [3:0] int_part;
     reg [13:0] base_value;
    reg [13:0] offset;
      begin
        // 根据整数部分确定基准值
        case(int_part)
            0: base_value = 14'd0;
            1: base_value = 14'd1638;
            2: base_value = 2*14'd1638;
            3: base_value = 3*14'd1638;
            4: base_value = 4*14'd1638;
            5: base_value = 5*14'd1638;
            6: base_value = 6*14'd1638;
            7: base_value = 7*14'd1638;
            8: base_value = 8*14'd1638;
            9: base_value = 9*14'd1638;
            default: base_value = 14'd0;
        endcase
        
        // 计算相对于基准值的偏移量
        offset = voltage_data - base_value;
        VPP_frac = (offset ) / 164;
        if (VPP_frac > 9) VPP_frac = 9;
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
        calc_voltage_frac = (offset ) / 164;
        if (calc_voltage_frac > 9) calc_voltage_frac = 9;
    end
endfunction


//周期、频率的整数第一位计算
function [3:0] zhouqi_voltage_int; 
input [28:0] zhouqi_data;
begin   
  if(zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)
     zhouqi_voltage_int = 0;
   if(zhouqi_data >=28'd1_000_000 && zhouqi_data < 28'd2_000_000)
     zhouqi_voltage_int =1;
     if(zhouqi_data >= 28'd2_000_000 && zhouqi_data <= 28'd3_000_000)
     zhouqi_voltage_int =2;
     if(zhouqi_data >= 28'd3_000_000 && zhouqi_data <= 28'd4_000_000)
     zhouqi_voltage_int =3;
     if(zhouqi_data >= 28'd4_000_000 && zhouqi_data <= 28'd5_000_000)
     zhouqi_voltage_int =4;
     if(zhouqi_data >= 28'd5_000_000 && zhouqi_data <= 28'd6_000_000)
     zhouqi_voltage_int =5;
end
endfunction

//周期、频率的整数第二位计算
function [3:0] zhouqi_voltage_int1;
input [27:0] zhouqi_data;
begin
/*
  if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd1_000_000 && zhouqi_data < 28'd1_100_000)||(zhouqi_data >= 28'd2_000_000 && zhouqi_data <= 28'd2_100_000)
      ||(zhouqi_data >= 28'd2_000_000 && zhouqi_data <= 28'd2_100_000)||(zhouqi_data >= 28'd2_000_000 && zhouqi_data <= 28'd2_100_000))
     zhouqi_voltage_int = 0;
  if((zhouqi_data >= 28'd1_000_000 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 1;
  if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 2;
  if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 3;
    if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 4;
     if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 5;
      if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 6;
      if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 7;
      if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 8;
       if((zhouqi_data >= 28'd0 && zhouqi_data < 28'd1_000_000)||(zhouqi_data >=28'd10_000_000 && zhouqi_data < 28'd11_000_000)||(zhouqi_data >= 28'd20_000_000 && zhouqi_data <= 28'd21_000_000))
     zhouqi_voltage_int = 9;
     */
    zhouqi_voltage_int1 =zhouqi_data/100_000 %10;

end
endfunction

//周期、频率的整数第三位计算
function [3:0] zhouqi_voltage_int2;
input [27:0] zhouqi_data;
begin
 zhouqi_voltage_int2 =zhouqi_data/10_000%10;
end
endfunction

//周期、频率的整数第四位计算
function [3:0] zhouqi_voltage_int3;
input [27:0] zhouqi_data;
begin
  zhouqi_voltage_int3 =zhouqi_data/1_000%10;
end
endfunction

function [3:0] duty_voltage_int;
input [27:0] duty_data;
begin
  duty_voltage_int =duty_data/100%10;
end
endfunction

function [3:0] duty_voltage_int1;
input [27:0] duty_data;
begin
  duty_voltage_int1 =duty_data/10%10;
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
endmodule
