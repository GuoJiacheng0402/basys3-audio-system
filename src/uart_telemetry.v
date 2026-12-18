`timescale 1ns / 1ps

module uart_telemetry #(
    parameter integer BAUD_DIV  = 868,
    parameter integer FRAME_DIV = 3_333_333
) (
    input             clk,
    input             en,
    input      [3:0]  fsm_state,
    input      [1:0]  fft_sub,
    input      [3:0]  flags,
    input      [4:0]  vol_level,
    input      [4:0]  vol_peak,
    input      [15:0] peak_bcd,
    input      [11:0] vpp,
    input      [1:0]  game_state,
    input      [7:0]  score,
    output reg [5:0]  fft_rd_idx = 6'd0,
    input      [4:0]  fft_rd_val,
    output reg        tx         = 1'b1
);
    localparam [1:0] U_IDLE  = 2'd0;
    localparam [1:0] U_START = 2'd1;
    localparam [1:0] U_DATA  = 2'd2;
    localparam [1:0] U_STOP  = 2'd3;

    reg [1:0]  state     = U_IDLE;
    reg [1:0]  nextstate = U_IDLE;
    reg [22:0] f_cnt     = 23'd0;
    reg [9:0]  b_cnt     = 10'd0;
    reg [2:0]  bit_idx   = 3'd0;
    reg [5:0]  byte_idx  = 6'd0;
    reg [7:0]  shreg     = 8'hFF;
    reg [7:0]  xsum      = 8'd0;
    reg        sending   = 1'b0;

    wire baud_tick  = (b_cnt >= BAUD_DIV - 1);
    wire frame_fire = en && (f_cnt >= FRAME_DIV - 1);

    reg [7:0] cur_byte;
    always @ (*) begin
        case (byte_idx)
            6'd0:    cur_byte = 8'hAA;
            6'd1:    cur_byte = 8'h55;
            6'd2:    cur_byte = {fsm_state, fft_sub, flags[1:0]};
            6'd3:    cur_byte = {flags[3:2], 1'b0, vol_level};
            6'd4:    cur_byte = {3'd0, vol_peak};
            6'd5:    cur_byte = 8'd0;
            6'd6:    cur_byte = peak_bcd[15:8];
            6'd7:    cur_byte = peak_bcd[7:0];
            6'd8:    cur_byte = {4'd0, vpp[11:8]};
            6'd9:    cur_byte = vpp[7:0];
            6'd10:   cur_byte = {6'd0, game_state};
            6'd11:   cur_byte = score;
            6'd60:   cur_byte = xsum;
            default: cur_byte = {3'd0, fft_rd_val};
        endcase
    end

    always @ (*) begin
        nextstate = state;
        case (state)
            U_IDLE:  if (sending) nextstate = U_START;
            U_START: if (baud_tick) nextstate = U_DATA;
            U_DATA:  if (baud_tick && bit_idx == 3'd7) nextstate = U_STOP;
            U_STOP:  if (baud_tick) nextstate = (byte_idx == 6'd60) ? U_IDLE : U_START;
        endcase
    end

    always @ (posedge clk) begin
        state <= nextstate;
        if (f_cnt >= FRAME_DIV - 1) f_cnt <= 23'd0;
        else f_cnt <= f_cnt + 23'd1;

        if (frame_fire && !sending) begin
            sending    <= 1'b1;
            byte_idx   <= 6'd0;
            fft_rd_idx <= 6'd0;
            xsum       <= 8'd0;
        end

        if (state == U_IDLE) begin
            tx    <= 1'b1;
            b_cnt <= 10'd0;
            if (sending) begin
                shreg <= cur_byte;
                xsum  <= 8'hAA;
            end
        end else begin
            if (baud_tick) b_cnt <= 10'd0;
            else           b_cnt <= b_cnt + 10'd1;

            case (state)
                U_START: begin
                    tx <= 1'b0;
                    if (baud_tick) shreg <= cur_byte;
                end
                U_DATA: begin
                    tx <= shreg[0];
                    if (baud_tick) begin
                        shreg   <= {1'b1, shreg[7:1]};
                        bit_idx <= bit_idx + 3'd1;
                    end
                end
                U_STOP: begin
                    tx <= 1'b1;
                    if (baud_tick) begin
                        bit_idx <= 3'd0;
                        if (byte_idx == 6'd60) begin
                            sending  <= 1'b0;
                            byte_idx <= 6'd0;
                        end else begin
                            byte_idx <= byte_idx + 6'd1;
                            if (byte_idx >= 6'd11 && byte_idx < 6'd59) begin
                                fft_rd_idx <= byte_idx - 6'd11;
                            end
                            if (byte_idx < 6'd59) xsum <= xsum ^ cur_byte;
                        end
                    end
                end
            endcase
        end
    end
endmodule
