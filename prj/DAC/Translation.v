//Moving phase
module Translation
#(
parameter AMP_MIN  = 14'd0,     // 最小减幅(-3.2v) 
parameter AMP_MAX  = 14'd16383, // 最大减幅(3.2v) 
parameter AMP_STEP = 14'd256,  // 每次减少的固定振幅 (0.1v)
parameter AMP_ZERO = 14'd8192  // 零值 
)
(
    input           Clk_I,              // 时钟 
    input           Rst_N_I,            // 复位信号 
    input[13:0]     Dac_Data,
    input[3:0]      scale,
    input           Key_Trans_I,      // 相位按键 
    input           Switch_I,          // 上下切换拨键
    input   [3:0]   voice_i,        
    output[13:0]    Dac_Data_O
);
wire [6:0] max_cnt;
wire Key_Out; 
wire Sum_Ctrl;
reg symbol;
reg [6:0] cnt;
reg Voice_Switch;
reg [19:0] Dac_Data_Reg;    // 缩放后的输出
assign max_cnt = (10 - scale) * AMP_ZERO / (10 * AMP_STEP);
assign Dac_Data_O = Dac_Data_Reg[13:0]; 

/* 按键消抖 */ 
Key_Delay u_Key_Delay( 
    .Clk_I      (Clk_I), 
    .Key_I      (Key_Trans_I), 
    .Key_O      (Key_Out) 
);     

always @(posedge Clk_I) 
begin
	if (!Rst_N_I) 
		Voice_Switch<=1'b0;
	else
		Voice_Switch <= (voice_i == 4'd5||voice_i == 4'd6) ? 1'b1 : 1'b0;
end
assign Sum_Ctrl = ~(Voice_Switch ^ Key_Out);

  
always @(posedge Sum_Ctrl or negedge Rst_N_I) begin
    if (!Rst_N_I) begin
        cnt <= 6'd0;
    end else begin
        /*key control*/
        if (cnt < max_cnt) begin
            // 先确定符号位，再计数
            if (Switch_I == 1) begin
                if (cnt == 6'd0) 
                    symbol <= 1'b1; // 设置为负方向
                cnt <= (symbol == 1'b1) ? cnt + 6'd1 : cnt - 6'd1;
            end else begin
                if (cnt == 6'd0) 
                    symbol <= 1'b0; // 设置为正方向  
                cnt <= (symbol == 1'b0) ? cnt + 6'd1 : cnt - 6'd1;
            end
        end else begin
            cnt <= 6'd0;
            // 可选：重置时也重置符号位
            // symbol <= 1'b0;
        end
        /*key control*/
        
        /*voice control*/
        if (voice_i == 4'd6) begin
            if (cnt == 6'd0) 
                symbol <= 1'b0; // 设置为正方向  
            cnt <= (symbol == 1'b0) ? cnt + 6'd1 : cnt - 6'd1;
        end
        if (voice_i == 4'd5) begin
            if (cnt == 6'd0) 
                symbol <= 1'b1; // 设置为负方向
            cnt <= (symbol == 1'b1) ? cnt + 6'd1 : cnt - 6'd1;
        end
        /*voice control*/
    end
end

/* 主波形选择与幅度计算 */
always @(posedge Clk_I or negedge Rst_N_I) begin 
    if(!Rst_N_I) begin 
        Dac_Data_Reg   <= 20'd0; 
    end 
    else begin 
        Dac_Data_Reg<=(symbol==0)?{6'd0, Dac_Data}+AMP_STEP*cnt:{6'd0, Dac_Data}-AMP_STEP*cnt;
         if (Dac_Data_Reg > AMP_MAX)
            Dac_Data_Reg <= AMP_MAX;
        else if (Dac_Data_Reg < AMP_MIN)
            Dac_Data_Reg <= AMP_MIN;
    end 
end 
endmodule
