module freq1( 
    input wire clk,   
    input wire rst_n,        
    input wire [13:0] adc_data, 
    input wire data_valid,   
    input wire enable,       
    output reg [27:0] freq_hz, 
    output reg [27:0] zhouqi,
    output reg [27:0] duty_cycle,
    output reg valid          
);

    
    reg [13:0] adc_data_d1;   
    reg [13:0] adc_data_d2;  
    reg [27:0] sample_counter; 
    reg [27:0] period_samples; 
    reg [27:0] zero_crossing_count; 
    reg [27:0] peak_count;         
    reg [27:0] period_sum;         
    reg [3:0] period_count;         
    reg [27:0] avg_period_samples;  
    reg [27:0] high_duration;  
    reg [27:0] avg_high_duration;  
    reg level_high;     
    
    localparam IDLE = 0,
               WAIT_FIRST_CROSS = 1,
               MEASURE_PERIOD = 2,
               CALCULATE_FREQ = 3,
               UPDATE_RESULT = 4;
    reg [2:0] state;
    

    parameter ADC_SAMPLING_FREQ = 50_000_000; 
    

    wire positive_crossing;    
    wire negative_crossing;    
    wire zero_crossing;        
    

    reg signed [14:0] prev_sample; 
    reg signed [14:0] curr_sample; 
    reg signed [14:0] next_sample; 

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            adc_data_d1 <= 0;
            adc_data_d2 <= 0;
        end else begin
            adc_data_d1 <= adc_data;
            adc_data_d2 <= adc_data_d1;
        end
    end
    

    always @(posedge clk) begin
   
        curr_sample <= $signed({1'b0, adc_data}) - 8192;
        
        prev_sample <= $signed({1'b0, adc_data_d1}) - 8192;
    
    end
    
    assign positive_crossing = (prev_sample < 0) && (curr_sample >= 0);
    
    assign negative_crossing = (prev_sample > 0) && (curr_sample <= 0);
   
    assign zero_crossing = positive_crossing || negative_crossing;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_counter <= 0;
            period_samples <= 0;
            zero_crossing_count <= 0;
            peak_count <= 0;
            period_sum <= 0;
            period_count <= 0;
            avg_period_samples <= 0;
            high_duration <= 0;
            avg_high_duration <= 0;
            level_high <= 0;
            freq_hz <= 0;
            valid <= 0;
            state <= IDLE;
             avg_high_duration<=0;
        end else begin
            case (state)
                IDLE: begin
                    sample_counter <= 0;
                    period_samples <= 0;
                    zero_crossing_count <= 0;
                    peak_count <= 0;
                    period_sum <= 0;
                    period_count <= 0;
                    avg_period_samples <= 0;
                    high_duration <= 0;
                    avg_high_duration <= 0;
                    valid <= 0;
                    
                    if (enable && data_valid) begin
                        state <= WAIT_FIRST_CROSS;
                    end
                end
                
                WAIT_FIRST_CROSS: begin
                    sample_counter <= sample_counter + 1;
                    
                    if (zero_crossing && data_valid) begin
                        sample_counter <= 1;
                        zero_crossing_count <= 1;
                        state <= MEASURE_PERIOD;
                    end
		    if (negative_crossing && data_valid) begin
                        high_duration <= 0;
			level_high <= 0;
                    end else begin
 			if (positive_crossing && data_valid) begin
			   high_duration <= 0;
			   level_high <= 1'b1;
			end
                    end
                end
                
                MEASURE_PERIOD: begin
                    sample_counter <= sample_counter + 1;

		    if (negative_crossing && data_valid) begin
			level_high <= 0;
                    end else begin
 			if (positive_crossing && data_valid) begin
			   level_high <= 1'b1;
			end
                    end

                    if (level_high && period_count < 4) begin
                        high_duration <= high_duration +1;
                    end

                    if (zero_crossing && data_valid) begin
                    
                        
                        period_sum <= period_sum + sample_counter;
                        period_count <= period_count + 1;
                        
                        sample_counter <= 1;
                        
                        if (period_count == 4) begin
                            avg_period_samples <= (period_sum *2) /4; 
			    avg_high_duration <= (high_duration *2) /4;
                            state <= CALCULATE_FREQ;
                        end
                    end
                end
                
                CALCULATE_FREQ: begin
                    if (avg_period_samples > 0) begin
                        freq_hz <= ADC_SAMPLING_FREQ / avg_period_samples;
                        zhouqi <= avg_period_samples*20;
                    end else begin
                        freq_hz <= 0;
                    end


                     if (avg_high_duration > 0) begin
                        duty_cycle <= (avg_high_duration*1000 / avg_period_samples);
                    end else begin
                        avg_high_duration <= 0;
                    end


                    state <= UPDATE_RESULT;
                end
                
                UPDATE_RESULT: begin
                    valid <= 1;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end
    

endmodule
