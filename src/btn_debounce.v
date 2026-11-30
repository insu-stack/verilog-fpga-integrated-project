`timescale 1ns / 1ps

module btn_debounce (
    input  clk,
    input  rst,
    input  i_btn,
    output o_btn

); 

    reg [9:0] q_reg;
    wire debounce; // debounce signal
    reg edge_reg;  // dege detect signal
    reg tick_1mhz;   // 1MHz tick (clock enable)


    // clk div 100mhz -> 1mhz : 100mhz에서 debounce가 잘 안 되는 경우 발생 -> 1mhz로 낮춤
    parameter F_COUNT = 100; 
    reg [$clog2(F_COUNT)- 1:0] counter_reg;
    //reg clk_1mhz;

    always @(posedge clk, posedge rst)begin
        if(rst)begin
            counter_reg <=0;
            tick_1mhz <= 1'b0;
        end else begin
            counter_reg <= counter_reg+1;
            if(counter_reg == (F_COUNT-1) ) begin
                counter_reg <= 0;
                tick_1mhz <= 1'b1;
            end else begin
                tick_1mhz <= 1'b0;
            end
        end
    end

    // 8bit shift register : SPIO
  /*  always @(posedge clk_1mhz, posedge rst) begin 
        if (rst) begin
            q_reg <= 8'h00;
        end else begin
            q_reg <= {i_btn, q_reg[9:1]};  // right shifrt, msb : in, 7:1 -> 6:0
        end
    end */

     always @(posedge clk, posedge rst) begin 
        if (rst) begin
            q_reg <= 0;
        end else if (tick_1mhz) begin
            q_reg <= {i_btn, q_reg[9:1]};  // right shifrt, msb : in, 7:1 -> 6:0
        end
    end
 

    // 8-input AND gate : 8bit가 모두 1일 때 q_reg[7] & q_reg[6] & ... & q_reg[0]
    assign debounce = &q_reg;

    
    // edge detection
    always @(posedge clk, posedge rst) begin
        if (rst) begin
            edge_reg <= 1'b0;
        end else begin
            edge_reg <= debounce; // 엣지 검출을 위해
        end
    end

    // rising edge, tick;
    assign o_btn = ~edge_reg & debounce; // 이렇게 해줌으로써 계속 버튼을 누르고 있어도 한 번만 발생

endmodule
