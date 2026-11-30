`timescale 1ns / 1ps

module control_unit (
    input         clk,
    input         rst,
    input         btnR,
    input         btnL,
    input         btnU,
    input         btnD,
    input         sw_mode,          // 0: watch, 1: stopwatch
    input         sw_display_mode,  // h/m <-> m/s
    input         sw_control,       // time control
    input         sw_sensor,        // 1: sr04
    input         sw_dht11,         // 1: dht11

    // UART RX
    input         rx_empty,         // uart.rx_empty (1 = 데이터 있음)
    input  [ 7:0] rx_pop_data,
    output        rx_pop,

    // watch 값
    input  [ 6:0] watch_msec,
    input  [ 5:0] watch_sec,
    input  [ 5:0] watch_min,
    input  [ 4:0] watch_hour,

    // stopwatch 값
    input  [ 6:0] stopwatch_msec,
    input  [ 5:0] stopwatch_sec,
    input  [ 5:0] stopwatch_min,
    input  [ 4:0] stopwatch_hour,

    // 센서 값
    input  [12:0] distance,         // mm (0.1cm), 8191 = 에러
    input  [15:0] humidity,         // [15:8] 정수, [7:0] 소수
    input  [15:0] temperature,      // [15:8] 정수, [7:0] 소수

    // UART TX
    input         tx_full,
    output        tx_push,
    output [ 7:0] tx_data,

    // 센서 제어 (1클럭 펄스)
    output        sr04_start,
    output        dht11_btnR,       // dht11 측정 시작
    output        dht11_btnU,       // dht11 모드에서 btnU/'u'

    output        watch_btnR,
    output        watch_btnL,
    output        watch_btnU,
    output        watch_btnD,

    output        stopwatch_btnR,
    output        stopwatch_btnL,
    output        stopwatch_btnU,
    output        stopwatch_btnD,

    output        sr04_btnR,
    output        sr04_btnL,
    output        sr04_btnU,
    output        sr04_btnD
);

    // ---------------- wire ----------------
    wire w_btnR_bdb, w_btnL_bdb, w_btnU_bdb, w_btnD_bdb;
    wire run_stop, clear, mode;                // UART 'r', 'c', 'u'
    wire [3:0] w_bin;

    wire w_cmd_s, w_cmd_w, w_cmd_t, w_cmd_d;   // 값 읽기
    wire w_cmd_a, w_cmd_b;                     // 측정 시작

    // ---------------- debounce ----------------
    btn_debounce U_BD_LEFT (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnL),
        .o_btn(w_btnL_bdb)
    );
    btn_debounce U_BD_RIGHT (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnR),
        .o_btn(w_btnR_bdb)
    );
    btn_debounce U_BD_UP (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnU),
        .o_btn(w_btnU_bdb)
    );
    btn_debounce U_BD_DOWN (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btnD),
        .o_btn(w_btnD_bdb)
    );

    // ---------------- mode select ----------------
    // 센서 > stopwatch/watch, 센서 둘 다 켜지면 watch
    wire both_sensor     =  sw_sensor & sw_dht11;
    wire w_sel_dht11     =  sw_dht11  & ~sw_sensor;
    wire w_sel_sr04      =  sw_sensor & ~sw_dht11;
    wire w_sel_stopwatch = ~sw_sensor & ~sw_dht11 &  sw_mode;
    wire w_sel_watch     =  both_sensor | (~sw_sensor & ~sw_dht11 & ~sw_mode);

    // =====================================================================
    //  규칙
    //   - 버튼        : 현재 선택된 모드에서만 동작
    //   - UART 명령   : 모드와 상관없이 항상 동작
    //       r / c / u  -> stopwatch run_stop / clear / mode
    //       a          -> dht11 측정 시작
    //       b          -> sr04  측정 시작
    //       s / w / t / d -> stopwatch / watch / dht11 / sr04 값 출력
    // =====================================================================

    // ---------------- 센서 start ----------------
    assign dht11_btnR = w_cmd_a | (w_sel_dht11 & w_btnR_bdb);   // 'a' or dht11 모드 btnR
    assign sr04_start = w_cmd_b | (w_sel_sr04  & w_btnR_bdb);   // 'b' or sr04  모드 btnR
    assign dht11_btnU = w_sel_dht11 & w_btnU_bdb;

    // ---------------- 값 출력 명령 ----------------
    // 's','w','t','d' : 모드 상관없이
    // btnU            : 센서 모드일 때 그 센서 값 출력
    wire w_send_s = w_cmd_s;
    wire w_send_w = w_cmd_w;
    wire w_send_t = w_cmd_t | (w_sel_dht11 & w_btnU_bdb);
    wire w_send_d = w_cmd_d | (w_sel_sr04  & w_btnU_bdb);

    // ---------------- stopwatch: 버튼(모드일 때만) | UART(항상) ----------------
    wire w_sw_btnR, w_sw_btnL, w_sw_btnU;   // 모드로 걸러진 버튼

    // ---------------- button routing (mux) ----------------
    // watch
    btn_mux_2x1 U_WATCH_R_MUX (
        .sel    (w_sel_watch),
        .in0    (1'b0),
        .in1    (w_btnR_bdb),
        .mux_out(watch_btnR)
    );
    btn_mux_2x1 U_WATCH_L_MUX (
        .sel    (w_sel_watch),
        .in0    (1'b0),
        .in1    (w_btnL_bdb),
        .mux_out(watch_btnL)
    );
    btn_mux_2x1 U_WATCH_U_MUX (
        .sel    (w_sel_watch),
        .in0    (1'b0),
        .in1    (w_btnU_bdb),
        .mux_out(watch_btnU)
    );
    btn_mux_2x1 U_WATCH_D_MUX (
        .sel    (w_sel_watch),
        .in0    (1'b0),
        .in1    (w_btnD_bdb),
        .mux_out(watch_btnD)
    );

    // stopwatch: 버튼은 mux로 걸러서, UART r/c/u는 mux 뒤에서 OR (모드 무관)
    btn_mux_2x1 U_STOPWATCH_R_MUX (
        .sel    (w_sel_stopwatch),
        .in0    (1'b0),
        .in1    (w_btnR_bdb),
        .mux_out(w_sw_btnR)
    );
    btn_mux_2x1 U_STOPWATCH_L_MUX (
        .sel    (w_sel_stopwatch),
        .in0    (1'b0),
        .in1    (w_btnL_bdb),
        .mux_out(w_sw_btnL)
    );
    btn_mux_2x1 U_STOPWATCH_U_MUX (
        .sel    (w_sel_stopwatch),
        .in0    (1'b0),
        .in1    (w_btnU_bdb),
        .mux_out(w_sw_btnU)
    );

    assign stopwatch_btnR = w_sw_btnR | run_stop;   // 'r'
    assign stopwatch_btnL = w_sw_btnL | clear;      // 'c'
    assign stopwatch_btnU = w_sw_btnU | mode;       // 'u'
    btn_mux_2x1 U_STOPWATCH_D_MUX (
        .sel    (w_sel_stopwatch),
        .in0    (1'b0),
        .in1    (w_btnD_bdb),
        .mux_out(stopwatch_btnD)
    );

    // sr04
    btn_mux_2x1 U_SR04_R_MUX (
        .sel    (w_sel_sr04),
        .in0    (1'b0),
        .in1    (w_btnR_bdb),
        .mux_out(sr04_btnR)
    );
    btn_mux_2x1 U_SR04_L_MUX (
        .sel    (w_sel_sr04),
        .in0    (1'b0),
        .in1    (w_btnL_bdb),
        .mux_out(sr04_btnL)
    );
    btn_mux_2x1 U_SR04_U_MUX (
        .sel    (w_sel_sr04),
        .in0    (1'b0),
        .in1    (w_btnU_bdb),
        .mux_out(sr04_btnU)
    );
    btn_mux_2x1 U_SR04_D_MUX (
        .sel    (w_sel_sr04),
        .in0    (1'b0),
        .in1    (w_btnD_bdb),
        .mux_out(sr04_btnD)
    );

    // ---------------- UART 명령 해석 ----------------
    ascii_decoder U_ASCII (
        .clk     (clk),
        .rst     (rst),
        .enable  (rx_empty),
        .ascii   (rx_pop_data),
        .bin     (w_bin),
        .pop     (rx_pop),
        .run_stop(run_stop),
        .clear   (clear),
        .mode    (mode),
        .cmd_s   (w_cmd_s),
        .cmd_w   (w_cmd_w),
        .cmd_t   (w_cmd_t),
        .cmd_d   (w_cmd_d),
        .cmd_a   (w_cmd_a),
        .cmd_b   (w_cmd_b)
    );

    // ---------------- 값 → UART 문자열 ----------------
    sender U_SENDER (
        .clk           (clk),
        .rst           (rst),
        .cmd_s         (w_send_s),
        .cmd_w         (w_send_w),
        .cmd_t         (w_send_t),
        .cmd_d         (w_send_d),

        .full          (tx_full),

        .watch_msec    (watch_msec),
        .watch_sec     (watch_sec),
        .watch_min     (watch_min),
        .watch_hour    (watch_hour),

        .stopwatch_msec(stopwatch_msec),
        .stopwatch_sec (stopwatch_sec),
        .stopwatch_min (stopwatch_min),
        .stopwatch_hour(stopwatch_hour),

        .distance      (distance / 10),       // mm → cm
        .humidity      (humidity[15:8]),      // 정수부
        .temperature   (temperature[15:8]),   // 정수부

        .push          (tx_push),
        .data          (tx_data)
    );

endmodule


module sender (
    input            clk,
    input            rst,
    input            cmd_s,
    input            cmd_w,
    input            cmd_t,
    input            cmd_d,
    input            full,

    input      [6:0] watch_msec,
    input      [5:0] watch_sec,
    input      [5:0] watch_min,
    input      [4:0] watch_hour,

    input      [6:0] stopwatch_msec,
    input      [5:0] stopwatch_sec,
    input      [5:0] stopwatch_min,
    input      [4:0] stopwatch_hour,

    input      [8:0] distance,       // cm
    input      [7:0] humidity,
    input      [7:0] temperature,

    output reg       push,
    output reg [7:0] data
);

    // ---------------- 스냅샷 ----------------
    reg [4:0] snap_hour;
    reg [5:0] snap_min, snap_sec;
    reg [6:0] snap_msec;
    reg [8:0] snap_dist;
    reg [7:0] snap_hum, snap_temp;

    // ---------------- 송신 제어 ----------------
    reg [1:0] sel;      // 0: stopwatch, 1: watch, 2: distance, 3: dht11
    reg       busy;
    reg [4:0] idx;      // 몇 번째 글자 (최대 30글자라 5비트)
    reg [4:0] len;      // 총 글자 수
    reg [7:0] ch;       // 지금 보낼 글자

    // ---------------- 숫자 → ASCII ('0' = 8'h30) ----------------
    wire [7:0] hour10  = snap_hour / 10       + 8'h30;
    wire [7:0] hour1   = snap_hour % 10       + 8'h30;
    wire [7:0] min10   = snap_min  / 10       + 8'h30;
    wire [7:0] min1    = snap_min  % 10       + 8'h30;
    wire [7:0] sec10   = snap_sec  / 10       + 8'h30;
    wire [7:0] sec1    = snap_sec  % 10       + 8'h30;
    wire [7:0] msec10  = snap_msec / 10       + 8'h30;
    wire [7:0] msec1   = snap_msec % 10       + 8'h30;
    wire [7:0] dist100 = snap_dist / 100      + 8'h30;
    wire [7:0] dist10  = snap_dist / 10 % 10  + 8'h30;
    wire [7:0] dist1   = snap_dist % 10       + 8'h30;
    wire [7:0] temp10  = snap_temp / 10       + 8'h30;
    wire [7:0] temp1   = snap_temp % 10       + 8'h30;
    wire [7:0] hum10   = snap_hum  / 10       + 8'h30;
    wire [7:0] hum1    = snap_hum  % 10       + 8'h30;

    // ---------------- idx → 글자 ----------------
    always @(*) begin
        ch = " ";
        case (sel)
            0: begin                    // "stopwatch HH:MM:SS:CC\r\n" (23글자)
                case (idx)
                    0:  ch = "s";
                    1:  ch = "t";
                    2:  ch = "o";
                    3:  ch = "p";
                    4:  ch = "w";
                    5:  ch = "a";
                    6:  ch = "t";
                    7:  ch = "c";
                    8:  ch = "h";
                    9:  ch = " ";
                    10: ch = hour10;
                    11: ch = hour1;
                    12: ch = ":";
                    13: ch = min10;
                    14: ch = min1;
                    15: ch = ":";
                    16: ch = sec10;
                    17: ch = sec1;
                    18: ch = ":";
                    19: ch = msec10;
                    20: ch = msec1;
                    21: ch = 8'h0D;     // \r
                    22: ch = 8'h0A;     // \n
                endcase
            end
            1: begin                    // "watch HH:MM:SS:CC\r\n" (19글자)
                case (idx)
                    0:  ch = "w";
                    1:  ch = "a";
                    2:  ch = "t";
                    3:  ch = "c";
                    4:  ch = "h";
                    5:  ch = " ";
                    6:  ch = hour10;
                    7:  ch = hour1;
                    8:  ch = ":";
                    9:  ch = min10;
                    10: ch = min1;
                    11: ch = ":";
                    12: ch = sec10;
                    13: ch = sec1;
                    14: ch = ":";
                    15: ch = msec10;
                    16: ch = msec1;
                    17: ch = 8'h0D;
                    18: ch = 8'h0A;
                endcase
            end
            2: begin                    // "distance 123cm\r\n" (16글자)
                case (idx)
                    0:  ch = "d";
                    1:  ch = "i";
                    2:  ch = "s";
                    3:  ch = "t";
                    4:  ch = "a";
                    5:  ch = "n";
                    6:  ch = "c";
                    7:  ch = "e";
                    8:  ch = " ";
                    9:  ch = dist100;
                    10: ch = dist10;
                    11: ch = dist1;
                    12: ch = "c";
                    13: ch = "m";
                    14: ch = 8'h0D;
                    15: ch = 8'h0A;
                endcase
            end
            3: begin                    // "humidity 60% temperature 25C\r\n" (30글자)
                case (idx)
                    0:  ch = "h";
                    1:  ch = "u";
                    2:  ch = "m";
                    3:  ch = "i";
                    4:  ch = "d";
                    5:  ch = "i";
                    6:  ch = "t";
                    7:  ch = "y";
                    8:  ch = " ";
                    9:  ch = hum10;
                    10: ch = hum1;
                    11: ch = "%";
                    12: ch = " ";
                    13: ch = "t";
                    14: ch = "e";
                    15: ch = "m";
                    16: ch = "p";
                    17: ch = "e";
                    18: ch = "r";
                    19: ch = "a";
                    20: ch = "t";
                    21: ch = "u";
                    22: ch = "r";
                    23: ch = "e";
                    24: ch = " ";
                    25: ch = temp10;
                    26: ch = temp1;
                    27: ch = "C";
                    28: ch = 8'h0D;
                    29: ch = 8'h0A;
                endcase
            end
        endcase
    end

    // ---------------- 스냅샷 + 한 글자씩 push ----------------
    always @(posedge clk, posedge rst) begin
        if (rst) begin
            push <= 0; data <= 0;
            busy <= 0; idx <= 0; len <= 0; sel <= 0;
            snap_hour <= 0; snap_min <= 0; snap_sec <= 0; snap_msec <= 0;
            snap_dist <= 0; snap_hum <= 0; snap_temp <= 0;
        end else begin
            push <= 0;

            if (!busy) begin
                idx <= 0;
                if (cmd_s) begin
                    snap_hour <= stopwatch_hour; snap_min  <= stopwatch_min;
                    snap_sec  <= stopwatch_sec;  snap_msec <= stopwatch_msec;
                    sel <= 0; len <= 23; busy <= 1;     // 10 + 13
                end else if (cmd_w) begin
                    snap_hour <= watch_hour; snap_min  <= watch_min;
                    snap_sec  <= watch_sec;  snap_msec <= watch_msec;
                    sel <= 1; len <= 19; busy <= 1;     //  6 + 13
                end else if (cmd_d) begin
                    snap_dist <= distance;
                    sel <= 2; len <= 16; busy <= 1;     //  9 + 7
                end else if (cmd_t) begin
                    snap_temp <= temperature; snap_hum <= humidity;
                    sel <= 3; len <= 30; busy <= 1;     // 9 + 4 + 12 + 5
                end

            end else if (!full && !push) begin
                push <= 1;
                data <= ch;
                if (idx == len - 1) busy <= 0;
                else                idx  <= idx + 1;
            end
        end
    end

endmodule


module btn_mux_2x1 (
    input  sel,
    input  in0,
    input  in1,
    output mux_out
);
    assign mux_out = (sel) ? in1 : in0;
endmodule