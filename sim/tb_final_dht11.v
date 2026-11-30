`timescale 1ns / 1ps
// ============================================================================
//  tb_dht11 : dht11_controller 단독 동작 테스트
//   - DHT11 센서 동작 모델(응답 + 40bit 데이터)을 testbench 안에 구현
//   - TEST1 : 정상 데이터   (습도 60.0%, 온도 25.3C)
//   - TEST2 : 체크섬 오류   (값 갱신 X, valid = 0)
//   - TEST3 : 정상 데이터   (습도 45.0%, 온도 18.5C) -> 값 갱신 확인
//   - TEST4 : 센서 무응답   (타임아웃 없으면 SYNC_L에서 멈춤)
//  시뮬레이션 시간 : 약 110ms  (Tcl 콘솔에서 run all)
// ============================================================================
module tb_dht11;

    // ---------------- clock / reset ----------------
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;   // 100MHz

    // ---------------- 1us tick ----------------
    reg       us_tick;
    reg [6:0] us_cnt;
    always @(posedge clk) begin
        if (rst) begin
            us_cnt  <= 0;
            us_tick <= 1'b0;
        end else if (us_cnt == 7'd99) begin
            us_cnt  <= 0;
            us_tick <= 1'b1;
        end else begin
            us_cnt  <= us_cnt + 1;
            us_tick <= 1'b0;
        end
    end

    // ---------------- DUT ----------------
    reg         dht11_start = 1'b0;
    wire        valid;
    wire [15:0] humidity, temperature;
    wire        dht11_io;

    dht11_controller dut (
        .clk        (clk),
        .rst        (rst),
        .us_tick    (us_tick),
        .dht11_start(dht11_start),
        .valid      (valid),
        .humidity   (humidity),
        .temperature(temperature),
        .dht11_io   (dht11_io)
    );

    // ---------------- 단선 버스 : 풀업 + 센서 open-drain ----------------
    pullup (dht11_io);                         // XDC PULLUP 역할
    reg sensor_low = 1'b0;                     // 1 : 센서가 LOW로 당김
    assign dht11_io = sensor_low ? 1'b0 : 1'bz;

    // ---------------- 결과 집계 ----------------
    integer pass_cnt = 0;
    integer fail_cnt = 0;

    // ---------------- 40bit 프레임 생성 ----------------
    // [39:32] 습도 정수 / [31:24] 습도 소수 / [23:16] 온도 정수 / [15:8] 온도 소수 / [7:0] 체크섬
    function [39:0] make_frame;
        input [7:0] hum_i, hum_d, tmp_i, tmp_d;
        input       bad_checksum;
        reg   [7:0] cks;
        begin
            cks = hum_i + hum_d + tmp_i + tmp_d;
            if (bad_checksum) cks = cks + 8'd1;
            make_frame = {hum_i, hum_d, tmp_i, tmp_d, cks};
        end
    endfunction

    // ---------------- start 펄스 (1클럭) ----------------
    // negedge에서 바꿔야 DUT가 posedge에서 확실히 1을 샘플링함 (race 방지)
    task start_pulse;
        begin
            @(negedge clk); dht11_start = 1'b1;
            @(negedge clk); dht11_start = 1'b0;
        end
    endtask

    // ---------------- DHT11 센서 모델 ----------------
    task sensor_respond;
        input [39:0] frame;
        integer i;
        time    t0;
        begin
            // 1) 호스트 start LOW 측정
            wait (dht11_io === 1'b0);
            t0 = $time;
            wait (dht11_io === 1'b1);
            $display("[%0t ns] host start LOW = %0d us", $time, ($time - t0) / 1000);

            // 2) 응답 지연 (스펙 20~40us) : 호스트 해제(30us) 이후로 설정
            #35_000;

            // 3) 응답 : LOW 80us -> HIGH 80us
            sensor_low = 1'b1; #80_000;
            sensor_low = 1'b0; #80_000;

            // 4) 데이터 40bit : LOW 50us + HIGH (0 : 26us / 1 : 70us)
            for (i = 39; i >= 0; i = i - 1) begin
                sensor_low = 1'b1; #50_000;
                sensor_low = 1'b0;
                if (frame[i]) #70_000;
                else          #26_000;
            end

            // 5) 종료 : LOW 50us 후 해제
            sensor_low = 1'b1; #50_000;
            sensor_low = 1'b0;
        end
    endtask

    // ---------------- 결과 확인 ----------------
    task check;
        input [8*24-1:0] name;
        input [15:0]     exp_hum;
        input [15:0]     exp_tmp;
        input            exp_valid;
        begin
            if (humidity === exp_hum && temperature === exp_tmp && valid === exp_valid) begin
                pass_cnt = pass_cnt + 1;
                $display("PASS %0s : hum=%0d.%0d  tmp=%0d.%0d  valid=%b",
                         name, humidity[15:8], humidity[7:0],
                         temperature[15:8], temperature[7:0], valid);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("FAIL %0s : hum=%h(exp %h)  tmp=%h(exp %h)  valid=%b(exp %b)",
                         name, humidity, exp_hum, temperature, exp_tmp, valid, exp_valid);
            end
        end
    endtask

    // ---------------- 시나리오 ----------------
    initial begin
        #100  rst = 1'b0;
        #1000;

        // TEST1 : 정상 (60.0%, 25.3C)
        $display("\n=== TEST1 : normal frame ===");
        fork
            start_pulse;
            sensor_respond(make_frame(8'd60, 8'd0, 8'd25, 8'd3, 1'b0));
        join
        #200_000;
        check("TEST1 normal", 16'h3C00, 16'h1903, 1'b1);

        // TEST2 : 체크섬 오류 -> 이전 값 유지, valid = 0
        #2_000_000;
        $display("\n=== TEST2 : bad checksum ===");
        fork
            start_pulse;
            sensor_respond(make_frame(8'd55, 8'd0, 8'd30, 8'd1, 1'b1));
        join
        #200_000;
        check("TEST2 bad checksum", 16'h3C00, 16'h1903, 1'b0);

        // TEST3 : 정상 (45.0%, 18.5C) -> 값 갱신
        #2_000_000;
        $display("\n=== TEST3 : value update ===");
        fork
            start_pulse;
            sensor_respond(make_frame(8'd45, 8'd0, 8'd18, 8'd5, 1'b0));
        join
        #200_000;
        check("TEST3 update", 16'h2D00, 16'h1205, 1'b1);

        // TEST4 : 센서 무응답 -> 타임아웃이 있으면 IDLE(0)로 복귀
        #2_000_000;
        $display("\n=== TEST4 : no response ===");
        start_pulse;
        #25_000_000;                            // start 19ms + 여유
        if (dut.c_state == 3'd0) begin
            pass_cnt = pass_cnt + 1;
            $display("PASS TEST4 : no response -> IDLE 복귀");
        end else begin
            fail_cnt = fail_cnt + 1;
            $display("FAIL TEST4 : no response -> state %0d 에서 멈춤 (타임아웃 필요)", dut.c_state);
        end

        $display("\n=== RESULT : PASS %0d / FAIL %0d ===\n", pass_cnt, fail_cnt);
        $finish;
    end

    // ---------------- 전체 watchdog ----------------
    initial begin
        #200_000_000;
        $display("TIMEOUT : simulation watchdog");
        $finish;
    end

endmodule