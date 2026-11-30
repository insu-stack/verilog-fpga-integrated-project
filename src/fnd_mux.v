`timescale 1ns / 1ps

module fnd_mux(
    input         sw_mode,       // 0: watch, 1: stopwatch
    input         sw_sensor,     // 1: sr04 (sw_mode보다 우선)
    input         sw_dht11, 
    

    input  [6:0]  watch_msec,
    input  [5:0]  watch_sec,
    input  [5:0]  watch_min,
    input  [4:0]  watch_hour,

    input  [6:0]  sw_msec,
    input  [5:0]  sw_sec,
    input  [5:0]  sw_min,
    input  [4:0]  sw_hour,

    // dht11 ================================
    input         sw_display_mode,  
    input  [7:0]  dht_temp,         // 온도 
    input  [7:0]  dht_humi,         // 습도 
    output        display_mode,     // fnd_controller의 sw_display_mode로 연결
    // =======================================

    // sr04 =================================
    input   [12:0] sr04_distance,
    output  sr04_mode,
    // =====================================
    
    output reg [6:0] msec,
    output reg [5:0] sec,
    output reg [5:0] min,
    output reg [4:0] hour
);
    localparam [12:0] SR04_ERROR_VALUE = 13'd8191;
    localparam sensor_display_mode = 1'b0;   // sec/msec 화면
    // sr04 ==================================
    assign sr04_mode = sw_sensor && !sw_dht11;

    // =================================================

    assign display_mode = ((sw_sensor && !sw_dht11) || (sw_dht11 && !sw_sensor)) ? sensor_display_mode : sw_display_mode;

    always @(*) begin
        msec = watch_msec;
        sec  = watch_sec;
        min  = watch_min;
        hour = watch_hour;

        case ({sw_sensor, sw_mode})
            2'b00: begin   // watch
                msec = watch_msec;
                sec  = watch_sec;
                min  = watch_min;
                hour = watch_hour;
            end
            2'b01: begin   // stopwatch
                msec = sw_msec;
                sec  = sw_sec;
                min  = sw_min;
                hour = sw_hour;
            end
            default: begin // 2'b10, 2'b11: sr04 (아직 모듈 없음, 일단 watch 값 유지)
                msec = watch_msec;
                sec  = watch_sec;
                min  = watch_min;
                hour = watch_hour;
            end
        endcase 
        // dht11 ================================  
        if (sw_dht11 & ~sw_sensor) begin   
            hour = 5'd0;
            min  = 6'd0;
            sec  = (dht_temp > 8'd59) ? 6'd59 : dht_temp[5:0];
            msec = (dht_humi > 8'd99) ? 7'd99 : dht_humi[6:0];
        end
        // =======================================

        // sr04 ==================================
        if (!sw_dht11 & sw_sensor) begin
            hour = 5'd0;
            min = 6'd0;
            if(sr04_distance == SR04_ERROR_VALUE) begin
                sec = 6'd0;
                msec = 7'd0;
            end else begin
                sec = sr04_distance / 100;
                msec = sr04_distance % 100;
            end
        end
    end

endmodule
