//顶层逻辑
module TOP
(
    input      sys_clk,
    input      sys_rst_n,

    input 		Otr_A,		// 通道A超出范围
	input 		Otr_B,		// 通道B超出范围
	input	      [13:0] Adc_In,		// 通道输入数据
/********DAC*********/
	input           Uart_Key,
	input 			Key_Fre,	// 频率按键
	input 			Key_Wave,	// 波形类型按键
	input 			Key_Amp,	// 波形类型按键
    input           Key_Trans,
    input           Wifi_Key,   // 读WiFi串口   
    input           Switch1,
    input           Switch2,    // 幅值加减控制
    input           key1,
    output          Uart_Wifi,  //wifi写串口
	output 			Dac_Clk,	// DAC时钟
	output [13:0] 	Dac_Data,	// DAC数据
/********DAC*********/
    
	output	wire 		Adc_Clk_A,	// 通道A时钟
	output	wire 		Adc_Clk_B	,// 通道B时钟
    output wire    hsync  ,
    output wire    vsync  ,
    
    output wire  [11:0] vga_rgb
 );


wire [13:0] CHA_DATA;			// 通道A采集数据
wire [13:0] CHB_DATA;			// 通道B采集数据

//VGA模块用到的信号
wire vga_clk ;
wire locked  ;
wire rst_n    ;
wire trigger_output;

wire [9:0]  pix_x;
wire [9:0]  pix_y;
wire [11:0] pix_data ;

/********DAC**********/
wire Clk_60M;
wire Clk_180M;
wire [1:0] voice_ctrl;
wire [13:0] Dac_Data_Wire;
wire [13:0] Dac_Data_Scale;
wire  [3:0]  scale_i;
wire [63:0] Fre_Control;	// 频率控制字
wire [11:0] Rom_Addr;		// ROM地址
wire [13:0] Wave_Sine;		// 正弦波
wire [13:0] wave_Triangular;// 三角波
wire [13:0] wave_Square;	// 方波

assign wave_Triangular = Rom_Addr[11] ? {11'd2047-Rom_Addr[10:0],3'b000} : {Rom_Addr[10:0],3'b000};
assign wave_Square = Rom_Addr[11] ? 14'b11_1111_1111_1111 : 14'b00_0000_0000_0000;

assign Dac_Data = 14'h3FFF - Dac_Data_Wire;
/********DAC**********/
assign rst_n = (sys_rst_n && locked) ;

//AD采样+FIFO存储数据
 AD9248 AD9248_inst
(
    .sys_rst_n (sys_rst_n),	// 外部复位
	.sys_clk (sys_clk),	// 外部时钟50Mhz
	
	.Otr_A (Otr_A),		// 通道A超出范围
	.Otr_B (Otr_B),		// 通道B超出范围
	.Adc_In (Adc_In),		// 通道输入数据
	.Adc_Clk_A (Adc_Clk_A),	// 通道A时钟
	.Adc_Clk_B (Adc_Clk_B),	// 通道B时钟
    .CHA_DATA(CHA_DATA),
    .CHB_DATA(CHB_DATA)
 );

//25MHZ时钟生成
 clk_gen  clk_gen_inst1
  (
  .refclk  (sys_clk),
  .reset  (~sys_rst_n),
  .extlock(locked),
  .clk0_out (vga_clk)
);

VGA_ctrl  vga_ctrl_inst
(
    .vga_clk  (vga_clk) ,
    .sys_rst_n (rst_n) ,
    .pix_data    (pix_data),
    
    .pix_x      (pix_x),
    .pix_y      (pix_y),
    .hsync     (hsync),
    .vsync     (vsync),
    .vga_rgb  (vga_rgb),
    .rgb_valid (rgb_valid)
);

wire [13:0] max_value;
wire [13:0] min_value;
wire [13:0] vpp;
wire window_ready;

MIN_MAX MIN_MAX_inst(
    .clk (sys_clk),
    .rst_n (rst_n),
    .adc_data (CHA_DATA),
    .data_valid (1'b1),
    .window_size (28'd1024),   // 窗口大小（采样点数）
    .max_value (max_value),
    .min_value (min_value),
    .VPP (vpp),
    .window_ready (window_ready)     // 窗口完成标志
);


trigger1 trigger1_inst(
     .clk (vga_clk),               // 时钟信号
    .reset (rst_n),             // 复位信号（高电平有效）
    .data_in (CHA_DATA),    // 14位输入数据
    .threshold (14'd8192),  // 触发阈值
    .trigger_enable (1'b1),    // 触发使能
    .trigger_output (trigger_output), // 触发输出
   .sample_count (sample_count),
   .trigger_condition (trigger_condition)
);
/*
wire [28:0] freq_hz;
 freq freq_inst( 
    .clk (sys_clk),
    .rst_n (rst_n),
    .adc_data (CHA_DATA),    // 无符号数字信号输入
    .data_valid(1'b1),
    .enable(1'b1),
    .freq_hz (freq_hz),
    .valid (valid)
);

*/


wire [27:0] duty_cycle;
wire [27:0] freq_hz;
wire [27:0] zhouqi;

 freq1 freq1_inst( 
    . clk(sys_clk),          
    . rst_n (rst_n),         
    . adc_data(CHA_DATA), 
    . data_valid (1'b1),    
    . enable (1'b1),        
    . freq_hz (freq_hz), 
    . duty_cycle (duty_cycle),
    .zhouqi(zhouqi),
    . valid (valid)          
);


VGA_xians5 VGA_xians5_inst(
    .clk (vga_clk),
    .rst (rst_n),
    .x_pos (pix_x),
    .y_pos (pix_y),
     .vpp_in_data(vpp),
    .display_en (rgb_valid),
    .adc_data(CHA_DATA),
    .data_valid(trigger_output),
    .display_mode (1'b0),     // 显示模式控制
    .max_voltage_data (max_value),
    .min_voltage_data  (min_value),
     .zhouqi_data (freq_hz),
     .key1(key1),
     .duty_cycle(duty_cycle),
    .vga_rgb(pix_data)  // 12位颜色输出
);


/*******************/


DAC904 U_DAC(
	.Ext_Rst_n	(sys_rst_n)     ,// 外部复位
	.Ext_Clk	(sys_clk)       ,// 外部时钟50Mhz
	.Uart_Key   (Uart_Key)      ,// 读串口
    .Wifi_Key   (Wifi_Key)      ,
	.Key_Fre	(Key_Fre)       ,// 频率按键
	.Key_Wave	(Key_Wave)      ,// 波形类型按键
	.Key_Amp	(Key_Amp)       ,// 波形类型按键
    .Key_Trans  (Key_Trans)     ,
    .Switch1    (Switch1)       ,// 幅值加减控制
    .Switch2    (Switch2)       ,// 相位加减控制

    .Uart_Wifi  (Uart_Wifi)     ,                      
	.Dac_Clk	(Dac_Clk)       ,// DAC时钟
	.Dac_Data	(Dac_Data_Wire)  // DAC数据
);
/*******************/
endmodule
