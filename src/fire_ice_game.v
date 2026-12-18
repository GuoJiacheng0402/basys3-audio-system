`timescale 1ns / 1ps

module fire_ice_game (
    input             clk,
    input             rst,
    input             active,
    input             tick_30hz,
    input             freeze,
    input             btn_u,
    input             btn_d_p,
    input             btn_l,
    input             btn_r,
    input             btn_c_p,
    input             sw_gate,
    input             sw_turbo,
    input             sw_god,
    input      [6:0]  px,
    input      [5:0]  py,
    output reg [15:0] rgb     = 16'h0000,
    output reg [1:0]  g_state = 2'd0,
    output reg [1:0]  level   = 2'd0,
    output reg        who     = 1'b0,
    output reg [3:0]  gems_ok = 4'd0,
    output     [15:0] led_out
);
    localparam [1:0] G_TITLE = 2'd0;
    localparam [1:0] G_PLAY  = 2'd1;
    localparam [1:0] G_WIN   = 2'd2;
    localparam [1:0] G_DEAD  = 2'd3;

    reg [1:0] g_next = G_TITLE;

    function [2:0] map_tile;
        input [1:0] lv;
        input [3:0] tx;
        input [2:0] ty;
        begin
            map_tile = 3'd0;
            if (ty == 3'd0 || ty == 3'd7 || tx == 4'd0 || tx >= 4'd11) map_tile = 3'd1;
            else case (lv)
                2'd0: begin
                    if (ty == 3'd6 && (tx == 4'd3 || tx == 4'd4)) map_tile = 3'd2;
                    if (ty == 3'd6 && (tx == 4'd7 || tx == 4'd8)) map_tile = 3'd3;
                    if (ty == 3'd5 && (tx == 4'd9 || tx == 4'd10)) map_tile = 3'd1;
                    if (ty == 3'd4 && (tx >= 4'd1 && tx <= 4'd8)) map_tile = 3'd1;
                    if (ty == 3'd3 && (tx == 4'd5 || tx == 4'd6)) map_tile = 3'd4;
                    if (ty == 3'd3 && (tx == 4'd1)) map_tile = 3'd1;
                    if (ty == 3'd2 && (tx >= 4'd3 && tx <= 4'd10)) map_tile = 3'd1;
                end
                2'd1: begin
                    if (ty == 3'd6 && tx == 4'd3) map_tile = 3'd5;
                    if (ty == 3'd6 && (tx == 4'd5 || tx == 4'd6)) map_tile = 3'd4;
                    if (ty == 3'd6 && (tx == 4'd8)) map_tile = 3'd1;
                    if (ty == 3'd5 && (tx == 4'd9 || tx == 4'd10)) map_tile = 3'd1;
                    if (ty == 3'd4 && (tx >= 4'd2 && tx <= 4'd8)) map_tile = 3'd1;
                    if (ty == 3'd3 && tx == 4'd5) map_tile = 3'd6;
                    if (ty == 3'd3 && tx == 4'd7) map_tile = 3'd2;
                    if (ty == 3'd3 && tx == 4'd3) map_tile = 3'd3;
                    if (ty == 3'd3 && tx == 4'd1) map_tile = 3'd1;
                    if (ty == 3'd2 && (tx >= 4'd2 && tx <= 4'd10)) map_tile = 3'd1;
                end
                default: begin
                    if (ty == 3'd6 && tx == 4'd2) map_tile = 3'd5;
                    if (ty == 3'd6 && (tx == 4'd4 || tx == 4'd5)) map_tile = 3'd2;
                    if (ty == 3'd6 && (tx == 4'd6 || tx == 4'd7)) map_tile = 3'd3;
                    if (ty == 3'd6 && tx == 4'd9) map_tile = 3'd4;
                    if (ty == 3'd5 && (tx == 4'd10)) map_tile = 3'd1;
                    if (ty == 3'd4 && (tx >= 4'd5 && tx <= 4'd9)) map_tile = 3'd1;
                    if (ty == 3'd4 && (tx == 4'd3 || tx == 4'd4)) map_tile = 3'd7;
                    if (ty == 3'd4 && (tx == 4'd1 || tx == 4'd2)) map_tile = 3'd1;
                    if (ty == 3'd3 && tx == 4'd1) map_tile = 3'd1;
                    if (ty == 3'd2 && (tx >= 4'd2 && tx <= 4'd10)) map_tile = 3'd1;
                end
            endcase
        end
    endfunction

    reg [6:0]        fx = 7'd10, wx = 7'd18;
    reg [7:0]        fyq = 8'd192, wyq = 8'd192;
    reg signed [5:0] fvy = 6'sd0, wvy = 6'sd0;
    reg              fgnd = 1'b1, wgnd = 1'b1;
    reg [5:0]        anim = 6'd0;
    reg [3:0]        g_got = 4'd0;

    wire [5:0] fy = fyq[7:2];
    wire [5:0] wy = wyq[7:2];

    wire [2:0] ft_c = map_tile(level, (fx + 7'd2) >> 3, (fy + 6'd5) >> 3);
    wire [2:0] wt_c = map_tile(level, (wx + 7'd2) >> 3, (wy + 6'd5) >> 3);
    reg  [2:0] ft_c_r = 3'd0;
    reg  [2:0] wt_c_r = 3'd0;
    reg        gate_open = 1'b0;
    reg        f_dead_r  = 1'b0;
    reg        w_dead_r  = 1'b0;
    reg        both_in_r = 1'b0;
    reg        tp1       = 1'b0;

    function is_solid;
        input [2:0] t;
        input       gopen;
        begin
            is_solid = (t == 3'd1) || (t == 3'd6 && !gopen) || (t == 3'd7 && gopen);
        end
    endfunction

    wire [6:0] fd_x = 7'd68, wd_x = 7'd78;
    wire [5:0] fd_y = 6'd8,  wd_y = 6'd8;

    wire [6:0] gx0 = (level == 2'd0) ? 7'd28 : (level == 2'd1) ? 7'd58 : 7'd36;
    wire [5:0] gy0 = (level == 2'd0) ? 6'd50 : (level == 2'd1) ? 6'd26 : 6'd50;
    wire [6:0] gx1 = (level == 2'd0) ? 7'd60 : (level == 2'd1) ? 7'd26 : 7'd52;
    wire [5:0] gy1 = (level == 2'd0) ? 6'd50 : (level == 2'd1) ? 6'd26 : 6'd50;
    wire [6:0] gx2 = 7'd36;
    wire [5:0] gy2 = 6'd10;
    wire [6:0] gx3 = 7'd52;
    wire [5:0] gy3 = 6'd10;

    wire f_door = (fx + 7'd3 >= fd_x) && (fx <= fd_x + 7'd5) && (fy <= fd_y + 6'd4);
    wire w_door = (wx + 7'd3 >= wd_x) && (wx <= wd_x + 7'd5) && (wy <= wd_y + 6'd4);

    always @ (*) begin
        g_next = g_state;
        case (g_state)
            G_TITLE: if (active && btn_c_p) g_next = G_PLAY;
            G_PLAY: begin
                if (tick_30hz && !freeze) begin
                    if (f_dead_r || w_dead_r) g_next = G_DEAD;
                    else if (both_in_r && level == 2'd2) g_next = G_WIN;
                end
            end
            G_WIN,
            G_DEAD: if (active && btn_c_p) g_next = G_PLAY;
        endcase
    end

    reg [6:0] nfx, nwx;
    reg [7:0] nfyq, nwyq;
    reg signed [5:0] nfvy, nwvy;

    always @ (posedge clk) begin
        ft_c_r    <= ft_c;
        wt_c_r    <= wt_c;
        gate_open <= sw_gate || (ft_c_r == 3'd5) || (wt_c_r == 3'd5);
        f_dead_r  <= !sw_god && (ft_c_r == 3'd3 || ft_c_r == 3'd4);
        w_dead_r  <= !sw_god && (wt_c_r == 3'd2 || wt_c_r == 3'd4);
        both_in_r <= f_door && w_door;
        tp1       <= 1'b0;

        if (active) begin
            g_state <= g_next;
            if (btn_d_p && g_state == G_PLAY) who <= ~who;

            if ((g_state != G_PLAY) && (g_next == G_PLAY)) begin
                if (g_state == G_DEAD) begin
                    fx <= 7'd10; wx <= 7'd16; fyq <= 8'd192; wyq <= 8'd192;
                    fvy <= 6'sd0; wvy <= 6'sd0; fgnd <= 1'b1; wgnd <= 1'b1;
                    g_got <= 4'd0; who <= 1'b0;
                end else begin
                    level <= 2'd0;
                    fx <= 7'd10; wx <= 7'd16; fyq <= 8'd192; wyq <= 8'd192;
                    fvy <= 6'sd0; wvy <= 6'sd0; fgnd <= 1'b1; wgnd <= 1'b1;
                    g_got <= 4'd0; who <= 1'b0;
                end
            end else if (g_state == G_PLAY && tick_30hz && !freeze) begin
                anim <= anim + 6'd1;
                if (both_in_r && level < 2'd2) begin
                    level <= level + 2'd1;
                    fx <= 7'd10; wx <= 7'd16; fyq <= 8'd192; wyq <= 8'd192;
                    fvy <= 6'sd0; wvy <= 6'sd0; fgnd <= 1'b1; wgnd <= 1'b1;
                    g_got <= 4'd0; who <= 1'b0;
                end else begin
                    tp1 <= 1'b1;
                    nfx = fx;
                    if (!who) begin
                        if (btn_r) nfx = fx + (sw_turbo ? 7'd2 : 7'd1);
                        else if (btn_l && fx > 7'd8) nfx = fx - (sw_turbo ? 7'd2 : 7'd1);
                    end
                    if (!is_solid(map_tile(level, nfx >> 3, fy >> 3), gate_open) &&
                        !is_solid(map_tile(level, (nfx + 7'd4) >> 3, fy >> 3), gate_open) &&
                        !is_solid(map_tile(level, nfx >> 3, (fy + 6'd6) >> 3), gate_open) &&
                        !is_solid(map_tile(level, (nfx + 7'd4) >> 3, (fy + 6'd6) >> 3), gate_open)) begin
                        fx <= nfx;
                    end

                    nwx = wx;
                    if (who) begin
                        if (btn_r) nwx = wx + (sw_turbo ? 7'd2 : 7'd1);
                        else if (btn_l && wx > 7'd8) nwx = wx - (sw_turbo ? 7'd2 : 7'd1);
                    end
                    if (!is_solid(map_tile(level, nwx >> 3, wy >> 3), gate_open) &&
                        !is_solid(map_tile(level, (nwx + 7'd4) >> 3, wy >> 3), gate_open) &&
                        !is_solid(map_tile(level, nwx >> 3, (wy + 6'd6) >> 3), gate_open) &&
                        !is_solid(map_tile(level, (nwx + 7'd4) >> 3, (wy + 6'd6) >> 3), gate_open)) begin
                        wx <= nwx;
                    end
                end
            end else if (g_state == G_PLAY && tp1) begin
                nfvy = fvy;
                if (!who && btn_u && fgnd) nfvy = -6'sd12;
                else if (fvy < 6'sd10) nfvy = fvy + 6'sd1;
                nfyq = fyq + {{2{nfvy[5]}}, nfvy};
                if (nfvy > 6'sd0 && (
                    is_solid(map_tile(level, fx >> 3, (nfyq[7:2] + 6'd7) >> 3), gate_open) ||
                    is_solid(map_tile(level, (fx + 7'd4) >> 3, (nfyq[7:2] + 6'd7) >> 3), gate_open))) begin
                    fyq  <= {((nfyq[7:2] + 6'd7) & 6'b111_000) - 6'd7, 2'b00};
                    fvy  <= 6'sd0;
                    fgnd <= 1'b1;
                end else if (nfvy < 6'sd0 && (
                    is_solid(map_tile(level, fx >> 3, nfyq[7:2] >> 3), gate_open) ||
                    is_solid(map_tile(level, (fx + 7'd4) >> 3, nfyq[7:2] >> 3), gate_open))) begin
                    fyq  <= {((nfyq[7:2] >> 3) + 6'd1) << 3, 2'b00};
                    fvy  <= 6'sd0;
                    fgnd <= 1'b0;
                end else begin
                    fyq  <= nfyq;
                    fvy  <= nfvy;
                    fgnd <= 1'b0;
                end

                nwvy = wvy;
                if (who && btn_u && wgnd) nwvy = -6'sd12;
                else if (wvy < 6'sd10) nwvy = wvy + 6'sd1;
                nwyq = wyq + {{2{nwvy[5]}}, nwvy};
                if (nwvy > 6'sd0 && (
                    is_solid(map_tile(level, wx >> 3, (nwyq[7:2] + 6'd7) >> 3), gate_open) ||
                    is_solid(map_tile(level, (wx + 7'd4) >> 3, (nwyq[7:2] + 6'd7) >> 3), gate_open))) begin
                    wyq  <= {((nwyq[7:2] + 6'd7) & 6'b111_000) - 6'd7, 2'b00};
                    wvy  <= 6'sd0;
                    wgnd <= 1'b1;
                end else if (nwvy < 6'sd0 && (
                    is_solid(map_tile(level, wx >> 3, nwyq[7:2] >> 3), gate_open) ||
                    is_solid(map_tile(level, (wx + 7'd4) >> 3, nwyq[7:2] >> 3), gate_open))) begin
                    wyq  <= {((nwyq[7:2] >> 3) + 6'd1) << 3, 2'b00};
                    wvy  <= 6'sd0;
                    wgnd <= 1'b0;
                end else begin
                    wyq  <= nwyq;
                    wvy  <= nwvy;
                    wgnd <= 1'b0;
                end

                if (fx + 7'd4 >= gx0 && gx0 + 7'd3 >= fx && fy + 6'd6 >= gy0 && gy0 + 6'd3 >= fy) g_got[0] <= 1'b1;
                if (wx + 7'd4 >= gx1 && gx1 + 7'd3 >= wx && wy + 6'd6 >= gy1 && gy1 + 6'd3 >= wy) g_got[1] <= 1'b1;
                if (fx + 7'd4 >= gx2 && gx2 + 7'd3 >= fx && fy + 6'd6 >= gy2 && gy2 + 6'd3 >= fy) g_got[2] <= 1'b1;
                if (wx + 7'd4 >= gx3 && gx3 + 7'd3 >= wx && wy + 6'd6 >= gy3 && gy3 + 6'd3 >= wy) g_got[3] <= 1'b1;
            end
        end
        gems_ok <= g_got;
        if (rst) g_state <= G_TITLE;
    end

    wire [2:0] pt  = map_tile(level, px[6:3], py[5:3]);
    wire on_fire   = (px >= fx && px < fx + 7'd5 && py >= fy && py < fy + 6'd7);
    wire on_water  = (px >= wx && px < wx + 7'd5 && py >= wy && py < wy + 6'd7);
    wire on_ptr_f  = !who && (px == fx + 7'd2) && (py == fy - 6'd2 || py == fy - 6'd3) && anim[3];
    wire on_ptr_w  = who  && (px == wx + 7'd2) && (py == wy - 6'd2 || py == wy - 6'd3) && anim[3];
    wire on_fdoor  = (px >= fd_x && px < fd_x + 7'd6 && py >= fd_y && py < fd_y + 6'd8);
    wire on_wdoor  = (px >= wd_x && px < wd_x + 7'd6 && py >= wd_y && py < wd_y + 6'd8);
    wire on_g0     = !g_got[0] && ((px >= gx0 ? px - gx0 : gx0 - px) + (py >= gy0 ? py - gy0 : gy0 - py) <= 7'd2);
    wire on_g1     = !g_got[1] && ((px >= gx1 ? px - gx1 : gx1 - px) + (py >= gy1 ? py - gy1 : gy1 - py) <= 7'd2);
    wire on_g2     = !g_got[2] && ((px >= gx2 ? px - gx2 : gx2 - px) + (py >= gy2 ? py - gy2 : gy2 - py) <= 7'd2);
    wire on_g3     = !g_got[3] && ((px >= gx3 ? px - gx3 : gx3 - px) + (py >= gy3 ? py - gy3 : gy3 - py) <= 7'd2);

    reg [6:0] px_r = 7'd0;
    reg [5:0] py_r = 6'd0;
    reg [2:0] pt_r = 3'd0;
    reg       on_fire_r = 1'b0, on_water_r = 1'b0, on_ptr_f_r = 1'b0, on_ptr_w_r = 1'b0;
    reg       on_fdoor_r = 1'b0, on_wdoor_r = 1'b0, on_fgem_r = 1'b0, on_wgem_r = 1'b0;

    always @ (posedge clk) begin
        px_r       <= px;
        py_r       <= py;
        pt_r       <= pt;
        on_fire_r  <= on_fire;
        on_water_r <= on_water;
        on_ptr_f_r <= on_ptr_f;
        on_ptr_w_r <= on_ptr_w;
        on_fdoor_r <= on_fdoor;
        on_wdoor_r <= on_wdoor;
        on_fgem_r  <= on_g0 || on_g2;
        on_wgem_r  <= on_g1 || on_g3;

        rgb <= 16'h0000;
        if (on_ptr_f_r)      rgb <= 16'hFFE0;
        else if (on_ptr_w_r) rgb <= 16'hFFFF;
        else if (on_fire_r)  rgb <= (py_r == fy + 6'd2 && (px_r == fx + 7'd1 || px_r == fx + 7'd3)) ? 16'hFFE0 : 16'hF880;
        else if (on_water_r) rgb <= (py_r == wy + 6'd2 && (px_r == wx + 7'd1 || px_r == wx + 7'd3)) ? 16'hFFFF : 16'h05FF;
        else if (on_fgem_r)  rgb <= 16'hFA00;
        else if (on_wgem_r)  rgb <= 16'h07FF;
        else if (on_fdoor_r) rgb <= (px_r == fd_x || px_r == fd_x + 7'd5 || py_r == fd_y) ? 16'hF800 : 16'h3000;
        else if (on_wdoor_r) rgb <= (px_r == wd_x || px_r == wd_x + 7'd5 || py_r == wd_y) ? 16'h05FF : 16'h00C6;
        else case (pt_r)
            3'd1: rgb <= (py_r[2:0] == 3'd0 || px_r[2:0] == 3'd0) ? 16'h4A69 : 16'h2945;
            3'd2: rgb <= (py_r[2:0] >= 3'd5) ? (anim[2] ? 16'hF800 : 16'hFA60) : 16'h0000;
            3'd3: rgb <= (py_r[2:0] >= 3'd5) ? (anim[2] ? 16'h05FF : 16'h03DF) : 16'h0000;
            3'd4: rgb <= (py_r[2:0] >= 3'd5) ? (anim[2] ? 16'h07E0 : 16'h0540) : 16'h0000;
            3'd5: rgb <= (py_r[2:0] >= 3'd6) ? (gate_open ? 16'h07E0 : 16'hFFE0) : 16'h0000;
            3'd6: rgb <= (!gate_open && (px_r[2:0] >= 3'd2 && px_r[2:0] <= 3'd5)) ? 16'hF81F : 16'h0000;
            3'd7: rgb <= (gate_open && py_r[2:0] <= 3'd2) ? 16'hFFE0 : (py_r[2:0] == 3'd1 && px_r[0] ? 16'h4208 : 16'h0000);
            default: rgb <= 16'h0000;
        endcase
    end

    assign led_out = {who ? 4'h0 : 4'hF, 4'd0, g_got, 2'd0, gate_open, who};
endmodule
