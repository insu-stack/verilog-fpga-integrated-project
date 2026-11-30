`timescale 1ns / 1ps


module control_unit_watch (

    input      clk,
    input      rst,
    input      btn_up,     //btn_UP
    input      btn_down,   //btn_DOWN
    input      btn_left,   //btn_LEFT
    input      btn_right,  //btn_RIGHT
    input      sw_control,
    output reg up,         //signl up
    output reg down,       //signl down
    output reg left,       //signl left
    output reg right,       //signl right
    output reg load,       //[추가] 12:00:00:00 으로 초기화 (1클럭)
    output reg set
);

    parameter IDLE = 0, UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4;
    parameter RUN = 5, STOP = 6;   // 시간 조정을 위한 설정 

    reg [3:0] c_state, n_state;


    always @(posedge clk, posedge rst) begin
        if (rst) begin
            c_state <= RUN;
        end else begin
            c_state <= n_state;
        end
    end

    always @(*) begin

            n_state = c_state;
            up = 0;
            down = 0;
            left = 0;
            right =0;
            load = 0;
            set = 1;

        case (c_state)
       
            IDLE: begin
                up = 1'b0;
                down = 1'b0;
                left = 1'b0;
                right = 1'b0;
                load = 0;  

                if (sw_control == 1'b0) begin       // [추가] sw2 내리면 다시 흐름
                    n_state = RUN;
                end else if (btn_up == 1'b1) begin
                    n_state = UP;
                end else if (btn_down == 1'b1) begin
                    n_state = DOWN;
                end else if (btn_left == 1'b1) begin
                    n_state = LEFT;
                end else if (btn_right == 1'b1) begin
                    n_state = RIGHT;
                end
            end

            UP: begin
                up = 1'b1;
                n_state = IDLE;
                end

            DOWN: begin
                down = 1'b1;
                n_state = IDLE;

            end

            LEFT: begin
                left = 1'b1;
                n_state = IDLE;

            end

            RIGHT: begin
                right = 1'b1;
                n_state = IDLE;
            end

            RUN: begin
                set = 1'b0;
                if (sw_control) begin
                    n_state = STOP;
                end else begin
                    if (btn_up == 1'b1) begin
                        n_state = UP;
                    end else if (btn_down == 1'b1) begin
                        n_state = DOWN;
                    end else if (btn_left == 1'b1) begin
                        n_state = LEFT;
                    end else if (btn_right == 1'b1) begin
                        n_state = RIGHT;
                    end
                end

            end

            STOP : begin              // 12:00:00:00 으로 초기화 (1클럭)
                load = 1'b1;
                n_state = IDLE;
            end
 

            default : begin
                n_state = IDLE;                
            end
            
        endcase
    end


endmodule
