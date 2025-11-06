module uart_rx
#(
	parameter CLK_FRE = 50,      //时钟频率，单位为MHz，默认为50MHz
	parameter BAUD_RATE = 115200 //串行波特率，默认为115200
)
(
	input                        clk,              //clock input
	input                        rst_n,            //asynchronous reset input, low active 
	input                        rx_pin,            //串行数据输入
	output reg[3:0]				 ctrl
	
);
//calculates the clock cycle for baud rate 
localparam                       CYCLE = CLK_FRE * 1000000 / BAUD_RATE;//根据时钟频率和波特率计算出的每个波特率周期对应的时钟周期数
//state machine code
localparam                       S_IDLE      = 1;//空闲状态，等待起始位
localparam                       S_START     = 2; //start bit检测到起始位后，进入该状态
localparam                       S_REC_BYTE  = 3; //data bits接收数据位
localparam                       S_STOP      = 4; //stop bit检测停止位
localparam                       S_DATA      = 5;//数据准备好，等待接收模块准备好

reg[2:0]                         state;
reg[2:0]                         next_state;		//下一个状态
reg                              rx_d0;            //用于检测rx_pin的下降沿
reg                              rx_d1;            //用于检测rx_pin的下降沿
wire                             rx_negedge;       //临时存储接收到的数据
reg[7:0]                         rx_bits;          //temporary storage of received data
reg[15:0]                        cycle_cnt;        //波特率计数器
reg[2:0]                         bit_cnt;          //位计数器
reg                   			 rx_data_valid;    //接收到的串行数据有效信号，当该信号为高时，表示rx_data上的数据有效
reg[7:0]	          			 rx_data;          //接收到的串行数据，8位宽

/*****下降沿检测*****/
//通过两个寄存器rx_d0和rx_d1来检测rx_pin的下降沿。当rx_d1为高且rx_d0为低时，表示检测到下降沿。
assign rx_negedge = rx_d1 && ~rx_d0;
always@(posedge clk or negedge rst_n)
begin
	if(rst_n == 1'b0)
	begin
		rx_d0 <= 1'b0;
		rx_d1 <= 1'b0;	
	end
	else
	begin
		rx_d0 <= rx_pin;
		rx_d1 <= rx_d0;
	end
end

/*****状态机状态更新*****/
//在时钟上升沿或复位信号下降沿时，更新状态机的状态
always@(posedge clk or negedge rst_n)
begin

	if(rst_n == 1'b0)
		state <= S_IDLE;
	else
		state <= next_state;
end

always@(posedge clk or negedge rst_n)
begin
    if(rst_n == 1'b0)
        ctrl <= 4'd0;
    else if(state == S_DATA)
    begin   
        case (rx_data)
            8'd1:ctrl <= 4'd1;
            8'd2:ctrl <= 4'd2;
            8'd3:ctrl <= 4'd3;
            8'd4:ctrl <= 4'd4;
            8'd5:ctrl <= 4'd5;
            8'd6:ctrl <= 4'd6;
            8'd7:ctrl <= 4'd7;
            default:ctrl <= 4'd0;
            endcase
    end
    else
        ctrl <= 4'd0;
end
/*****状态机逻辑*****/
always@(*)
begin
	case(state)
		S_IDLE://空闲状态，等待起始位。如果检测到下降沿，进入S_START状态
			if(rx_negedge)
				next_state <= S_START;
			else
				next_state <= S_IDLE;
		S_START://检测到起始位后，等待一个波特率周期，然后进入S_REC_BYTE状态
			if(cycle_cnt == CYCLE - 1)//one data cycle (减1是由于计数器从0开始计数)
				next_state <= S_REC_BYTE;
			else
				next_state <= S_START;
		S_REC_BYTE://接收数据位。每接收一个数据位，bit_cnt加1，直到接收完8个数据位，进入S_STOP状态:字节:
			if(cycle_cnt == CYCLE - 1  && bit_cnt == 3'd7)  //receive 8bit data
				next_state <= S_STOP;
			else
				next_state <= S_REC_BYTE;
		S_STOP://检测停止位。在中间时刻采样一次，然后进入S_DATA状态
			if(cycle_cnt == CYCLE/2 - 1)//half bit cycle,to avoid missing the next byte receiver(在每个数据位的正中间采样,半比特周期，以避免丢失下一个字节接收器)
				next_state <= S_DATA;
			else
				next_state <= S_STOP;
		S_DATA://在S_DATA状态，当接收模块准备好时，清除rx_data_valid
				next_state <= S_IDLE;
		default:
			next_state <= S_IDLE;
	endcase
end

/*****数据有效信号*****/
always@(posedge clk or negedge rst_n)
begin
	if(rst_n == 1'b0)
		rx_data_valid <= 1'b0;
	else if(state == S_STOP && next_state != state)//在S_STOP状态，当状态即将改变时，设置rx_data_valid为高，表示数据有效
		rx_data_valid <= 1'b1;
	else if(state == S_DATA)//在S_DATA状态，当接收模块准备好时，清除rx_data_valid
	// begin
	// 	if(rx_data==8'd1)
	// 		ctrl<=2'd1;
	// 	else if(rx_data==8'd2)
	// 		ctrl<=2'd2;
    //     else
    //         ctrl<=2'd3;
		rx_data_valid <= 1'b0;
	// end
    // else
    //     ctrl<=2'd0;
end

/*****数据输出*****/
always@(posedge clk or negedge rst_n)
begin
	if(rst_n == 1'b0)
		rx_data <= 8'd0;
	else if(state == S_STOP && next_state != state)//在S_STOP状态，当状态即将改变时，将接收到的数据rx_bits锁存到rx_data
		rx_data <= rx_bits;//latch received data
end
/*****位计数器*****/
always@(posedge clk or negedge rst_n)
begin
	if(rst_n == 1'b0)
		begin
			bit_cnt <= 3'd0;
		end
	else if(state == S_REC_BYTE)//在S_REC_BYTE状态，每接收一个数据位，bit_cnt加1
		if(cycle_cnt == CYCLE - 1)
			bit_cnt <= bit_cnt + 3'd1;
		else
			bit_cnt <= bit_cnt;
	else
		bit_cnt <= 3'd0;
end

/*****波特率计数器*****/
always@(posedge clk or negedge rst_n)
begin
	if(rst_n == 1'b0)
		cycle_cnt <= 16'd0;
	else if((state == S_REC_BYTE && cycle_cnt == CYCLE - 1) || next_state != state)//在S_REC_BYTE状态，每接收一个数据位，cycle_cnt加1，直到达到一个波特率周期
		cycle_cnt <= 16'd0;//在接收完数据或切换状态时进行清零
	else
		cycle_cnt <= cycle_cnt + 16'd1;	
end
//receive serial data bit data
//在`S_REC_BYTE`状态，每半个波特率周期采样一次`rx_pin`，并将采样值存储到`rx_bits`的对应位。
always@(posedge clk or negedge rst_n)//数据接收
begin
	if(rst_n == 1'b0)
		rx_bits <= 8'd0;
	else if(state == S_REC_BYTE && cycle_cnt == CYCLE/2 - 1)
		rx_bits[bit_cnt] <= rx_pin;
	else
		rx_bits <= rx_bits; 
end
endmodule 
