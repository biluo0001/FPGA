/* 选择输出波形 */ 
module Sel_WaveType
#( 

parameter AMP_ZERO = 14'd8192 // 零值 

) 
( 
    input           Clk_I,              // 时钟 
    input           Rst_N_I,            // 复位信号 
    input           Key_Wave_I,         // 波形类型按键 
    input           Switch_I,           // 上下切换拨键
    input           Key_Amp_I,          // 幅值调节按键 
    input   [13:0]  Wave_Sine_I,        // 正弦波 
    input   [13:0]  wave_Triangular_I,  // 三角波 
    input   [13:0]  wave_Square_I,      // 方波 
    input   [3:0]   voice_i, 
    output  [13:0]  Dac_Scale_O,        // DAC数据 
    output  [3:0]   scale_o
); 
 
// 内部信号定义
wire Key_Out; 
wire Key_Amp_Out;
wire Sum_ctrl1;
wire Sum_ctrl2;
reg [17:0] Dac_Data_Reg_i;  // 波形原始值
reg [13:0] Dac_Data_Reg;    // 缩放后的输出
reg [1:0]  Sel;             // 波形选择
reg [3:0]  Scale;        // 幅度模式：2**4=16（10~0）
reg        Voice_Switch1;//波形改变语音开关
reg        Voice_Switch2;//幅值改变语音开关

assign Dac_Scale_O = Dac_Data_Reg; 
assign scale_o = Scale; 

/* 按键消抖 */ 
Key_Delay u_Key_Delay( 
    .Clk_I      (Clk_I), 
    .Key_I      (Key_Wave_I), 
    .Key_O      (Key_Out) 
); 
 
/* 振幅按键消抖 */ 
Key_Delay u_Key_Delay_Amp( 
    .Clk_I      (Clk_I), 
    .Key_I      (Key_Amp_I), 
    .Key_O      (Key_Amp_Out) 
); 

/* 声音控制与波形切换控制 */
always @(posedge Clk_I) begin 
    if (!Rst_N_I) begin
        Voice_Switch1 <= 1'b0; 
        Voice_Switch2 <= 1'b0 ;
    end
    else begin 
        if (voice_i == 4'd2) begin
           Voice_Switch1 <= 1'b1 ;
           Voice_Switch2 <= 1'b0 ;
        end 
        else if (voice_i == 4'd3||voice_i == 4'd4) begin
           Voice_Switch1 <= 1'b0 ;
           Voice_Switch2 <= 1'b1 ;
        end
        else begin
           Voice_Switch1 <= 1'b0 ;
           Voice_Switch2 <= 1'b0 ;
        end
    end
end

assign Sum_ctrl1 = ~(Voice_Switch1 ^ Key_Out); 
assign Sum_ctrl2 = ~(Voice_Switch2 ^ Key_Amp_Out); 

always @(posedge Sum_ctrl1 or negedge Rst_N_I) begin 
    if(!Rst_N_I)
        Sel <= 2'd1;
    else if(Sel == 2'd3)
        Sel <= 2'd1;
    else
        Sel <= Sel + 2'd1;
end 

/* 振幅缩放模式切换逻辑 */
always @(posedge Sum_ctrl2 or negedge Rst_N_I) begin 
    if (!Rst_N_I) 
        Scale <= 4'd10;  // 默认 100%
    else begin 
        if(Voice_Switch2==1'b1)
            case(voice_i)
                4'd3:Scale =(Scale>=4'd10)?4'd10 : Scale + 4'd1;
                4'd4:Scale =(Scale<=4'd1) ?4'd1 :  Scale - 4'd1;
            endcase
        else begin
            case(Switch_I)
                1'b0:Scale =(Scale>=4'd10)?4'd10 : Scale + 4'd1;
                1'b1:Scale =(Scale<=4'd1) ?4'd1 :  Scale - 4'd1;
            endcase
        end
    end
end 
    

/* 主波形选择与幅度计算 */
always @(posedge Clk_I or negedge Rst_N_I) begin 
    if(!Rst_N_I) begin 
        Dac_Data_Reg_i <= 17'd0; 
        Dac_Data_Reg   <= 14'd0; 
    end 
    else begin 
        // 选择波形
        case(Sel) 
            2'd1 : Dac_Data_Reg_i <= Wave_Sine_I; 
            2'd2 : Dac_Data_Reg_i <= wave_Triangular_I; 
            2'd3 : Dac_Data_Reg_i <= wave_Square_I; 
            default: Dac_Data_Reg_i <= Wave_Sine_I; 
        endcase 
        
        if(Dac_Data_Reg_i>AMP_ZERO)
            Dac_Data_Reg <= (Dac_Data_Reg_i-AMP_ZERO)*Scale/10+AMP_ZERO;
        else if (Dac_Data_Reg_i<=AMP_ZERO)
            Dac_Data_Reg <= AMP_ZERO-(AMP_ZERO-Dac_Data_Reg_i)*Scale/10;
    end 
end 
 
endmodule
