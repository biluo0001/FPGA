module AD9248
(
    input 	wire		sys_rst_n,	// 外部复位
	input 	wire 		sys_clk,	// 外部时钟50Mhz
	
	input 	wire 		Otr_A,		// 通道A超出范围
	input 	wire 		Otr_B,		// 通道B超出范围
	input	     [13:0]	Adc_In,		//  synthesis keep
    
    output  wire [13:0]  CHA_DATA,  
    output  wire [13:0]  CHB_DATA,        
	output	wire 		Adc_Clk_A,	// 通道A时钟
	output	wire 		Adc_Clk_B	// 通道B时钟
 );

wire ReadClk;			// 60MHz时钟
wire Adc_Clk_60M;		// 60MHz的ADC时钟

wire [13:0] Adc_Data_CHA;		// 通道A采集数据
wire [13:0] Adc_Data_CHB;		// 通道B采集数据
wire locked;

assign CHA_DATA = Adc_In;

assign ReadClk = sys_clk;
assign Adc_Clk_60M = sys_clk;
assign Adc_Clk_A = Adc_Clk_60M;	// 通道A时钟输出
assign Adc_Clk_B = ~Adc_Clk_60M; // 通道B时钟输出




endmodule
