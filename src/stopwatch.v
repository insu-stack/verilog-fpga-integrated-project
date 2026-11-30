`timescale 1ns / 1ps


module stopwatch (
    input         clk,
    input         rst,
    input         btnR,
    input         btnL,
    input         btnU,
    input         btnD,
    input         sw_display_mode,
    input         sw_10sec,
    input         sw_1min,
    input         sw_1hour,
    input         cmd_s,
    output [ 6:0] msec,
    output [ 5:0] sec,
    output [ 5:0] min,
    output [ 4:0] hour,
    output [15:0] led
);

    //parameter
    parameter MSEC_BIT_WIDTH = 7;
    parameter SEC_BIT_WIDTH = 6;
    parameter MIN_BIT_WIDTH = 6;
    parameter HOUR_BIT_WIDTH = 5;

    wire w_btn_run_stop, w_run_stop_ctrl;
    wire w_btn_clear, w_clear;
    wire w_btn_mode, w_mode;
    wire w_btn_lap;

    assign w_btn_run_stop = btnR;
    assign w_btn_clear    = btnL;
    assign w_btn_mode     = btnU;
    assign w_btn_lap      = btnD;

    wire [MSEC_BIT_WIDTH-1:0] w_msec;
    wire [ SEC_BIT_WIDTH-1:0] w_sec;
    wire [ MIN_BIT_WIDTH-1:0] w_min;
    wire [HOUR_BIT_WIDTH-1:0] w_hour;

    // timer : 0 ?�� ?���? 멈춤
    wire w_timer_done;
    wire w_run_stop = w_run_stop_ctrl && !w_timer_done;

    // lap
    reg       lap_show;  // 1 : ???��?�� lap ?���? 보여주기
    reg [6:0] lap_msec;
    reg [5:0] lap_sec;
    reg [5:0] lap_min;
    reg [4:0] lap_hour;

    // datapath ?���? (lap_show �? ???��?�� ?���?) ?�� 출력 ?��?���? ?��보내�?
    assign msec = lap_show ? lap_msec : w_msec;
    assign sec  = lap_show ? lap_sec  : w_sec;
    assign min  = lap_show ? lap_min  : w_min;
    assign hour = lap_show ? lap_hour : w_hour;

    /* // DB_RUNSTOP
    btn_debounce U_BD_RUN_STOP (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnR),
        .o_btn(w_btn_run_stop)
    );

    // DB_CLEAR
    btn_debounce U_BD_CLEAR (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnL),
        .o_btn(w_btn_clear)
    );

    //DB_MODE
    btn_debounce U_BD_MODE (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnU),
        .o_btn(w_btn_mode)
    );

    //DB_LAP
    btn_debounce U_BD_LAP (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnD),
        .o_btn(w_btn_lap)
    ); */

    // lap ???��
    always @(posedge clk, posedge rst) begin
        if (rst) begin
            lap_show <= 1'b0;
            lap_msec <= 0;
            lap_sec  <= 0;
            lap_min  <= 0;
            lap_hour <= 0;
        end else if (w_clear) begin
            lap_show <= 1'b0;  // clear ?���? lap ?���? ?���?
        end else if (w_btn_lap) begin
            if (lap_show) begin
                lap_show <= 1'b0;  // ?��?�� ?��르면 ?��?�� ?��간으�?
            end else if (w_run_stop) begin
                lap_show <= 1'b1;  // run 중에 ?��르면 �? ?���? ???��
                lap_msec <= w_msec;
                lap_sec  <= w_sec;
                lap_min  <= w_min;
                lap_hour <= w_hour;
            end
        end
    end

    control_unit_stopwatch U_CONTROL_UNIT_STOPWATCH (
        .clk         (clk),
        .rst         (rst),
        .btn_run_stop(w_btn_run_stop),  //run_stop
        .btn_clear   (w_btn_clear),     //clear
        .btn_mode    (w_btn_mode),      //mode
        .run_stop    (w_run_stop_ctrl),
        .clear       (w_clear),
        .mode        (w_mode)
    );

    stopwatch_datapath U_STOPWATCH_DATAPATH (
        .clk       (clk),
        .rst       (rst),
        .run_stop  (w_run_stop),
        .clear     (w_clear),
        .mode      (w_mode),
        .sw_10sec  (sw_10sec),
        .sw_1min   (sw_1min),
        .sw_1hour  (sw_1hour),
        .msec      (w_msec),
        .sec       (w_sec),
        .min       (w_min),
        .hour      (w_hour),
        .timer_done(w_timer_done),
        .led       (led)
    );

endmodule


module stopwatch_datapath #( 
    parameter MSEC_BIT_WIDTH = 7,
    parameter SEC_BIT_WIDTH = 6,  
    parameter MIN_BIT_WIDTH = 6,  
    parameter HOUR_BIT_WIDTH = 5  

)    (
    input clk,
    input rst,
    input run_stop,
    input clear,
    input mode,
    input  sw_10sec,   
    input  sw_1min,   
    input  sw_1hour,   
    output [MSEC_BIT_WIDTH-1:0] msec,
    output [SEC_BIT_WIDTH -1:0] sec,
    output [MIN_BIT_WIDTH -1:0] min,
    output [HOUR_BIT_WIDTH -1:0] hour,
    output  reg timer_done,                            
    output reg [15:0] led                                            
);


    wire w_tick_10ms, w_tick_sec, w_tick_min, w_tick_hour;

//===================================================
            // option
//===================================================
    // ?��?���? ?��?��?�� ?���? ?��리셋 �? ?��?��
    wire [SEC_BIT_WIDTH-1:0]  load_sec   = sw_10sec ? 6'd10 : 6'd0;
    wire [MIN_BIT_WIDTH-1:0]  load_min   = sw_1min ? 6'd1  : 6'd0;
    wire [HOUR_BIT_WIDTH-1:0] load_hour  = sw_1hour ? 5'd1  : 5'd0;
    reg timer;

// ?��?���? �? ?��?��?��?�� 켜져 ?��?���? ???���?(카운?��?��?��) 모드�? ?��?��
    wire is_timer_mode = (sw_10sec || sw_1min || sw_1hour); 

    // ?��?�� ?��간이 0?���? ?��?��
    wire current_time = (hour == 0) && (min == 0) && (sec == 0) && (msec == 0);

    // ???���? 모드?�� ?���? ?��간이 0?�� ?���? 멈추?���? ?��?��
    
    
       always @(posedge clk, posedge rst) begin
            if (rst) begin 
                timer_done <= 1'b0;
            end else begin
                     timer_done <= is_timer_mode && mode && current_time && timer;
            end
        end
    
    wire w_count_enable = run_stop && !timer_done;

    wire load_en =
    clear ||
    (!timer && !run_stop && is_timer_mode);

    // 0?�� ?���? LED �? ?���? ?��?��
    always @(posedge clk, posedge rst) begin
        if (rst || clear) begin
            timer <= 1'b0;
            led   <= 16'h0000;      
        end else begin
            if (run_stop) begin
                timer <= 1'b1; 
            end
            
            // ???���? 모드?���?, ?��?�� 중이?��?���?, ?��간이 0?�� ?��?��?��?�� ?�� LED ?��?��
            if (is_timer_mode && mode && current_time && timer) begin
                led <= 16'hFFFF;       
            end
        end
    end

//==========================================================

    tick_counter #(
    .TIMES(24),
    .BIT_WIDTH(HOUR_BIT_WIDTH)
    )U_HOUR_COUNTER(
    .clk(clk),
    .rst(rst),
    .i_tick(w_tick_hour),
    .clear(clear),
    .mode(mode),
    .load_en(load_en),
    .load_value(load_hour),
    .time_count(hour),
    .o_tick()   
    );
    
    tick_counter #(
    .TIMES(60),
    .BIT_WIDTH(MIN_BIT_WIDTH)
    )U_MMIN_COUNTER(
    .clk(clk),
    .rst(rst),
    .i_tick(w_tick_min),
    .clear(clear),
    .mode(mode),
    .load_en(load_en),
    .load_value(load_min),
    .time_count(min),
    .o_tick(w_tick_hour)   
    );


    tick_counter #(
    .TIMES(60),
    .BIT_WIDTH(SEC_BIT_WIDTH)
    )U_SEC_COUNTER(
    .clk(clk),
    .rst(rst),
    .i_tick(w_tick_sec),
    .clear(clear),
    .mode(mode),
    .load_en(load_en),
    .load_value(load_sec),
    .time_count(sec),
    .o_tick(w_tick_min)   
    );

    tick_counter #(
    .TIMES(100),
    .BIT_WIDTH(MSEC_BIT_WIDTH)
    )U_MSEC_COUNTER(
    .clk(clk),
    .rst(rst),
    .i_tick(w_tick_10ms),
    .clear(clear),
    .mode(mode),
    .load_en(load_en),
    .load_value(7'd0),
    .time_count(msec),
    .o_tick(w_tick_sec)   
    );

    tick_gen_100hz U_TICK_GEN_100HZ(
    .clk(clk),
    .rst(rst),
    .run_stop(w_count_enable),
    .clear(clear),
    .o_tick(w_tick_10ms)  
    );



endmodule

module  tick_counter #(
    parameter TIMES = 100, 
    BIT_WIDTH = 7
)  (
    input clk,
    input rst,
    input i_tick,
    input clear,
    input mode,
    input load_en,
    //input timer_done,
    input [BIT_WIDTH - 1:0] load_value,
    output [BIT_WIDTH - 1:0] time_count,
    output reg o_tick   
);
    reg [$clog2(TIMES)- 1:0] counter_reg;

    assign time_count = counter_reg;

    always@(posedge clk, posedge rst)begin
        if (rst | clear)begin
            counter_reg <= 0;
            o_tick      <= 1'b0;
        end else if (load_en)begin
            counter_reg <= load_value;
            o_tick      <= 1'b0;
        end else begin
            if(mode) begin
                // [?��?��] ?��?��카운?�� 로직 ?��?�� �?�? (먼�? 0 체크 �? 롤오�?)
                if (i_tick) begin
                    if (counter_reg == 0) begin
                        counter_reg <= TIMES - 1;
                        o_tick      <= 1'b1;
                    end else begin
                        counter_reg <= counter_reg - 1;
                        o_tick      <= 1'b0;
                    end
                end else begin
                    o_tick <= 1'b0;
                end
            end else begin 
                //up
                if (i_tick) begin
                    if (counter_reg == TIMES - 1) begin
                        counter_reg <= 0;
                        o_tick      <= 1'b1;
                    end else begin
                        counter_reg <= counter_reg + 1;
                        o_tick      <= 1'b0;
                    end
                end else begin
                    o_tick <= 1'b0;
                end 
            end
        end
    end
endmodule

module tick_gen_100hz(
    input clk,
    input rst,
    input run_stop,
    input clear,
    output reg o_tick   // 100hz tick
);

    parameter F_COUNT = 1_000_000;
    reg [$clog2(F_COUNT)- 1:0] counter_reg;

    always @(posedge clk, posedge rst)begin
        if (rst | clear) begin
            counter_reg <= 0;
            o_tick      <= 1'b0;
        end else begin
            if(run_stop) begin
            counter_reg <= counter_reg + 1;
            if(counter_reg == (F_COUNT -1))begin
                counter_reg <= 0;
                o_tick      <= 1'b1;
            end else begin
                o_tick <= 1'b0;
            end
            end else begin
                // run_stop, o_tick ?�� 1?��?��, run_stop ?�� 0?���? 바�?�면
                // 계속 o_tick ?�� 1�? ?��?�� 경우 ?���?
                o_tick <= 1'b0;
            end
        end
    end
endmodule
