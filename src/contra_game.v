`timescale 1ns / 1ps

module contra_game (
    input             clk,
    input             rst,
    input             active,
    input             tick_30hz,
    input             freeze,
    input             btn_u,
    input             btn_d,
    input             btn_l,
    input             btn_r,
    input             btn_c_p,
    input             sw_auto,
    input             sw_turbo,
    input             sw_spread,
    input      [6:0]  px,
    input      [5:0]  py,
    output reg [15:0] rgb     = 16'h0000,
    output reg [1:0]  g_state = 2'd0,
    output reg [1:0]  hp      = 2'd3,
    output reg [7:0]  score   = 8'd0,
    output     [15:0] led_out
);
    localparam [1:0] C_TITLE = 2'd0;
    localparam [1:0] C_PLAY  = 2'd1;
    localparam [1:0] C_WIN   = 2'd2;
    localparam [1:0] C_OVER  = 2'd3;

    reg [1:0] g_next = C_TITLE;

    function [1:0] stage_tile;
        input [5:0] tx;
        input [2:0] ty;
        begin
            stage_tile = 2'd0;
            if (ty == 3'd7) begin
                if (tx == 6'd14 || tx == 6'd15 || tx == 6'd27 || tx == 6'd28) stage_tile = 2'd3;
                else stage_tile = 2'd1;
            end else if (ty == 3'd5 && ((tx >= 6'd5 && tx <= 6'd9) || (tx >= 6'd18 && tx <= 6'd23) || (tx >= 6'd32 && tx <= 6'd36) || (tx >= 6'd40 && tx <= 6'd43))) begin
                stage_tile = 2'd2;
            end else if (ty == 3'd3 && ((tx >= 6'd11 && tx <= 6'd16) || (tx >= 6'd25 && tx <= 6'd30))) begin
                stage_tile = 2'd2;
            end else if (tx == 6'd47 && ty >= 3'd1 && ty <= 3'd6) begin
                stage_tile = 2'd1;
            end
        end
    endfunction

    reg [8:0]        pl_x   = 9'd16;
    reg [7:0]        pl_yq  = 8'd184;
    reg signed [5:0] pl_vy  = 6'sd0;
    reg              pl_gnd = 1'b1;
    reg              facing = 1'b0;
    reg              crouch = 1'b0;
    reg              has_s  = 1'b0;
    reg [5:0]        invuln = 6'd0;
    reg [3:0]        fcd    = 4'd0;
    reg [8:0]        cam_x  = 9'd0;
    reg [5:0]        anim   = 6'd0;
    reg              pend_f = 1'b0;

    wire [5:0] pl_y = pl_yq[7:2];
    wire       spread_on = has_s || sw_spread;

    reg        cap_on = 1'b1;
    wire [8:0] cap_x  = 9'd112;
    wire [5:0] cap_y  = 6'd16;

    reg        pb_on [0:5];
    reg [8:0]  pb_x  [0:5];
    reg [5:0]  pb_y  [0:5];
    reg signed [3:0] pb_vx [0:5];
    reg signed [3:0] pb_vy [0:5];

    reg        eb_on [0:3];
    reg [8:0]  eb_x  [0:3];
    reg [5:0]  eb_y  [0:3];
    reg signed [3:0] eb_vx [0:3];

    reg        en_on [0:3];
    reg [8:0]  en_x  [0:3];
    reg [5:0]  en_y  [0:3];
    reg [5:0]  en_cd [0:3];
    reg [1:0]  en_hp [0:3];

    reg [4:0]  boss_hp = 5'd20;
    reg [5:0]  boss_cd = 6'd30;
    reg [2:0]  boss_fl = 3'd0;
    wire [8:0] boss_x  = 9'd366;
    wire [5:0] boss_y  = 6'd28;

    integer i;
    wire [5:0] pl_h = crouch ? 6'd4 : 6'd9;
    wire [5:0] pl_top = crouch ? (pl_y + 6'd5) : pl_y;
    wire       in_pit = (pl_y >= 6'd54);

    always @ (*) begin
        g_next = g_state;
        case (g_state)
            C_TITLE: if (active && btn_c_p) g_next = C_PLAY;
            C_PLAY: begin
                if (tick_30hz && !freeze) begin
                    if (boss_hp == 5'd0) g_next = C_WIN;
                    else if ((hp == 2'd0) || (in_pit && hp == 2'd1)) g_next = C_OVER;
                end
            end
            C_WIN,
            C_OVER: if (active && btn_c_p) g_next = C_PLAY;
        endcase
    end

    reg [8:0] npx;
    reg [7:0] npyq;
    reg signed [5:0] npvy;
    reg [2:0] slot;
    reg       do_fire;
    reg       tp1 = 1'b0;
    reg       tp2 = 1'b0;

    always @ (posedge clk) begin
        tp1 <= 1'b0;
        tp2 <= 1'b0;
        if (active && g_state == C_PLAY && btn_c_p) pend_f <= 1'b1;
        if (!active) pend_f <= 1'b0;

        if (active) begin
            g_state <= g_next;
            if ((g_state != C_PLAY) && (g_next == C_PLAY)) begin
                pl_x <= 9'd16; pl_yq <= 8'd184; pl_vy <= 6'sd0; pl_gnd <= 1'b1;
                facing <= 1'b0; crouch <= 1'b0; has_s <= 1'b0;
                hp <= 2'd3; invuln <= 6'd20; fcd <= 4'd0; cam_x <= 9'd0; score <= 8'd0;
                cap_on <= 1'b1;
                boss_hp <= 5'd20; boss_cd <= 6'd30; boss_fl <= 3'd0;
                en_on[0] <= 1'b1; en_x[0] <= 9'd96;  en_y[0] <= 6'd47; en_cd[0] <= 6'd35; en_hp[0] <= 2'd2;
                en_on[1] <= 1'b1; en_x[1] <= 9'd164; en_y[1] <= 6'd31; en_cd[1] <= 6'd40; en_hp[1] <= 2'd2;
                en_on[2] <= 1'b1; en_x[2] <= 9'd212; en_y[2] <= 6'd47; en_cd[2] <= 6'd30; en_hp[2] <= 2'd2;
                en_on[3] <= 1'b1; en_x[3] <= 9'd276; en_y[3] <= 6'd31; en_cd[3] <= 6'd25; en_hp[3] <= 2'd2;
                for (i = 0; i < 6; i = i + 1) pb_on[i] <= 1'b0;
                for (i = 0; i < 4; i = i + 1) eb_on[i] <= 1'b0;
                pend_f <= 1'b0;
            end else if (g_state == C_PLAY && tick_30hz && !freeze) begin
                tp1  <= 1'b1;
                anim <= anim + 6'd1;
                if (invuln > 6'd0) invuln <= invuln - 6'd1;
                if (fcd > 4'd0) fcd <= fcd - 4'd1;
                if (boss_fl > 3'd0) boss_fl <= boss_fl - 3'd1;

                crouch <= btn_d && pl_gnd;
                npx = pl_x;
                if (!(btn_d && pl_gnd)) begin
                    if (btn_r && pl_x < 9'd356) begin npx = pl_x + (sw_turbo ? 9'd2 : 9'd1); facing <= 1'b0; end
                    else if (btn_l && pl_x > cam_x + 9'd2) begin npx = pl_x - (sw_turbo ? 9'd2 : 9'd1); facing <= 1'b1; end
                end
                pl_x <= npx;
                if (npx > cam_x + 9'd36) begin
                    cam_x <= (npx - 9'd36 > 9'd288) ? 9'd288 : (npx - 9'd36);
                end
            end else if (g_state == C_PLAY && tp1) begin
                tp2 <= 1'b1;
                npvy = pl_vy;
                if (btn_u && pl_gnd && !btn_d) npvy = -6'sd12;
                else if (pl_vy < 6'sd10) npvy = pl_vy + 6'sd1;
                npyq = pl_yq + {{2{npvy[5]}}, npvy};

                if (in_pit) begin
                    if (hp > 2'd1) begin
                        hp <= hp - 2'd1;
                        pl_x <= cam_x + 9'd10;
                        pl_yq <= 8'd96;
                        pl_vy <= 6'sd0;
                        invuln <= 6'd45;
                    end
                end else if (npvy >= 6'sd0 && (
                    stage_tile(pl_x[8:3], (npyq[7:2] + 6'd9) >> 3) == 2'd1 ||
                    stage_tile((pl_x + 9'd4) >> 3, (npyq[7:2] + 6'd9) >> 3) == 2'd1 ||
                    ((stage_tile(pl_x[8:3], (npyq[7:2] + 6'd9) >> 3) == 2'd2 || stage_tile((pl_x + 9'd4) >> 3, (npyq[7:2] + 6'd9) >> 3) == 2'd2) && ((pl_y + 6'd9) <= (((npyq[7:2] + 6'd9) & 6'b111_000) + 6'd2))))) begin
                    pl_yq  <= {((npyq[7:2] + 6'd9) & 6'b111_000) - 6'd9, 2'b00};
                    pl_vy  <= 6'sd0;
                    pl_gnd <= 1'b1;
                end else begin
                    pl_yq  <= npyq;
                    pl_vy  <= npvy;
                    pl_gnd <= 1'b0;
                end

                if (cap_on && pl_x + 9'd6 >= cap_x && cap_x + 9'd6 >= pl_x && pl_y <= cap_y + 6'd8 && pl_y + 6'd9 >= cap_y) begin
                    cap_on <= 1'b0;
                    has_s  <= 1'b1;
                    score  <= score + 8'd15;
                end

                do_fire = (pend_f || sw_auto) && (fcd == 4'd0);
                pend_f <= 1'b0;
                if (do_fire) begin
                    fcd <= sw_auto ? 4'd9 : 4'd6;
                    slot = 3'd7;
                    for (i = 0; i < 6; i = i + 1) if (!pb_on[i] && slot == 3'd7) slot = i[2:0];
                    if (slot < 3'd6) begin
                        pb_on[slot] <= 1'b1;
                        pb_x[slot]  <= facing ? (pl_x - 9'd1) : (pl_x + 9'd5);
                        pb_y[slot]  <= crouch ? (pl_y + 6'd6) : (pl_y + 6'd3);
                        pb_vx[slot] <= facing ? -4'sd3 : 4'sd3;
                        pb_vy[slot] <= 4'sd0;
                    end
                    if (spread_on) begin
                        if (!pb_on[4] && slot != 3'd4) begin
                            pb_on[4] <= 1'b1; pb_x[4] <= facing ? pl_x : (pl_x + 9'd5); pb_y[4] <= pl_y + 6'd3;
                            pb_vx[4] <= facing ? -4'sd3 : 4'sd3; pb_vy[4] <= -4'sd1;
                        end
                        if (!pb_on[5] && slot != 3'd5) begin
                            pb_on[5] <= 1'b1; pb_x[5] <= facing ? pl_x : (pl_x + 9'd5); pb_y[5] <= pl_y + 6'd3;
                            pb_vx[5] <= facing ? -4'sd3 : 4'sd3; pb_vy[5] <= 4'sd1;
                        end
                    end
                end

                for (i = 0; i < 6; i = i + 1) begin
                    if (pb_on[i]) begin
                        pb_x[i] <= pb_x[i] + {{5{pb_vx[i][3]}}, pb_vx[i]};
                        pb_y[i] <= pb_y[i] + {{2{pb_vy[i][3]}}, pb_vy[i]};
                        if (pb_x[i] < cam_x || pb_x[i] > cam_x + 9'd95 || pb_y[i] < 6'd2 || pb_y[i] > 6'd61) begin
                            pb_on[i] <= 1'b0;
                        end else if (cap_on && pb_x[i] + 9'd2 >= cap_x && pb_x[i] <= cap_x + 9'd5 && pb_y[i] + 6'd2 >= cap_y && pb_y[i] <= cap_y + 6'd5) begin
                            cap_on <= 1'b0; has_s <= 1'b1; pb_on[i] <= 1'b0; score <= score + 8'd15;
                        end else if (pb_x[i] >= boss_x && pb_x[i] <= boss_x + 9'd10 && pb_y[i] >= boss_y && pb_y[i] <= boss_y + 6'd16 && boss_hp > 5'd0) begin
                            pb_on[i] <= 1'b0;
                            boss_hp  <= boss_hp - 5'd1;
                            boss_fl  <= 3'd3;
                            score    <= score + 8'd5;
                        end
                    end
                end
            end else if (g_state == C_PLAY && tp2) begin
                for (i = 0; i < 4; i = i + 1) begin
                    if (en_on[i]) begin
                        if (pb_on[0] && pb_x[0] >= en_x[i] && pb_x[0] <= en_x[i] + 9'd6 && pb_y[0] >= en_y[i] && pb_y[0] <= en_y[i] + 6'd9) begin pb_on[0] <= 1'b0; if (en_hp[i] == 2'd1) begin en_on[i] <= 1'b0; score <= score + 8'd10; end else en_hp[i] <= en_hp[i] - 2'd1; end
                        else if (pb_on[1] && pb_x[1] >= en_x[i] && pb_x[1] <= en_x[i] + 9'd6 && pb_y[1] >= en_y[i] && pb_y[1] <= en_y[i] + 6'd9) begin pb_on[1] <= 1'b0; if (en_hp[i] == 2'd1) begin en_on[i] <= 1'b0; score <= score + 8'd10; end else en_hp[i] <= en_hp[i] - 2'd1; end
                        else if (pb_on[2] && pb_x[2] >= en_x[i] && pb_x[2] <= en_x[i] + 9'd6 && pb_y[2] >= en_y[i] && pb_y[2] <= en_y[i] + 6'd9) begin pb_on[2] <= 1'b0; if (en_hp[i] == 2'd1) begin en_on[i] <= 1'b0; score <= score + 8'd10; end else en_hp[i] <= en_hp[i] - 2'd1; end
                        else if (pb_on[3] && pb_x[3] >= en_x[i] && pb_x[3] <= en_x[i] + 9'd6 && pb_y[3] >= en_y[i] && pb_y[3] <= en_y[i] + 6'd9) begin pb_on[3] <= 1'b0; if (en_hp[i] == 2'd1) begin en_on[i] <= 1'b0; score <= score + 8'd10; end else en_hp[i] <= en_hp[i] - 2'd1; end
                        else if (pb_on[4] && pb_x[4] >= en_x[i] && pb_x[4] <= en_x[i] + 9'd6 && pb_y[4] >= en_y[i] && pb_y[4] <= en_y[i] + 6'd9) begin pb_on[4] <= 1'b0; if (en_hp[i] == 2'd1) begin en_on[i] <= 1'b0; score <= score + 8'd10; end else en_hp[i] <= en_hp[i] - 2'd1; end
                        else if (pb_on[5] && pb_x[5] >= en_x[i] && pb_x[5] <= en_x[i] + 9'd6 && pb_y[5] >= en_y[i] && pb_y[5] <= en_y[i] + 6'd9) begin pb_on[5] <= 1'b0; if (en_hp[i] == 2'd1) begin en_on[i] <= 1'b0; score <= score + 8'd10; end else en_hp[i] <= en_hp[i] - 2'd1; end

                        if (en_x[i] >= cam_x + 9'd10 && en_x[i] <= cam_x + 9'd92) begin
                            if (en_cd[i] == 6'd0) begin
                                en_cd[i] <= sw_turbo ? 6'd32 : 6'd50;
                                if (!eb_on[i]) begin
                                    eb_on[i] <= 1'b1;
                                    eb_x[i]  <= en_x[i] - 9'd2;
                                    eb_y[i]  <= en_y[i] + 6'd3;
                                    eb_vx[i] <= -4'sd2;
                                end
                            end else en_cd[i] <= en_cd[i] - 6'd1;
                        end
                    end
                end

                if (cam_x >= 9'd270 && boss_hp > 5'd0) begin
                    if (boss_cd == 6'd0) begin
                        boss_cd <= sw_turbo ? 6'd26 : 6'd42;
                        if (!eb_on[0]) begin eb_on[0] <= 1'b1; eb_x[0] <= boss_x - 9'd2; eb_y[0] <= anim[5] ? 6'd50 : 6'd34; eb_vx[0] <= -4'sd2; end
                        if (!eb_on[1]) begin eb_on[1] <= 1'b1; eb_x[1] <= boss_x - 9'd2; eb_y[1] <= 6'd26; eb_vx[1] <= -4'sd2; end
                    end else boss_cd <= boss_cd - 6'd1;
                end

                for (i = 0; i < 4; i = i + 1) begin
                    if (eb_on[i]) begin
                        eb_x[i] <= eb_x[i] + {{5{eb_vx[i][3]}}, eb_vx[i]};
                        if (eb_x[i] < cam_x + 9'd2) eb_on[i] <= 1'b0;
                        else if (invuln == 6'd0 && eb_x[i] >= pl_x && eb_x[i] <= pl_x + 9'd5 && eb_y[i] >= pl_top && eb_y[i] <= pl_top + pl_h) begin
                            eb_on[i] <= 1'b0;
                            if (hp > 2'd0) hp <= hp - 2'd1;
                            invuln <= 6'd45;
                        end
                    end
                end
            end
        end
        if (rst) begin
            g_state <= C_TITLE;
            pend_f  <= 1'b0;
        end
    end

    reg [8:0] wx_r1 = 9'd0, wx_r2 = 9'd0;
    reg [6:0] px_r1 = 7'd0, px_r2 = 7'd0;
    reg [5:0] py_r1 = 6'd0, py_r2 = 6'd0;
    reg [1:0] wt_r2 = 2'd0;
    reg       on_pl_r2 = 1'b0, on_cap_r2 = 1'b0, on_boss_r2 = 1'b0;
    reg       on_pb_r2 = 1'b0, on_eb_r2  = 1'b0, on_en_r2   = 1'b0;

    wire [1:0] wt  = stage_tile(wx_r1[8:3], py_r1[5:3]);
    wire on_pl = (invuln == 6'd0 || !invuln[2]) &&
                 (wx_r1 >= pl_x && wx_r1 < pl_x + (crouch ? 9'd8 : 9'd5)) &&
                 (py_r1 >= pl_top && py_r1 < pl_top + pl_h);
    wire on_cap = cap_on && (wx_r1 >= cap_x && wx_r1 < cap_x + 9'd6 && py_r1 >= cap_y && py_r1 < cap_y + 6'd6);
    wire on_boss = (boss_hp > 5'd0) && (wx_r1 >= boss_x && wx_r1 < boss_x + 9'd10 && py_r1 >= boss_y && py_r1 < boss_y + 6'd16);

    reg on_pb, on_eb, on_en;
    always @ (*) begin
        on_pb = 1'b0; on_eb = 1'b0; on_en = 1'b0;
        for (i = 0; i < 6; i = i + 1)
            if (pb_on[i] && wx_r1 >= pb_x[i] && wx_r1 <= pb_x[i] + 9'd2 && py_r1 >= pb_y[i] && py_r1 <= pb_y[i] + 6'd1) on_pb = 1'b1;
        for (i = 0; i < 4; i = i + 1) begin
            if (eb_on[i] && wx_r1 >= eb_x[i] && wx_r1 <= eb_x[i] + 9'd2 && py_r1 >= eb_y[i] && py_r1 <= eb_y[i] + 6'd1) on_eb = 1'b1;
            if (en_on[i] && wx_r1 >= en_x[i] && wx_r1 < en_x[i] + 9'd5 && py_r1 >= en_y[i] && py_r1 < en_y[i] + 6'd9) on_en = 1'b1;
        end
    end

    always @ (posedge clk) begin
        wx_r1 <= cam_x + {2'd0, px};
        px_r1 <= px;
        py_r1 <= py;

        wx_r2      <= wx_r1;
        px_r2      <= px_r1;
        py_r2      <= py_r1;
        wt_r2      <= wt;
        on_pl_r2   <= on_pl;
        on_cap_r2  <= on_cap;
        on_boss_r2 <= on_boss;
        on_pb_r2   <= on_pb;
        on_eb_r2   <= on_eb;
        on_en_r2   <= on_en;

        rgb <= 16'h0004;
        if (py_r2 >= 6'd2 && py_r2 <= 6'd4 && px_r2 >= 7'd3 && px_r2 <= 7'd17) begin
            if ((px_r2 <= 7'd6 && hp >= 2'd1) || (px_r2 >= 7'd8 && px_r2 <= 7'd11 && hp >= 2'd2) || (px_r2 >= 7'd13 && hp >= 2'd3)) rgb <= 16'hF800;
        end else if (py_r2 >= 6'd2 && py_r2 <= 6'd4 && cam_x >= 9'd270 && px_r2 >= 7'd52 && px_r2 <= 7'd91) begin
            if (px_r2 < 7'd52 + {1'b0, boss_hp, 1'b0}) rgb <= 16'hFA00;
            else rgb <= 16'h2104;
        end else if (on_pb_r2) begin
            rgb <= spread_on ? 16'hFFE0 : 16'h07FF;
        end else if (on_eb_r2) begin
            rgb <= anim[1] ? 16'hF81F : 16'hFFFF;
        end else if (on_pl_r2) begin
            rgb <= (py_r2 == pl_top + 6'd1) ? 16'hF800 : (py_r2 < pl_top + 6'd4) ? 16'hFD8F : 16'h041F;
        end else if (on_en_r2) begin
            rgb <= (py_r2[1:0] == 2'd0) ? 16'hFFE0 : 16'hE186;
        end else if (on_cap_r2) begin
            rgb <= (wx_r2 == cap_x || wx_r2 == cap_x + 9'd5 || py_r2 == cap_y || py_r2 == cap_y + 6'd5) ? 16'hFFFF : 16'hF800;
        end else if (on_boss_r2) begin
            if (boss_fl != 3'd0) rgb <= 16'hFFFF;
            else if (wx_r2 >= boss_x + 9'd2 && wx_r2 <= boss_x + 9'd7 && py_r2 >= boss_y + 6'd4 && py_r2 <= boss_y + 6'd11)
                rgb <= anim[2] ? 16'hF800 : 16'hB000;
            else rgb <= 16'h632C;
        end else case (wt_r2)
            2'd1: rgb <= (py_r2[2:0] == 3'd0) ? 16'h5D48 : ((wx_r2[2:0] == 3'd0 || py_r2[2:0] == 3'd4) ? 16'h39E7 : 16'h2124);
            2'd2: rgb <= (py_r2[2:0] <= 3'd2) ? 16'h6B4D : 16'h0004;
            2'd3: rgb <= (py_r2[2:0] >= 3'd3) ? (anim[2] ? 16'h02DF : 16'h0194) : 16'h0004;
            default: rgb <= (wx_r2[4:0] == 5'd7 && py_r2[4:0] == 5'd11) ? 16'h4208 : 16'h0004;
        endcase
    end

    wire [15:0] bhp_bar = (boss_hp >= 5'd16) ? 16'hFFFF : ((16'd1 << boss_hp[3:0]) - 16'd1);
    assign led_out = (cam_x >= 9'd270) ? bhp_bar : {hp[1], hp[0], 1'b0, spread_on, 4'd0, score};
endmodule
