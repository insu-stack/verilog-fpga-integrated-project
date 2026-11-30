module sr04_cntr (
    input            clk,
    input            rst,
    input            sr04_start,
    input            echo,
    input            us_tick,
    output           trig,
    output reg       clear,
    output     [12:0] distance
);

    localparam IDLE = 0, START = 1, WAIT = 2, DISTANCE = 3, STOP = 4;
    reg [2:0] c_state, n_state;
    reg [15:0] tick_cnt_reg, tick_cnt_next;
    reg [12:0] distance_reg, distance_next;
    reg echo_reg, echo_sync;
    reg trig_reg, trig_next;

    // Inetegrated Logic Analyzer
    // probing trig, echo, fsm c_state


    assign distance = distance_reg;
    assign trig = trig_reg;

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            c_state <= IDLE;
            tick_cnt_reg <= 0;
            distance_reg <= 0;
            trig_reg <= 0;
        end else begin
            c_state <= n_state;
            tick_cnt_reg <= tick_cnt_next;
            distance_reg <= distance_next;
            trig_reg <= trig_next;
        end
    end

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            echo_sync <= 0;
            echo_reg  <= 0;
        end else begin
            echo_reg  <= echo;
            echo_sync <= echo_reg;
        end
    end

    always @(*) begin
        n_state = c_state;
        tick_cnt_next = tick_cnt_reg;
        distance_next = distance_reg;
        trig_next = trig_reg;
        clear = 0;
        case (c_state)
            IDLE: begin
                clear = 1;
                if (sr04_start) begin
                    tick_cnt_next = 0;
                    distance_next = 0;
                    n_state = START;
                end
            end
            START: begin
                clear = 0;
                trig_next = 1'b1;
                if (us_tick) begin
                    if (tick_cnt_reg == 10) begin
                        n_state = WAIT;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            WAIT: begin
                trig_next = 1'b0;
                if (echo_sync) begin
                    tick_cnt_next = 0;
                    n_state = DISTANCE;
                end
            end
            DISTANCE: begin
                if (us_tick) begin
                    if (!echo_sync) begin
                        if(tick_cnt_reg < 105 | tick_cnt_reg > 25_500) begin
                            distance_next = 8191;
                        end else begin
                            distance_next = (tick_cnt_reg * 10) / 58;
                        end
                        tick_cnt_next = 0;
                        n_state = STOP;
                    end else begin
                        if (tick_cnt_reg >= 38_000 - 1) begin
                            distance_next = 8191;
                            tick_cnt_next = 0;
                            n_state = STOP;
                        end
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            STOP: begin
                if (us_tick) begin
                    if (tick_cnt_reg >= 60_000) begin
                        n_state = IDLE;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
        endcase
    end


endmodule
