`timescale 1ns / 1ps

module TOP (
    input              clk,
    input              rst,
    input              btnR,
    input              btnL,
    input              btnU,
    input              btnD,
    input              sw_10sec,         // timer 10sec
    input              sw_1min,          // timer 1min
    input              sw_1hour,         // timer 1hour
    input              sw_mode,          // 0: watch, 1: stopwatch
    input              sw_display_mode,  // h/m <-> m/s
    input              sw_control,       // time control
    input              sw_sensor,        // sw[3] 1: sr04
    input              sw_dht11,         // sw[4] 1: dht11
    input              sw_uart,          // sw[5] (control_unit에 연결하면 사용)
    input              echo,
    input              rx,
    output             tx,
    output      [ 3:0] fnd_com,
    output      [ 7:0] fnd_font,
    output      [15:0] led,
    inout  wire        dht11_data,
    output             trig
);

    // dht11
    wire [15:0] w_dht_temp, w_dht_humi;
    wire        w_dht_valid;
    wire        w_dht11_start;
    wire        w_dht11_btnU;

    // sr04
    wire [12:0] w_distance;
    wire        w_sr04_start;     // [수정] sr04_btnR과 분리
    wire        w_sr04_clear;     // [수정] 선언 추가 (사용 안 함)
    wire        w_sr04_mode;      // [수정] fnd_mux 출력 받을 wire

    // 공용
    wire        w_us_tick;
    wire        w_display_mode;

    // control_unit 출력 (버튼 분배)
    wire watch_btnR,     watch_btnL,     watch_btnU,     watch_btnD;
    wire stopwatch_btnR, stopwatch_btnL, stopwatch_btnU, stopwatch_btnD;
    wire sr04_btnR,      sr04_btnL,      sr04_btnU,      sr04_btnD;

    // stopwatch output
    wire [6:0] sw_msec;
    wire [5:0] sw_sec;
    wire [5:0] sw_min;
    wire [4:0] sw_hour;

    // watch output
    wire [6:0] watch_msec;
    wire [5:0] watch_sec;
    wire [5:0] watch_min;
    wire [4:0] watch_hour;

    // fnd로 갈 값
    wire [6:0] w_msec;
    wire [5:0] w_sec;
    wire [5:0] w_min;
    wire [4:0] w_hour;

    // uart
    wire [7:0] w_rx_pop_data;
    wire       w_rx_empty, w_rx_pop;
    wire       w_tx_push, w_tx_full;
    wire [7:0] w_tx_data;


    dht11_controller U_DHT11_CONTROLLER (
        .clk        (clk),
        .rst        (rst),
        .us_tick    (w_us_tick),
        .dht11_start(w_dht11_start),
        .valid      (w_dht_valid),
        .humidity   (w_dht_humi),
        .temperature(w_dht_temp),
        .dht11_io   (dht11_data)
    );

    sr04_cntr U_SR04_CNTL (
        .clk       (clk),
        .rst       (rst),
        .clear     (w_sr04_clear),   // [수정] tick_gen_us에 연결하지 않음
        .sr04_start(w_sr04_start),   // [수정] control_unit의 sr04_start
        .echo      (echo),
        .us_tick   (w_us_tick),
        .trig      (trig),
        .distance  (w_distance)
    );

    control_unit U_CONTROL_UNIT (
        .clk            (clk),
        .rst            (rst),
        .btnR           (btnR),
        .btnL           (btnL),
        .btnU           (btnU),
        .btnD           (btnD),
        .sw_mode        (sw_mode),
        .sw_display_mode(sw_display_mode),
        .sw_control     (sw_control),
        .sw_sensor      (sw_sensor),
        .sw_dht11       (sw_dht11),

        .rx_empty       (w_rx_empty),
        .rx_pop_data    (w_rx_pop_data),
        .rx_pop         (w_rx_pop),

        .watch_msec     (watch_msec),
        .watch_sec      (watch_sec),
        .watch_min      (watch_min),
        .watch_hour     (watch_hour),

        .stopwatch_msec (sw_msec),
        .stopwatch_sec  (sw_sec),
        .stopwatch_min  (sw_min),
        .stopwatch_hour (sw_hour),

        .distance       (w_distance),
        .humidity       (w_dht_humi),
        .temperature    (w_dht_temp),

        .tx_full        (w_tx_full),
        .tx_push        (w_tx_push),
        .tx_data        (w_tx_data),

        .sr04_start     (w_sr04_start),   // [수정] sr04_btnR -> w_sr04_start
        .dht11_btnR     (w_dht11_start),
        .dht11_btnU     (w_dht11_btnU),

        .watch_btnR     (watch_btnR),
        .watch_btnL     (watch_btnL),
        .watch_btnU     (watch_btnU),
        .watch_btnD     (watch_btnD),

        .stopwatch_btnR (stopwatch_btnR),
        .stopwatch_btnL (stopwatch_btnL),
        .stopwatch_btnU (stopwatch_btnU),
        .stopwatch_btnD (stopwatch_btnD),

        .sr04_btnR      (sr04_btnR),
        .sr04_btnL      (sr04_btnL),
        .sr04_btnU      (sr04_btnU),
        .sr04_btnD      (sr04_btnD)
    );

    uart U_UART (
        .clk         (clk),
        .rst         (rst),
        .rx          (rx),
        .fifo_rx_pop (w_rx_pop),
        .tx_push     (w_tx_push),
        .tx_push_data(w_tx_data),
        .tx          (tx),
        .rx_pop_data (w_rx_pop_data),
        .rx_empty    (w_rx_empty),
        .tx_full     (w_tx_full)
    );

    watch U_WATCH (
        .clk            (clk),
        .rst            (rst),
        .btnR           (watch_btnR),
        .btnL           (watch_btnL),
        .btnU           (watch_btnU),
        .btnD           (watch_btnD),
        .sw_display_mode(sw_display_mode),
        .sw_control     (sw_control),
        .msec           (watch_msec),
        .sec            (watch_sec),
        .min            (watch_min),
        .hour           (watch_hour)
    );

    stopwatch U_STOPWATCH (
        .clk            (clk),
        .rst            (rst),
        .btnR           (stopwatch_btnR),
        .btnL           (stopwatch_btnL),
        .btnU           (stopwatch_btnU),
        .btnD           (stopwatch_btnD),
        .sw_10sec       (sw_10sec),
        .sw_1min        (sw_1min),
        .sw_1hour       (sw_1hour),
        .sw_display_mode(sw_display_mode),
        .msec           (sw_msec),
        .sec            (sw_sec),
        .min            (sw_min),
        .hour           (sw_hour),
        .led            (led)
    );

    fnd_mux U_FND_MUX (
        .sw_mode        (sw_mode),
        .sw_sensor      (sw_sensor),
        .sw_dht11       (sw_dht11),
        .watch_msec     (watch_msec),
        .watch_sec      (watch_sec),
        .watch_min      (watch_min),
        .watch_hour     (watch_hour),
        .sw_msec        (sw_msec),
        .sw_sec         (sw_sec),
        .sw_min         (sw_min),
        .sw_hour        (sw_hour),
        // dht11
        .sw_display_mode(sw_display_mode),
        .dht_temp       (w_dht_temp[15:8]),
        .dht_humi       (w_dht_humi[15:8]),
        .display_mode   (w_display_mode),
        // sr04
        .sr04_distance  (w_distance),
        .sr04_mode      (w_sr04_mode),     // [수정] sw_sensor -> w_sr04_mode (출력이라 wire로)

        .msec           (w_msec),
        .sec            (w_sec),
        .min            (w_min),
        .hour           (w_hour)
    );

    fnd_controller U_FND_CNTL (
        .clk            (clk),
        .rst            (rst),
        .sw_display_mode(w_display_mode),  // [수정] 스위치 직접 말고 fnd_mux 출력
        .msec           (w_msec),
        .sec            (w_sec),
        .min            (w_min),
        .hour           (w_hour),
        .distance       ({1'b0, w_distance}),  // [추가] 거리 000.0 표시용
        .dist_mode      (w_sr04_mode),         // [추가]
        .fnd_com        (fnd_com),
        .fnd_font       (fnd_font)
    );

    // us tick: dht11, sr04 공용 -> clear 걸지 않음
    tick_gen_us U_TICK_GEN_US (
        .clk    (clk),
        .rst    (rst),
        .clear  (1'b0),                    // [수정] sr04 clear로 멈추면 dht11도 멈춤
        .us_tick(w_us_tick)
    );

endmodule


module tick_gen_us (
    input      clk,
    input      rst,
    input      clear,
    output reg us_tick
);

    parameter FREQ = 100_000_000 / 1_000_000;
    reg [$clog2(FREQ)-1:0] counter_reg;

    always @(posedge clk, posedge rst) begin
        if (rst | clear) begin
            counter_reg <= 0;
            us_tick     <= 0;
        end else begin
            counter_reg <= counter_reg + 1;
            if (counter_reg == (FREQ - 1)) begin
                counter_reg <= 0;
                us_tick     <= 1'b1;
            end else begin
                us_tick <= 1'b0;
            end
        end
    end

endmodule