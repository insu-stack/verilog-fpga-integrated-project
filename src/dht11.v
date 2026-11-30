`timescale 1ns / 1ps

module dht11_controller (
    input         clk,
    input         rst,
    input         us_tick,
    input         dht11_start,  // strat trigger
    output        valid,        // check sum ik
    output [15:0] humidity,     //
    output [15:0] temperature,
    inout         dht11_io      //single wire, for half duplexint
);
    localparam IDLE =      0, START =    1, WAIT = 2,   
               SYNC_L =    3, SYNC_H =   4, 
               DATA_SYNC = 5, DATA_BIT = 6, STOP = 7;
    localparam TIMEOUT_US = 200;  // [수정] over-time : 센서 대기 상태 최대 시간 (정상 최대 ≈120 us + 여유)
    reg [2:0] c_state, n_state;
    reg dht11_io_control_reg, dht11_io_control_next;
    reg dht11_io_reg, dht11_io_next;
    reg [$clog2(19_000)-1:0] tick_cnt_reg, tick_cnt_next;

    reg [5:0] bit_cnt_reg, bit_cnt_next;  // bit count 
    reg [39:0] data_reg, data_next;  // bit data

    reg sync1, sync2, io_d;  // dht11_io -> sync1 -> sync2 -> io_d
    wire io_rise = ~io_d & sync2;
    wire io_fall = io_d & ~sync2;

    wire [7:0] sum = data_reg[39:32] + data_reg[31:24] + data_reg[23:16] + data_reg[15:8];
    reg [15:0] hum_reg, temp_reg;
    reg        valid_reg;

    assign humidity    = hum_reg;
    assign temperature = temp_reg;
    assign valid       = valid_reg;



    //output control by 3 state buffer
    assign dht11_io    = (dht11_io_control_reg) ? dht11_io_reg : 1'bz;


    always @(posedge clk, posedge rst) begin

        if (rst) begin
            c_state              <= IDLE;
            dht11_io_control_reg <= 1'b1;
            dht11_io_reg         <= 1'b1;
            tick_cnt_reg         <= 0;
            bit_cnt_reg          <= 0;
            sync1                <= 1'b1;
            sync2                <= 1'b1;
            io_d                 <= 1'b1;
            data_reg             <= 0;

        end else begin
            c_state              <= n_state;
            dht11_io_control_reg <= dht11_io_control_next;
            dht11_io_reg         <= dht11_io_next;
            tick_cnt_reg         <= tick_cnt_next;
            bit_cnt_reg          <= bit_cnt_next;
            sync1                <= dht11_io;
            sync2                <= sync1;
            io_d                 <= sync2;
            data_reg             <= data_next;
        end
    end

    // STOP > IDLE
    always @(posedge clk, posedge rst) begin
        if (rst) begin
            hum_reg   <= 0;
            temp_reg  <= 0;
            valid_reg <= 1'b0;
        end else if (c_state == STOP && n_state == IDLE) begin
            valid_reg <= (sum == data_reg[7:0]);
            if (sum == data_reg[7:0]) begin
                hum_reg  <= data_reg[39:24];
                temp_reg <= data_reg[23:8];
            end
        end else if (n_state == IDLE && c_state != STOP && c_state != IDLE) begin  // [수정] over-time으로 IDLE 복귀
            valid_reg <= 1'b0;                                                        // [수정] 측정 실패 표시 (hum · temp는 이전 값 유지)
        end
    end

    //next, output
    always @(*) begin
        n_state               = c_state;
        dht11_io_control_next = dht11_io_control_reg;
        dht11_io_next         = dht11_io_reg;
        tick_cnt_next         = tick_cnt_reg;
        bit_cnt_next          = bit_cnt_reg;
        data_next             = data_reg;
        case (c_state)
            IDLE: begin  // 0         
                dht11_io_next         = 1'b1;
                dht11_io_control_next = 1'b1;
                if (dht11_start) begin
                    tick_cnt_next = 0;
                    bit_cnt_next  = 0;
                    n_state       = START;
                end
            end
            START: begin  // 1
                dht11_io_next         = 1'b0;
                dht11_io_control_next = 1'b1;
                if (us_tick) begin
                    if (tick_cnt_reg == 19_000) begin  // 18+1(margin) ms
                        tick_cnt_next = 0;
                        n_state = WAIT;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            WAIT: begin  // 2
                dht11_io_next = 1'b1;
                if (us_tick) begin
                    if (tick_cnt_reg == 30 - 1) begin  // 30 us
                        // change output to high impedance
                        dht11_io_control_next = 1'b0;
                        tick_cnt_next = 0;
                        n_state = SYNC_L;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
        
            SYNC_L: begin    // 3
                if (io_rise) begin
                    tick_cnt_next = 0;                    // [수정] 다음 상태 대기 시간 카운트 초기화
                    n_state = SYNC_H;
                end else if (us_tick) begin               // [수정] 응답 대기 시간 카운트
                    tick_cnt_next = tick_cnt_reg + 1;     // [수정]
                end                                       // [수정]
            end
            SYNC_H: begin    // 4
                if (io_fall) begin
                    tick_cnt_next = 0;                    // [수정] 다음 상태 대기 시간 카운트 초기화
                    n_state = DATA_SYNC;
                end else if (us_tick) begin               // [수정] 응답 대기 시간 카운트
                    tick_cnt_next = tick_cnt_reg + 1;     // [수정]
                end                                       // [수정]
            end
            DATA_SYNC: begin     // 5
                if (io_rise) begin
                    tick_cnt_next = 0;
                    n_state       = DATA_BIT;
                end else if (us_tick) begin               // [수정] 비트 시작 Low 대기 시간 카운트
                    tick_cnt_next = tick_cnt_reg + 1;     // [수정]
                end                                       // [수정]
            end
            DATA_BIT: begin     // 6
                if (io_fall) begin
                    data_next     = {data_reg[38:0], (tick_cnt_reg > 39)};
                    tick_cnt_next = 0;
                    if (bit_cnt_reg == 40 - 1) begin
                        n_state = STOP;
                    end else begin
                        bit_cnt_next = bit_cnt_reg + 1;
                        n_state      = DATA_SYNC;
                    end
                end else if (us_tick) begin
                    tick_cnt_next = tick_cnt_reg + 1;
                end
            end
           
            STOP: begin  // 7
                if (us_tick) begin
                    if (tick_cnt_reg == 60 - 1) begin
                        tick_cnt_next = 0;
                        dht11_io_control_next = 1'b1;
                        n_state = IDLE;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end

        endcase

        // [수정] over-time 처리 : 센서 대기 상태에서 TIMEOUT_US 동안 에지가 없으면 IDLE 복귀 (sync -> Idle)
        if ((c_state == SYNC_L || c_state == SYNC_H || c_state == DATA_SYNC || c_state == DATA_BIT)
             && tick_cnt_reg >= TIMEOUT_US) begin
            tick_cnt_next         = 0;     // [수정]
            dht11_io_control_next = 1'b1;  // [수정] 버스를 다시 출력(High)으로
            n_state               = IDLE;  // [수정]
        end
    end

endmodule