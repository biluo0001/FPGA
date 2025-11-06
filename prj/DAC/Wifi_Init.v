// Create Date: 2021/03/19 12:47:28 
// Design Name: 串口测试模块 
// Module Name: uart_test 
module Wifi_Init 
#( 
    parameter CLK_FRE = 50,      //时钟频率(Mhz) 
    parameter BAUD_RATE = 115200 //串口波特率 
) 
( 
    input                        clk, 
    input                        rst_n,
    input                [3:0]   voice_i, 
    output                       tx_pin 
); 
 
localparam                       IDLE =  0; 
localparam                       SEND =  1;   //发送第一条消息 
localparam                       WAIT =  2;   //等待4秒 
localparam                       SEND2 = 3;   //发送第二条消息 
reg[7:0]                         tx_data; 
reg[7:0]                         tx_str; 
reg[7:0]                         tx_cnt; 
reg[31:0]                        wait_cnt; 
reg[3:0]                         state; 
 
//计算波特率对应的时钟周期数 
localparam                       CYCLE = CLK_FRE * 1000000 / BAUD_RATE; 
 
//UART发送状态机 
localparam                       S_IDLE       = 1; 
localparam                       S_START      = 2; //起始位 
localparam                       S_SEND_BYTE  = 3; //数据位 
localparam                       S_STOP       = 4; //停止位 
 
reg[2:0]                         T_state; 
reg[2:0]                         next_state; 
reg[15:0]                        cycle_cnt;   //波特率计数器 
reg[2:0]                         bit_cnt;     //位计数器 
reg[7:0]                         tx_data_latch; //发送数据锁存 
reg                              tx_reg;      //串口数据输出 
 
assign tx_pin = tx_reg; 


