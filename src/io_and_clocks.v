`timescale 1ns / 1ps

module clk_div_toggle #(
    parameter integer HALF_PERIOD = 8
) (
    input      clk,
    output reg clk_out = 1'b0,
    output reg rise_en = 1'b0
);
    reg [23:0] cnt = 24'd0;

    always @ (posedge clk) begin
        if (cnt >= HALF_PERIOD - 1) begin
            cnt     <= 24'd0;
            clk_out <= ~clk_out;
            rise_en <= ~clk_out;
        end else begin
            cnt     <= cnt + 24'd1;
            rise_en <= 1'b0;
        end
    end
endmodule

// Power-on reset pulse, plus a reboot pulse after the button is held for HOLD_CYCLES.
module reset_ctrl #(
    parameter integer HOLD_CYCLES  = 300_000_000,   // 3 s at 100 MHz
    parameter integer PULSE_CYCLES = 100            // 1 us, covers several 6.25 MHz edges
) (
    input      clk,
    input      btn,
    output reg rst = 1'b1
);
    reg [1:0]  btn_s     = 2'b00;
    reg [28:0] hold_cnt  = 29'd0;
    reg        fired     = 1'b0;
    reg [23:0] pulse_cnt = 24'd0;

    wire hold_hit = btn_s[1] && !fired && (hold_cnt == HOLD_CYCLES - 1);

    always @ (posedge clk) begin
        btn_s <= {btn_s[0], btn};

        if (!btn_s[1]) begin
            hold_cnt <= 29'd0;
            fired    <= 1'b0;
        end else if (hold_hit) begin
            fired    <= 1'b1;
        end else if (!fired) begin
            hold_cnt <= hold_cnt + 29'd1;
        end

        if (hold_hit) begin
            rst       <= 1'b1;
            pulse_cnt <= 24'd0;
        end else if (rst) begin
            if (pulse_cnt >= PULSE_CYCLES - 1) rst <= 1'b0;
            else                               pulse_cnt <= pulse_cnt + 24'd1;
        end
    end
endmodule

module btn_debounce #(
    parameter integer DEB_CYCLES = 1_500_000
) (
    input      clk,
    input      raw,
    output reg level  = 1'b0,
    output reg rise_p = 1'b0,
    output reg fall_p = 1'b0
);
    reg        s0  = 1'b0;
    reg        s1  = 1'b0;
    reg [21:0] cnt = 22'd0;

    always @ (posedge clk) begin
        s0     <= raw;
        s1     <= s0;
        rise_p <= 1'b0;
        fall_p <= 1'b0;
        if (s1 == level) begin
            cnt <= 22'd0;
        end else if (cnt >= DEB_CYCLES - 1) begin
            cnt    <= 22'd0;
            level  <= s1;
            rise_p <= s1;
            fall_p <= ~s1;
        end else begin
            cnt <= cnt + 22'd1;
        end
    end
endmodule

module hold_timer_fsm #(
    parameter integer HOLD_STEP = 625_000
) (
    input             clk,
    input             en,
    input             btn_level,
    output            hold_done,
    output reg [6:0]  progress = 7'd0
);
    localparam [1:0] H_IDLE  = 2'd0;
    localparam [1:0] H_COUNT = 2'd1;
    localparam [1:0] H_WAIT  = 2'd2;

    reg [1:0]  state     = H_IDLE;
    reg [1:0]  nextstate = H_IDLE;
    reg [21:0] sub_cnt   = 22'd0;
    wire       step_tick = (sub_cnt >= HOLD_STEP - 1);
    wire       reached   = step_tick && (progress >= 7'd95);

    always @ (*) begin
        nextstate = state;
        case (state)
            H_IDLE:  if (en && btn_level) nextstate = H_COUNT;
            H_COUNT: begin
                if (!en || !btn_level) nextstate = H_IDLE;
                else if (reached)      nextstate = H_WAIT;
            end
            H_WAIT:  if (!btn_level) nextstate = H_IDLE;
            default: nextstate = H_IDLE;
        endcase
    end

    always @ (posedge clk) begin
        state <= nextstate;
        if (state != H_COUNT) begin
            sub_cnt  <= 22'd0;
            progress <= 7'd0;
        end else if (step_tick) begin
            sub_cnt  <= 22'd0;
            if (progress < 7'd96) progress <= progress + 7'd1;
        end else begin
            sub_cnt <= sub_cnt + 22'd1;
        end
    end

    assign hold_done = (state == H_COUNT) && reached;
endmodule

module seg7_dec (
    input      [4:0] code,
    output reg [6:0] seg
);
    always @ (*) begin
        case (code)
            5'd0:    seg = 7'b1000000;
            5'd1:    seg = 7'b1111001;
            5'd2:    seg = 7'b0100100;
            5'd3:    seg = 7'b0110000;
            5'd4:    seg = 7'b0011001;
            5'd5:    seg = 7'b0010010;
            5'd6:    seg = 7'b0000010;
            5'd7:    seg = 7'b1111000;
            5'd8:    seg = 7'b0000000;
            5'd9:    seg = 7'b0010000;
            5'd10:   seg = 7'b0001000;
            5'd11:   seg = 7'b0000011;
            5'd12:   seg = 7'b1000110;
            5'd13:   seg = 7'b0100001;
            5'd14:   seg = 7'b0000110;
            5'd15:   seg = 7'b0001110;
            5'd16:   seg = 7'b0111111;
            5'd17:   seg = 7'b1000111;
            5'd18:   seg = 7'b0001100;
            5'd19:   seg = 7'b0010010;
            5'd20:   seg = 7'b1000001;
            5'd21:   seg = 7'b0001001;
            5'd22:   seg = 7'b0000111;
            5'd23:   seg = 7'b0101111;
            5'd24:   seg = 7'b0100011;
            default: seg = 7'b1111111;
        endcase
    end
endmodule

module seg7_mux (
    input             clk,
    input      [4:0]  d3,
    input      [4:0]  d2,
    input      [4:0]  d1,
    input      [4:0]  d0,
    input      [3:0]  dp_mask,
    output reg [6:0]  seg = 7'b1111111,
    output reg        dp  = 1'b1,
    output reg [3:0]  an  = 4'b1111
);
    reg [15:0] cnt = 16'd0;
    reg [1:0]  sel = 2'd0;

    always @ (posedge clk) begin
        cnt <= cnt + 16'd1;
        if (cnt == 16'hFFFF) sel <= sel + 2'd1;
    end

    reg [4:0] cur_code;
    always @ (*) begin
        case (sel)
            2'd0: cur_code = d0;
            2'd1: cur_code = d1;
            2'd2: cur_code = d2;
            2'd3: cur_code = d3;
        endcase
    end

    wire [6:0] dec_seg;
    seg7_dec u_dec (.code(cur_code), .seg(dec_seg));

    always @ (posedge clk) begin
        seg <= dec_seg;
        dp  <= ~dp_mask[sel];
        case (sel)
            2'd0: an <= 4'b1110;
            2'd1: an <= 4'b1101;
            2'd2: an <= 4'b1011;
            2'd3: an <= 4'b0111;
        endcase
    end
endmodule
