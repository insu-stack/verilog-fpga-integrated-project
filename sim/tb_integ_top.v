`timescale 1ns / 1ps
// ============================================================================
//  tb_integ_top : 2차 세션 통합 검증 (TOP 전체)
//
//   [UART 명령 경로]  I1~I12 : r c u w s a t b d, 알 수 없는 문자, 송신 중(busy) 새 명령
//   [모드 전환]       I13~I18 : 스위치 모드별 버튼 격리, 센서 스위치 동시 ON, 모드 무관 UART
//
//  - PC 역할 : rx로 9600 bps 문자 송신, tx를 받아 한 줄씩 복원해 기대 문자열과 비교
//  - DHT11 센서 모델(응답 + 40 bit), HC-SR04 echo 모델 포함
//  - self-checking : 각 항목 PASS / FAIL, 마지막에 합계
//  - 실제 시간 시뮬레이션, 약 330 ms (Tcl 콘솔 : run all, 수 분 소요)
//  - sr04_cntr 안의 ila_0 때문에 "ila_0 모듈 없음" 오류가 나면 ila_0_stub.v를
//    Simulation Sources에만 추가
// ============================================================================
module tb_integ_top;

    // ------------------------------------------------------------------
    // clock / reset
    // ------------------------------------------------------------------
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;                          // 100 MHz

    // ------------------------------------------------------------------
    // 보드 입력
    // ------------------------------------------------------------------
    reg btnR = 0, btnL = 0, btnU = 0, btnD = 0;
    reg sw_10sec = 0, sw_1min = 0, sw_1hour = 0;
    reg sw_mode = 0, sw_display_mode = 0, sw_control = 0;
    reg sw_sensor = 0, sw_dht11 = 0, sw_uart = 0;
    reg rx_r = 1'b1;
    reg echo_r = 1'b0;

    wire        tx, trig;
    wire [3:0]  fnd_com;
    wire [7:0]  fnd_font;
    wire [15:0] led;
    wire        dht11_data;

    // DHT11 단선 : 풀업 + 센서 open-drain
    pullup (dht11_data);
    reg sensor_low = 1'b0;
    assign dht11_data = sensor_low ? 1'b0 : 1'bz;

    // ------------------------------------------------------------------
    // DUT
    // ------------------------------------------------------------------
    TOP dut (
        .clk            (clk),
        .rst            (rst),
        .btnR           (btnR),
        .btnL           (btnL),
        .btnU           (btnU),
        .btnD           (btnD),
        .sw_10sec       (sw_10sec),
        .sw_1min        (sw_1min),
        .sw_1hour       (sw_1hour),
        .sw_mode        (sw_mode),
        .sw_display_mode(sw_display_mode),
        .sw_control     (sw_control),
        .sw_sensor      (sw_sensor),
        .sw_dht11       (sw_dht11),
        .sw_uart        (sw_uart),
        .echo           (echo_r),
        .rx             (rx_r),
        .tx             (tx),
        .fnd_com        (fnd_com),
        .fnd_font       (fnd_font),
        .led            (led),
        .dht11_data     (dht11_data),
        .trig           (trig)
    );

    // ------------------------------------------------------------------
    // 결과 집계
    // ------------------------------------------------------------------
    integer pass_cnt = 0;
    integer fail_cnt = 0;

    task check;
        input [8*120-1:0] name;
        input             cond;
        begin
            if (cond) begin
                pass_cnt = pass_cnt + 1;
                $display("[%0t ns] PASS  %s", $time, name);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[%0t ns] FAIL  %s", $time, name);
            end
        end
    endtask

    // ------------------------------------------------------------------
    // PC -> FPGA : UART 1글자 송신 (9600 bps, 8N1)
    // ------------------------------------------------------------------
    localparam integer BIT = 104_167;              // ns

    task uart_send;
        input [7:0] c;
        integer i;
        begin
            rx_r = 1'b0; #BIT;
            for (i = 0; i < 8; i = i + 1) begin
                rx_r = c[i]; #BIT;
            end
            rx_r = 1'b1; #BIT;
        end
    endtask

    // ------------------------------------------------------------------
    // FPGA -> PC : tx 수신, CR LF까지 한 줄로 복원
    // ------------------------------------------------------------------
    reg  [7:0]     rbuf [0:63];
    integer        rlen       = 0;
    integer        lines_done = 0;
    reg  [8*48-1:0] last_line = 0;                 // CR LF 제외 본문 (오른쪽 정렬)
    integer        last_len   = 0;
    reg            last_crlf  = 1'b0;
    reg  [7:0]     ch_r;
    integer        bi, k;

    always begin
        @(negedge tx);
        #(BIT / 2);
        if (tx === 1'b0) begin
            for (bi = 0; bi < 8; bi = bi + 1) begin
                #BIT;
                ch_r[bi] = tx;
            end
            #BIT;                                  // stop 비트 중앙
            if (ch_r == 8'h0A) begin
                last_crlf = (rlen > 0) && (rbuf[rlen-1] == 8'h0D);
                last_len  = last_crlf ? (rlen - 1) : rlen;
                last_line = 0;
                for (k = 0; k < last_len; k = k + 1)
                    last_line = {last_line[8*47-1:0], rbuf[k]};
                lines_done = lines_done + 1;
                $display("[%0t ns]       PC 수신 %0d번째 줄 : \"%s\" (%0d글자, CRLF %b)",
                         $time, lines_done, last_line, last_len, last_crlf);
                rlen = 0;
            end else if (rlen < 64) begin
                rbuf[rlen] = ch_r;
                rlen       = rlen + 1;
            end
        end
    end

    // 새 줄이 들어올 때까지 대기 (timeout_us)
    task wait_line;
        input  integer timeout_us;
        output         got;
        integer start, t;
        begin
            start = lines_done;
            t     = 0;
            while ((lines_done == start) && (t < timeout_us)) begin
                #1000;
                t = t + 1;
            end
            got = (lines_done != start);
        end
    endtask

    // 숫자 -> ASCII
    function [7:0] D;
        input integer v;
        D = 8'h30 + v;
    endfunction

    // ------------------------------------------------------------------
    // sender가 명령을 받는 순간의 원본 값 캡처 (기대 문자열 생성용)
    // ------------------------------------------------------------------
    integer cs_h, cs_m, cs_s, cs_c;                // 's' stopwatch
    integer cw_h, cw_m, cw_s, cw_c;                // 'w' watch
    integer ct_h, ct_t;                            // 't' 습도 · 온도 (정수부)
    integer cd_d;                                  // 'd' 거리 (cm)

    always @(posedge clk) begin
        if (!dut.U_CONTROL_UNIT.U_SENDER.busy) begin
            if (dut.U_CONTROL_UNIT.w_send_s) begin
                cs_h = dut.sw_hour;    cs_m = dut.sw_min;    cs_s = dut.sw_sec;    cs_c = dut.sw_msec;
            end else if (dut.U_CONTROL_UNIT.w_send_w) begin
                cw_h = dut.watch_hour; cw_m = dut.watch_min; cw_s = dut.watch_sec; cw_c = dut.watch_msec;
            end else if (dut.U_CONTROL_UNIT.w_send_d) begin
                cd_d = dut.w_distance / 10;
            end else if (dut.U_CONTROL_UNIT.w_send_t) begin
                ct_h = dut.w_dht_humi[15:8]; ct_t = dut.w_dht_temp[15:8];
            end
        end
    end

    // ------------------------------------------------------------------
    // 1클럭 펄스 횟수 (모드 격리 확인용)
    // ------------------------------------------------------------------
    integer n_wR = 0, n_wU = 0, n_sR = 0, n_sU = 0;
    integer n_rU = 0, n_dU = 0, n_dS = 0, n_rS = 0;

    always @(posedge clk) begin
        if (dut.watch_btnR)     n_wR = n_wR + 1;
        if (dut.watch_btnU)     n_wU = n_wU + 1;
        if (dut.stopwatch_btnR) n_sR = n_sR + 1;
        if (dut.stopwatch_btnU) n_sU = n_sU + 1;
        if (dut.sr04_btnU)      n_rU = n_rU + 1;
        if (dut.w_dht11_btnU)   n_dU = n_dU + 1;
        if (dut.w_dht11_start)  n_dS = n_dS + 1;
        if (dut.w_sr04_start)   n_rS = n_rS + 1;
    end

    // ------------------------------------------------------------------
    // 버튼 누르기 : 50 us 누름 / 50 us 뗌 (디바운스 판정 10 us보다 충분히 김)
    // ------------------------------------------------------------------
    task press;
        input [1:0] which;                         // 0 R / 1 L / 2 U / 3 D
        begin
            case (which)
                2'd0: btnR = 1'b1;
                2'd1: btnL = 1'b1;
                2'd2: btnU = 1'b1;
                2'd3: btnD = 1'b1;
            endcase
            #50_000;
            btnR = 1'b0; btnL = 1'b0; btnU = 1'b0; btnD = 1'b0;
            #50_000;
        end
    endtask

    // ------------------------------------------------------------------
    // DHT11 센서 모델 (tb_dht11과 동일)
    // ------------------------------------------------------------------
    function [39:0] make_frame;
        input [7:0] hum_i, hum_d, tmp_i, tmp_d;
        reg   [7:0] cks;
        begin
            cks        = hum_i + hum_d + tmp_i + tmp_d;
            make_frame = {hum_i, hum_d, tmp_i, tmp_d, cks};
        end
    endfunction

    task sensor_respond;
        input [39:0] frame;
        integer i;
        begin
            wait (dht11_data === 1'b0);            // 보드 start LOW
            wait (dht11_data === 1'b1);
            #35_000;
            sensor_low = 1'b1; #80_000;            // 응답 LOW 80 us
            sensor_low = 1'b0; #80_000;            // 응답 HIGH 80 us
            for (i = 39; i >= 0; i = i - 1) begin
                sensor_low = 1'b1; #50_000;
                sensor_low = 1'b0;
                if (frame[i]) #70_000;
                else          #26_000;
            end
            sensor_low = 1'b1; #50_000;            // 종료 LOW
            sensor_low = 1'b0;
        end
    endtask

    // DHT11 측정이 끝나 IDLE로 돌아올 때까지 대기
    task wait_dht_idle;
        integer t;
        begin
            t = 0;
            while ((dut.U_DHT11_CONTROLLER.c_state == 3'd0) && (t < 5000)) begin #1000; t = t + 1; end
            t = 0;
            while ((dut.U_DHT11_CONTROLLER.c_state != 3'd0) && (t < 40000)) begin #1000; t = t + 1; end
            #100_000;
        end
    endtask

    // ------------------------------------------------------------------
    // HC-SR04 echo 모델 : trig 하강 200 us 뒤 echo_us 동안 High
    // ------------------------------------------------------------------
    integer echo_us = 1000;

    always begin
        @(negedge trig);
        if (!rst) begin                            // 리셋 중 X -> 0 변화는 무시
            #200_000;
            echo_r = 1'b1;
            #(echo_us * 1000);
            echo_r = 1'b0;
        end
    end

    // SR04가 IDLE(측정 후 60 ms 대기 끝)일 때까지 대기
    task wait_sr04_idle;
        integer t;
        begin
            t = 0;
            while ((dut.U_SR04_CNTL.c_state != 3'd0) && (t < 120000)) begin #1000; t = t + 1; end
        end
    endtask

    // ==================================================================
    // 시나리오
    // ==================================================================
    reg  [8*48-1:0] exp_line;
    reg             got;
    integer         v, l0, a0, a1, a2, a3, a4, a5;

    initial begin
        #1000 rst = 1'b0;
        #1_000_000;

        // ==============================================================
        // UART 명령 경로 (스위치 모두 0 : watch 모드)
        // ==============================================================
        $display("\n=== I1~I4 : UART r c u -> stopwatch ===");
        uart_send("r"); #200_000;
        check("I1-1 'r' -> stopwatch STOP -> RUN",
              dut.U_STOPWATCH.U_CONTROL_UNIT_STOPWATCH.c_state == 2'd1);
        #30_000_000;
        check("I1-2 RUN 30 ms 후 stopwatch 1/100초 증가 (watch 모드에서도 동작)",
              (dut.sw_msec >= 2) || (dut.sw_sec > 0));

        uart_send("r"); #200_000;
        v = dut.sw_msec;
        check("I2-1 'r' -> RUN -> STOP",
              dut.U_STOPWATCH.U_CONTROL_UNIT_STOPWATCH.c_state == 2'd0);
        #20_000_000;
        check("I2-2 STOP 20 ms 동안 값 유지", dut.sw_msec == v);

        uart_send("c"); #200_000;
        check("I3 'c' -> clear : 00:00:00:00",
              (dut.sw_hour == 0) && (dut.sw_min == 0) && (dut.sw_sec == 0) && (dut.sw_msec == 0));

        uart_send("u"); #200_000;
        check("I4-1 'u' -> mode up -> down", dut.U_STOPWATCH.U_CONTROL_UNIT_STOPWATCH.mode_reg == 1'b1);
        uart_send("u"); #200_000;
        check("I4-2 'u' -> mode down -> up", dut.U_STOPWATCH.U_CONTROL_UNIT_STOPWATCH.mode_reg == 1'b0);

        // --------------------------------------------------------------
        $display("\n=== I5~I6 : UART w s -> 시간 문자열 ===");
        uart_send("w");
        wait_line(40_000, got);
        exp_line = {"watch ", D(cw_h/10), D(cw_h%10), ":", D(cw_m/10), D(cw_m%10), ":",
                         D(cw_s/10), D(cw_s%10), ":", D(cw_c/10), D(cw_c%10)};
        check("I5 'w' -> \"watch HH:MM:SS:CC\" 19글자 (명령 순간 값)",
              got && (last_line == exp_line) && (last_len == 17) && last_crlf);

        uart_send("s");
        wait_line(40_000, got);
        exp_line = {"stopwatch ", D(cs_h/10), D(cs_h%10), ":", D(cs_m/10), D(cs_m%10), ":",
                             D(cs_s/10), D(cs_s%10), ":", D(cs_c/10), D(cs_c%10)};
        check("I6 's' -> \"stopwatch 00:00:00:00\" 23글자",
              got && (last_line == exp_line) && (last_len == 21) && last_crlf && (cs_s == 0) && (cs_c == 0));

        // --------------------------------------------------------------
        $display("\n=== I7~I8 : UART a t -> DHT11 측정 · 송신 ===");
        a0 = n_dS; a1 = n_rS;
        fork
            uart_send("a");
            sensor_respond(make_frame(8'd60, 8'd0, 8'd25, 8'd3));
        join
        wait_dht_idle;
        check("I7-1 'a' -> DHT11 시작 펄스 1회, SR04 시작 0회 (a = DHT11)",
              ((n_dS - a0) == 1) && ((n_rS - a1) == 0));
        check("I7-2 DHT11 측정 : valid 1, 습도 3c00 · 온도 1903 (60.0 % / 25.3 C)",
              (dut.w_dht_valid === 1'b1) && (dut.w_dht_humi === 16'h3C00) && (dut.w_dht_temp === 16'h1903));

        uart_send("t");
        wait_line(45_000, got);
        exp_line = {"humidity ", D(ct_h/10), D(ct_h%10), "% temperature ", D(ct_t/10), D(ct_t%10), "C"};
        check("I8 't' -> \"humidity 60% temperature 25C\" 30글자",
              got && (last_line == exp_line) && (last_len == 28) && last_crlf && (ct_h == 60) && (ct_t == 25));

        // --------------------------------------------------------------
        $display("\n=== I9~I10 : UART b d -> SR04 측정 · 송신 ===");
        a0 = n_dS; a1 = n_rS;
        echo_us = 1000;
        uart_send("b");
        #3_000_000;
        check("I9-1 'b' -> SR04 시작 펄스 1회, DHT11 시작 0회 (b = SR04)",
              ((n_rS - a1) == 1) && ((n_dS - a0) == 0));
        check("I9-2 echo 1,000 us -> distance 172 (17.2 cm)", dut.w_distance == 13'd172);

        uart_send("d");
        wait_line(25_000, got);
        exp_line = {"distance ", D(cd_d/100), D((cd_d/10)%10), D(cd_d%10), "cm"};
        check("I10 'd' -> \"distance 017cm\" 16글자",
              got && (last_line == exp_line) && (last_len == 14) && last_crlf && (cd_d == 17));

        // --------------------------------------------------------------
        $display("\n=== I11 : 알 수 없는 문자 ===");
        l0 = lines_done; a0 = n_dS; a1 = n_rS; a2 = n_sR; a3 = n_sU;
        uart_send("x");
        #3_000_000;
        check("I11 'x' -> 명령 펄스 없음, 송신 없음, RX FIFO 비움",
              (lines_done == l0) && (n_dS == a0) && (n_rS == a1) && (n_sR == a2) && (n_sU == a3) &&
              (dut.w_rx_empty == 1'b0));

        // --------------------------------------------------------------
        $display("\n=== I12 : 송신 중(busy) 새 명령 ===");
        l0 = lines_done;
        uart_send("s");
        uart_send("w");                            // 's' 문자열 송신 중 도착
        #60_000_000;
        exp_line = {"stopwatch ", D(cs_h/10), D(cs_h%10), ":", D(cs_m/10), D(cs_m%10), ":",
                             D(cs_s/10), D(cs_s%10), ":", D(cs_c/10), D(cs_c%10)};
        $display("              60 ms 동안 수신한 줄 수 : %0d", lines_done - l0);
        check("I12 's' 송신 중 'w' -> 's' 문자열 1줄만 온전히 송신, 'w'는 처리 안 함 (명세)",
              ((lines_done - l0) == 1) && (last_line == exp_line) && last_crlf);

        // ==============================================================
        // 모드 전환 · 버튼 격리
        // ==============================================================
        $display("\n=== I13~I14 : stopwatch / watch 모드 버튼 격리 ===");
        sw_mode = 1'b1; #10_000;                   // stopwatch 모드
        a0 = n_sU; a1 = n_wU;
        press(2);                                  // btnU
        check("I13 stopwatch 모드 btnU -> stopwatch만 1회, watch 0회",
              ((n_sU - a0) == 1) && ((n_wU - a1) == 0));
        press(2);                                  // mode 원래대로

        sw_mode = 1'b0; #10_000;                   // watch 모드
        a0 = n_sU; a1 = n_wU;
        press(2);
        check("I14 watch 모드 btnU -> watch만 1회, stopwatch 0회",
              ((n_wU - a1) == 1) && ((n_sU - a0) == 0));

        // --------------------------------------------------------------
        $display("\n=== I15 : DHT11 모드 (SW4) ===");
        sw_dht11 = 1'b1; #10_000;
        a0 = n_dS; a1 = n_rS; a2 = n_sR; a3 = n_wR;
        fork
            press(0);                              // btnR -> 측정
            sensor_respond(make_frame(8'd45, 8'd0, 8'd18, 8'd5));
        join
        wait_dht_idle;
        check("I15-1 DHT11 모드 btnR -> DHT11 시작만 1회 (SR04 · stopwatch · watch 0회)",
              ((n_dS - a0) == 1) && ((n_rS - a1) == 0) && ((n_sR - a2) == 0) && ((n_wR - a3) == 0));
        check("I15-2 측정값 갱신 45.0 % / 18.5 C, valid 1",
              (dut.w_dht_valid === 1'b1) && (dut.w_dht_humi === 16'h2D00) && (dut.w_dht_temp === 16'h1205));
        check("I15-3 FND 경로 : 초 자리 = 온도 18, 1/100초 자리 = 습도 45, 초 화면",
              (dut.w_sec == 6'd18) && (dut.w_msec == 7'd45) && (dut.w_display_mode == 1'b0));
        a4 = n_dU;
        press(2);                                  // btnU -> 값 송신
        wait_line(45_000, got);
        exp_line = {"humidity ", D(ct_h/10), D(ct_h%10), "% temperature ", D(ct_t/10), D(ct_t%10), "C"};
        check("I15-4 DHT11 모드 btnU -> \"humidity 45% temperature 18C\"",
              got && (last_line == exp_line) && (ct_h == 45) && (ct_t == 18) && ((n_dU - a4) == 1));

        // --------------------------------------------------------------
        $display("\n=== I16 : SR04 모드 (SW3) ===");
        sw_dht11 = 1'b0; sw_sensor = 1'b1; #10_000;
        wait_sr04_idle;
        a0 = n_dS; a1 = n_rS; a2 = n_sR; a3 = n_wR;
        echo_us = 2050;                            // ±1 us 오차에도 같은 결과가 나오는 값
        press(0);                                  // btnR -> 측정
        #3_000_000;
        check("I16-1 SR04 모드 btnR -> SR04 시작만 1회 (DHT11 · stopwatch · watch 0회)",
              ((n_rS - a1) == 1) && ((n_dS - a0) == 0) && ((n_sR - a2) == 0) && ((n_wR - a3) == 0));
        check("I16-2 echo 2,050 us -> distance 353 (2050 x 90395 >> 19), 거리 표시 모드 ON",
              (dut.w_distance == 13'd353) && (dut.w_sr04_mode == 1'b1));
        press(2);                                  // btnU -> 값 송신
        wait_line(25_000, got);
        exp_line = {"distance ", D(cd_d/100), D((cd_d/10)%10), D(cd_d%10), "cm"};
        check("I16-3 SR04 모드 btnU -> \"distance 035cm\"",
              got && (last_line == exp_line) && (cd_d == 35));

        // --------------------------------------------------------------
        $display("\n=== I17 : 센서 스위치 동시 ON -> watch ===");
        sw_dht11 = 1'b1; #10_000;                  // sw_sensor = 1, sw_dht11 = 1
        wait_sr04_idle;
        a0 = n_wU; a1 = n_rU; a2 = n_dU; a3 = n_rS; a4 = n_dS;
        press(2);                                  // btnU
        press(0);                                  // btnR
        check("I17-1 btnU -> watch만, SR04 · DHT11 버튼 0회",
              ((n_wU - a0) == 1) && ((n_rU - a1) == 0) && ((n_dU - a2) == 0));
        check("I17-2 btnR -> SR04 · DHT11 측정 시작 0회", ((n_rS - a3) == 0) && ((n_dS - a4) == 0));
        check("I17-3 거리 표시 모드 OFF, 화면 선택은 SW1 따름",
              (dut.w_sr04_mode == 1'b0) && (dut.w_display_mode == sw_display_mode));

        // --------------------------------------------------------------
        $display("\n=== I18 : 센서 모드에서도 UART 명령 동작 ===");
        sw_sensor = 1'b0; sw_dht11 = 1'b1; #10_000; // DHT11 모드
        uart_send("r"); #200_000;
        check("I18-1 DHT11 모드에서 'r' -> stopwatch RUN",
              dut.U_STOPWATCH.U_CONTROL_UNIT_STOPWATCH.c_state == 2'd1);
        uart_send("r"); #200_000;
        check("I18-2 DHT11 모드에서 'r' -> stopwatch STOP",
              dut.U_STOPWATCH.U_CONTROL_UNIT_STOPWATCH.c_state == 2'd0);

        // --------------------------------------------------------------
        $display("\n=== RESULT : PASS %0d / FAIL %0d ===\n", pass_cnt, fail_cnt);
        $finish;
    end

    // watchdog
    initial begin
        #800_000_000;
        $display("TIMEOUT : watchdog");
        $finish;
    end

endmodule
