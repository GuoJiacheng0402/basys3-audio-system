`timescale 1ns / 1ps

module fft_256_engine (
    input                     clk,
    input                     start,
    input                     cal_nf,
    input      [15:0]         band_sw,
    input                     solo_mode,
    input      [10:0]         w10k_ptr,
    output reg [10:0]         r10k_addr    = 11'd0,
    input      signed [11:0]  r10k_data,
    output                    busy,
    output reg                done         = 1'b0,
    output reg [6:0]          peak_bin     = 7'd0,
    output reg [15:0]         peak_bcd     = 16'd0,
    output reg [15:0]         peak_mag     = 16'd0,
    input      [5:0]          rd_idx_a,
    output     [4:0]          rd_val_a,
    input      [5:0]          rd_idx_b,
    output     [4:0]          rd_val_b,
    input      [3:0]          rd_g16_idx,
    output     [4:0]          rd_g16_val,
    output     [4:0]          rd_pk16_val,
    output reg [6:0]          wf_wr_col    = 7'd0,
    input      [12:0]         wf_rd_addr,
    output reg [4:0]          wf_rd_data   = 5'd0
);
    localparam [3:0] F_IDLE   = 4'd0;
    localparam [3:0] F_LD_RD  = 4'd1;
    localparam [3:0] F_LD_M   = 4'd11;
    localparam [3:0] F_LD_WR  = 4'd2;
    localparam [3:0] F_BF_RD  = 4'd3;
    localparam [3:0] F_BF_M1  = 4'd4;
    localparam [3:0] F_BF_M2  = 4'd5;
    localparam [3:0] F_BF_WP  = 4'd6;
    localparam [3:0] F_BF_WQ  = 4'd7;
    localparam [3:0] F_MAG    = 4'd8;
    localparam [3:0] F_MAG1   = 4'd12;
    localparam [3:0] F_MAG2   = 4'd13;
    localparam [3:0] F_BAND   = 4'd9;
    localparam [3:0] F_BAND1  = 4'd14;
    localparam [3:0] F_BAND2  = 4'd15;
    localparam [3:0] F_DONE   = 4'd10;

    reg [3:0] state     = F_IDLE;
    reg [3:0] nextstate = F_IDLE;

    (* rom_style = "distributed" *) reg [7:0]         hann_rom [0:255];
    (* rom_style = "distributed" *) reg signed [15:0] tw_re    [0:127];
    (* rom_style = "distributed" *) reg signed [15:0] tw_im    [0:127];
    (* rom_style = "distributed" *) reg [6:0]         map_lo   [0:47];
    (* rom_style = "distributed" *) reg [6:0]         map_hi   [0:47];
    (* rom_style = "distributed" *) reg [15:0]        hz_bcd   [0:127];

    initial begin
        $readmemh("hann_256.mem", hann_rom);
        $readmemh("twiddle_re.mem", tw_re);
        $readmemh("twiddle_im.mem", tw_im);
        $readmemh("fft_map_lo.mem", map_lo);
        $readmemh("fft_map_hi.mem", map_hi);
        $readmemh("fft_hz_bcd.mem", hz_bcd);
    end

    (* ram_style = "distributed" *) reg signed [15:0] re_mem   [0:255];
    (* ram_style = "distributed" *) reg signed [15:0] im_mem   [0:255];
    (* ram_style = "distributed" *) reg [5:0]         log_mag  [0:127];
    (* ram_style = "distributed" *) reg [4:0]         band_mem   [0:47];
    (* ram_style = "distributed" *) reg [4:0]         band16_mem [0:15];
    (* ram_style = "distributed" *) reg [4:0]         pk16_mem   [0:15];
    (* ram_style = "block" *)       reg [4:0]         wf_mem     [0:4607];

    assign rd_val_a    = (rd_idx_a < 6'd48) ? band_mem[rd_idx_a] : 5'd0;
    assign rd_val_b    = (rd_idx_b < 6'd48) ? band_mem[rd_idx_b] : 5'd0;
    assign rd_g16_val  = band16_mem[rd_g16_idx];
    assign rd_pk16_val = pk16_mem[rd_g16_idx];

    reg [10:0] base_ptr = 11'd0;
    reg [7:0]  n_cnt    = 8'd0;
    reg [2:0]  stg      = 3'd0;
    reg [6:0]  bf_cnt   = 7'd0;

    wire [7:0] bitrev_n = {n_cnt[0], n_cnt[1], n_cnt[2], n_cnt[3], n_cnt[4], n_cnt[5], n_cnt[6], n_cnt[7]};
    wire [7:0] mask_lo  = (8'd1 << stg) - 8'd1;
    wire [7:0] j_idx    = {1'b0, bf_cnt} & mask_lo;
    wire [7:0] grp_idx  = ({1'b0, bf_cnt} & ~mask_lo) << 1;
    wire [7:0] p_idx    = grp_idx | j_idx;
    wire [7:0] q_idx    = p_idx | (8'd1 << stg);
    wire [6:0] tw_idx   = j_idx[6:0] << (3'd7 - stg);

    reg signed [15:0] ur = 16'sd0, ui = 16'sd0, vr = 16'sd0, vi = 16'sd0;
    reg signed [15:0] wr = 16'sd0, wi = 16'sd0;
    reg signed [31:0] m_rr = 32'sd0, m_ii = 32'sd0, m_ri = 32'sd0, m_ir = 32'sd0;
    reg signed [15:0] pr_out = 16'sd0, pi_out = 16'sd0, qr_out = 16'sd0, qi_out = 16'sd0;
    reg [7:0] p_reg = 8'd0, q_reg = 8'd0;

    reg [6:0]  m_idx     = 7'd0;
    reg [6:0]  cur_pk_b  = 7'd1;
    reg [15:0] cur_pk_m  = 16'd0;

    reg [5:0]  b_idx     = 6'd0;
    reg [6:0]  b_scan    = 7'd1;
    reg [5:0]  b_max     = 6'd0;
    reg [5:0]  nf_floor  = 6'd8;
    reg [1:0]  pk_div    = 2'd0;
    reg [3:0]  g_idx     = 4'd0;
    reg [1:0]  g_sub     = 2'd0;
    reg [4:0]  g_max     = 5'd0;
    reg [5:0]  filt_pk_v = 6'd0;
    reg [6:0]  filt_pk_b = 7'd0;
    reg [15:0] band_sw_r = 16'd0;
    reg        solo_r    = 1'b0;
    reg        g_muted_r = 1'b0;

    reg signed [15:0] mr_r = 16'sd0, mi_r = 16'sd0;
    reg [16:0]        mag_est_r = 17'd0;
    reg signed [15:0] win_q14_r = 16'sd0;
    reg [5:0]         scan_v_r  = 6'd0;
    reg [6:0]         cur_hi_r  = 7'd0;
    reg [4:0]         b_val5_r  = 5'd0;

    wire [15:0] amr = mr_r[15] ? (~mr_r + 16'd1) : mr_r;
    wire [15:0] ami = mi_r[15] ? (~mi_r + 16'd1) : mi_r;
    wire [15:0] m_hi = (amr >= ami) ? amr : ami;
    wire [15:0] m_lo = (amr >= ami) ? ami : amr;
    wire [16:0] mag_est = m_hi + {2'd0, m_lo[15:2]};

    reg [5:0] log_q2;
    always @ (*) begin
        if (mag_est_r[15])      log_q2 = {4'd15, mag_est_r[14:13]};
        else if (mag_est_r[14]) log_q2 = {4'd14, mag_est_r[13:12]};
        else if (mag_est_r[13]) log_q2 = {4'd13, mag_est_r[12:11]};
        else if (mag_est_r[12]) log_q2 = {4'd12, mag_est_r[11:10]};
        else if (mag_est_r[11]) log_q2 = {4'd11, mag_est_r[10:9]};
        else if (mag_est_r[10]) log_q2 = {4'd10, mag_est_r[9:8]};
        else if (mag_est_r[9])  log_q2 = {4'd9,  mag_est_r[8:7]};
        else if (mag_est_r[8])  log_q2 = {4'd8,  mag_est_r[7:6]};
        else if (mag_est_r[7])  log_q2 = {4'd7,  mag_est_r[6:5]};
        else if (mag_est_r[6])  log_q2 = {4'd6,  mag_est_r[5:4]};
        else if (mag_est_r[5])  log_q2 = {4'd5,  mag_est_r[4:3]};
        else if (mag_est_r[4])  log_q2 = {4'd4,  mag_est_r[3:2]};
        else if (mag_est_r[3])  log_q2 = {4'd3,  mag_est_r[2:1]};
        else if (mag_est_r[2])  log_q2 = {4'd2,  mag_est_r[1:0]};
        else if (mag_est_r[1])  log_q2 = {4'd1,  mag_est_r[0], 1'b0};
        else                    log_q2 = 6'd0;
    end

    wire [5:0] fin_max = (scan_v_r > b_max) ? scan_v_r : b_max;
    wire [5:0] sub_nf  = (fin_max > nf_floor) ? (fin_max - nf_floor) : 6'd0;
    wire [4:0] b_val5  = (sub_nf >= 6'd31) ? 5'd31 : sub_nf[4:0];
    wire [12:0] wf_wa  = {1'b0, wf_wr_col, 5'd0} + {2'd0, wf_wr_col, 4'd0} + {7'd0, b_idx};

    always @ (*) begin
        nextstate = state;
        case (state)
            F_IDLE:  if (start) nextstate = F_LD_RD;
            F_LD_RD: nextstate = F_LD_M;
            F_LD_M:  nextstate = F_LD_WR;
            F_LD_WR: nextstate = (n_cnt == 8'd255) ? F_BF_RD : F_LD_RD;
            F_BF_RD: nextstate = F_BF_M1;
            F_BF_M1: nextstate = F_BF_M2;
            F_BF_M2: nextstate = F_BF_WP;
            F_BF_WP: nextstate = F_BF_WQ;
            F_BF_WQ: nextstate = (stg == 3'd7 && bf_cnt == 7'd127) ? F_MAG : F_BF_RD;
            F_MAG:   nextstate = F_MAG1;
            F_MAG1:  nextstate = F_MAG2;
            F_MAG2:  nextstate = (m_idx == 7'd127) ? F_BAND : F_MAG;
            F_BAND:  nextstate = F_BAND1;
            F_BAND1: nextstate = (b_scan < cur_hi_r) ? F_BAND : F_BAND2;
            F_BAND2: nextstate = (b_idx == 6'd47) ? F_DONE : F_BAND;
            F_DONE:  nextstate = F_IDLE;
            default: nextstate = F_IDLE;
        endcase
    end

    wire signed [20:0] win_prod = r10k_data * $signed({1'b0, hann_rom[n_cnt]});
    wire signed [15:0] win_q14  = {win_prod[20:8], 3'b000};
    wire signed [31:0] tr_full  = m_rr - m_ii;
    wire signed [31:0] ti_full  = m_ri + m_ir;
    wire signed [16:0] tr_s     = $signed({tr_full[31], tr_full[29:14]});
    wire signed [16:0] ti_s     = $signed({ti_full[31], ti_full[29:14]});
    wire signed [16:0] sum_r    = $signed({ur[15], ur}) + tr_s;
    wire signed [16:0] sum_i    = $signed({ui[15], ui}) + ti_s;
    wire signed [16:0] dif_r    = $signed({ur[15], ur}) - tr_s;
    wire signed [16:0] dif_i    = $signed({ui[15], ui}) - ti_s;

    always @ (posedge clk) begin
        state      <= nextstate;
        done       <= 1'b0;
        wf_rd_data <= wf_mem[wf_rd_addr];
        band_sw_r  <= band_sw;
        solo_r     <= solo_mode;

        case (state)
            F_IDLE: begin
                if (start) begin
                    base_ptr  <= w10k_ptr - 11'd256;
                    n_cnt     <= 8'd0;
                    r10k_addr <= w10k_ptr - 11'd256;
                end
            end
            F_LD_RD: begin
                r10k_addr <= base_ptr + {3'd0, n_cnt};
            end
            F_LD_M: begin
                win_q14_r <= win_q14;
            end
            F_LD_WR: begin
                re_mem[bitrev_n] <= win_q14_r;
                im_mem[bitrev_n] <= 16'sd0;
                if (n_cnt == 8'd255) begin
                    stg    <= 3'd0;
                    bf_cnt <= 7'd0;
                end else begin
                    n_cnt     <= n_cnt + 8'd1;
                    r10k_addr <= base_ptr + {3'd0, n_cnt} + 11'd1;
                end
            end
            F_BF_RD: begin
                p_reg <= p_idx;
                q_reg <= q_idx;
                ur    <= re_mem[p_idx];
                ui    <= im_mem[p_idx];
                vr    <= re_mem[q_idx];
                vi    <= im_mem[q_idx];
                wr    <= tw_re[tw_idx];
                wi    <= tw_im[tw_idx];
            end
            F_BF_M1: begin
                m_rr <= vr * wr;
                m_ii <= vi * wi;
                m_ri <= vr * wi;
                m_ir <= vi * wr;
            end
            F_BF_M2: begin
                pr_out <= sum_r[16:1];
                pi_out <= sum_i[16:1];
                qr_out <= dif_r[16:1];
                qi_out <= dif_i[16:1];
            end
            F_BF_WP: begin
                re_mem[p_reg] <= pr_out;
                im_mem[p_reg] <= pi_out;
            end
            F_BF_WQ: begin
                re_mem[q_reg] <= qr_out;
                im_mem[q_reg] <= qi_out;
                if (bf_cnt == 7'd127) begin
                    bf_cnt <= 7'd0;
                    if (stg == 3'd7) begin
                        m_idx    <= 7'd0;
                        cur_pk_b <= 7'd1;
                        cur_pk_m <= 16'd0;
                    end else begin
                        stg <= stg + 3'd1;
                    end
                end else begin
                    bf_cnt <= bf_cnt + 7'd1;
                end
            end
            F_MAG: begin
                mr_r <= re_mem[{1'b0, m_idx}];
                mi_r <= im_mem[{1'b0, m_idx}];
            end
            F_MAG1: begin
                mag_est_r <= mag_est;
            end
            F_MAG2: begin
                log_mag[m_idx] <= log_q2;
                if (m_idx >= 7'd1 && mag_est_r[15:0] > cur_pk_m) begin
                    cur_pk_m <= mag_est_r[15:0];
                    cur_pk_b <= m_idx;
                end
                if (m_idx == 7'd127) begin
                    b_idx     <= 6'd0;
                    b_scan    <= map_lo[0];
                    b_max     <= 6'd0;
                    g_idx     <= 4'd0;
                    g_sub     <= 2'd0;
                    g_max     <= 5'd0;
                    filt_pk_v <= 6'd0;
                    filt_pk_b <= 7'd0;
                    pk_div    <= pk_div + 2'd1;
                end else begin
                    m_idx <= m_idx + 7'd1;
                end
            end
            F_BAND: begin
                scan_v_r  <= log_mag[b_scan];
                cur_hi_r  <= map_hi[b_idx];
                g_muted_r <= solo_r ? ~band_sw_r[4'd15 - g_idx] : band_sw_r[4'd15 - g_idx];
            end
            F_BAND1: begin
                if (!g_muted_r && scan_v_r > filt_pk_v) begin
                    filt_pk_v <= scan_v_r;
                    filt_pk_b <= b_scan;
                end
                if (b_scan < cur_hi_r) begin
                    b_max  <= fin_max;
                    b_scan <= b_scan + 7'd1;
                end else begin
                    b_val5_r <= g_muted_r ? 5'd0 : b_val5;
                end
            end
            F_BAND2: begin
                band_mem[b_idx] <= b_val5_r;
                wf_mem[wf_wa]   <= b_val5_r;
                if (g_sub < 2'd2) begin
                    g_sub <= g_sub + 2'd1;
                    g_max <= (g_sub == 2'd0) ? b_val5_r : ((b_val5_r > g_max) ? b_val5_r : g_max);
                end else begin
                    band16_mem[g_idx] <= (b_val5_r > g_max) ? b_val5_r : g_max;
                    if (((b_val5_r > g_max) ? b_val5_r : g_max) >= pk16_mem[g_idx]) begin
                        pk16_mem[g_idx] <= (b_val5_r > g_max) ? b_val5_r : g_max;
                    end else if (pk_div == 2'd0 && pk16_mem[g_idx] > 5'd0) begin
                        pk16_mem[g_idx] <= pk16_mem[g_idx] - 5'd1;
                    end
                    g_sub <= 2'd0;
                    g_max <= 5'd0;
                    if (g_idx < 4'd15) g_idx <= g_idx + 4'd1;
                end
                if (b_idx < 6'd47) begin
                    b_idx  <= b_idx + 6'd1;
                    b_scan <= map_lo[b_idx + 6'd1];
                    b_max  <= 6'd0;
                end
            end
            F_DONE: begin
                done      <= 1'b1;
                peak_mag  <= cur_pk_m;
                if (band_sw_r == 16'd0 && !solo_r) begin
                    peak_bin <= cur_pk_b;
                    peak_bcd <= hz_bcd[cur_pk_b];
                end else if (filt_pk_v == 6'd0) begin
                    peak_bin <= 7'd0;
                    peak_bcd <= 16'd0;
                end else begin
                    peak_bin <= filt_pk_b;
                    peak_bcd <= hz_bcd[filt_pk_b];
                end
                wf_wr_col <= (wf_wr_col == 7'd95) ? 7'd0 : wf_wr_col + 7'd1;
                if (cal_nf) begin
                    nf_floor <= (log_mag[cur_pk_b] < 6'd28) ? (log_mag[cur_pk_b] + 6'd3) : 6'd30;
                end
            end
        endcase
    end

    assign busy = (state != F_IDLE);
endmodule
