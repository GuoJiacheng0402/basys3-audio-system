`timescale 1ns / 1ps

module audio_frontend (
    input                     clk,
    input                     samp_20k,
    input      [11:0]         mic_in,
    input                     sw_demo,
    input      [1:0]          demo_sel,
    input      [1:0]          sens,
    input                     cal_req,
    input                     scope_hold,
    input      [1:0]          scope_stride,
    input      [1:0]          scope_gain,
    input      [10:0]         scope_pan,
    input      [10:0]         r10k_addr,
    output reg signed [11:0]  r10k_data   = 12'sd0,
    output reg [10:0]         w10k_ptr    = 11'd0,
    output reg                hop_tick    = 1'b0,
    output reg                samp_10k    = 1'b0,
    output reg signed [11:0]  x10k        = 12'sd0,
    output reg [4:0]          vol_level   = 5'd0,
    output reg [4:0]          vol_peak    = 5'd0,
    output reg [11:0]         vpp_out     = 12'd0,
    output reg                clap_soft   = 1'b0,
    output reg                clap_loud   = 1'b0,
    output reg [1:0]          trig_state  = 2'd0,
    input      [6:0]          sc_rd_x,
    output     [5:0]          sc_rd_y
);
    (* rom_style = "distributed" *) reg signed [11:0] sine_rom [0:255];
    initial $readmemh("sine_256.mem", sine_rom);

    reg [23:0] nco_phase = 24'd0;
    reg [20:0] sweep_inc = 21'd167_772;
    reg        sweep_dir = 1'b0;
    reg [7:0]  sweep_div = 8'd0;

    wire [23:0] phase_inc = (demo_sel == 2'b00) ? {3'd0, sweep_inc} :
                            (demo_sel == 2'b01) ? 24'd369_099 :
                            (demo_sel == 2'b10) ? 24'd438_933 :
                                                  24'd838_861;

    wire signed [11:0] demo_val = sine_rom[nco_phase[23:16]];

    reg [19:0] dc_acc = 20'h80000;
    wire signed [12:0] diff_s = $signed({1'b0, mic_in}) - $signed({1'b0, dc_acc[19:8]});
    wire signed [11:0] mic_ac = (diff_s > 13'sd2047)  ? 12'sd2047 :
                                (diff_s < -13'sd2048) ? -12'sd2048 : diff_s[11:0];

    reg s20_p1 = 1'b0;
    reg s20_p2 = 1'b0;
    reg signed [11:0] x20k_r    = 12'sd0;
    reg [11:0]        abs20k_r  = 12'd0;
    reg [11:0]        u_x20k_r  = 12'd2048;
    reg [11:0]        net_sig_r = 12'd0;
    reg [4:0]         v_cur_r   = 5'd0;
    reg [4:0]         v_cur;            // level of the current window, set further below
    reg signed [16:0] hb_sum_r  = 17'sd0;

    reg [21:0] env_acc   = 22'd0;
    reg [19:0] nf_acc    = 20'd10_240;
    reg [11:0] env_prev  = 12'd0;
    reg [12:0] clap_cd   = 13'd0;
    reg [10:0] win_cnt   = 11'd0;
    reg [11:0] win_max   = 12'd0;
    reg [11:0] win_min   = 12'd4095;
    reg [10:0] pk_hold_c = 11'd0;

    wire [11:0] env_est = env_acc[21:10];
    wire [11:0] nf_est  = nf_acc[19:8];
    wire [11:0] net_sig = (env_est > nf_est + 12'd16) ? (env_est - nf_est - 12'd16) : 12'd0;

    wire [13:0] scaled_sig = (sens == 2'b00) ? {2'd0, net_sig_r} :
                             (sens == 2'b01) ? {1'd0, net_sig_r, 1'b0} :
                             (sens == 2'b10) ? {3'd0, net_sig_r[11:1]} :
                                               {net_sig_r, 2'b00};

    wire [11:0] soft_thr = (sens == 2'b00) ? 12'd150 :
                           (sens == 2'b01) ? 12'd85  :
                           (sens == 2'b10) ? 12'd280 : 12'd55;
    wire [11:0] loud_thr = {soft_thr[10:0], 1'b0} + soft_thr[11:1];

    reg signed [11:0] d0 = 12'sd0;
    reg signed [11:0] d1 = 12'sd0;
    reg signed [11:0] d2 = 12'sd0;
    reg signed [11:0] d3 = 12'sd0;
    reg signed [11:0] d4 = 12'sd0;
    reg signed [11:0] d5 = 12'sd0;
    reg               dec_tog = 1'b0;
    reg [7:0]         hop_cnt = 8'd0;

    wire signed [16:0] hb_sum =
        - $signed({{5{x20k_r[11]}}, x20k_r})
        + (($signed({{5{d1[11]}}, d1}) <<< 3) + $signed({{5{d1[11]}}, d1}))
        + ($signed({{5{d2[11]}}, d2}) <<< 4)
        + (($signed({{5{d3[11]}}, d3}) <<< 3) + $signed({{5{d3[11]}}, d3}))
        - $signed({{5{d5[11]}}, d5})
        + 17'sd16;
    wire signed [12:0] hb_sh = hb_sum_r[16:5];
    wire signed [11:0] hb_out = (hb_sh > 13'sd2047)  ? 12'sd2047 :
                                (hb_sh < -13'sd2048) ? -12'sd2048 : hb_sh[11:0];

    (* ram_style = "block" *) reg signed [11:0] ring10k [0:2047];
    (* ram_style = "block" *) reg signed [11:0] ring20k [0:2047];
    reg [10:0] w20k_ptr = 11'd0;

    reg [10:0]        r20k_addr = 11'd0;
    reg signed [11:0] r20k_data = 12'sd0;
    reg signed [11:0] r20k_reg  = 12'sd0;

    always @ (posedge clk) begin
        s20_p1 <= samp_20k;
        s20_p2 <= s20_p1;
        samp_10k  <= 1'b0;
        hop_tick  <= 1'b0;
        clap_soft <= 1'b0;
        clap_loud <= 1'b0;

        if (samp_20k) begin
            nco_phase <= nco_phase + phase_inc;
            sweep_div <= sweep_div + 8'd1;
            if (sweep_div == 8'd19) begin
                sweep_div <= 8'd0;
                if (!sweep_dir) begin
                    if (sweep_inc >= 21'd1_845_000) sweep_dir <= 1'b1;
                    else sweep_inc <= sweep_inc + 21'd1_000;
                end else begin
                    if (sweep_inc <= 21'd168_000) sweep_dir <= 1'b0;
                    else sweep_inc <= sweep_inc - 21'd1_000;
                end
            end
            dc_acc    <= dc_acc + {{8{diff_s[12]}}, diff_s[11:0]};
            x20k_r    <= sw_demo ? demo_val : mic_ac;
            net_sig_r <= net_sig;
        end

        if (s20_p1) begin
            abs20k_r <= x20k_r[11] ? (~x20k_r + 12'd1) : x20k_r;
            u_x20k_r <= x20k_r + 12'd2048;
            hb_sum_r <= hb_sum;
            v_cur_r  <= v_cur;
            if (!scope_hold) begin
                ring20k[w20k_ptr] <= x20k_r;
                w20k_ptr          <= w20k_ptr + 11'd1;
            end
            d0 <= x20k_r;
            d1 <= d0;
            d2 <= d1;
            d3 <= d2;
            d4 <= d3;
            d5 <= d4;
        end

        if (s20_p2) begin
            if (abs20k_r > env_est) begin
                env_acc <= env_acc + ({10'd0, abs20k_r - env_est} << 5);
            end else begin
                env_acc <= env_acc - {10'd0, env_est - abs20k_r};
            end

            if (cal_req) begin
                nf_acc <= {env_est, 8'd0} + 20'd4096;
            end else if (win_cnt[6:0] == 7'd0) begin
                if (env_est < nf_est) begin
                    if (nf_acc > 20'd3072) nf_acc <= nf_acc - {8'd0, nf_est - env_est};
                end else if (env_est < nf_est + 12'd80) begin
                    if (nf_acc < 20'd102_400) nf_acc <= nf_acc + 20'd4;
                end
            end

            if (win_cnt == 11'd999) begin
                win_cnt <= 11'd0;
                vpp_out <= (win_max >= win_min) ? (win_max - win_min) : 12'd0;
                win_max <= 12'd0;
                win_min <= 12'd4095;
            end else begin
                win_cnt <= win_cnt + 11'd1;
                if (u_x20k_r > win_max) win_max <= u_x20k_r;
                if (u_x20k_r < win_min) win_min <= u_x20k_r;
            end

            if (clap_cd != 13'd0) begin
                clap_cd <= clap_cd - 13'd1;
            end else if ((abs20k_r > nf_est + soft_thr) && (abs20k_r > env_prev + (soft_thr >> 1))) begin
                if (abs20k_r > nf_est + loud_thr) clap_loud <= 1'b1;
                else                              clap_soft <= 1'b1;
                clap_cd <= 13'd4400;
            end
            env_prev <= env_est;

            dec_tog <= ~dec_tog;
            if (dec_tog) begin
                x10k              <= hb_out;
                samp_10k          <= 1'b1;
                ring10k[w10k_ptr] <= hb_out;
                w10k_ptr          <= w10k_ptr + 11'd1;
                if (hop_cnt == 8'd255) begin
                    hop_cnt  <= 8'd0;
                    hop_tick <= 1'b1;
                end else begin
                    hop_cnt  <= hop_cnt + 8'd1;
                    hop_tick <= 1'b0;
                end
            end
        end

        r10k_data <= ring10k[r10k_addr];
        r20k_data <= ring20k[r20k_addr];
        r20k_reg  <= r20k_data;
    end

    always @ (*) begin
        if (scaled_sig < 14'd16)        v_cur = 5'd0;
        else if (scaled_sig < 14'd48)   v_cur = 5'd1;
        else if (scaled_sig < 14'd90)   v_cur = 5'd2;
        else if (scaled_sig < 14'd145)  v_cur = 5'd3;
        else if (scaled_sig < 14'd210)  v_cur = 5'd4;
        else if (scaled_sig < 14'd285)  v_cur = 5'd5;
        else if (scaled_sig < 14'd370)  v_cur = 5'd6;
        else if (scaled_sig < 14'd465)  v_cur = 5'd7;
        else if (scaled_sig < 14'd570)  v_cur = 5'd8;
        else if (scaled_sig < 14'd685)  v_cur = 5'd9;
        else if (scaled_sig < 14'd810)  v_cur = 5'd10;
        else if (scaled_sig < 14'd945)  v_cur = 5'd11;
        else if (scaled_sig < 14'd1090) v_cur = 5'd12;
        else if (scaled_sig < 14'd1245) v_cur = 5'd13;
        else if (scaled_sig < 14'd1410) v_cur = 5'd14;
        else if (scaled_sig < 14'd1580) v_cur = 5'd15;
        else                             v_cur = 5'd16;
    end

    always @ (posedge clk) begin
        if (s20_p2 && win_cnt[7:0] == 8'd0) begin
            vol_level <= v_cur_r;
            if (v_cur_r >= vol_peak) begin
                vol_peak  <= v_cur_r;
                pk_hold_c <= 11'd0;
            end else if (pk_hold_c >= 11'd18) begin
                pk_hold_c <= 11'd12;
                if (vol_peak > 5'd0) vol_peak <= vol_peak - 5'd1;
            end else begin
                pk_hold_c <= pk_hold_c + 11'd1;
            end
        end
    end

    localparam [1:0] T_ARM  = 2'd0;
    localparam [1:0] T_WAIT = 2'd1;
    localparam [1:0] T_POST = 2'd2;
    localparam [1:0] T_COPY = 2'd3;

    reg [1:0]  t_next    = T_ARM;
    reg [10:0] trig_ptr  = 11'd0;
    reg [10:0] t_timeout = 11'd0;
    reg [10:0] post_cnt  = 11'd0;
    reg [6:0]  cp_idx    = 7'd0;
    reg [1:0]  cp_st     = 2'd0;

    wire [10:0] stride_val = (scope_stride == 2'd0) ? 11'd1 :
                             (scope_stride == 2'd1) ? 11'd2 :
                             (scope_stride == 2'd2) ? 11'd4 : 11'd8;
    wire [10:0] post_need  = (scope_stride == 2'd0) ? 11'd100 :
                             (scope_stride == 2'd1) ? 11'd200 :
                             (scope_stride == 2'd2) ? 11'd400 : 11'd800;
    wire signed [11:0] hyst = (vpp_out[11:3] > 9'd24) ? $signed({3'd0, vpp_out[11:3]}) : 12'sd24;

    always @ (*) begin
        t_next = trig_state;
        case (trig_state)
            T_ARM: begin
                if (scope_hold) t_next = T_COPY;
                else if (s20_p1 && (x20k_r < -hyst)) t_next = T_WAIT;
                else if (s20_p1 && (t_timeout >= 11'd1023)) t_next = T_COPY;
            end
            T_WAIT: begin
                if (scope_hold) t_next = T_COPY;
                else if (s20_p1 && (x20k_r >= hyst)) t_next = T_POST;
                else if (s20_p1 && (t_timeout >= 11'd1023)) t_next = T_COPY;
            end
            T_POST: begin
                if (scope_hold || (s20_p1 && (post_cnt >= post_need))) t_next = T_COPY;
            end
            T_COPY: begin
                if (cp_st == 2'd2 && (cp_idx == 7'd95)) t_next = scope_hold ? T_COPY : T_ARM;
            end
        endcase
    end

    (* ram_style = "distributed" *) reg [5:0] scope_y [0:95];
    assign sc_rd_y = scope_y[sc_rd_x];

    wire signed [11:0] g_val = (scope_gain == 2'd0) ? (r20k_reg >>> 6) :
                               (scope_gain == 2'd1) ? (r20k_reg >>> 5) :
                               (scope_gain == 2'd2) ? (r20k_reg >>> 4) : (r20k_reg >>> 3);
    wire signed [7:0]  y_tmp = 8'sd24 - g_val[7:0];
    wire [5:0]         y_clp = (y_tmp < 8'sd2) ? 6'd2 : (y_tmp > 8'sd45) ? 6'd45 : y_tmp[5:0];

    reg [10:0] base_ptr = 11'd0;

    always @ (posedge clk) begin
        trig_state <= t_next;
        case (trig_state)
            T_ARM: begin
                cp_idx   <= 7'd0;
                cp_st    <= 2'd0;
                post_cnt <= 11'd0;
                if (s20_p1) begin
                    if (t_timeout >= 11'd1023) begin
                        t_timeout <= 11'd0;
                        trig_ptr  <= w20k_ptr - post_need;
                    end else begin
                        t_timeout <= t_timeout + 11'd1;
                    end
                end
            end
            T_WAIT: begin
                if (s20_p1) begin
                    if (x20k_r >= hyst) begin
                        trig_ptr  <= w20k_ptr;
                        post_cnt  <= 11'd0;
                        t_timeout <= 11'd0;
                    end else if (t_timeout >= 11'd1023) begin
                        trig_ptr  <= w20k_ptr - post_need;
                        t_timeout <= 11'd0;
                    end else begin
                        t_timeout <= t_timeout + 11'd1;
                    end
                end
            end
            T_POST: begin
                if (s20_p1) post_cnt <= post_cnt + 11'd1;
                cp_idx <= 7'd0;
                cp_st  <= 2'd0;
            end
            T_COPY: begin
                base_ptr <= scope_hold ? (w20k_ptr - 11'd1024 + scope_pan) : trig_ptr;
                if (cp_st == 2'd0) begin
                    r20k_addr <= base_ptr + (cp_idx * stride_val);
                    cp_st     <= 2'd1;
                end else if (cp_st == 2'd1) begin
                    cp_st     <= 2'd2;
                end else begin
                    scope_y[cp_idx] <= y_clp;
                    cp_st           <= 2'd0;
                    if (cp_idx == 7'd95) cp_idx <= 7'd0;
                    else                 cp_idx <= cp_idx + 7'd1;
                end
            end
        endcase
    end
endmodule
