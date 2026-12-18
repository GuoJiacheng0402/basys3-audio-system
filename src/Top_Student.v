`timescale 1ns / 1ps

module Top_Student #(
    parameter integer RESET_HOLD_CYCLES = 300_000_000   // btnC hold time for a reboot (3 s)
) (
    input         clk,
    input         J_MIC3_Pin3,
    output        J_MIC3_Pin1,
    output        J_MIC3_Pin4,
    output        JB_cs,
    output        JB_sdin,
    output        JB_sclk,
    output        JB_d_cn,
    output        JB_resn,
    output        JB_vccen,
    output        JB_pmoden,
    output        RsTx,
    input         btnC,
    input         btnU,
    input         btnL,
    input         btnR,
    input         btnD,
    input  [15:0] sw,
    output [15:0] led,
    output [6:0]  seg,
    output        dp,
    output [3:0]  an
);
    wire clk20k, rise_20k;
    wire clk6p25m, rise_6p25m;

    clk_div_toggle #(.HALF_PERIOD(2500)) u_c20k (.clk(clk), .clk_out(clk20k), .rise_en(rise_20k));
    clk_div_toggle #(.HALF_PERIOD(8))    u_c625 (.clk(clk), .clk_out(clk6p25m), .rise_en(rise_6p25m));

    // Power-on reset, and a full reboot when btnC is held for 3 s.
    wire sys_rst;
    reset_ctrl #(.HOLD_CYCLES(RESET_HOLD_CYCLES)) u_rst (.clk(clk), .btn(btnC), .rst(sys_rst));

    reg [1:0] s20_d = 2'd0;
    always @ (posedge clk) s20_d <= {s20_d[0], rise_20k};
    wire samp_20k = s20_d[1];

    wire [11:0] mic_in;
    Audio_Capture u_mic (
        .CLK      (clk),
        .cs       (clk20k),
        .MISO     (J_MIC3_Pin3),
        .clk_samp (J_MIC3_Pin1),
        .sclk     (J_MIC3_Pin4),
        .sample   (mic_in)
    );

    wire        frame_begin, sending_pixels, sample_pixel;
    wire [12:0] pixel_index;
    wire [4:0]  teststate;
    wire [15:0] oled_data;

    Oled_Display u_oled (
        .clk            (clk6p25m),
        .reset          (sys_rst),
        .frame_begin    (frame_begin),
        .sending_pixels (sending_pixels),
        .sample_pixel   (sample_pixel),
        .pixel_index    (pixel_index),
        .pixel_data     (oled_data),
        .cs             (JB_cs),
        .sdin           (JB_sdin),
        .sclk           (JB_sclk),
        .d_cn           (JB_d_cn),
        .resn           (JB_resn),
        .vccen          (JB_vccen),
        .pmoden         (JB_pmoden),
        .teststate      (teststate)
    );

    reg [2:0] fb_sync = 3'd0;
    reg       t30_tog = 1'b0;
    always @ (posedge clk) begin
        fb_sync <= {fb_sync[1:0], frame_begin};
        if (fb_sync[1] && ~fb_sync[2]) t30_tog <= ~t30_tog;
    end
    wire frame_tick = fb_sync[1] && ~fb_sync[2];
    wire tick_30hz  = frame_tick && t30_tog;

    reg [15:0] sw_s0 = 16'd0, sw_s1 = 16'd0;
    always @ (posedge clk) begin
        sw_s0 <= sw;
        sw_s1 <= sw_s0;
    end

    wire bc_l, bc_r, bc_f;
    wire bu_l, bu_r, bu_f;
    wire bd_l, bd_r, bd_f;
    wire bl_l, bl_r, bl_f;
    wire br_l, br_r, br_f;

    btn_debounce u_bc (.clk(clk), .raw(btnC), .level(bc_l), .rise_p(bc_r), .fall_p(bc_f));
    btn_debounce u_bu (.clk(clk), .raw(btnU), .level(bu_l), .rise_p(bu_r), .fall_p(bu_f));
    btn_debounce u_bd (.clk(clk), .raw(btnD), .level(bd_l), .rise_p(bd_r), .fall_p(bd_f));
    btn_debounce u_bl (.clk(clk), .raw(btnL), .level(bl_l), .rise_p(bl_r), .fall_p(bl_f));
    btn_debounce u_br (.clk(clk), .raw(btnR), .level(br_l), .rise_p(br_r), .fall_p(br_f));

    wire [3:0] sys_state;
    wire [3:0] sel_app;
    wire [7:0] boot_prog;
    wire       in_boot, in_app, cal_boot;
    wire       hold_done;
    wire [6:0] hold_prog;
    wire       in_calc = (sys_state == 4'd7);
    wire       in_fft  = (sys_state == 4'd3);
    wire       sw_free = !in_calc && !in_fft;

    hold_timer_fsm u_hold (
        .clk       (clk),
        .en        (in_app),
        .btn_level (bc_l),
        .hold_done (hold_done),
        .progress  (hold_prog)
    );

    localparam integer NUM_APPS = 10;   // apps on the HOME grid (S2..S11)

    system_fsm #(.NUM_APPS(NUM_APPS)) u_sys (
        .clk        (clk),
        .reset      (sys_rst),
        .btn_u      (bu_r),
        .btn_d      (bd_r),
        .btn_l      (bl_r),
        .btn_r      (br_r),
        .btn_c      (bc_r),
        .hold_home  (hold_done),
        .frame_tick (frame_tick),
        .state      (sys_state),
        .sel_app    (sel_app),
        .boot_prog  (boot_prog),
        .in_boot    (in_boot),
        .in_app     (in_app),
        .cal_boot   (cal_boot)
    );

    reg [1:0] set_theme = 2'd0;
    reg       set_dim   = 1'b0;
    reg [1:0] set_sens  = 2'd0;
    reg       set_demo  = 1'b0;
    reg       set_uart  = 1'b0;
    reg [2:0] set_cur   = 3'd0;
    reg [5:0] cal_fl_c  = 6'd0;
    reg       abt_page  = 1'b0;

    wire       eff_border = sw_free ? sw_s1[0] : 1'b0;
    wire       eff_demo   = sw_free ? (set_demo ^ sw_s1[1]) : set_demo;
    wire       eff_uart   = sw_free ? (set_uart ^ sw_s1[15]) : set_uart;
    wire [1:0] eff_theme  = set_theme;
    wire       eff_dim    = set_dim;
    wire [1:0] eff_sens   = set_sens;

    reg        vu_horiz     = 1'b0;
    reg [1:0]  fft_sub      = 2'd0;
    reg        fft_solo     = 1'b0;
    reg [1:0]  scope_stride = 2'd0;
    reg [1:0]  scope_gain   = 2'd1;
    reg        scope_hold   = 1'b0;
    reg [10:0] scope_pan    = 11'd0;
    // Menu-style btnC actions fire on release (bc_tap): a hold returns to HOME before the
    // release, so leaving an app never also toggles its setting. c_armed ignores the
    // release of the press that opened the app from HOME.
    reg        c_armed      = 1'b0;
    always @ (posedge clk) begin
        if (bc_r)      c_armed <= in_app;
        else if (bc_f) c_armed <= 1'b0;
    end
    wire       bc_tap       = bc_f && c_armed;
    reg        cal_pulse    = 1'b0;      // one-clock request from a button
    reg [2:0]  cal_hold     = 3'd0;      // keeps the request up for 4 ticks of 30 Hz (~130 ms):
    wire       cal_active   = (cal_hold != 3'd0);   // the mic path samples it at 20 kHz, the FFT once per frame

    always @ (posedge clk) begin
        cal_pulse <= 1'b0;
        if (cal_pulse)                      cal_hold <= 3'd4;
        else if (tick_30hz && cal_active)   cal_hold <= cal_hold - 3'd1;
        if (tick_30hz && cal_fl_c > 6'd0) cal_fl_c <= cal_fl_c - 6'd1;

        if (sys_state == 4'd2) begin
            if (bc_tap) vu_horiz <= ~vu_horiz;
            if (br_r) cal_pulse <= 1'b1;
        end else if (sys_state == 4'd3) begin
            if (bc_tap) fft_sub <= (fft_sub == 2'd2) ? 2'd0 : fft_sub + 2'd1;
            if (bd_r) fft_solo <= ~fft_solo;
            if (br_r) cal_pulse <= 1'b1;
        end else if (sys_state == 4'd4) begin
            if (bc_tap) scope_hold <= ~scope_hold;
            if (!scope_hold) begin
                if (br_r) scope_stride <= scope_stride + 2'd1;
                if (bl_r) scope_stride <= scope_stride - 2'd1;
                scope_pan <= 11'd0;
            end else if (tick_30hz) begin
                if (br_l && scope_pan < 11'd900) scope_pan <= scope_pan + 11'd12;
                else if (bl_l && scope_pan >= 11'd12) scope_pan <= scope_pan - 11'd12;
            end
            if (bu_r) scope_gain <= scope_gain + 2'd1;
            if (bd_r) scope_gain <= scope_gain - 2'd1;
        end else if (sys_state == 4'd8) begin
            if (bd_r) set_cur <= (set_cur == 3'd5) ? 3'd0 : set_cur + 3'd1;
            if (bu_r) set_cur <= (set_cur == 3'd0) ? 3'd5 : set_cur - 3'd1;
            if (bc_tap || br_r) case (set_cur)
                3'd0: set_theme <= set_theme + 2'd1;
                3'd1: set_dim   <= ~set_dim;
                3'd2: set_sens  <= set_sens + 2'd1;
                3'd3: set_demo  <= ~set_demo;
                3'd4: set_uart  <= ~set_uart;
                3'd5: begin cal_pulse <= 1'b1; cal_fl_c <= 6'd30; end
            endcase
            if (bl_r) case (set_cur)
                3'd0: set_theme <= set_theme - 2'd1;
                3'd1: set_dim   <= ~set_dim;
                3'd2: set_sens  <= set_sens - 2'd1;
                3'd3: set_demo  <= ~set_demo;
                3'd4: set_uart  <= ~set_uart;
                3'd5: begin cal_pulse <= 1'b1; cal_fl_c <= 6'd30; end
            endcase
        end else if (sys_state == 4'd9) begin
            if (bu_r || bd_r || bl_r || br_r) abt_page <= ~abt_page;
        end

        if (sys_state != 4'd4) scope_hold <= 1'b0;

        if (sys_rst) begin
            set_theme    <= 2'd0;
            set_dim      <= 1'b0;
            set_sens     <= 2'd0;
            set_demo     <= 1'b0;
            set_uart     <= 1'b0;
            set_cur      <= 3'd0;
            cal_fl_c     <= 6'd0;
            abt_page     <= 1'b0;
            vu_horiz     <= 1'b0;
            fft_sub      <= 2'd0;
            fft_solo     <= 1'b0;
            scope_stride <= 2'd0;
            scope_gain   <= 2'd1;
            scope_hold   <= 1'b0;
            scope_pan    <= 11'd0;
        end
    end

    wire [10:0]        fft_raddr, w10k_ptr;
    wire signed [11:0] r10k_data, x10k;
    wire               fft_busy, fft_done;
    wire               hop_tick, samp_10k;
    wire [4:0]         vol_level, vol_peak;
    wire [11:0]        vpp_out;
    wire               clap_soft, clap_loud;
    wire [1:0]         trig_state;
    wire [6:0]         sc_rd_x;
    wire [5:0]         sc_rd_y;

    audio_frontend u_fe (
        .clk          (clk),
        .samp_20k     (samp_20k),
        .mic_in       (mic_in),
        .sw_demo      (eff_demo),
        .demo_sel     (2'b01),
        .sens         (eff_sens),
        .cal_req      (cal_boot || cal_active),
        .scope_hold   (scope_hold),
        .scope_stride (scope_stride),
        .scope_gain   (scope_gain),
        .scope_pan    (scope_pan),
        .r10k_addr    (fft_raddr),
        .r10k_data    (r10k_data),
        .w10k_ptr     (w10k_ptr),
        .hop_tick     (hop_tick),
        .samp_10k     (samp_10k),
        .x10k         (x10k),
        .vol_level    (vol_level),
        .vol_peak     (vol_peak),
        .vpp_out      (vpp_out),
        .clap_soft    (clap_soft),
        .clap_loud    (clap_loud),
        .trig_state   (trig_state),
        .sc_rd_x      (sc_rd_x),
        .sc_rd_y      (sc_rd_y)
    );

    wire [6:0]  fft_pk_bin, wf_wr_col;
    wire [15:0] fft_pk_bcd, fft_pk_mag;
    wire [5:0]  fft_rd_idx_o, fft_rd_idx_u;
    wire [4:0]  fft_rd_val_o, fft_rd_val_u;
    wire [3:0]  fft_g16_idx_o;
    wire [4:0]  fft_g16_val_o, fft_pk16_val_o;
    wire [12:0] wf_rd_addr;
    wire [4:0]  wf_rd_data;
    wire [15:0] fft_band_sw = in_fft ? sw_s1 : 16'd0;
    wire        fft_solo_en = in_fft ? fft_solo : 1'b0;

    fft_256_engine u_fft (
        .clk         (clk),
        .start       (hop_tick),
        .cal_nf      (cal_boot || cal_active),
        .band_sw     (fft_band_sw),
        .solo_mode   (fft_solo_en),
        .w10k_ptr    (w10k_ptr),
        .r10k_addr   (fft_raddr),
        .r10k_data   (r10k_data),
        .busy        (fft_busy),
        .done        (fft_done),
        .peak_bin    (fft_pk_bin),
        .peak_bcd    (fft_pk_bcd),
        .peak_mag    (fft_pk_mag),
        .rd_idx_a    (fft_rd_idx_o),
        .rd_val_a    (fft_rd_val_o),
        .rd_idx_b    (fft_rd_idx_u),
        .rd_val_b    (fft_rd_val_u),
        .rd_g16_idx  (fft_g16_idx_o),
        .rd_g16_val  (fft_g16_val_o),
        .rd_pk16_val (fft_pk16_val_o),
        .wf_wr_col   (wf_wr_col),
        .wf_rd_addr  (wf_rd_addr),
        .wf_rd_data  (wf_rd_data)
    );

    wire [2:0]  calc_op;
    wire        calc_lmode, calc_shex;
    wire [7:0]  calc_a, calc_b;
    wire [15:0] calc_res, calc_led;
    wire [19:0] calc_rbcd;
    wire [11:0] calc_abcd, calc_bbcd;

    binary_calc u_calc (
        .clk      (clk),
        .rst      (sys_rst),
        .active   (in_calc),
        .btn_l_p  (bl_r),
        .btn_r_p  (br_r),
        .btn_u_p  (bu_r),
        .btn_d_p  (bd_r),
        .sw       (sw_s1),
        .op_sel   (calc_op),
        .led_mode (calc_lmode),
        .seg_hex  (calc_shex),
        .op_a     (calc_a),
        .op_b     (calc_b),
        .result   (calc_res),
        .res_bcd  (calc_rbcd),
        .a_bcd    (calc_abcd),
        .b_bcd    (calc_bbcd),
        .led_out  (calc_led)
    );

    wire [6:0]  g_px;
    wire [5:0]  g_py;
    wire [15:0] duo_rgb, run_rgb;
    wire [1:0]  duo_st, run_st;
    wire [1:0]  duo_lv, run_hp;
    wire [7:0]  run_sc;
    wire [3:0]  duo_gm;
    wire        duo_who;
    wire [15:0] duo_led, run_led;

    fire_ice_game u_duo (
        .clk       (clk),
        .rst       (sys_rst),
        .active    (sys_state == 4'd5),
        .tick_30hz (tick_30hz),
        .freeze    (1'b0),
        .btn_u     (bu_l),
        .btn_d_p   (bd_r),
        .btn_l     (bl_l),
        .btn_r     (br_l),
        .btn_c_p   (bc_r),
        .sw_gate   (1'b0),
        .sw_turbo  (1'b0),
        .sw_god    (1'b0),
        .px        (g_px),
        .py        (g_py),
        .rgb       (duo_rgb),
        .g_state   (duo_st),
        .level     (duo_lv),
        .who       (duo_who),
        .gems_ok   (duo_gm),
        .led_out   (duo_led)
    );

    contra_game u_run (
        .clk       (clk),
        .rst       (sys_rst),
        .active    (sys_state == 4'd6),
        .tick_30hz (tick_30hz),
        .freeze    (1'b0),
        .btn_u     (bu_l),
        .btn_d     (bd_l),
        .btn_l     (bl_l),
        .btn_r     (br_l),
        .btn_c_p   (bc_r),
        .sw_auto   (1'b0),
        .sw_turbo  (1'b0),
        .sw_spread (1'b0),
        .px        (g_px),
        .py        (g_py),
        .rgb       (run_rgb),
        .g_state   (run_st),
        .hp        (run_hp),
        .score     (run_sc),
        .led_out   (run_led)
    );

    // ------------------------------------------------------------ plug-in apps
    // Every plug-in app owns one system state and has the same ports (see
    // src/app_seq.v and docs/add-an-app.md). To add one: instantiate it here,
    // add a row to the mux below, raise NUM_APPS on u_sys.
    wire [15:0] seq_rgb, seq_led, tlc_rgb, tlc_led;
    wire [23:0] seq_seg, tlc_seg;

    app_seq u_seq (
        .clk(clk), .rst(sys_rst), .active(sys_state == 4'd10), .tick_30hz(tick_30hz),
        .btn_u_p(bu_r), .btn_d_p(bd_r), .btn_l_p(bl_r), .btn_r_p(br_r), .btn_c_p(bc_tap),
        .sw(sw), .px(g_px), .py(g_py), .rgb(seq_rgb), .led(seq_led), .seg(seq_seg)
    );

    app_tlc u_tlc (
        .clk(clk), .rst(sys_rst), .active(sys_state == 4'd11), .tick_30hz(tick_30hz),
        .btn_u_p(bu_r), .btn_d_p(bd_r), .btn_l_p(bl_r), .btn_r_p(br_r), .btn_c_p(bc_tap),
        .sw(sw), .px(g_px), .py(g_py), .rgb(tlc_rgb), .led(tlc_led), .seg(tlc_seg)
    );

    reg        plug_on;
    reg [15:0] plug_rgb, plug_led;
    reg [23:0] plug_seg;
    always @ (*) begin
        plug_on = 1'b1; plug_rgb = 16'h0000; plug_led = 16'h0000; plug_seg = 24'd0;
        case (sys_state)
            4'd10:   begin plug_rgb = seq_rgb; plug_led = seq_led; plug_seg = seq_seg; end
            4'd11:   begin plug_rgb = tlc_rgb; plug_led = tlc_led; plug_seg = tlc_seg; end
            default: plug_on = 1'b0;
        endcase
    end

    oled_compositor #(.NUM_APPS(NUM_APPS)) u_comp (
        .clk         (clk),
        .frame_tick  (frame_tick),
        .pixel_index (pixel_index),
        .sys_state   (sys_state),
        .sel_app     (sel_app),
        .boot_prog   (boot_prog),
        .hold_prog   (hold_prog),
        .theme       (eff_theme),
        .sw_dim      (eff_dim),
        .sw_uart     (eff_uart),
        .sw_demo     (eff_demo),
        .sw_border   (eff_border),
        .eff_sens    (eff_sens),
        .vu_horiz    (vu_horiz),
        .vol_level   (vol_level),
        .vol_peak    (vol_peak),
        .fft_sub      (fft_sub),
        .fft_solo     (fft_solo_en),
        .fft_band_sw  (fft_band_sw),
        .fft_rd_idx   (fft_rd_idx_o),
        .fft_rd_val   (fft_rd_val_o),
        .fft_g16_idx  (fft_g16_idx_o),
        .fft_g16_val  (fft_g16_val_o),
        .fft_pk16_val (fft_pk16_val_o),
        .wf_wr_col   (wf_wr_col),
        .wf_rd_addr  (wf_rd_addr),
        .wf_rd_data  (wf_rd_data),
        .scope_hold  (scope_hold),
        .sc_rd_x     (sc_rd_x),
        .sc_rd_y     (sc_rd_y),
        .calc_op     (calc_op),
        .calc_lmode  (calc_lmode),
        .calc_a      (calc_a),
        .calc_b      (calc_b),
        .calc_res    (calc_res),
        .calc_rbcd   (calc_rbcd),
        .calc_abcd   (calc_abcd),
        .calc_bbcd   (calc_bbcd),
        .set_cur     (set_cur),
        .cal_flash   (cal_fl_c != 6'd0),
        .abt_page    (abt_page),
        .g_px        (g_px),
        .g_py        (g_py),
        .duo_rgb     (duo_rgb),
        .duo_st      (duo_st),
        .run_rgb     (run_rgb),
        .run_st      (run_st),
        .plug_on     (plug_on),
        .plug_rgb    (plug_rgb),
        .oled_data   (oled_data)
    );

    wire [1:0] g_st_mux = (sys_state == 4'd5) ? duo_st : run_st;
    wire [7:0] g_sc_mux = (sys_state == 4'd5) ? {4'd0, duo_gm} : run_sc;

    uart_telemetry u_uart (
        .clk        (clk),
        .en         (eff_uart),
        .fsm_state  (sys_state),
        .fft_sub    (fft_sub),
        .flags      ({eff_demo, 1'b0, scope_hold, eff_border}),
        .vol_level  (vol_level),
        .vol_peak   (vol_peak),
        .peak_bcd   (fft_pk_bcd),
        .vpp        (vpp_out),
        .game_state (g_st_mux),
        .score      (g_sc_mux),
        .fft_rd_idx (fft_rd_idx_u),
        .fft_rd_val (fft_rd_val_u),
        .tx         (RsTx)
    );

    wire [15:0] vol_bar    = (vol_level == 5'd16) ? 16'hFFFF : ((16'd1 << vol_level) - 16'd1);
    wire [15:0] vol_pk_dot = (vol_peak > 5'd0 && vol_peak <= 5'd16) ? (16'd1 << (vol_peak - 5'd1)) : 16'h0000;
    wire [15:0] vol_led    = vol_bar | vol_pk_dot;
    wire [15:0] boot_led   = 16'h0001 << boot_prog[5:2];

    assign led = in_boot              ? boot_led :
                 in_calc              ? calc_led :
                 plug_on              ? plug_led :
                 (sys_state == 4'd5)  ? duo_led  :
                 (sys_state == 4'd6)  ? run_led  : vol_led;

    reg [3:0]  sc_step = 4'd0;
    reg [7:0]  sc_sh   = 8'd0;
    reg [11:0] sc_tmp  = 12'd0;
    reg [11:0] run_bcd = 12'd0;
    wire [3:0] sb0 = (sc_tmp[3:0]  >= 4'd5) ? (sc_tmp[3:0]  + 4'd3) : sc_tmp[3:0];
    wire [3:0] sb1 = (sc_tmp[7:4]  >= 4'd5) ? (sc_tmp[7:4]  + 4'd3) : sc_tmp[7:4];
    wire [3:0] sb2 = (sc_tmp[11:8] >= 4'd5) ? (sc_tmp[11:8] + 4'd3) : sc_tmp[11:8];
    always @ (posedge clk) begin
        if (sc_step == 4'd0) begin
            sc_sh   <= run_sc;
            sc_tmp  <= 12'd0;
            sc_step <= 4'd1;
        end else if (sc_step <= 4'd8) begin
            sc_tmp  <= {sb2[2:0], sb1, sb0, sc_sh[7]};
            sc_sh   <= {sc_sh[6:0], 1'b0};
            sc_step <= sc_step + 4'd1;
        end else begin
            run_bcd <= sc_tmp;
            sc_step <= 4'd0;
        end
    end

    wire [3:0] vt = (vol_level >= 5'd10) ? 4'd1 : 4'd0;
    wire [3:0] vo = (vol_level >= 5'd10) ? (vol_level - 5'd10) : vol_level[3:0];
    wire [3:0] pt = (vol_peak  >= 5'd10) ? 4'd1 : 4'd0;
    wire [3:0] po = (vol_peak  >= 5'd10) ? (vol_peak  - 5'd10) : vol_peak[3:0];
    wire [2:0] duo_gcnt = {2'd0, duo_gm[0]} + {2'd0, duo_gm[1]} + {2'd0, duo_gm[2]} + {2'd0, duo_gm[3]};

    reg [4:0] sd3, sd2, sd1, sd0;
    reg [3:0] sdp;

    always @ (*) begin
        sd3 = 5'd31; sd2 = 5'd31; sd1 = 5'd31; sd0 = 5'd31; sdp = 4'b0000;
        case (sys_state)
            4'd1: begin
                sd3 = 5'd17; sd2 = 5'd31; sd1 = {1'b0, vt}; sd0 = {1'b0, vo};
            end
            4'd2: begin
                sd3 = {1'b0, vt}; sd2 = {1'b0, vo}; sd1 = {1'b0, pt}; sd0 = {1'b0, po};
                sdp = 4'b0100;
            end
            4'd3: begin
                sd3 = {1'b0, fft_pk_bcd[15:12]};
                sd2 = {1'b0, fft_pk_bcd[11:8]};
                sd1 = {1'b0, fft_pk_bcd[7:4]};
                sd0 = {1'b0, fft_pk_bcd[3:0]};
            end
            4'd4: begin
                if (scope_hold) begin
                    sd3 = 5'd21; sd2 = 5'd0; sd1 = 5'd17; sd0 = 5'd13;
                end else begin
                    sd3 = {1'b0, fft_pk_bcd[15:12]};
                    sd2 = {1'b0, fft_pk_bcd[11:8]};
                    sd1 = {1'b0, fft_pk_bcd[7:4]};
                    sd0 = {1'b0, fft_pk_bcd[3:0]};
                end
            end
            4'd5: begin
                sd3 = 5'd17; sd2 = {3'd0, duo_lv + 2'd1}; sd1 = 5'd0; sd0 = {2'd0, duo_gcnt};
                sdp = 4'b0100;
            end
            4'd6: begin
                sd3 = {3'd0, run_hp};
                sd2 = {1'b0, run_bcd[11:8]};
                sd1 = {1'b0, run_bcd[7:4]};
                sd0 = {1'b0, run_bcd[3:0]};
                sdp = 4'b1000;
            end
            4'd7: begin
                if (calc_shex) begin
                    sd3 = {1'b0, calc_res[15:12]}; sd2 = {1'b0, calc_res[11:8]};
                    sd1 = {1'b0, calc_res[7:4]};   sd0 = {1'b0, calc_res[3:0]};
                    sdp = 4'b1000;
                end else begin
                    sd3 = {1'b0, calc_rbcd[15:12]}; sd2 = {1'b0, calc_rbcd[11:8]};
                    sd1 = {1'b0, calc_rbcd[7:4]};   sd0 = {1'b0, calc_rbcd[3:0]};
                    if (calc_rbcd[19:16] != 4'd0) sdp = 4'b1111;
                end
            end
            4'd8: begin
                sd3 = 5'd19; sd2 = 5'd14; sd1 = 5'd22; sd0 = {2'd0, set_cur} + 5'd1;
            end
            default: begin
                sd3 = 5'd4; sd2 = 5'd7; sd1 = 5'd2; sd0 = 5'd5;
            end
        endcase
        if (plug_on) {sdp, sd3, sd2, sd1, sd0} = plug_seg;
    end

    seg7_mux u_seg (
        .clk     (clk),
        .d3      (sd3),
        .d2      (sd2),
        .d1      (sd1),
        .d0      (sd0),
        .dp_mask (sdp),
        .seg     (seg),
        .dp      (dp),
        .an      (an)
    );
endmodule
