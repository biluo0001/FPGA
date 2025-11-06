module DAC904(
	input 			Ext_Rst_n,	// 外部复位
	input 			Ext_Clk,	// 外部时钟50Mhz
	input           Uart_Key,   // 读串口    
	input           Wifi_Key,   // 读WiFi串口    
	input 			Key_Fre,	// 频率按键
	input 			Key_Wave,	// 波形类型按键
	input 			Key_Amp,	// 波形类型按键
    input           Key_Trans,
    input           Switch1,    // 幅值加减控制
    input           Switch2,    // 相位加减控制

    output          Uart_Wifi,  //wifi写串口
	output 			Dac_Clk,	// DAC时钟
	output [13:0] 	Dac_Data	// DAC数据
);
wire                Reset;

wire                Clk_180M;
wire [3:0]          Voice_Ctrl;
wire [3:0]          Wifi_Ctrl;
wire [13:0]         Dac_Data_Wire;
wire [13:0]         Dac_Data_Scale;
wire [3:0]          Scale_i;
wire [63:0]         Fre_Control;	// 频率控制字
wire [11:0]         Rom_Addr;		// ROM地址
wire [13:0]         Wave_Sine;		// 正弦波
wire [13:0]         wave_Triangular;// 三角波
wire [13:0]         wave_Square;	// 方波
wire [3:0]          Control;
assign wave_Triangular = Rom_Addr[11] ? {11'd2047-Rom_Addr[10:0],3'b000} : {Rom_Addr[10:0],3'b000};
assign wave_Square = Rom_Addr[11] ? 14'b11_1111_1111_1111 : 14'b00_0000_0000_0000;
assign Dac_Data = 14'h3FFF - Dac_Data_Wire;

assign Voice_Rst =(Voice_Ctrl==4'd10)?1'b1:1'b0;
assign Reset = Voice_Rst ^ Ext_Rst_n;
assign  Control = Wifi_Ctrl|Voice_Ctrl;
// 锁相环
PLL0 My_PLL0(
	.refclk		        ( Ext_Clk	),	// 60Mhz时钟
    .reset              ( ~Reset    ), 
	.clk0_out	        ( Dac_Clk	),	// DAC时钟
	.clk1_out	        ( Clk_180M	)	// 180MHz时钟
);
uart_rx #
(
	.CLK_FRE(50),
	.BAUD_RATE(115200)
)
Voice_Uart_key(
     .clk              ( Ext_Clk   ),
     .rst_n            ( Reset     ),
     .rx_pin           ( Uart_Key  ),
     .ctrl             ( Voice_Ctrl)
);

uart_rx #
(
	.CLK_FRE(50),
	.BAUD_RATE(115200)
)
Wifi_Uart_key(
     .clk              ( Ext_Clk   ),
     .rst_n            ( Reset     ),
     .rx_pin           ( Wifi_Key  ),
     .ctrl             ( Wifi_Ctrl)
);

/* 频率控制字 */
Fre_ControlWord	u_Fre_ControlWord(
	.Clk_I		        ( Clk_180M	 ),
	.Rst_N_I	        ( Reset	     ),
	.Key_Fre_I	        ( Key_Fre	 ),
    .voice_i            ( Control ),
	.Fre_W_O	        ( Fre_Control)
);

/* ROM地址累加 */
ROM_Addr_Add u_ROM_Addr_Add(
	.Clk_I		        ( Clk_180M	  ),
	.Rst_N_I	        ( Reset	      ),
	.Fre_W_I	        ( Fre_Control ),
	.Addr_O		        ( Rom_Addr	  )
);

/* ROM查表正弦波数据 */
Rom_SineData u_Rom_SineData(
	.clka	            ( Clk_180M	),
	.addra	            ( Rom_Addr	),
	.doa	            ( Wave_Sine	)
);

/* 选择输出波形 */
Sel_WaveType u_Sel_WaveType(
	.Clk_I		        ( Clk_180M	     ),
	.Rst_N_I	        ( Reset	         ),
	.Key_Wave_I	        ( Key_Wave	     ),
	.Key_Amp_I	        ( Key_Amp	     ),
    .Switch_I           ( Switch1        ),
    .voice_i            ( Control     ),
	.Wave_Sine_I        ( Wave_Sine	     ),
	.wave_Triangular_I  ( wave_Triangular),	
	.wave_Square_I      ( wave_Square    ),
	.Dac_Scale_O	    ( Dac_Data_Scale ),
    .scale_o            ( Scale_i        )
);
Translation u_Translation(
    .Clk_I		        ( Clk_180M	    ),
	.Rst_N_I	        ( Reset	        ),
    .scale              ( Scale_i       ),
    .Key_Trans_I        ( Key_Trans     ),          // 相位按键 
    .voice_i            ( Control    ),
    .Dac_Data           ( Dac_Data_Scale),
    .Switch_I           ( Switch2       ),         // 上下切换拨键
    .Dac_Data_O         ( Dac_Data_Wire )
);


Wifi_Init u_Wifi_Init(
    .clk(Ext_Clk),                  // clock input
    .rst_n(Reset),               // asynchronous reset input, low active
    .voice_i(Control),
    .tx_pin(Uart_Wifi)              // serial data output
);

endmodule 