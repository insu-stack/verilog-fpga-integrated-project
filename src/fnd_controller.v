`timescale 1ns / 1ps

module fnd_controller #(
    parameter MSEC_BIT_WIDTH = 7, // 100
    parameter SEC_BIT_WIDTH  = 6, // 60
    parameter MIN_BIT_WIDTH  = 6, // 60
    parameter HOUR_BIT_WIDTH = 5  // 24
) (
    input                       clk,
    input                       rst,
    input  [MSEC_BIT_WIDTH-1:0] msec,
    input  [ SEC_BIT_WIDTH-1:0] sec,
    input  [ MIN_BIT_WIDTH-1:0] min,
    input  [HOUR_BIT_WIDTH-1:0] hour,
    input                       sw_display_mode,  // msec,sec / min,hour
    input  [13:0]               distance,         // [추가] mm (0.1cm), 8191 = 에러
    input                       dist_mode,        // [추가] 1: 거리 표시
    output [ 3:0]               fnd_com,
    output [ 7:0]               fnd_font
);

    /* wire ----------------------------------------------------------------------------------------------------*/
    wire [3:0] w_msec_ds1, w_msec_ds10;
    wire [3:0] w_sec_ds1,  w_sec_ds10;
    wire [3:0] w_min_ds1,  w_min_ds10;
    wire [3:0] w_hour_ds1, w_hour_ds10;
    wire [3:0] w_mux_out, w_msec_sec_mux_out, w_min_hour_mux_out;

    wire [2:0] w_ds_sel;
    wire       w_clk_800hz;
    wire       w_dot_onoff;

    /* clock & digit select ------------------------------------------------------------------------------------*/
    clock_div_800hz U_clock_div_800hz (
        .clk        (clk),
        .rst        (rst),
        .o_clk_800hz(w_clk_800hz)
    );

    counter_8 U_counter_8 (
        .clk   (w_clk_800hz),
        .rst   (rst),
        .ds_sel(w_ds_sel)
    );

    /* decoder -------------------------------------------------------------------------------------------------*/
    decoder_2x4 U_DECODER_2X4 (
        .ds_sel (w_ds_sel[1:0]),
        .fnd_com(fnd_com)
    );

    /* digit_splitter (시간) -----------------------------------------------------------------------------------*/
    digit_splitter #(.BIT_WIDTH(MSEC_BIT_WIDTH)) U_MSEC_DIGIT_SPLITTER (
        .dsin(msec),
        .ds1 (w_msec_ds1),
        .ds10(w_msec_ds10)
    );

    digit_splitter #(.BIT_WIDTH(SEC_BIT_WIDTH)) U_SEC_DIGIT_SPLITTER (
        .dsin(sec),
        .ds1 (w_sec_ds1),
        .ds10(w_sec_ds10)
    );

    digit_splitter #(.BIT_WIDTH(MIN_BIT_WIDTH)) U_MIN_DIGIT_SPLITTER (
        .dsin(min),
        .ds1 (w_min_ds1),
        .ds10(w_min_ds10)
    );

    digit_splitter #(.BIT_WIDTH(HOUR_BIT_WIDTH)) U_HOUR_DIGIT_SPLITTER (
        .dsin(hour),
        .ds1 (w_hour_ds1),
        .ds10(w_hour_ds10)
    );

    /* 점멸 dot ------------------------------------------------------------------------------------------------*/
    dot_comparator U_DOT_COMP (
        .msec     (msec),
        .dot_onoff(w_dot_onoff)
    );

    /* MUX (시간) ----------------------------------------------------------------------------------------------*/
    mux_8x1 U_MSEC_SEC_MUX_8x1 (
        .sel    (w_ds_sel),
        .in0    (w_msec_ds1),
        .in1    (w_msec_ds10),
        .in2    (w_sec_ds1),
        .in3    (w_sec_ds10),
        .in4    (4'hf),
        .in5    (4'hf), 
        .in6    ({3'b111, w_dot_onoff}),  // dot display
        .in7    (4'hf),
        .mux_out(w_msec_sec_mux_out)
    );

    mux_8x1 U_MIN_HOUR_MUX_8x1 (
        .sel    (w_ds_sel),
        .in0    (w_min_ds1),
        .in1    (w_min_ds10),
        .in2    (w_hour_ds1),
        .in3    (w_hour_ds10),
        .in4    (4'hf),
        .in5    (4'hf),
        .in6    ({3'b111, w_dot_onoff}),  // dot display
        .in7    (4'hf),
        .mux_out(w_min_hour_mux_out)
    );

    mux_2x1 U_MUX_DISPLAY_MODE (
        .sel    (sw_display_mode),
        .in0    (w_msec_sec_mux_out),
        .in1    (w_min_hour_mux_out),
        .mux_out(w_mux_out)
    );

    /* [추가] 거리 4자리 ---------------------------------------------------------------------------------------*/
    wire [3:0] w_d1       = distance % 10;            // 0.1cm 자리
    wire [3:0] w_d10      = (distance / 10)   % 10;   // 1cm 자리
    wire [3:0] w_d100     = (distance / 100)  % 10;   // 10cm 자리
    wire [3:0] w_d1000    = (distance / 1000) % 10;   // 100cm 자리
    wire       w_dist_err = (distance == 14'd8191);   // 측정 실패
    wire [3:0] w_dist_mux_out;

    mux_8x1 U_DIST_MUX_8x1 (
        .sel    (w_ds_sel),
        .in0    (w_d1),
        .in1    (w_d10),
        .in2    (w_d100),
        .in3    (w_d1000),
        .in4    (4'hf),        // 두 번째 바퀴는 전부 꺼짐
        .in5    (4'hf),
        .in6    (4'hf),
        .in7    (4'hf),
        .mux_out(w_dist_mux_out)
    );

    /* [추가] 시간 / 거리 선택 → bcd ---------------------------------------------------------------------------*/
    wire [3:0] w_digit = dist_mode ? w_dist_mux_out : w_mux_out;
    wire [7:0] w_bcd_font;

    bcd U_bcd (
        .bin     (w_digit),
        .fnd_font(w_bcd_font)
    );

    /* [추가] 에러 글자 "Err" ----------------------------------------------------------------------------------*/
    reg [7:0] error_font;

    always @(*) begin
        case (w_ds_sel)
            3'd0:    error_font = 8'hAF;  // r
            3'd1:    error_font = 8'hAF;  // r
            3'd2:    error_font = 8'h86;  // E
            default: error_font = 8'hFF;  // 꺼짐
        endcase
    end

    /* [추가] 최종 출력 ----------------------------------------------------------------------------------------*/
    // 거리 모드: 1cm 자리(ds_sel = 1)에 소수점 → 123.4
    wire [7:0] w_dist_font = {(w_ds_sel == 3'd1) ? 1'b0 : 1'b1, w_bcd_font[6:0]};

    assign fnd_font = (!dist_mode) ? w_bcd_font  :
                      (w_dist_err) ? error_font  :
                                     w_dist_font;

endmodule


/* dot_comparator ----------------------------------------------------------------------------------------------*/
module dot_comparator (
    input  [6:0] msec,
    output       dot_onoff
);
    // 1: dot off, 0: dot on
    assign dot_onoff = (msec >= 50);
endmodule


/* mux_2x1 -----------------------------------------------------------------------------------------------------*/
module mux_2x1 (
    input        sel,
    input  [3:0] in0,
    input  [3:0] in1,
    output [3:0] mux_out
);
    assign mux_out = (sel) ? in1 : in0;
endmodule


/* clock -------------------------------------------------------------------------------------------------------*/
module clock_div_800hz (
    input      clk,
    input      rst,
    output reg o_clk_800hz
);
    reg [15:0] counter_reg;

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            counter_reg <= 16'd0;
            o_clk_800hz <= 1'b0;
        end else begin
            counter_reg <= counter_reg + 1;
            if (counter_reg == (62_500 - 1)) begin
                counter_reg <= 16'd0;
                o_clk_800hz <= ~o_clk_800hz;
            end
        end
    end
endmodule


module counter_8 (
    input        clk,
    input        rst,
    output [2:0] ds_sel
);
    reg [2:0] counter_reg;

    assign ds_sel = counter_reg;

    always @(posedge clk, posedge rst) begin
        if (rst) counter_reg <= 3'b0;
        else     counter_reg <= counter_reg + 1;
    end
endmodule


module decoder_2x4 (
    input      [1:0] ds_sel,
    output reg [3:0] fnd_com
);
    always @(*) begin
        case (ds_sel)
            2'b00:   fnd_com = 4'b1110;
            2'b01:   fnd_com = 4'b1101;
            2'b10:   fnd_com = 4'b1011;
            2'b11:   fnd_com = 4'b0111;
            default: fnd_com = 4'b1111;
        endcase
    end
endmodule


/* mux ---------------------------------------------------------------------------------------------------------*/
module mux_8x1 (
    input      [2:0] sel,
    input      [3:0] in0,
    input      [3:0] in1,
    input      [3:0] in2,
    input      [3:0] in3,
    input      [3:0] in4,
    input      [3:0] in5,
    input      [3:0] in6,
    input      [3:0] in7,
    output reg [3:0] mux_out
);
    always @(*) begin
        case (sel)
            3'b000:  mux_out = in0;
            3'b001:  mux_out = in1;
            3'b010:  mux_out = in2;
            3'b011:  mux_out = in3;
            3'b100:  mux_out = in4;
            3'b101:  mux_out = in5;
            3'b110:  mux_out = in6;
            3'b111:  mux_out = in7;
            default: mux_out = in0;
        endcase
    end
endmodule


/* digit_splitter ----------------------------------------------------------------------------------------------*/
module digit_splitter #(
    parameter BIT_WIDTH = 7
) (
    input  [BIT_WIDTH-1:0] dsin,
    output [3:0]           ds1,   // 1의 자리
    output [3:0]           ds10   // 10의 자리
);
    assign ds1  = dsin % 10;
    assign ds10 = (dsin / 10) % 10;
endmodule


/* bcd ---------------------------------------------------------------------------------------------------------*/
module bcd (
    input      [3:0] bin,
    output reg [7:0] fnd_font
);
    always @(*) begin
        case (bin)
            4'b0000: fnd_font = 8'hc0;  // 0
            4'b0001: fnd_font = 8'hf9;  // 1
            4'b0010: fnd_font = 8'ha4;  // 2
            4'b0011: fnd_font = 8'hb0;  // 3
            4'b0100: fnd_font = 8'h99;  // 4
            4'b0101: fnd_font = 8'h92;  // 5
            4'b0110: fnd_font = 8'h82;  // 6
            4'b0111: fnd_font = 8'hf8;  // 7
            4'b1000: fnd_font = 8'h80;  // 8
            4'b1001: fnd_font = 8'h90;  // 9
            4'b1010: fnd_font = 8'h88;
            4'b1011: fnd_font = 8'h83;
            4'b1100: fnd_font = 8'hc6;
            4'b1101: fnd_font = 8'ha1;
            4'b1110: fnd_font = 8'h7f;  // dot only
            4'b1111: fnd_font = 8'hff;  // off
            default: fnd_font = 8'hff;
        endcase
    end
endmodule