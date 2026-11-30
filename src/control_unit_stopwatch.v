`timescale 1ns / 1ps

module control_unit_stopwatch  (
    input        clk,
    input        rst,
    input        btn_run_stop,   //run_stop
    input        btn_clear,      //clear
    input        btn_mode,       //mode
    output reg   run_stop,
    output reg   clear,
    output       mode,
    output       set // w2�?
);

    parameter STOP  = 2'b00,
              RUN   = 2'b01,
              CLEAR = 2'b10,
              MODE  = 2'b11;

    reg [1:0] c_state; 
    reg [1:0] n_state;
    reg mode_reg, mode_next; //mode_reg: current mode, mode_next: next mode

    assign mode = mode_reg; 


    // ?��?�� ?���??��?�� 
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            c_state <= STOP;
            mode_reg <= 1'b0;
        end
        else begin
            c_state <= n_state;
            mode_reg <= mode_next;
        end
    end 

    // ?��?�� ?��?�� �? Moore 출력 로직
    always @(*) begin
        // 기본�?
        n_state = c_state;
        run_stop = 1'b0;
        clear    = 1'b0;
        mode_next = mode_reg;   //�?경이 ?��?���? ?��?��?��?�� ?���?

        case (c_state)
            STOP: begin
                run_stop = 1'b0;
                clear = 1'b0;
                if (btn_run_stop == 1'b1 )
                    n_state = RUN;
                else if (btn_clear == 1'b1)
                    n_state = CLEAR;
                else if(btn_mode == 1'b1)
                    n_state = MODE;
            end

            RUN: begin
                run_stop = 1'b1;
                if (btn_run_stop == 1'b1)
                    n_state = STOP;
            end

            CLEAR: begin
                clear = 1'b1;
                n_state = STOP;
            end

            MODE : begin
                mode_next = ~mode_reg;
                n_state = STOP;
            end


            default: begin
                n_state = STOP;
            end
        endcase
    end

endmodule
