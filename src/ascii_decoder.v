`timescale 1ns / 1ps

module ascii_decoder (
    input            clk,
    input            rst,
    input            enable,     // RX FIFO에 데이터 있음 (uart.rx_empty)
    input      [7:0] ascii,
    output reg [3:0] bin,
    output reg       pop,
    // 원격 버튼
    output reg       run_stop,   // 'r'
    output reg       clear,      // 'c'
    output reg       mode,       // 'u'
    // 값 읽기
    output reg       cmd_s,      // 's' stopwatch
    output reg       cmd_w,      // 'w' watch
    output reg       cmd_t,      // 't' dht11
    output reg       cmd_d,      // 'd' distance
    // 측정 시작
    output reg       cmd_a,      // 'a' sr04 start
    output reg       cmd_b       // 'b' dht11 start
);

    reg [7:0] data_reg, data_next;

    always @(posedge clk, posedge rst) begin
        if (rst) data_reg <= 0;
        else     data_reg <= data_next;
    end

    always @(*) begin
        // 기본값: 전부 0 (없으면 래치가 생겨 한 번 1이 되면 계속 1)
        bin       = 4'h0;
        pop       = 1'b0;
        run_stop  = 1'b0;
        clear     = 1'b0;
        mode      = 1'b0;
        cmd_s     = 1'b0;
        cmd_w     = 1'b0;
        cmd_t     = 1'b0;
        cmd_d     = 1'b0;
        cmd_a     = 1'b0;
        cmd_b     = 1'b0;
        data_next = data_reg;

        if (enable) begin
            data_next = ascii;
            pop = 1'b1;                    // 한 글자 꺼냄
            case (ascii)
                8'h72: run_stop = 1'b1;    // 'r'
                8'h63: clear    = 1'b1;    // 'c'
                8'h75: mode     = 1'b1;    // 'u'
                8'h73: cmd_s    = 1'b1;    // 's'
                8'h77: cmd_w    = 1'b1;    // 'w'
                8'h74: cmd_t    = 1'b1;    // 't'
                8'h64: cmd_d    = 1'b1;    // 'd'
                8'h61: cmd_a    = 1'b1;    // 'a'
                8'h62: cmd_b    = 1'b1;    // 'b'
                default: ;                 // 그 외 글자는 무시
            endcase
        end else begin
            case (data_reg)
                8'h30: bin = 4'h0;
                8'h31: bin = 4'h1;
                8'h32: bin = 4'h2;
                8'h33: bin = 4'h3;
                8'h34: bin = 4'h4;
                8'h35: bin = 4'h5;
                8'h36: bin = 4'h6;
                8'h37: bin = 4'h7;
                8'h38: bin = 4'h8;
                8'h39: bin = 4'h9;
                8'h41: bin = 4'hA;
                8'h42: bin = 4'hB;
                8'h43: bin = 4'hC;
                8'h44: bin = 4'hD;
                8'h45: bin = 4'hE;
                8'h46: bin = 4'hF;
                default: bin = 4'h0;
            endcase
        end
    end

endmodule