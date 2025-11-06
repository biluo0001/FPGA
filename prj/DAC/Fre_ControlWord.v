/* 频率控制字 */
module Fre_ControlWord (
	input			Clk_I, 		// 时钟
	input			Rst_N_I,	// 复位信号
	input			Key_Fre_I,	// 频率按键
	input  [3:0]    voice_i,
	output [63:0]	Fre_W_O		// 频率控制字
);

reg	[63:0]	Fre;
reg	Voice_Switch;
wire Key_Out;
wire Sum_Ctrl;

/* 按键消抖 */
Key_Delay u_Key_Delay(
	.Clk_I		( Clk_I		),
	.Key_I		( Key_Fre_I),
	.Key_O		( Key_Out	)
);

always @(posedge Clk_I) 
begin
	if (!Rst_N_I) 
		Voice_Switch<=1'b0;

	else
		Voice_Switch <= (voice_i == 4'd1) ? 1'b1 : 1'b0;
		
end
assign Sum_Ctrl = ~(Voice_Switch ^ Key_Out);

always @(posedge Sum_Ctrl or negedge Rst_N_I) 
begin
	if (!Rst_N_I)
	begin
		Fre <= 64'd102481911520608;	/* 1KHz的频率控制字 */
	end
	else 
	begin
		if(Fre < 64'd1024819115206080)
			Fre <= Fre + 64'd102481911520608;
		else if(Fre < 64'd10248191152060800)
			Fre <= Fre + 64'd1024819115206080;
		else if(Fre < 64'd102481911520608000)
			Fre <= Fre + 64'd10248191152060800;
		else if(Fre < 64'd6148914691236517205)
			Fre <= Fre + 64'd102481911520608000;
		else
			Fre <= 64'd102481911520608;
	end
end

assign  Fre_W_O = Fre;

endmodule 