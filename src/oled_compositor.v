`timescale 1ns / 1ps

module oled_compositor #(
    parameter integer NUM_APPS = 10
) (
    input             clk,
    input             frame_tick,
    input      [12:0] pixel_index,
    input      [3:0]  sys_state,
    input      [3:0]  sel_app,
    input      [7:0]  boot_prog,
    input      [6:0]  hold_prog,
    input      [1:0]  theme,
    input             sw_dim,
    input             sw_uart,
    input             sw_demo,
    input             sw_border,
    input      [1:0]  eff_sens,
    input             vu_horiz,
    input      [4:0]  vol_level,
    input      [4:0]  vol_peak,
    input      [1:0]  fft_sub,
    input             fft_solo,
    input      [15:0] fft_band_sw,
    output     [5:0]  fft_rd_idx,
    input      [4:0]  fft_rd_val,
    output     [3:0]  fft_g16_idx,
    input      [4:0]  fft_g16_val,
    input      [4:0]  fft_pk16_val,
    input      [6:0]  wf_wr_col,
    output     [12:0] wf_rd_addr,
    input      [4:0]  wf_rd_data,
    input             scope_hold,
    output     [6:0]  sc_rd_x,
    input      [5:0]  sc_rd_y,
    input      [2:0]  calc_op,
    input             calc_lmode,
    input      [7:0]  calc_a,
    input      [7:0]  calc_b,
    input      [15:0] calc_res,
    input      [19:0] calc_rbcd,
    input      [11:0] calc_abcd,
    input      [11:0] calc_bbcd,
    input      [2:0]  set_cur,
    input             cal_flash,
    input             abt_page,
    output     [6:0]  g_px,
    output     [5:0]  g_py,
    input      [15:0] duo_rgb,
    input      [1:0]  duo_st,
    input      [15:0] run_rgb,
    input      [1:0]  run_st,
    input             plug_on,     // a plug-in app owns the body area (rows 10..63)
    input      [15:0] plug_rgb,
    output reg [15:0] oled_data = 16'h0000
);
    localparam [3:0] S_BOOT      = 4'd0;
    localparam [3:0] S_HOME      = 4'd1;
    localparam [3:0] S_APP_VU    = 4'd2;
    localparam [3:0] S_APP_FFT   = 4'd3;
    localparam [3:0] S_APP_SCOPE = 4'd4;
    localparam [3:0] S_APP_DUO   = 4'd5;
    localparam [3:0] S_APP_RUN   = 4'd6;
    localparam [3:0] S_APP_CALC  = 4'd7;
    localparam [3:0] S_APP_SET   = 4'd8;
    localparam [3:0] S_APP_ABOUT = 4'd9;
    localparam [3:0] S_APP_SEQ   = 4'd10;
    localparam [3:0] S_APP_TLC   = 4'd11;

    (* rom_style = "distributed" *) reg [4:0]  font_rom [0:511];
    (* rom_style = "distributed" *) reg [15:0] icon_rom [0:255];
    (* rom_style = "distributed" *) reg [15:0] inf_rom  [0:31];
    (* rom_style = "block" *)       reg [15:0] logo_rom [0:1023];
    initial begin
        $readmemh("font_5x7.mem", font_rom);
        $readmemh("icons_8x16.mem", icon_rom);
        $readmemh("inferno_32.mem", inf_rom);
        $readmemh("nusri_logo.mem", logo_rom);
    end

    function [4:0] div3;
        input [6:0] v;
        reg [15:0] m;
        begin
            m = {9'd0, v} * 16'd171;
            div3 = m[13:9];
        end
    endfunction

    function [3:0] div6;
        input [6:0] v;
        reg [4:0] d3;
        begin
            d3 = div3(v);
            div6 = d3[4:1];
        end
    endfunction

    function [4:0] div5;
        input [6:0] v;
        reg [15:0] m;
        begin
            m = {9'd0, v} * 16'd205;
            div5 = m[14:10];
        end
    endfunction

    function [7:0] hex_ch;
        input [3:0] n;
        begin
            hex_ch = (n < 4'd10) ? (8'd48 + {4'd0, n}) : (8'd55 + {4'd0, n});
        end
    endfunction

    function [5:0] ch_idx;
        input [7:0] asc;
        begin
            ch_idx = (asc >= 8'h20 && asc < 8'h60) ? (asc - 8'h20) : 6'd0;
        end
    endfunction

    reg [6:0] wf_col_snap = 7'd0;
    reg [5:0] blink_cnt   = 6'd0;
    always @ (posedge clk) begin
        if (frame_tick) begin
            wf_col_snap <= wf_wr_col;
            blink_cnt   <= blink_cnt + 6'd1;
        end
    end
    wire blink_on = blink_cnt[4];

    reg [12:0] pidx_r = 13'd0;
    always @ (posedge clk) pidx_r <= pixel_index;

    wire [7:0]  q32  = pidx_r[12:5];
    wire [15:0] prod = ({8'd0, q32} << 7) + ({8'd0, q32} << 5) + ({8'd0, q32} << 3) + ({8'd0, q32} << 1) + {8'd0, q32};
    wire [5:0]  py_w = prod[14:9];
    wire [1:0]  rm_w = q32[1:0] + py_w[1:0];
    wire [6:0]  px_w = {rm_w, pidx_r[4:0]};

    reg [6:0] px = 7'd0;
    reg [5:0] py = 6'd0;
    always @ (posedge clk) begin
        px <= px_w;
        py <= py_w;
    end

    assign g_px = px;
    assign g_py = py;

    wire [7:0] wf_raw_c = {1'b0, wf_col_snap} + {1'b0, px};
    wire [6:0] wf_c     = (wf_raw_c >= 8'd96) ? (wf_raw_c - 8'd96) : wf_raw_c[6:0];
    wire [5:0] wf_row   = (py >= 6'd16) ? (6'd63 - py) : 6'd0;
    assign wf_rd_addr   = {1'b0, wf_c, 5'd0} + {2'd0, wf_c, 4'd0} + {7'd0, wf_row};

    assign fft_rd_idx  = px[6:1];
    assign sc_rd_x     = px;

    reg [6:0] px_prev   = 7'd0;
    reg [5:0] sc_y_prev = 6'd24;
    reg [5:0] sc_y_cur  = 6'd24;
    always @ (posedge clk) begin
        px_prev <= px;
        if (px == 7'd0) begin
            sc_y_prev <= sc_rd_y;
            sc_y_cur  <= sc_rd_y;
        end else if (px != px_prev) begin
            sc_y_prev <= sc_y_cur;
            sc_y_cur  <= sc_rd_y;
        end
    end
    wire [5:0] sc_ymin_w = (sc_y_prev <= sc_y_cur) ? sc_y_prev : sc_y_cur;
    wire [5:0] sc_ymax_w = (sc_y_prev >= sc_y_cur) ? sc_y_prev : sc_y_cur;

    wire in_boot_logo = (sys_state == S_BOOT) && (px >= 7'd4 && px <= 7'd27 && py >= 6'd8 && py <= 6'd37);
    wire in_abt_logo  = (sys_state == S_APP_ABOUT) && !abt_page && (px >= 7'd2 && px <= 7'd25 && py >= 6'd11 && py <= 6'd40);
    wire logo_in_w    = in_boot_logo || in_abt_logo;
    wire [4:0] lg_x   = (sys_state == S_BOOT) ? (px - 7'd4) : (px - 7'd2);
    wire [4:0] lg_y   = (sys_state == S_BOOT) ? (py - 6'd8) : (py - 6'd11);
    wire [9:0] lg_addr = {1'b0, lg_y, 4'd0} + {2'd0, lg_y, 3'd0} + {5'd0, lg_x};

    reg [15:0] c_text, c_line, c_panel, c_acc;
    always @ (*) begin
        case (theme)
            2'b00: begin c_text = 16'hEF3B; c_line = 16'h4228; c_panel = 16'h10A3; c_acc = 16'hFBC0; end
            2'b01: begin c_text = 16'hB7F6; c_line = 16'h1B43; c_panel = 16'h01C1; c_acc = 16'h27E8; end
            2'b10: begin c_text = 16'hFEEF; c_line = 16'h5A40; c_panel = 16'h20E0; c_acc = 16'hFD20; end
            2'b11: begin c_text = 16'hDF3E; c_line = 16'h52AA; c_panel = 16'h18E3; c_acc = 16'h7E7F; end
        endcase
    end

    function [15:0] app_col;
        input [3:0] id;
        input [1:0] th;
        input [15:0] acc;
        begin
            if (th != 2'b00) app_col = acc;
            else case (id)
                4'd0:    app_col = 16'h07E0;
                4'd1:    app_col = 16'h26CF;
                4'd2:    app_col = 16'h065D;
                4'd3:    app_col = 16'hF9C2;
                4'd4:    app_col = 16'hF106;
                4'd5:    app_col = 16'h57EA;
                4'd6:    app_col = 16'h7DFD;
                4'd8:    app_col = 16'hFFE0;
                4'd9:    app_col = 16'hC81F;
                default: app_col = 16'hFBC0;
            endcase
        end
    endfunction

    wire in_hc0  = (px >= 7'd1  && px <= 7'd22);
    wire in_hc1  = (px >= 7'd25 && px <= 7'd46);
    wire in_hc2  = (px >= 7'd49 && px <= 7'd70);
    wire in_hc3  = (px >= 7'd73 && px <= 7'd94);
    wire in_hr0  = (py >= 6'd12 && py <= 6'd36);
    wire in_hr1  = (py >= 6'd38 && py <= 6'd62);
    wire [1:0] h_col = in_hc3 ? 2'd3 : (in_hc2 ? 2'd2 : (in_hc1 ? 2'd1 : 2'd0));
    wire       h_row = in_hr1;
    wire       h_val = (in_hc0 || in_hc1 || in_hc2 || in_hc3) && (in_hr0 || in_hr1);
    // 8 tiles per page; page = sel_app[3]. Tiles past the last app are empty slots.
    wire [3:0] h_id  = {sel_app[3], h_row, h_col};
    wire       h_ex  = (h_id < NUM_APPS);
    wire       h_sel = h_val && (h_id == sel_app);
    wire [4:0] hlx   = in_hc3 ? (px - 7'd73) : (in_hc2 ? (px - 7'd49) : (in_hc1 ? (px - 7'd25) : (px - 7'd1)));
    wire [4:0] hly   = in_hr1 ? (py - 6'd38) : (py - 6'd12);

    wire [15:0] h_irow = icon_rom[{h_id, hly[3:0] - 4'd3}];
    wire        h_ihit = (sys_state == S_HOME) && h_val && (hlx >= 5'd3 && hlx <= 5'd18 && hly >= 5'd3 && hly <= 5'd12) && h_irow[4'd15 - (hlx - 5'd3)];

    wire [3:0] c_col16 = div6(px);
    assign fft_g16_idx = c_col16;
    wire [2:0] c_sub16 = px - ({3'd0, c_col16} << 2) - ({3'd0, c_col16} << 1);

    wire [6:0] tx_d2 = px - 7'd2;
    wire [3:0] ci_d2 = div6(tx_d2);
    wire [2:0] cs_d2 = tx_d2 - ({3'd0, ci_d2} << 2) - ({3'd0, ci_d2} << 1);

    wire [6:0] tx_bt = px - 7'd32;
    wire [3:0] ci_bt = div6(tx_bt);
    wire [2:0] cs_bt = tx_bt - ({3'd0, ci_bt} << 2) - ({3'd0, ci_bt} << 1);

    wire [6:0] tx_g2 = (px - 7'd18) >> 1;
    wire [3:0] ci_g2 = div6(tx_g2);
    wire [2:0] cs_g2 = tx_g2 - ({3'd0, ci_g2} << 2) - ({3'd0, ci_g2} << 1);

    wire [6:0] tx_gp = px - 7'd27;
    wire [3:0] ci_gp = div6(tx_gp);
    wire [2:0] cs_gp = tx_gp - ({3'd0, ci_gp} << 2) - ({3'd0, ci_gp} << 1);

    wire [6:0] tx_sc = px - 7'd70;
    wire [3:0] ci_sc = div6(tx_sc);
    wire [2:0] cs_sc = tx_sc - ({3'd0, ci_sc} << 2) - ({3'd0, ci_sc} << 1);

    wire [4:0] hl_o  = hlx - 5'd3;
    wire [3:0] ci_hl = div6({2'd0, hl_o});
    wire [2:0] cs_hl = hl_o - ({1'b0, ci_hl} << 2) - ({1'b0, ci_hl} << 1);

    wire [6:0] op_dx = px - 7'd4;
    reg  [2:0] op_ci;
    reg  [3:0] op_sub;
    always @ (*) begin
        if (op_dx < 7'd11)      begin op_ci = 3'd0; op_sub = op_dx[3:0]; end
        else if (op_dx < 7'd22) begin op_ci = 3'd1; op_sub = op_dx - 7'd11; end
        else if (op_dx < 7'd33) begin op_ci = 3'd2; op_sub = op_dx - 7'd22; end
        else if (op_dx < 7'd44) begin op_ci = 3'd3; op_sub = op_dx - 7'd33; end
        else if (op_dx < 7'd55) begin op_ci = 3'd4; op_sub = op_dx - 7'd44; end
        else if (op_dx < 7'd66) begin op_ci = 3'd5; op_sub = op_dx - 7'd55; end
        else if (op_dx < 7'd77) begin op_ci = 3'd6; op_sub = op_dx - 7'd66; end
        else                    begin op_ci = 3'd7; op_sub = op_dx - 7'd77; end
    end

    wire [3:0] vtens = (vol_level >= 5'd10) ? 4'd1 : 4'd0;
    wire [3:0] vones = (vol_level >= 5'd10) ? (vol_level - 5'd10) : vol_level[3:0];
    wire is_game = (sys_state == S_APP_DUO) || (sys_state == S_APP_RUN);

    wire [2:0] s_row = (py - 6'd12) >> 3;
    wire [2:0] s_ry  = py - 6'd12 - {s_row, 3'd0};

    wire [5:0] dy_vu  = (py >= 6'd14) ? (py - 6'd14) : 6'd0;
    wire [4:0] vu_t5  = div3({1'b0, dy_vu});
    wire [3:0] vu_top = vu_t5[3:0];
    wire [1:0] vu_rem = dy_vu - ({vu_top, 1'b0} + vu_top);
    wire [3:0] vu_idx = 4'd15 - vu_top;
    wire [15:0] vu_col = (vu_idx <= 4'd4) ? 16'h07E0 : (vu_idx <= 4'd10) ? 16'hFFE0 : 16'hF800;

    wire [6:0] dx_vh  = (px >= 7'd8) ? (px - 7'd8) : 7'd0;
    wire [4:0] vh_i5  = div5(dx_vh);
    wire [3:0] vh_idx = vh_i5[3:0];
    wire [2:0] vh_rem = dx_vh - ({1'b0, vh_idx} << 2) - vh_idx;
    wire [15:0] vh_col = (vh_idx <= 4'd4) ? 16'h07E0 : (vh_idx <= 4'd10) ? 16'hFFE0 : 16'hF800;

    wire [5:0] fft_h_full  = {1'b0, fft_rd_val} + {2'd0, fft_rd_val[4:1]};
    wire [5:0] fft_h_g16   = {1'b0, fft_g16_val} + {2'd0, fft_g16_val[4:1]};
    wire [5:0] fft_pk_h    = {1'b0, fft_pk16_val} + {2'd0, fft_pk16_val[4:1]};
    wire       g16_bit_w   = fft_band_sw[4'd15 - c_col16];
    wire       g16_muted_w = fft_solo ? ~g16_bit_w : g16_bit_w;

    wire [3:0] hdr_sub  = sys_state - 4'd2;
    wire [3:0] hdr_id   = (sys_state == S_HOME) ? sel_app : hdr_sub;
    wire [15:0] sel_hcol = app_col(h_id, theme, c_acc);
    wire [15:0] hdr_col  = app_col(hdr_id, theme, c_acc);

    reg [6:0]  px_m = 7'd0;
    reg [5:0]  py_m = 6'd0;
    reg        logo_in_r = 1'b0;
    reg [15:0] logo_px   = 16'h0000;
    reg        h_val_r = 1'b0, h_sel_r = 1'b0, h_ihit_r = 1'b0, h_ex_r = 1'b0;
    reg [3:0]  h_id_r = 4'd0, hdr_id_r = 4'd0;
    reg [4:0]  hlx_r = 5'd0, hly_r = 5'd0;
    reg [3:0]  c_col16_r = 4'd0, ci_d2_r = 4'd0, ci_bt_r = 4'd0, ci_g2_r = 4'd0;
    reg [3:0]  ci_gp_r = 4'd0, ci_sc_r = 4'd0, ci_hl_r = 4'd0;
    reg [2:0]  c_sub16_r = 3'd0, cs_d2_r = 3'd0, cs_bt_r = 3'd0, cs_g2_r = 3'd0;
    reg [2:0]  cs_gp_r = 3'd0, cs_sc_r = 3'd0, cs_hl_r = 3'd0;
    reg [2:0]  op_ci_r = 3'd0, s_row_r = 3'd0, s_ry_r = 3'd0;
    reg [3:0]  op_sub_r = 4'd0, vu_idx_r = 4'd0, vh_idx_r = 4'd0;
    reg [1:0]  vu_rem_r = 2'd0;
    reg [2:0]  vh_rem_r = 3'd0;
    reg [15:0] vu_col_r = 16'd0, vh_col_r = 16'd0, sel_hcol_r = 16'd0, hdr_col_r = 16'd0;
    reg [5:0]  fft_h_full_r = 6'd0, fft_h_g16_r = 6'd0, fft_pk_h_r = 6'd0;
    reg [4:0]  fft_rv_r = 5'd0, fft_g16_rv_r = 5'd0, fft_pk_rv_r = 5'd0;
    reg        g16_muted_r = 1'b0;
    reg [5:0]  sc_ymin_r = 6'd24, sc_ymax_r = 6'd24;

    always @ (posedge clk) begin
        px_m         <= px;
        py_m         <= py;
        logo_in_r    <= logo_in_w;
        logo_px      <= logo_rom[lg_addr];
        h_val_r      <= h_val;
        h_sel_r      <= h_sel;
        h_ex_r       <= h_ex;
        h_ihit_r     <= h_ihit;
        h_id_r       <= h_id;
        hdr_id_r     <= hdr_id;
        hlx_r        <= hlx;
        hly_r        <= hly;
        c_col16_r    <= c_col16;
        c_sub16_r    <= c_sub16;
        ci_d2_r      <= ci_d2;
        cs_d2_r      <= cs_d2;
        ci_bt_r      <= ci_bt;
        cs_bt_r      <= cs_bt;
        ci_g2_r      <= ci_g2;
        cs_g2_r      <= cs_g2;
        ci_gp_r      <= ci_gp;
        cs_gp_r      <= cs_gp;
        ci_sc_r      <= ci_sc;
        cs_sc_r      <= cs_sc;
        ci_hl_r      <= ci_hl;
        cs_hl_r      <= cs_hl;
        op_ci_r      <= op_ci;
        op_sub_r     <= op_sub;
        s_row_r      <= s_row;
        s_ry_r       <= s_ry;
        vu_idx_r     <= vu_idx;
        vu_rem_r     <= vu_rem;
        vu_col_r     <= vu_col;
        vh_idx_r     <= vh_idx;
        vh_rem_r     <= vh_rem;
        vh_col_r     <= vh_col;
        sel_hcol_r   <= sel_hcol;
        hdr_col_r    <= hdr_col;
        fft_h_full_r <= fft_h_full;
        fft_h_g16_r  <= fft_h_g16;
        fft_pk_h_r   <= fft_pk_h;
        fft_rv_r     <= fft_rd_val;
        fft_g16_rv_r <= fft_g16_val;
        fft_pk_rv_r  <= fft_pk16_val;
        g16_muted_r  <= g16_muted_w;
        sc_ymin_r    <= sc_ymin_w;
        sc_ymax_r    <= sc_ymax_w;
    end

    reg       ch_en_w;
    reg [7:0] ch_ask_w;
    reg [2:0] ch_row_w;
    reg [2:0] ch_col_w;
    reg [15:0] txt_col_w;

    always @ (*) begin
        ch_en_w   = 1'b0;
        ch_ask_w  = " ";
        ch_row_w  = 3'd0;
        ch_col_w  = 3'd0;
        txt_col_w = c_text;

        if (!is_game && sys_state != S_BOOT && py_m >= 6'd1 && py_m <= 6'd7 && px_m >= 7'd2 && px_m <= 7'd61) begin
            if (cs_d2_r < 3'd5) begin
                ch_en_w   = 1'b1;
                ch_row_w  = py_m - 6'd1;
                ch_col_w  = cs_d2_r;
                txt_col_w = 16'h0000;
                case (hdr_id_r)
                    4'd0:    case (ci_d2_r) 0:ch_ask_w="V";1:ch_ask_w="U";2:ch_ask_w=" ";3:ch_ask_w="M";4:ch_ask_w="E";5:ch_ask_w="T";6:ch_ask_w="E";7:ch_ask_w="R"; default:ch_en_w=0; endcase
                    4'd1:    case (ci_d2_r) 0:ch_ask_w="S";1:ch_ask_w="P";2:ch_ask_w="E";3:ch_ask_w="C";4:ch_ask_w="T";5:ch_ask_w="R";6:ch_ask_w="U";7:ch_ask_w="M"; default:ch_en_w=0; endcase
                    4'd2:    case (ci_d2_r) 0:ch_ask_w="S";1:ch_ask_w="C";2:ch_ask_w="O";3:ch_ask_w="P";4:ch_ask_w="E"; default:ch_en_w=0; endcase
                    4'd3:    case (ci_d2_r) 0:ch_ask_w="F";1:ch_ask_w="I";2:ch_ask_w="R";3:ch_ask_w="E";4:ch_ask_w=" ";5:ch_ask_w="&";6:ch_ask_w=" ";7:ch_ask_w="I";8:ch_ask_w="C";9:ch_ask_w="E"; default:ch_en_w=0; endcase
                    4'd4:    case (ci_d2_r) 0:ch_ask_w="C";1:ch_ask_w="O";2:ch_ask_w="N";3:ch_ask_w="T";4:ch_ask_w="R";5:ch_ask_w="A"; default:ch_en_w=0; endcase
                    4'd5:    case (ci_d2_r) 0:ch_ask_w="B";1:ch_ask_w="I";2:ch_ask_w="N";3:ch_ask_w=" ";4:ch_ask_w="C";5:ch_ask_w="A";6:ch_ask_w="L";7:ch_ask_w="C"; default:ch_en_w=0; endcase
                    4'd6:    case (ci_d2_r) 0:ch_ask_w="S";1:ch_ask_w="E";2:ch_ask_w="T";3:ch_ask_w="T";4:ch_ask_w="I";5:ch_ask_w="N";6:ch_ask_w="G";7:ch_ask_w="S"; default:ch_en_w=0; endcase
                    4'd7:    case (ci_d2_r) 0:ch_ask_w="A";1:ch_ask_w="B";2:ch_ask_w="O";3:ch_ask_w="U";4:ch_ask_w="T"; default:ch_en_w=0; endcase
                    4'd8:    case (ci_d2_r) 0:ch_ask_w="S";1:ch_ask_w="E";2:ch_ask_w="Q";4:ch_ask_w="D";5:ch_ask_w="E";6:ch_ask_w="T";7:ch_ask_w="E";8:ch_ask_w="C";9:ch_ask_w="T"; default:ch_en_w=0; endcase
                    4'd9:    case (ci_d2_r) 0:ch_ask_w="T";1:ch_ask_w="R";2:ch_ask_w="A";3:ch_ask_w="F";4:ch_ask_w="F";5:ch_ask_w="I";6:ch_ask_w="C"; default:ch_en_w=0; endcase
                    default: ch_en_w = 1'b0;
                endcase
            end
        end else if (!is_game && sys_state != S_BOOT && py_m >= 6'd1 && py_m <= 6'd7 && px_m >= 7'd78 && px_m <= 7'd95) begin
            if (c_sub16_r < 3'd5) begin
                ch_en_w   = 1'b1;
                ch_row_w  = py_m - 6'd1;
                ch_col_w  = c_sub16_r;
                txt_col_w = sw_demo ? 16'hFFE0 : (sw_uart ? 16'h07FF : c_text);
                case (c_col16_r)        // "S<n>", or "S1<n>" for states 10..15
                    4'd13: if (sys_state >= 4'd10) ch_ask_w = "S"; else ch_en_w = 1'b0;
                    4'd14: ch_ask_w = (sys_state >= 4'd10) ? "1" : "S";
                    4'd15: ch_ask_w = 8'd48 + ((sys_state >= 4'd10) ? {4'd0, sys_state - 4'd10} : {4'd0, sys_state});
                    default: ch_en_w = 1'b0;
                endcase
            end
        end else if (sys_state == S_BOOT && py_m <= 6'd34 && px_m >= 7'd32 && px_m <= 7'd91 && cs_bt_r < 3'd5) begin
            // title rows only (10..34); without the row limit this branch hid the name lines below
            if (py_m >= 6'd10 && py_m <= 6'd16) begin
                ch_en_w = 1'b1; ch_row_w = py_m - 6'd10; ch_col_w = cs_bt_r; txt_col_w = 16'hFFFF;
                case (ci_bt_r) 0:ch_ask_w="B";1:ch_ask_w="A";2:ch_ask_w="S";3:ch_ask_w="Y";4:ch_ask_w="S";6:ch_ask_w="3"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd19 && py_m <= 6'd25) begin
                ch_en_w = 1'b1; ch_row_w = py_m - 6'd19; ch_col_w = cs_bt_r; txt_col_w = 16'hFBC0;
                case (ci_bt_r) 0:ch_ask_w="A";1:ch_ask_w="U";2:ch_ask_w="D";3:ch_ask_w="I";4:ch_ask_w="O";6:ch_ask_w="S";7:ch_ask_w="Y";8:ch_ask_w="S"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd28 && py_m <= 6'd34) begin
                ch_en_w = 1'b1; ch_row_w = py_m - 6'd28; ch_col_w = cs_bt_r; txt_col_w = 16'h065D;
                case (ci_bt_r) 0:ch_ask_w="E";1:ch_ask_w="E";2:ch_ask_w="S";3:ch_ask_w="4";4:ch_ask_w="7";5:ch_ask_w="2";6:ch_ask_w="5"; default:ch_en_w=0; endcase
            end
        end else if (sys_state == S_BOOT && py_m >= 6'd44 && py_m <= 6'd50 && c_sub16_r < 3'd5) begin
            // "GUO JIACHENG", columns 2..13 of the 6 px grid (x = 12..82)
            ch_en_w = 1'b1; ch_row_w = py_m - 6'd44; ch_col_w = c_sub16_r; txt_col_w = c_text;
            case (c_col16_r)
                2:ch_ask_w="G";3:ch_ask_w="U";4:ch_ask_w="O";6:ch_ask_w="J";7:ch_ask_w="I";8:ch_ask_w="A";
                9:ch_ask_w="C";10:ch_ask_w="H";11:ch_ask_w="E";12:ch_ask_w="N";13:ch_ask_w="G";
                default: ch_en_w = 1'b0;
            endcase
        end else if (sys_state == S_BOOT && py_m >= 6'd52 && py_m <= 6'd58 && px_m >= 7'd2 && cs_d2_r < 3'd5) begin
            // "& OU YANG", columns 3..11 of the grid shifted by 2 px (x = 20..72)
            ch_en_w = 1'b1; ch_row_w = py_m - 6'd52; ch_col_w = cs_d2_r; txt_col_w = c_text;
            case (ci_d2_r)
                3:ch_ask_w="&";5:ch_ask_w="O";6:ch_ask_w="U";8:ch_ask_w="Y";9:ch_ask_w="A";10:ch_ask_w="N";11:ch_ask_w="G";
                default: ch_en_w = 1'b0;
            endcase
        end else if (sys_state == S_HOME && h_val_r && hlx_r >= 5'd3 && hlx_r <= 5'd19 && hly_r >= 5'd16 && hly_r <= 5'd22) begin
            if (cs_hl_r < 3'd5) begin
                ch_en_w   = 1'b1;
                ch_row_w  = hly_r - 5'd16;
                ch_col_w  = cs_hl_r;
                txt_col_w = h_sel_r ? 16'h0000 : c_text;
                case (h_id_r)
                    4'd0:    case (ci_hl_r) 0:ch_ask_w=" ";1:ch_ask_w="V";2:ch_ask_w="U"; default:ch_en_w=0; endcase
                    4'd1:    case (ci_hl_r) 0:ch_ask_w="F";1:ch_ask_w="F";2:ch_ask_w="T"; default:ch_en_w=0; endcase
                    4'd2:    case (ci_hl_r) 0:ch_ask_w="S";1:ch_ask_w="C";2:ch_ask_w="P"; default:ch_en_w=0; endcase
                    4'd3:    case (ci_hl_r) 0:ch_ask_w="D";1:ch_ask_w="U";2:ch_ask_w="O"; default:ch_en_w=0; endcase
                    4'd4:    case (ci_hl_r) 0:ch_ask_w="R";1:ch_ask_w="U";2:ch_ask_w="N"; default:ch_en_w=0; endcase
                    4'd5:    case (ci_hl_r) 0:ch_ask_w="C";1:ch_ask_w="A";2:ch_ask_w="L"; default:ch_en_w=0; endcase
                    4'd6:    case (ci_hl_r) 0:ch_ask_w="S";1:ch_ask_w="E";2:ch_ask_w="T"; default:ch_en_w=0; endcase
                    4'd7:    case (ci_hl_r) 0:ch_ask_w="A";1:ch_ask_w="B";2:ch_ask_w="T"; default:ch_en_w=0; endcase
                    4'd8:    case (ci_hl_r) 0:ch_ask_w="S";1:ch_ask_w="E";2:ch_ask_w="Q"; default:ch_en_w=0; endcase
                    4'd9:    case (ci_hl_r) 0:ch_ask_w="T";1:ch_ask_w="L";2:ch_ask_w="C"; default:ch_en_w=0; endcase
                    default: ch_en_w = 1'b0;    // empty slot
                endcase
            end
        end else if (sys_state == S_APP_CALC && py_m >= 6'd12 && py_m <= 6'd18 && c_sub16_r < 3'd5) begin
            ch_row_w = py_m - 6'd12; ch_col_w = c_sub16_r;
            case (c_col16_r)
                4'd0: begin ch_en_w=1; ch_ask_w="A"; txt_col_w=16'h065D; end
                4'd1: begin ch_en_w=1; ch_ask_w=":"; txt_col_w=c_line; end
                4'd11: begin ch_en_w=1; ch_ask_w=hex_ch(calc_a[7:4]); txt_col_w=c_text; end
                4'd12: begin ch_en_w=1; ch_ask_w=hex_ch(calc_a[3:0]); txt_col_w=c_text; end
                4'd13: begin ch_en_w=1; ch_ask_w=hex_ch(calc_abcd[11:8]); txt_col_w=16'hFD80; end
                4'd14: begin ch_en_w=1; ch_ask_w=hex_ch(calc_abcd[7:4]); txt_col_w=16'hFD80; end
                4'd15: begin ch_en_w=1; ch_ask_w=hex_ch(calc_abcd[3:0]); txt_col_w=16'hFD80; end
                default: ch_en_w = 1'b0;
            endcase
        end else if (sys_state == S_APP_CALC && py_m >= 6'd21 && py_m <= 6'd27 && px_m >= 7'd4 && px_m <= 7'd91) begin
            if (op_sub_r >= 4'd3 && op_sub_r <= 4'd7) begin
                ch_en_w   = 1'b1;
                ch_row_w  = py_m - 6'd21;
                ch_col_w  = op_sub_r - 4'd3;
                txt_col_w = (op_ci_r == calc_op) ? 16'h0000 : c_text;
                case (op_ci_r)
                    3'd0: ch_ask_w="+";
                    3'd1: ch_ask_w="-";
                    3'd2: ch_ask_w="*";
                    3'd3: ch_ask_w="&";
                    3'd4: ch_ask_w="\\";
                    3'd5: ch_ask_w="^";
                    3'd6: ch_ask_w="<";
                    3'd7: ch_ask_w=">";
                endcase
            end
        end else if (sys_state == S_APP_CALC && py_m >= 6'd30 && py_m <= 6'd36 && c_sub16_r < 3'd5) begin
            ch_row_w = py_m - 6'd30; ch_col_w = c_sub16_r;
            case (c_col16_r)
                4'd0: begin ch_en_w=1; ch_ask_w="B"; txt_col_w=16'hFBC0; end
                4'd1: begin ch_en_w=1; ch_ask_w=":"; txt_col_w=c_line; end
                4'd11: begin ch_en_w=1; ch_ask_w=hex_ch(calc_b[7:4]); txt_col_w=c_text; end
                4'd12: begin ch_en_w=1; ch_ask_w=hex_ch(calc_b[3:0]); txt_col_w=c_text; end
                4'd13: begin ch_en_w=1; ch_ask_w=hex_ch(calc_bbcd[11:8]); txt_col_w=16'hFD80; end
                4'd14: begin ch_en_w=1; ch_ask_w=hex_ch(calc_bbcd[7:4]); txt_col_w=16'hFD80; end
                4'd15: begin ch_en_w=1; ch_ask_w=hex_ch(calc_bbcd[3:0]); txt_col_w=16'hFD80; end
                default: ch_en_w = 1'b0;
            endcase
        end else if (sys_state == S_APP_CALC && py_m >= 6'd41 && py_m <= 6'd47 && c_sub16_r < 3'd5) begin
            ch_row_w = py_m - 6'd41; ch_col_w = c_sub16_r;
            case (c_col16_r)
                4'd0:  begin ch_en_w=1; ch_ask_w="="; txt_col_w=16'h07E0; end
                4'd2:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_res[15:12]); txt_col_w=16'h07FF; end
                4'd3:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_res[11:8]); txt_col_w=16'h07FF; end
                4'd4:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_res[7:4]); txt_col_w=16'h07FF; end
                4'd5:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_res[3:0]); txt_col_w=16'h07FF; end
                4'd7:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_rbcd[19:16]); txt_col_w=16'h07E0; end
                4'd8:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_rbcd[15:12]); txt_col_w=16'h07E0; end
                4'd9:  begin ch_en_w=1; ch_ask_w=hex_ch(calc_rbcd[11:8]); txt_col_w=16'h07E0; end
                4'd10: begin ch_en_w=1; ch_ask_w=hex_ch(calc_rbcd[7:4]); txt_col_w=16'h07E0; end
                4'd11: begin ch_en_w=1; ch_ask_w=hex_ch(calc_rbcd[3:0]); txt_col_w=16'h07E0; end
                4'd13: begin ch_en_w=1; ch_ask_w="L"; txt_col_w=c_line; end
                4'd14: begin ch_en_w=1; ch_ask_w=":"; txt_col_w=c_line; end
                4'd15: begin ch_en_w=1; ch_ask_w=calc_lmode ? "I" : "R"; txt_col_w=c_text; end
                default: ch_en_w = 1'b0;
            endcase
        end else if (sys_state == S_APP_SET && py_m >= 6'd12 && py_m <= 6'd59 && s_row_r <= 3'd5 && s_ry_r < 3'd7 && c_sub16_r < 3'd5) begin
            ch_row_w  = s_ry_r;
            ch_col_w  = c_sub16_r;
            txt_col_w = (s_row_r == set_cur) ? 16'h0000 : ((c_col16_r >= 4'd11) ? 16'h07E0 : c_text);
            ch_en_w   = 1'b1;
            if (c_col16_r == 4'd0) ch_ask_w = (s_row_r == set_cur) ? "@" : " ";
            else case (s_row_r)
                3'd0: case (c_col16_r)
                    1:ch_ask_w="T";2:ch_ask_w="H";3:ch_ask_w="E";4:ch_ask_w="M";5:ch_ask_w="E";
                    11:ch_ask_w=(theme==0)?"B":(theme==1)?"G":(theme==2)?"A":"I";
                    12:ch_ask_w=(theme==0)?"L":(theme==1)?"R":(theme==2)?"M":"C";
                    13:ch_ask_w=(theme==0)?"U":(theme==1)?"N":(theme==2)?"B":"E";
                    14:ch_ask_w=(theme==0)?"E":" ";
                    default: ch_en_w = 0;
                endcase
                3'd1: case (c_col16_r)
                    1:ch_ask_w="B";2:ch_ask_w="R";3:ch_ask_w="I";4:ch_ask_w="G";5:ch_ask_w="H";6:ch_ask_w="T";
                    11:ch_ask_w=sw_dim?" ":"1";12:ch_ask_w=sw_dim?"5":"0";13:ch_ask_w="0";14:ch_ask_w="%";
                    default: ch_en_w = 0;
                endcase
                3'd2: case (c_col16_r)
                    1:ch_ask_w="M";2:ch_ask_w="I";3:ch_ask_w="C";5:ch_ask_w="G";6:ch_ask_w="A";7:ch_ask_w="I";8:ch_ask_w="N";
                    11:ch_ask_w=(eff_sens==2)?"L":(eff_sens==0)?"1":(eff_sens==1)?"2":"4";
                    12:ch_ask_w=(eff_sens==2)?"O":"X";
                    13:ch_ask_w=(eff_sens==2)?"W":" ";
                    default: ch_en_w = 0;
                endcase
                3'd3: case (c_col16_r)
                    1:ch_ask_w="T";2:ch_ask_w="E";3:ch_ask_w="S";4:ch_ask_w="T";6:ch_ask_w="T";7:ch_ask_w="O";8:ch_ask_w="N";9:ch_ask_w="E";
                    11:ch_ask_w="O";12:ch_ask_w=sw_demo?"N":"F";13:ch_ask_w=sw_demo?" ":"F";
                    default: ch_en_w = 0;
                endcase
                3'd4: case (c_col16_r)
                    1:ch_ask_w="U";2:ch_ask_w="A";3:ch_ask_w="R";4:ch_ask_w="T";6:ch_ask_w="T";7:ch_ask_w="X";
                    11:ch_ask_w="O";12:ch_ask_w=sw_uart?"N":"F";13:ch_ask_w=sw_uart?" ":"F";
                    default: ch_en_w = 0;
                endcase
                default: case (c_col16_r)
                    1:ch_ask_w="C";2:ch_ask_w="A";3:ch_ask_w="L";5:ch_ask_w="M";6:ch_ask_w="I";7:ch_ask_w="C";
                    11:ch_ask_w=cal_flash?"D":"R";12:ch_ask_w=cal_flash?"O":"U";13:ch_ask_w=cal_flash?"N":"N";14:ch_ask_w=cal_flash?"E":" ";
                    default: ch_en_w = 0;
                endcase
            endcase
        end else if (sys_state == S_APP_ABOUT && !abt_page && c_sub16_r < 3'd5) begin
            ch_col_w = c_sub16_r;
            if (py_m >= 6'd13 && py_m <= 6'd19) begin
                ch_row_w = py_m - 6'd13; txt_col_w = 16'hFBC0; ch_en_w = 1'b1;
                case (c_col16_r) 5:ch_ask_w="N";6:ch_ask_w="U";7:ch_ask_w="S";8:ch_ask_w="R";9:ch_ask_w="I"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd22 && py_m <= 6'd28) begin
                ch_row_w = py_m - 6'd22; txt_col_w = 16'hFFFF; ch_en_w = 1'b1;
                case (c_col16_r) 5:ch_ask_w="S";6:ch_ask_w="U";7:ch_ask_w="Z";8:ch_ask_w="H";9:ch_ask_w="O";10:ch_ask_w="U"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd31 && py_m <= 6'd37) begin
                ch_row_w = py_m - 6'd31; txt_col_w = 16'h065D; ch_en_w = 1'b1;
                case (c_col16_r) 5:ch_ask_w="E";6:ch_ask_w="E";7:ch_ask_w="S";8:ch_ask_w="4";9:ch_ask_w="7";10:ch_ask_w="2";11:ch_ask_w="5"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd41 && py_m <= 6'd47) begin
                ch_row_w = py_m - 6'd41; txt_col_w = 16'hFD80; ch_en_w = 1'b1;
                case (c_col16_r) 0:ch_ask_w="D";1:ch_ask_w="R";3:ch_ask_w="C";4:ch_ask_w="H";5:ch_ask_w="U";6:ch_ask_w="A";8:ch_ask_w="D";9:ch_ask_w="I";10:ch_ask_w="N";11:ch_ask_w="G";12:ch_ask_w="J";13:ch_ask_w="U";14:ch_ask_w="A";15:ch_ask_w="N"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd49 && py_m <= 6'd55) begin
                ch_row_w = py_m - 6'd49; txt_col_w = c_text; ch_en_w = 1'b1;
                case (c_col16_r) 1:ch_ask_w="G";2:ch_ask_w="U";3:ch_ask_w="O";5:ch_ask_w="J";6:ch_ask_w="I";7:ch_ask_w="A";8:ch_ask_w="C";9:ch_ask_w="H";10:ch_ask_w="E";11:ch_ask_w="N";12:ch_ask_w="G"; default:ch_en_w=0; endcase
            end else if (py_m >= 6'd57 && py_m <= 6'd63) begin
                ch_row_w = py_m - 6'd57; ch_en_w = 1'b1;
                txt_col_w = (c_col16_r >= 4'd11) ? c_line : c_text;
                case (c_col16_r) 1:ch_ask_w="O";2:ch_ask_w="U";4:ch_ask_w="Y";5:ch_ask_w="A";6:ch_ask_w="N";7:ch_ask_w="G";12:ch_ask_w="1";13:ch_ask_w="/";14:ch_ask_w="2"; default:ch_en_w=0; endcase
            end
        end else if (sys_state == S_APP_ABOUT && abt_page && py_m >= 6'd12 && py_m <= 6'd59 && s_row_r <= 3'd5 && s_ry_r < 3'd7 && c_sub16_r < 3'd5) begin
            ch_row_w = s_ry_r; ch_col_w = c_sub16_r; ch_en_w = 1'b1;
            case (s_row_r)
                3'd0: begin txt_col_w=16'hFBC0; case (c_col16_r) 1:ch_ask_w="B";2:ch_ask_w="A";3:ch_ask_w="S";4:ch_ask_w="Y";5:ch_ask_w="S";7:ch_ask_w="3";9:ch_ask_w="A";10:ch_ask_w="U";11:ch_ask_w="D";12:ch_ask_w="I";13:ch_ask_w="O"; default:ch_en_w=0; endcase end
                3'd1: begin txt_col_w=c_text; case (c_col16_r) 1:ch_ask_w="F";2:ch_ask_w="P";3:ch_ask_w="G";4:ch_ask_w="A";5:ch_ask_w=":";7:ch_ask_w="X";8:ch_ask_w="C";9:ch_ask_w="7";10:ch_ask_w="A";11:ch_ask_w="3";12:ch_ask_w="5";13:ch_ask_w="T"; default:ch_en_w=0; endcase end
                3'd2: begin txt_col_w=c_text; case (c_col16_r) 1:ch_ask_w="C";2:ch_ask_w="L";3:ch_ask_w="K";4:ch_ask_w=":";6:ch_ask_w="1";7:ch_ask_w="0";8:ch_ask_w="0";10:ch_ask_w="M";11:ch_ask_w="H";12:ch_ask_w="Z"; default:ch_en_w=0; endcase end
                3'd3: begin txt_col_w=16'h26CF; case (c_col16_r) 1:ch_ask_w="F";2:ch_ask_w="F";3:ch_ask_w="T";4:ch_ask_w=":";6:ch_ask_w="2";7:ch_ask_w="5";8:ch_ask_w="6";9:ch_ask_w="-";10:ch_ask_w="P";11:ch_ask_w="T";13:ch_ask_w="R";14:ch_ask_w="2"; default:ch_en_w=0; endcase end
                3'd4: begin txt_col_w=16'h26CF; case (c_col16_r) 1:ch_ask_w="F";2:ch_ask_w="S";3:ch_ask_w="M";4:ch_ask_w=":";6:ch_ask_w="S";7:ch_ask_w="0";8:ch_ask_w=" ";9:ch_ask_w="-";10:ch_ask_w=" ";11:ch_ask_w="S";12:ch_ask_w="1";13:ch_ask_w="1"; default:ch_en_w=0; endcase end
                default: begin txt_col_w=c_line; case (c_col16_r) 1:ch_ask_w="D";2:ch_ask_w="E";3:ch_ask_w="C";5:ch_ask_w="2";6:ch_ask_w="0";7:ch_ask_w="2";8:ch_ask_w="6";12:ch_ask_w="2";13:ch_ask_w="/";14:ch_ask_w="2"; default:ch_en_w=0; endcase end
            endcase
        end else if (sys_state == S_APP_VU && !vu_horiz && py_m >= 6'd28 && py_m <= 6'd41 && px_m >= 7'd64 && px_m <= 7'd87) begin
            if (((px_m - 7'd64) >> 1) < 7'd5 || (((px_m - 7'd64) >> 1) >= 7'd6 && ((px_m - 7'd64) >> 1) < 7'd11)) begin
                ch_en_w   = 1'b1;
                ch_row_w  = (py_m - 6'd28) >> 1;
                ch_col_w  = (((px_m - 7'd64) >> 1) >= 7'd6) ? (((px_m - 7'd64) >> 1) - 7'd6) : ((px_m - 7'd64) >> 1);
                txt_col_w = c_text;
                ch_ask_w  = 8'd48 + {4'd0, (((px_m - 7'd64) >> 1) >= 7'd6) ? vones : vtens};
            end
        end else if (sys_state == S_APP_VU && vu_horiz && py_m >= 6'd16 && py_m <= 6'd29 && px_m >= 7'd36 && px_m <= 7'd59) begin
            if (((px_m - 7'd36) >> 1) < 7'd5 || (((px_m - 7'd36) >> 1) >= 7'd6 && ((px_m - 7'd36) >> 1) < 7'd11)) begin
                ch_en_w   = 1'b1;
                ch_row_w  = (py_m - 6'd16) >> 1;
                ch_col_w  = (((px_m - 7'd36) >> 1) >= 7'd6) ? (((px_m - 7'd36) >> 1) - 7'd6) : ((px_m - 7'd36) >> 1);
                txt_col_w = c_text;
                ch_ask_w  = 8'd48 + {4'd0, (((px_m - 7'd36) >> 1) >= 7'd6) ? vones : vtens};
            end
        end else if (sys_state == S_APP_FFT && fft_solo && py_m >= 6'd12 && py_m <= 6'd18 && px_m >= 7'd70 && px_m <= 7'd93) begin
            if (cs_sc_r < 3'd5) begin
                ch_en_w = 1'b1; ch_row_w = py_m - 6'd12; ch_col_w = cs_sc_r; txt_col_w = 16'h07E0;
                case (ci_sc_r) 0:ch_ask_w="S";1:ch_ask_w="O";2:ch_ask_w="L";3:ch_ask_w="O"; default:ch_en_w=0; endcase
            end
        end else if (sys_state == S_APP_SCOPE && scope_hold && py_m >= 6'd12 && py_m <= 6'd18 && px_m >= 7'd70 && px_m <= 7'd93) begin
            if (cs_sc_r < 3'd5) begin
                ch_en_w = 1'b1; ch_row_w = py_m - 6'd12; ch_col_w = cs_sc_r; txt_col_w = 16'hFBC0;
                case (ci_sc_r) 0:ch_ask_w="H";1:ch_ask_w="O";2:ch_ask_w="L";3:ch_ask_w="D"; default:ch_en_w=0; endcase
            end
        end else if (is_game && py_m >= 6'd20 && py_m <= 6'd33 && px_m >= 7'd18 && px_m <= 7'd77) begin
            if ((sys_state == S_APP_DUO && duo_st != 2'd1) || (sys_state == S_APP_RUN && run_st != 2'd1)) begin
                if (cs_g2_r < 3'd5) begin
                    ch_en_w = 1'b1; ch_row_w = (py_m - 6'd20) >> 1; ch_col_w = cs_g2_r; txt_col_w = 16'hFFE0;
                    if ((sys_state == S_APP_DUO && duo_st == 2'd2) || (sys_state == S_APP_RUN && run_st == 2'd2)) begin
                        txt_col_w = 16'h07E0;
                        case (ci_g2_r) 0:ch_ask_w="C";1:ch_ask_w="L";2:ch_ask_w="E";3:ch_ask_w="A";4:ch_ask_w="R"; default:ch_en_w=0; endcase
                    end else if ((sys_state == S_APP_DUO && duo_st == 2'd3) || (sys_state == S_APP_RUN && run_st == 2'd3)) begin
                        txt_col_w = 16'hF800;
                        case (ci_g2_r) 0:ch_ask_w="R";1:ch_ask_w="E";2:ch_ask_w="T";3:ch_ask_w="R";4:ch_ask_w="Y"; default:ch_en_w=0; endcase
                    end else if (sys_state == S_APP_DUO) begin
                        case (ci_g2_r) 0:ch_ask_w="D";1:ch_ask_w="U";2:ch_ask_w="O"; default:ch_en_w=0; endcase
                    end else begin
                        case (ci_g2_r) 0:ch_ask_w="C";1:ch_ask_w="O";2:ch_ask_w="N";3:ch_ask_w="T";4:ch_ask_w="R"; default:ch_en_w=0; endcase
                    end
                end
            end
        end else if (is_game && py_m >= 6'd40 && py_m <= 6'd46 && px_m >= 7'd27 && px_m <= 7'd68) begin
            if ((sys_state == S_APP_DUO && duo_st != 2'd1) || (sys_state == S_APP_RUN && run_st != 2'd1)) begin
                if (cs_gp_r < 3'd5) begin
                    ch_en_w = 1'b1; ch_row_w = py_m - 6'd40; ch_col_w = cs_gp_r; txt_col_w = 16'hEF3B;
                    case (ci_gp_r) 0:ch_ask_w="P";1:ch_ask_w="R";2:ch_ask_w="E";3:ch_ask_w="S";4:ch_ask_w="S";6:ch_ask_w="C"; default:ch_en_w=0; endcase
                end
            end
        end
    end

    reg        ch_en_r    = 1'b0;
    reg [5:0]  ch_code_r  = 6'd0;
    reg [2:0]  ch_row_r   = 3'd0;
    reg [2:0]  ch_col_r   = 3'd0;
    reg [15:0] txt_col_r  = 16'h0000;
    reg [15:0] bg_r       = 16'h0000;
    reg        txt_hit_s2 = 1'b0;
    reg [15:0] txt_col_s2 = 16'h0000;
    reg [15:0] bg_s2      = 16'h0000;
    reg [6:0]  px_d1 = 7'd0, px_d2 = 7'd0;
    reg [5:0]  py_d1 = 6'd0, py_d2 = 6'd0;

    reg [15:0] bg_w;
    always @ (*) begin
        bg_w = 16'h0000;
        if (sys_state == S_BOOT) begin
            if (logo_in_r) bg_w = logo_px;
            else if (py_m >= 6'd39 && py_m <= 6'd41 && px_m >= 7'd12 && px_m <= 7'd83)
                bg_w = ({1'b0, px_m - 7'd12} < boot_prog) ? 16'hFBC0 : 16'h2104;
        end else if (py_m <= 6'd8) begin
            if (px_m >= 7'd1 && px_m <= 7'd62) bg_w = hdr_col_r;
            else if (py_m >= 6'd3 && py_m <= 6'd5 && px_m >= 7'd65 && px_m <= ((sys_state >= 4'd10) ? 7'd75 : 7'd79)) begin
                if ((px_m - 7'd65) & 7'd3)
                    bg_w = (((px_m - 7'd65) >> 2) < vol_level[4:2]) ? 16'h07E0 : 16'h2104;
            end else if (sw_uart && py_m >= 6'd3 && py_m <= 6'd5 && px_m >= 7'd81 && px_m <= 7'd82) begin
                bg_w = 16'h07FF;
            end
        end else if (py_m == 6'd9) begin
            if (sys_state == S_HOME && NUM_APPS > 8)      // page marker: left half = page 1, right half = page 2
                bg_w = ((px_m >= 7'd48) == sel_app[3]) ? c_acc : c_line;
            else
                bg_w = (hold_prog != 7'd0 && px_m < hold_prog) ? 16'hFBC0 : c_line;
        end else if (sys_state == S_HOME) begin
            if (h_val_r && !h_ex_r) begin                 // empty slot: dotted outline and a dim "+"
                if (hlx_r == 5'd0 || hlx_r == 5'd21 || hly_r == 5'd0 || hly_r == 5'd24)
                    bg_w = (hlx_r[0] ^ hly_r[0]) ? c_line : 16'h0000;
                else if (h_ihit_r) bg_w = c_line;
            end else if (h_val_r) begin
                if (h_sel_r && blink_on && (hlx_r <= 5'd2 || hlx_r >= 5'd19) && (hly_r <= 5'd2 || hly_r >= 5'd22)) bg_w = 16'hFFFF;
                else if (h_sel_r && (hlx_r <= 5'd1 || hlx_r >= 5'd20 || hly_r == 5'd0 || hly_r == 5'd24)) bg_w = sel_hcol_r;
                else if (!h_sel_r && (hlx_r == 5'd0 || hlx_r == 5'd21 || hly_r == 5'd0 || hly_r == 5'd24)) bg_w = c_line;
                else if (h_sel_r && hly_r >= 5'd15 && hly_r <= 5'd23 && hlx_r >= 5'd1 && hlx_r <= 5'd20) bg_w = sel_hcol_r;
                else if (h_ihit_r) bg_w = h_sel_r ? 16'hFFFF : ((sel_hcol_r & 16'hF7DE) >> 1);
                else bg_w = h_sel_r ? 16'h18E4 : c_panel;
            end
        end else if (sys_state == S_APP_ABOUT && !abt_page) begin
            if (logo_in_r) bg_w = logo_px;
        end else if (sys_state == S_APP_CALC) begin
            if (py_m >= 6'd13 && py_m <= 6'd17 && px_m >= 7'd14 && px_m <= 7'd60 && c_sub16_r < 3'd4 && c_col16_r >= 4'd2 && c_col16_r <= 4'd9)
                bg_w = calc_a[4'd9 - c_col16_r] ? 16'h065D : 16'h18E3;
            else if (py_m >= 6'd19 && py_m <= 6'd28 && px_m >= 7'd4 && px_m <= 7'd91 && op_sub_r <= 4'd9) begin
                if (op_ci_r == calc_op) bg_w = (blink_on && (py_m == 6'd19 || py_m == 6'd28)) ? 16'hFFFF : 16'hFBC0;
                else bg_w = (py_m == 6'd19 || py_m == 6'd28 || op_sub_r == 4'd0 || op_sub_r == 4'd9) ? c_line : c_panel;
            end else if (py_m >= 6'd31 && py_m <= 6'd35 && px_m >= 7'd14 && px_m <= 7'd60 && c_sub16_r < 3'd4 && c_col16_r >= 4'd2 && c_col16_r <= 4'd9)
                bg_w = calc_b[4'd9 - c_col16_r] ? 16'hFBC0 : 16'h18E3;
            else if (py_m == 6'd38) bg_w = c_line;
            else if (py_m >= 6'd51 && py_m <= 6'd56 && c_sub16_r < 3'd4)
                bg_w = calc_res[4'd15 - c_col16_r] ? 16'h07E0 : 16'h18E3;
        end else if (sys_state == S_APP_SET) begin
            if (py_m >= 6'd12 && py_m <= 6'd59 && s_row_r <= 3'd5 && s_row_r == set_cur && px_m >= 7'd1 && px_m <= 7'd94)
                bg_w = (s_ry_r == 3'd7) ? 16'h0000 : c_acc;
        end else if (sys_state == S_APP_VU) begin
            if (sw_border && (px_m == 7'd0 || px_m == 7'd95 || py_m == 6'd10 || py_m == 6'd63)) bg_w = c_text;
            else if (!vu_horiz) begin
                if (px_m >= 7'd34 && px_m <= 7'd53 && py_m >= 6'd14 && py_m <= 6'd60 && vu_rem_r < 2'd2) begin
                    if ({1'b0, vu_idx_r} < vol_level) bg_w = vu_col_r;
                    else if ({1'b0, vu_idx_r} == vol_peak && vol_peak != 5'd0) bg_w = c_text;
                    else bg_w = 16'h1082;
                end
            end else begin
                if (px_m >= 7'd8 && px_m <= 7'd87 && py_m >= 6'd36 && py_m <= 6'd52 && vh_rem_r < 3'd4) begin
                    if ({1'b0, vh_idx_r} < vol_level) bg_w = vh_col_r;
                    else if ({1'b0, vh_idx_r} == vol_peak && vol_peak != 5'd0) bg_w = c_text;
                    else bg_w = 16'h1082;
                end
            end
        end else if (sys_state == S_APP_FFT) begin
            if (py_m >= 6'd62 && c_sub16_r < 3'd5) begin
                bg_w = g16_muted_r ? 16'h5000 : (fft_solo ? 16'h07E0 : 16'h03A0);
            end else case (fft_sub)
                2'd0: if (py_m >= 6'd14 && py_m <= 6'd59 && c_sub16_r < 3'd5) begin
                    if (g16_muted_r) begin
                        if (py_m == 6'd59) bg_w = 16'h2945;
                    end else if ((6'd59 - py_m) < fft_h_g16_r) bg_w = inf_rom[fft_g16_rv_r];
                    else if ((6'd59 - py_m) == fft_pk_h_r && fft_pk_rv_r != 5'd0) bg_w = c_text;
                end
                2'd1: if (py_m >= 6'd14 && py_m <= 6'd59 && (6'd59 - py_m) < fft_h_full_r) bg_w = inf_rom[fft_rv_r];
                default: if (py_m >= 6'd16 && py_m <= 6'd60) bg_w = inf_rom[wf_rd_data];
            endcase
        end else if (sys_state == S_APP_SCOPE) begin
            if (py_m >= 6'd12 && py_m <= 6'd59) begin
                if ((py_m - 6'd12) >= sc_ymin_r && (py_m - 6'd12) <= sc_ymax_r) bg_w = (theme == 2'b00) ? 16'h065D : c_acc;
                else if (py_m == 6'd36 || (px_m[3:0] == 4'd0 && py_m[1:0] == 2'd0)) bg_w = 16'h10A3;
            end
        end
    end

    wire [4:0] font_bits = font_rom[{ch_code_r, ch_row_r}];
    reg [15:0] duo_d2  = 16'h0000;
    reg [15:0] fin_col = 16'h0000;

    always @ (posedge clk) begin
        ch_en_r   <= ch_en_w;
        ch_code_r <= ch_idx(ch_ask_w);
        ch_row_r  <= ch_row_w;
        ch_col_r  <= ch_col_w;
        txt_col_r <= txt_col_w;
        bg_r      <= bg_w;
        px_d1     <= px_m;
        py_d1     <= py_m;

        txt_hit_s2 <= ch_en_r && font_bits[3'd4 - ch_col_r];
        txt_col_s2 <= txt_col_r;
        bg_s2      <= bg_r;
        px_d2      <= px_d1;
        py_d2      <= py_d1;
        duo_d2     <= duo_rgb;

        if (is_game) begin
            if (hold_prog != 7'd0 && py_d2 <= 6'd1 && px_d2 < hold_prog) fin_col = 16'hFBC0;
            else if (txt_hit_s2) fin_col = txt_col_s2;
            else if (sys_state == S_APP_DUO) fin_col = (duo_st == 2'd1) ? duo_d2  : ((duo_d2  & 16'hE79C) >> 2);
            else                             fin_col = (run_st == 2'd1) ? run_rgb : ((run_rgb & 16'hE79C) >> 2);
        end else if (plug_on && py_d2 >= 6'd10) begin
            fin_col = plug_rgb;                           // plug-in app body (rgb is 3 clocks behind g_px/g_py)
        end else begin
            fin_col = txt_hit_s2 ? txt_col_s2 : bg_s2;
        end

        oled_data <= sw_dim ? ((fin_col & 16'hF7DE) >> 1) : fin_col;
    end
endmodule