//主状态机 - 控制数据发送流程 
always@(posedge clk or negedge rst_n) 
begin 
    if(!rst_n) begin 
        wait_cnt <= 32'd0; 
        tx_data <= 8'd0; 
        state <= IDLE; 
        tx_cnt <= 8'd0; 
    end else begin 
        case(state) 
            IDLE: begin 
                state <= SEND; 
                tx_cnt <= 8'd0; 
            end 
             
            SEND: begin 
                if(T_state == S_IDLE) begin 
                    if(tx_cnt < 8'd13) begin  //发送12字节数据 (0-12) 
                         tx_cnt <= tx_cnt + 8'd1; 
                         tx_data <= tx_str;// 设置下一个要发送的字节 
                        
                        
                    end else begin 
                        //tx_cnt <= 8'd13; //设置到第二条消息的起始位置 
                        state <= WAIT; 
                    end 
                end 
            end 
             
            WAIT: begin 
                wait_cnt <= wait_cnt + 32'd1; 
                if(wait_cnt >= CLK_FRE * 4000000) begin //等待4秒 
                    wait_cnt <= 32'd0; 
                    state <= SEND2; 
                end 
            end 
             
            SEND2: begin 
                 
                if(T_state == S_IDLE) begin 
                    if(tx_cnt < 8'd34) begin  //发送21字节数据 (13-33) 
                        tx_cnt <= tx_cnt + 8'd1; 
                        tx_data <= tx_str; 
                    end else begin 
                        tx_cnt <= 8'd0; //回到初始状态，准备重新开始 
                        state <= 5;  //或者可以改为IDLE重新开始循环 
                    end 
                end 
            end 
            5:begin 
                if(voice_i==4'd7) 
                    state <= IDLE;  //或者可以改为IDLE重新开始循环 
            end 
             
            default: state <= IDLE; 
        endcase 
    end 
end 
 
//组合逻辑 - 生成要发送的字符串 
always@(*) 
begin 
    case(tx_cnt) 
        8'd0:  tx_str <= "A"; 
        8'd1:  tx_str <= "T"; 
        8'd2:  tx_str <= "+"; 
        8'd3:  tx_str <= "C"; 
        8'd4:  tx_str <= "I"; 
        8'd5:  tx_str <= "P"; 
        8'd6:  tx_str <= "M"; 
        8'd7:  tx_str <= "U"; 
        8'd8:  tx_str <= "X"; 
        8'd9:  tx_str <= "="; 
        8'd10: tx_str <= "1"; 
        8'd11: tx_str <= 8'h0d; //\r 
        8'd12: tx_str <= 8'h0a; //\n 
        8'd13: tx_str <= "A"; 
        8'd14: tx_str <= "T"; 
        8'd15: tx_str <= "+"; 
        8'd16: tx_str <= "C"; 
        8'd17: tx_str <= "I"; 
        8'd18: tx_str <= "P"; 
        8'd19: tx_str <= "S"; 
        8'd20: tx_str <= "E"; 
        8'd21: tx_str <= "R"; 
        8'd22: tx_str <= "V"; 
        8'd23: tx_str <= "E"; 
        8'd24: tx_str <= "R"; 
        8'd25: tx_str <= "="; 
        8'd26: tx_str <= "1"; 
        8'd27: tx_str <= ","; 
        8'd28: tx_str <= "8"; 
        8'd29: tx_str <= "0"; 
        8'd30: tx_str <= "8"; 
        8'd31: tx_str <= "0"; 
        8'd32: tx_str <= 8'h0d; //\r 
        8'd33: tx_str <= 8'h0a; //\n 
        default: tx_str <= "!"; 
    endcase 
end 
 
//UART发送状态机转移 
always@(posedge clk or negedge rst_n) 
begin 
    if(!rst_n) 
        T_state <= S_IDLE; 
    else 
        T_state <= next_state; 
end 
 
//UART发送状态机组合逻辑 
always@(*) 
begin 
    case(T_state) 
        S_IDLE: 
            if((state == SEND || state == SEND2) && tx_data != 8'd0) //有数据要发送 
                next_state <= S_START; 
            else 
                next_state <= S_IDLE; 
                 
        S_START: 
            if(cycle_cnt == CYCLE - 1) 
                next_state <= S_SEND_BYTE; 
            else 
                next_state <= S_START; 
                 
        S_SEND_BYTE: 
            if(cycle_cnt == CYCLE - 1 && bit_cnt == 3'd7) 
                next_state <= S_STOP; 
            else 
                next_state <= S_SEND_BYTE; 
                 
        S_STOP: 
            if(cycle_cnt == CYCLE - 1) 
                next_state <= S_IDLE; 
            else 
                next_state <= S_STOP; 
                 
        default: 
            next_state <= S_IDLE; 
    endcase 
end 
 
//发送数据锁存 - 修复这里 
always@(posedge clk or negedge rst_n) 
begin 
    if(!rst_n) 
        tx_data_latch <= 8'd0; 
    else if(T_state == S_IDLE && (state == SEND || state == SEND2) && tx_data != 8'd0) 
        tx_data_latch <= tx_data; 
end 
 
//位计数器 
always@(posedge clk or negedge rst_n) 
begin 
    if(!rst_n) 
        bit_cnt <= 3'd0; 
    else if(T_state == S_SEND_BYTE) 
        if(cycle_cnt == CYCLE - 1) 
            bit_cnt <= bit_cnt + 3'd1; 
        else 
            bit_cnt <= bit_cnt; 
    else 
        bit_cnt <= 3'd0; 
end 
 
//波特率计数器 
always@(posedge clk or negedge rst_n) 
begin 
    if(!rst_n) 
        cycle_cnt <= 16'd0; 
    else if((T_state == S_SEND_BYTE && cycle_cnt == CYCLE - 1) || next_state != T_state) 
        cycle_cnt <= 16'd0; 
    else 
        cycle_cnt <= cycle_cnt + 16'd1;     
end 
 
//串口数据输出 
always@(posedge clk or negedge rst_n) 
begin 
    if(!rst_n) 
        tx_reg <= 1'b1; 
    else 
        case(T_state) 
            S_IDLE, S_STOP: tx_reg <= 1'b1;  
            S_START:        tx_reg <= 1'b0;  
            S_SEND_BYTE:    tx_reg <= tx_data_latch[bit_cnt]; 
            default:        tx_reg <= 1'b1;  
        endcase 
end 
 
endmodule 
 