`timescale 1ns / 1ps
// ============================================================================
//  tb_unit_edge : 2차 세션 단위 엣지 케이스 (1차 세션 AI 제안 시나리오 5개)
//
//   T1 sr04_cntr          : sr04_start 후 echo가 한 번도 High가 되지 않음   [알려진 결함 확인]
//   T2 uart_rx            : Stop 비트를 0으로 보낸 프레이밍 오류            [알려진 결함 확인]
//   T3 fifo               : full 상태에서 push 3회 연속
//   T4 btn_debounce       : 10 us 미만 짧은 펄스 · 채터링 후 안정
//   T5 tick_counter_watch : 시 23 + 10 -> 03, 02 - 10 -> 22 (분 경계 포함)
//
//  - 모든 시험은 기대값과 자동 비교해 PASS / FAIL 출력 (self-checking)
//  - [알려진 결함 확인] 항목은 현재 코드에서 FAIL이 예상되며, FAIL = 결함 재현
//  - 실제 시간 시뮬레이션 (100 MHz, 9600 bps, 1 us tick), 약 115 ms
//  - Tcl 콘솔 : run all
// ============================================================================
module tb_unit_edge;

    // ------------------------------------------------------------------
    // clock / reset / 1 us tick
    // ------------------------------------------------------------------
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;                      // 100 MHz

    reg       us_tick = 1'b0;
    reg [6:0] us_cnt  = 7'd0;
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

    // ------------------------------------------------------------------
    // 결과 집계
    // ------------------------------------------------------------------
    integer pass_cnt = 0;
    integer fail_cnt = 0;

    task check;
        input [8*120-1:0] name;
        input            cond;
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

    // ==================================================================
    // DUT 1 : sr04_cntr
    // ==================================================================
    reg         s_start = 1'b0;
    reg         echo    = 1'b0;
    wire        trig, s_clear;
    wire [12:0] distance;

    sr04_cntr U_SR04 (
        .clk       (clk),
        .rst       (rst),
        .sr04_start(s_start),
        .echo      (echo),
        .us_tick   (us_tick),
        .trig      (trig),
        .clear     (s_clear),
        .distance  (distance)
    );

    reg     trig_d  = 1'b0;
    integer n_trig  = 0;                       // trig 상승 에지 수
    always @(posedge clk) begin
        trig_d <= trig;
        if (trig & ~trig_d) n_trig = n_trig + 1;
    end

    // ==================================================================
    // DUT 2 : uart_rx (+ baud_tick_gen)
    // ==================================================================
    localparam integer BIT = 104_167;          // 9600 bps 1비트 (ns)

    wire       b_tick;
    reg        rx = 1'b1;
    wire [7:0] rx_data;
    wire       rx_done;

    baud_tick_gen U_BAUD (
        .clk   (clk),
        .rst   (rst),
        .b_tick(b_tick)
    );

    uart_rx U_RX (
        .clk    (clk),
        .rst    (rst),
        .b_tick (b_tick),
        .rx     (rx),
        .rx_data(rx_data),
        .rx_done(rx_done)
    );

    integer   n_rxdone = 0;
    reg [7:0] last_rx  = 8'h00;
    always @(posedge clk) begin
        if (rx_done) begin
            n_rxdone = n_rxdone + 1;
            last_rx  = rx_data;
            $display("[%0t ns]       uart_rx : rx_done, rx_data = %h", $time, rx_data);
        end
    end

    // 1 프레임 송신 : start 0 + data 8bit(LSB first) + stop(stop_val)
    task uart_frame;
        input [7:0] data;
        input       stop_val;
        integer i;
        begin
            rx = 1'b0; #BIT;
            for (i = 0; i < 8; i = i + 1) begin
                rx = data[i]; #BIT;
            end
            rx = stop_val; #BIT;
            rx = 1'b1;
        end
    endtask

    // ==================================================================
    // DUT 3 : fifo (깊이 4)
    // ==================================================================
    reg        f_push = 1'b0, f_pop = 1'b0;
    reg  [7:0] f_din  = 8'h00;
    wire [7:0] f_dout;
    wire       f_full, f_empty;

    fifo #(.DEPTH(4)) U_FIFO (
        .clk      (clk),
        .rst      (rst),
        .push     (f_push),
        .pop      (f_pop),
        .push_data(f_din),
        .pop_data (f_dout),
        .full     (f_full),
        .empty    (f_empty)
    );

    task fifo_push;
        input [7:0] d;
        begin
            @(negedge clk); f_din = d; f_push = 1'b1;
            @(negedge clk); f_push = 1'b0;
        end
    endtask

    task fifo_pop_check;                       // pop 직전 데이터 확인 후 pop
        input [7:0] exp_d;
        output      ok;
        begin
            @(negedge clk);
            ok = (f_dout === exp_d);
            if (!ok) $display("              fifo pop_data = %h (exp %h)", f_dout, exp_d);
            f_pop = 1'b1;
            @(negedge clk); f_pop = 1'b0;
        end
    endtask

    // ==================================================================
    // DUT 4 : btn_debounce
    // ==================================================================
    reg     btn   = 1'b0;
    wire    btn_o;
    integer n_db  = 0;

    btn_debounce U_DB (
        .clk  (clk),
        .rst  (rst),
        .i_btn(btn),
        .o_btn(btn_o)
    );

    always @(posedge clk) if (btn_o) n_db = n_db + 1;

    // ==================================================================
    // DUT 5 : tick_counter_watch (시 : 24, 분 : 60)
    // ==================================================================
    reg        h_up = 0, h_dn = 0, h_up10 = 0, h_dn10 = 0, h_load = 0;
    reg        m_up = 0, m_dn = 0, m_up10 = 0, m_dn10 = 0, m_load = 0;
    wire [4:0] hour;
    wire [5:0] minute;

    tick_counter_watch #(.TIMES(24), .BIT_WIDTH(5), .INIT(12)) U_HOUR (
        .clk(clk), .rst(rst), .i_tick(1'b0),
        .up(h_up), .up10(h_up10), .down(h_dn), .down10(h_dn10),
        .load(h_load), .set(1'b0), .time_count(hour), .o_tick()
    );

    tick_counter_watch #(.TIMES(60), .BIT_WIDTH(6), .INIT(0)) U_MIN (
        .clk(clk), .rst(rst), .i_tick(1'b0),
        .up(m_up), .up10(m_up10), .down(m_dn), .down10(m_dn10),
        .load(m_load), .set(1'b0), .time_count(minute), .o_tick()
    );

    // 1클럭 펄스 : sel 0 up / 1 down / 2 up10 / 3 down10 / 4 load
    task hpulse;
        input [2:0] sel;
        begin
            @(negedge clk);
            case (sel)
                3'd0: h_up   = 1'b1;
                3'd1: h_dn   = 1'b1;
                3'd2: h_up10 = 1'b1;
                3'd3: h_dn10 = 1'b1;
                3'd4: h_load = 1'b1;
            endcase
            @(negedge clk);
            {h_up, h_dn, h_up10, h_dn10, h_load} = 5'b0;
        end
    endtask

    task mpulse;
        input [2:0] sel;
        begin
            @(negedge clk);
            case (sel)
                3'd0: m_up   = 1'b1;
                3'd1: m_dn   = 1'b1;
                3'd2: m_up10 = 1'b1;
                3'd3: m_dn10 = 1'b1;
                3'd4: m_load = 1'b1;
            endcase
            @(negedge clk);
            {m_up, m_dn, m_up10, m_dn10, m_load} = 5'b0;
        end
    endtask

    // ==================================================================
    // 시나리오
    // ==================================================================
    integer i, n0, w0, ok, ok_all;

    initial begin
        #1000 rst = 1'b0;
        #2000;

        // --------------------------------------------------------------
        // T3 : FIFO full 상태에서 push 3회
        // --------------------------------------------------------------
        $display("\n=== T3 : fifo - full 상태 push 3회 ===");
        fifo_push(8'h11); fifo_push(8'h22); fifo_push(8'h33); fifo_push(8'h44);
        check("T3-1 push 4회 후 full = 1", f_full === 1'b1);
        w0 = U_FIFO.w_wptr;
        fifo_push(8'hAA); fifo_push(8'hBB); fifo_push(8'hCC);
        check("T3-2 full 중 push 3회 : full 유지, wptr 변화 없음",
              (f_full === 1'b1) && (U_FIFO.w_wptr == w0));
        check("T3-3 full 중 push 3회 : 메모리 11 22 33 44 유지 (덮어쓰기 없음)",
              (U_FIFO.U_REGISTER.mem[0] === 8'h11) && (U_FIFO.U_REGISTER.mem[1] === 8'h22) &&
              (U_FIFO.U_REGISTER.mem[2] === 8'h33) && (U_FIFO.U_REGISTER.mem[3] === 8'h44));
        ok_all = 1;
        fifo_pop_check(8'h11, ok); ok_all = ok_all & ok;
        fifo_pop_check(8'h22, ok); ok_all = ok_all & ok;
        fifo_pop_check(8'h33, ok); ok_all = ok_all & ok;
        fifo_pop_check(8'h44, ok); ok_all = ok_all & ok;
        check("T3-4 pop 4회 : 11 -> 22 -> 33 -> 44 순서, 이후 empty = 1",
              ok_all && (f_empty === 1'b1));

        // --------------------------------------------------------------
        // T5 : tick_counter_watch ±10 경계
        // --------------------------------------------------------------
        $display("\n=== T5 : tick_counter_watch +10 / -10 경계 ===");
        hpulse(4);                                     // load -> 12
        hpulse(2); hpulse(0);                          // 12 +10 -> 22, +1 -> 23
        check("T5-1 시 설정 23", hour == 5'd23);
        hpulse(2);                                     // 23 +10
        check("T5-2 시 23 + 10 -> 03", hour == 5'd3);
        hpulse(1);                                     // 3 -1 -> 2
        hpulse(3);                                     // 2 -10
        check("T5-3 시 02 - 10 -> 22", hour == 5'd22);
        hpulse(3); hpulse(3); hpulse(0); hpulse(0);    // 22 -> 12 -> 2 -> 3 -> 4
        hpulse(3);                                     // 4 -10
        check("T5-4 시 04 - 10 -> 14", hour == 5'd14);

        mpulse(4);                                     // load -> 0
        for (i = 0; i < 5; i = i + 1) mpulse(2);       // 50
        for (i = 0; i < 5; i = i + 1) mpulse(0);       // 55
        mpulse(2);                                     // 55 +10
        check("T5-5 분 55 + 10 -> 05", minute == 6'd5);
        mpulse(1); mpulse(1);                          // 3
        mpulse(3);                                     // 3 -10
        check("T5-6 분 03 - 10 -> 53", minute == 6'd53);

        // --------------------------------------------------------------
        // T4 : btn_debounce
        // --------------------------------------------------------------
        $display("\n=== T4 : btn_debounce 짧은 펄스 / 채터링 ===");
        n0 = n_db;
        for (i = 0; i < 20; i = i + 1) begin          // 5 us High / 15 us Low
            btn = 1'b1; #5_000;
            btn = 1'b0; #15_000;
        end
        for (i = 0; i < 20; i = i + 1) begin          // 3 us High / 7 us Low
            btn = 1'b1; #3_000;
            btn = 1'b0; #7_000;
        end
        #50_000;
        check("T4-1 10 us 미만 펄스 40회 : o_btn 0회", (n_db - n0) == 0);

        n0 = n_db;
        for (i = 0; i < 10; i = i + 1) begin          // 채터링 5 us / 5 us
            btn = 1'b1; #5_000;
            btn = 1'b0; #5_000;
        end
        btn = 1'b1; #100_000;                          // 안정 High
        btn = 1'b0; #100_000;
        check("T4-2 채터링 후 안정 : o_btn 정확히 1회", (n_db - n0) == 1);

        // 참고 (PASS/FAIL 집계 제외) : 10 us 이상 튀는 실제 채터링 폭
        n0 = n_db;
        for (i = 0; i < 5; i = i + 1) begin           // 15 us High / 5 us Low
            btn = 1'b1; #15_000;
            btn = 1'b0; #5_000;
        end
        btn = 1'b1; #100_000;
        btn = 1'b0; #100_000;
        $display("[%0t ns] INFO  T4-3 (참고) 15 us 튐 5회 후 안정 : o_btn %0d회 (디바운스 판정 구간 10 us)",
                 $time, n_db - n0);

        // --------------------------------------------------------------
        // T2 : uart_rx 프레이밍 오류
        // --------------------------------------------------------------
        $display("\n=== T2 : uart_rx Stop 비트 오류 ===");
        n0 = n_rxdone;
        uart_frame(8'h55, 1'b1);                       // 정상 기준 프레임
        #(BIT * 3);
        check("T2-1 정상 프레임 0x55 수신", ((n_rxdone - n0) == 1) && (last_rx == 8'h55));

        n0 = n_rxdone;
        uart_frame(8'h3C, 1'b0);                       // Stop 비트 = 0
        #3_000_000;                                    // 3 ms 대기
        $display("              Stop 비트 오류 프레임 후 rx_done %0d회", n_rxdone - n0);
        check("T2-2 [알려진 결함 확인] Stop 비트 0 : rx_done 미발생 (폐기)",
              (n_rxdone - n0) == 0);

        n0 = n_rxdone;
        uart_frame(8'hA3, 1'b1);                       // 오류 뒤 정상 프레임
        #(BIT * 3);
        check("T2-3 오류 뒤 정상 프레임 0xA3 수신 (복구)",
              ((n_rxdone - n0) == 1) && (last_rx == 8'hA3));

        // --------------------------------------------------------------
        // T1 : sr04 echo 무응답
        // --------------------------------------------------------------
        $display("\n=== T1 : sr04_cntr echo 무응답 ===");
        n0 = n_trig;
        @(negedge clk); s_start = 1'b1;
        @(negedge clk); s_start = 1'b0;
        #100_000_000;                                  // 100 ms (타임아웃 38 ms + STOP 60 ms 이상)
        $display("              100 ms 후 c_state = %0d, distance = %0d", U_SR04.c_state, distance);
        check("T1-1 [알려진 결함 확인] echo 무응답 : 100 ms 안에 IDLE 복귀",
              U_SR04.c_state == 3'd0);
        @(negedge clk); s_start = 1'b1;
        @(negedge clk); s_start = 1'b0;
        #100_000;
        check("T1-2 [알려진 결함 확인] 재측정 요청 시 trig 다시 발생",
              (n_trig - n0) == 2);

        // --------------------------------------------------------------
        $display("\n=== RESULT : PASS %0d / FAIL %0d ===", pass_cnt, fail_cnt);
        $display("    ([알려진 결함 확인] 항목의 FAIL = 결함이 시뮬레이션으로 재현됨)\n");
        $finish;
    end

    // watchdog
    initial begin
        #300_000_000;
        $display("TIMEOUT : watchdog");
        $finish;
    end

endmodule
