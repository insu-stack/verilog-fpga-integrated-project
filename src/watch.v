`timescale 1ns / 1ps


module watch (
    input clk,
    input rst,
    input btnR,
    input btnL,
    input btnU,
    input btnD,
    input sw_display_mode,
    input sw_control,

    output [6:0] msec,
    output [5:0] sec,
    output [5:0] min,
    output [4:0] hour
);


    //parameter
    parameter MSEC_BIT_WIDTH = 7;
    parameter SEC_BIT_WIDTH = 6;
    parameter MIN_BIT_WIDTH = 6;
    parameter HOUR_BIT_WIDTH = 5;

    wire w_btn_up, w_btn_down, w_btn_left, w_btn_right;
    wire w_up, w_down, w_left, w_right;
    wire w_load, w_set;

    wire [MSEC_BIT_WIDTH-1:0] w_msec;
    wire [ SEC_BIT_WIDTH-1:0] w_sec;
    wire [ MIN_BIT_WIDTH-1:0] w_min;
    wire [HOUR_BIT_WIDTH-1:0] w_hour;

    // datapath ?��간을 출력 ?��?���? ?��보내�?
    assign msec = w_msec;
    assign sec  = w_sec;
    assign min  = w_min;
    assign hour = w_hour;


    assign w_btn_left  = btnL;
    assign w_btn_right = btnR; 
    assign w_btn_up    = btnU;
    assign w_btn_down  = btnD;


    /*-------------------------------------------------------------------------*/
    /*                               datapath                                  */
    /*-------------------------------------------------------------------------*/
 

    watch_datapath U_WATCH_DATAPATH (
        .clk  (clk),
        .rst  (rst),
        .up   (w_up),
        .down (w_down),
        .left (w_left),
        .right(w_right),
        .msec (w_msec),
        .sec  (w_sec),
        .min  (w_min),
        .hour (w_hour),
        .sw_display_mode(sw_display_mode),
        .set(w_set),
        .load(w_load)

    );


    /*-------------------------------------------------------------------------*/
    /*               btn debounce & watch control unit                         */
    /*-------------------------------------------------------------------------*/

  /*  // DB_left
    btn_debounce U_BD_LEFT (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnL),
        .o_btn(w_btn_left)

    );

    // DB_right
    btn_debounce U_BD_RIGHT (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnR),
        .o_btn(w_btn_right)

    );

    //DB_up
    btn_debounce U_BD_UP (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnU),
        .o_btn(w_btn_up)

    );

    //DB_down
    btn_debounce U_BD_DOWN (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnD),
        .o_btn(w_btn_down)

    );
*/
    /*-------------------------------------------------------------------------*/
    /*                              control_unit_watch                         */
    /*-------------------------------------------------------------------------*/

    control_unit_watch U_control_unit_watch (

        .clk       (clk),
        .rst       (rst),
        .btn_up    (w_btn_up),     //btn_UP
        .btn_down  (w_btn_down),   //btn_DOWN
        .btn_left  (w_btn_left),   //btn_LEFT
        .btn_right (w_btn_right),  //btn_RIGHT
        .up        (w_up),         //signl up
        .down      (w_down),       //signl down
        .left      (w_left),       //signl left
        .right     (w_right),      //signl right
        .set       (w_set),
        .load      (w_load),
        .sw_control(sw_control)
    );



    /* tick_counter_watch #(
        .TIMES(100),
        .BIT_WIDTH(7)
    ) U_MSEC_COUNTER_watch (
        .clk       (clk),
        .rst       (rst),
        .i_tick    (w_tick_10ms),
        .up        (up),
        .down      (down),
        .time_count(msec),
        .o_tick    (w_tick_sec)
    );

    tick_gen_100hz_watch U_TICK_GEN_100HZ_watch (
        .clk   (clk),
        .rst   (rst),
        .o_tick(w_tick_10ms)
    ); */

endmodule



module watch_datapath #(
    parameter MSEC_BIT_WIDTH = 7,
    parameter SEC_BIT_WIDTH  = 6,
    parameter MIN_BIT_WIDTH  = 6,
    parameter HOUR_BIT_WIDTH = 5

) (
    input clk,
    input rst,
    input right,
    input left,
    input up,
    input down,
    input sw_display_mode,
    input set,
    input load,
    output [MSEC_BIT_WIDTH-1:0] msec,
    output [SEC_BIT_WIDTH -1:0] sec,
    output [MIN_BIT_WIDTH -1:0] min,
    output [HOUR_BIT_WIDTH -1:0] hour
);


    wire w_tick_10ms, w_tick_sec, w_tick_min, w_tick_hour;

    // watch_datapath ?��
    reg [3:0] sel_reg;  // [0]: msec, [1]: sec, [2]: min, [3]: hour

    always @(posedge clk, posedge rst) begin
        if (rst) sel_reg <= 3'b001;
        else begin
            if (left)
                //?��?�� ( sec > min > hour > sec)
                sel_reg <= {
                    sel_reg[2:0], sel_reg[3]
                };
            else if (right)
                //?��?�� ( sec > hour > min > sec)
                sel_reg <= {
                    sel_reg[0], sel_reg[3:1]
                };
        end
    end


    // up/down ?�� ?��?�� 카운?��?�� +1 / +10 ?���? 보낼�?
    reg w_hour_up, w_hour_down, w_hour_up10, w_hour_down10;
    reg w_min_up, w_min_down, w_min_up10, w_min_down10;
    reg w_sec_up, w_sec_down, w_sec_up10, w_sec_down10;
    reg w_msec_up, w_msec_down, w_msec_up10, w_msec_down10;

    always @(*) begin
        // 기본�?: ?���? 0 (?���? 방�?)
        w_hour_up = 1'b0;
        w_hour_down = 1'b0;
        w_hour_up10 = 1'b0;
        w_hour_down10 = 1'b0;
        w_min_up = 1'b0;
        w_min_down = 1'b0;
        w_min_up10 = 1'b0;
        w_min_down10 = 1'b0;
        w_sec_up = 1'b0;
        w_sec_down = 1'b0;
        w_sec_up10 = 1'b0;
        w_sec_down10 = 1'b0;
        w_msec_up = 1'b0;
        w_msec_down = 1'b0;
        w_msec_up10 = 1'b0;
        w_msec_down10 = 1'b0;

        if (sw_display_mode == 1'b1) begin  // ?��:�? ?���?
            w_hour_up10   = up & sel_reg[3];
            w_hour_down10 = down & sel_reg[3];
            w_hour_up     = up & sel_reg[2];
            w_hour_down   = down & sel_reg[2];
            w_min_up10    = up & sel_reg[1];
            w_min_down10  = down & sel_reg[1];
            w_min_up      = up & sel_reg[0];
            w_min_down    = down & sel_reg[0];
        end else begin  // �?:msec ?���?
            w_sec_up10    = up & sel_reg[3];
            w_sec_down10  = down & sel_reg[3];
            w_sec_up      = up & sel_reg[2];
            w_sec_down    = down & sel_reg[2];
            w_msec_up10   = up & sel_reg[1];
            w_msec_down10 = down & sel_reg[1];
            w_msec_up     = up & sel_reg[0];
            w_msec_down   = down & sel_reg[0];
        end
    end

    tick_counter_watch #(
        .TIMES(24),
        .BIT_WIDTH(HOUR_BIT_WIDTH),
        .INIT(12)
    ) U_HOUR_COUNTER_watch (
        .up(w_hour_up),  //signl up
        .up10(w_hour_up10),
        .down(w_hour_down),  //signl down
        .down10(w_hour_down10),
        .load(load),
        .clk(clk),
        .rst(rst),
        .i_tick(w_tick_hour),
        .time_count(hour),
        .o_tick()
    );

    tick_counter_watch #(
        .TIMES(60),
        .BIT_WIDTH(MIN_BIT_WIDTH),
        .INIT(0)
    ) U_MMIN_COUNTER_watch (
        .clk(clk),
        .rst(rst),
        .up(w_min_up),
        .up10(w_min_up10),  //signl up
        .down(w_min_down),  //signl down
        .down10(w_min_down10),
        .load(load),
        .i_tick(w_tick_min),
        .time_count(min),
        .o_tick(w_tick_hour)
    );


    tick_counter_watch #(
        .TIMES(60),
        .BIT_WIDTH(SEC_BIT_WIDTH),
        .INIT(0)
    ) U_SEC_COUNTER_watch (
        .clk(clk),
        .rst(rst),
        .up(w_sec_up),  //signl up
        .up10(w_sec_up10),
        .down(w_sec_down),  //signl down
        .down10(w_sec_down10),
        .load(load),
        .i_tick(w_tick_sec),
        .time_count(sec),
        .o_tick(w_tick_min)
    );

    tick_counter_watch #(
        .TIMES(100),
        .BIT_WIDTH(MSEC_BIT_WIDTH),
        .INIT(0)
    ) U_MSEC_COUNTER_watch (
        .clk(clk),
        .rst(rst),
        .up(w_msec_up),  //signl up
        .up10(w_msec_up10),
        .down(w_msec_down),  //signl down
        .down10(w_msec_down10),
        .load(load),
        .i_tick(w_tick_10ms),
        .time_count(msec),
        .o_tick(w_tick_sec)
    );

    tick_gen_100hz_watch U_TICK_GEN_100HZ_watch (
        .clk(clk),
        .rst(rst),
        .set(set),
        .o_tick(w_tick_10ms)
    );

endmodule

/*-------------------------------------------------------------------------*/
/*                         tick counter & tick_gen                         */
/*-------------------------------------------------------------------------*/



module tick_counter_watch #(
    parameter TIMES = 11,
    BIT_WIDTH = 7,
    INIT = 0
) (
    input                      clk,
    input                      rst,
    input                      i_tick,
    input                      up,
    input                      up10,
    input                      down,
    input                      down10,
    input                      load,
    input                      set,
    output     [BIT_WIDTH-1:0] time_count,
    output reg                 o_tick
);

    reg [$clog2(TIMES)-1 : 0] counter_reg;

    assign time_count = counter_reg;

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            counter_reg <= 0;
            o_tick <= 0;

        end else if (load) begin  // [추�?]
            counter_reg <= INIT;
            o_tick <= 0;


        end else begin
            if (i_tick) begin
                counter_reg <= counter_reg + 1;
                if (counter_reg == TIMES - 1) begin
                    counter_reg <= 0;
                    o_tick <= 1;
                end else begin
                    o_tick <= 1'b0;
                end
            end else if (up) begin
                o_tick <= 1'b0;


                counter_reg <= counter_reg + 1;
                if (counter_reg == TIMES - 1) counter_reg <= 0;
            end else if (down) begin
                o_tick <= 1'b0;
                counter_reg <= counter_reg - 1;
                if (counter_reg == 0) counter_reg <= TIMES - 1;
            end else if (up10) begin  // +10 (?��?���? ?�� 바�??)
                o_tick <= 1'b0;
                if (counter_reg + 10 > TIMES - 1)
                    counter_reg <= counter_reg % 10;  // 바�?? �?: 21 -> 01
                else counter_reg <= counter_reg + 10;
            end else if (down10) begin  // -10 (?��?���? ?�� 바�??)
                o_tick <= 1'b0;
                if (counter_reg < 10) begin
                    if (counter_reg + TIMES / 10 * 10 > TIMES - 1)
                        counter_reg <= counter_reg + TIMES/10*10 - 10;  // 04 -> 24 ?��?�� -> 14
                    else
                        counter_reg <= counter_reg + TIMES/10*10;       // 02 -> 22
                end else counter_reg <= counter_reg - 10;
            end else begin  // ?�� ?��?�� 추�?
                o_tick <= 1'b0;
            end
        end
    end
endmodule

module tick_gen_100hz_watch (
    input      clk,
    input      rst,
    input      set,
    output reg o_tick
);

    // 100Mhz -> 100HZ
    parameter F_COUNT = 100_000_000 / 100;
    reg [$clog2(F_COUNT)-1:0] counter_reg;



    always @(posedge clk, posedge rst) begin
        if (rst | set) begin
            counter_reg <= 0;
            o_tick <= 1'b0;
        end else begin
            counter_reg <= counter_reg + 1;
            if (counter_reg == (F_COUNT - 1)) begin
                o_tick <= 1'b1;
                counter_reg <= 0;
            end else begin
                o_tick <= 1'b0;
            end
        end
    end

endmodule

/*tick _counter*/
