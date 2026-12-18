`timescale 1ns / 1ps

module tb_dsp_check;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg        bu = 1'b0, bd = 1'b0, bl = 1'b0, br = 1'b0, bc = 1'b0, hh = 1'b0;
    wire [3:0] st;
    wire [3:0] sc;
    wire [7:0] bp;
    wire       ib, ia, cb;

    system_fsm #(.BOOT_CYCLES(10)) u_fsm (
        .clk(clk), .reset(1'b0), .btn_u(bu), .btn_d(bd), .btn_l(bl), .btn_r(br), .btn_c(bc),
        .hold_home(hh), .frame_tick(1'b1),
        .state(st), .sel_app(sc), .boot_prog(bp),
        .in_boot(ib), .in_app(ia), .cal_boot(cb)
    );

    // Plug-in teaching apps, driven directly (no display).
    reg        a_seq = 1'b0, a_tlc = 1'b0, tk = 1'b0;
    reg        pu = 1'b0, pl = 1'b0, pr = 1'b0;
    wire [15:0] seq_led, tlc_led, seq_rgb, tlc_rgb;
    wire [23:0] seq_seg, tlc_seg;
    app_seq u_seq (.clk(clk), .rst(1'b0), .active(a_seq), .tick_30hz(tk),
                   .btn_u_p(pu), .btn_d_p(1'b0), .btn_l_p(pl), .btn_r_p(pr), .btn_c_p(1'b0),
                   .sw(16'd0), .px(7'd0), .py(6'd0), .rgb(seq_rgb), .led(seq_led), .seg(seq_seg));
    app_tlc u_tlc (.clk(clk), .rst(1'b0), .active(a_tlc), .tick_30hz(tk),
                   .btn_u_p(pu), .btn_d_p(1'b0), .btn_l_p(pl), .btn_r_p(pr), .btn_c_p(1'b0),
                   .sw(16'd0), .px(7'd0), .py(6'd0), .rgb(tlc_rgb), .led(tlc_led), .seg(tlc_seg));

    task pulse;   // one-clock pulse on a button: 0=U 1=L 2=R 3=C(fsm) 4=D(fsm) 5=R(fsm) 6=L(fsm) 7=U(fsm)
        input [2:0] which;
        begin
            case (which)
                3'd0: pu = 1'b1; 3'd1: pl = 1'b1; 3'd2: pr = 1'b1; 3'd3: bc = 1'b1;
                3'd4: bd = 1'b1; 3'd5: br = 1'b1; 3'd6: bl = 1'b1; default: bu = 1'b1;
            endcase
            @(negedge clk);
            pu = 1'b0; pl = 1'b0; pr = 1'b0; bc = 1'b0; bd = 1'b0; br = 1'b0; bl = 1'b0; bu = 1'b0;
            @(negedge clk);
        end
    endtask

    task ticks;   // n pulses of the 30 Hz tick
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) begin
                tk = 1'b1; @(negedge clk); tk = 1'b0; @(negedge clk);
            end
        end
    endtask

    integer i;

    reg signed [11:0] ring [0:2047];
    wire [10:0] fa;
    wire        fbusy, fdone;
    reg signed [11:0] rdata = 12'sd0;
    always @ (posedge clk) rdata <= ring[fa];

    reg fstart = 1'b0;
    reg [15:0] bsw = 16'd0;
    reg        solo = 1'b0;
    wire [6:0]  pk_bin;
    wire [15:0] pk_bcd, pk_mag;
    wire [4:0]  va, vb, vg, vp, wfd;
    wire [6:0]  wfc;

    fft_256_engine u_fft (
        .clk(clk), .start(fstart), .cal_nf(1'b0), .band_sw(bsw), .solo_mode(solo), .w10k_ptr(11'd1024),
        .r10k_addr(fa), .r10k_data(rdata), .busy(fbusy), .done(fdone),
        .peak_bin(pk_bin), .peak_bcd(pk_bcd), .peak_mag(pk_mag),
        .rd_idx_a(6'd0), .rd_val_a(va), .rd_idx_b(6'd0), .rd_val_b(vb),
        .rd_g16_idx(4'd0), .rd_g16_val(vg), .rd_pk16_val(vp),
        .wf_wr_col(wfc), .wf_rd_addr(13'd0), .wf_rd_data(wfd)
    );

    integer k, err;
    real ang;

    task load_sine;
        input real freq;
        begin
            for (k = 0; k < 2048; k = k + 1) begin
                ang = 2.0 * 3.14159265358979 * freq * k / 10000.0;
                ring[k] = $rtoi(1500.0 * $sin(ang));
            end
        end
    endtask

    initial begin
        err = 0;
        repeat (15) @(posedge clk);
        @(negedge clk);   // drive inputs away from the sampling edge
        if (st !== 4'd1) begin $display("ERR_FSM_HOME st=%0d", st); err = err + 1; end
        br = 1'b1; @(negedge clk); br = 1'b0; @(negedge clk);
        bd = 1'b1; @(negedge clk); bd = 1'b0; @(negedge clk);
        if (sc !== 3'd5) begin $display("ERR_FSM_GRID sc=%0d", sc); err = err + 1; end
        bc = 1'b1; @(negedge clk); bc = 1'b0; @(negedge clk);
        if (st !== 4'd7) begin $display("ERR_FSM_CALC st=%0d", st); err = err + 1; end
        hh = 1'b1; @(negedge clk); hh = 1'b0; @(negedge clk);
        if (st !== 4'd1) begin $display("ERR_FSM_RET st=%0d", st); err = err + 1; end
        // ten apps on two HOME pages: R wraps 9 -> 0, L wraps 0 -> 9, U/D skip empty tiles
        for (i = 0; i < 4; i = i + 1) pulse(3'd5);
        if (sc !== 4'd9) begin $display("ERR_FSM_PAGE2 sc=%0d", sc); err = err + 1; end
        pulse(3'd4);
        if (sc !== 4'd9) begin $display("ERR_FSM_EMPTY sc=%0d", sc); err = err + 1; end
        pulse(3'd5);
        if (sc !== 4'd0) begin $display("ERR_FSM_WRAP_R sc=%0d", sc); err = err + 1; end
        pulse(3'd6);
        if (sc !== 4'd9) begin $display("ERR_FSM_WRAP_L sc=%0d", sc); err = err + 1; end
        pulse(3'd3);
        if (st !== 4'd11) begin $display("ERR_FSM_TLC st=%0d", st); err = err + 1; end
        hh = 1'b1; @(negedge clk); hh = 1'b0; @(negedge clk);
        pulse(3'd6); pulse(3'd3);
        if (st !== 4'd10) begin $display("ERR_FSM_SEQ st=%0d", st); err = err + 1; end
        hh = 1'b1; @(negedge clk); hh = 1'b0; @(negedge clk);
        if (err == 0) $display("FSM_CHECK_OK");

        // SEQ: 1011 detector with overlap. Input 1 0 1 1 0 1 1 -> found after bits 4 and 7.
        a_seq = 1'b1;
        pulse(3'd2); pulse(3'd1); pulse(3'd2); pulse(3'd2);
        if (seq_led[15] !== 1'b1 || seq_seg[14:10] !== 5'd4) begin $display("ERR_SEQ_FIRST z=%b s=%0d", seq_led[15], seq_seg[14:10]); err = err + 1; end
        pulse(3'd1);
        if (seq_led[15] !== 1'b0 || seq_seg[14:10] !== 5'd2) begin $display("ERR_SEQ_AFTER s=%0d", seq_seg[14:10]); err = err + 1; end
        pulse(3'd2); pulse(3'd2);
        if (seq_led[15] !== 1'b1 || seq_seg[4:0] !== 5'd2 || seq_led[6:0] !== 7'b1011011) begin
            $display("ERR_SEQ_OVERLAP cnt=%0d hist=%b", seq_seg[4:0], seq_led[7:0]); err = err + 1; end
        pulse(3'd0);
        if (seq_seg[14:10] !== 5'd0 || seq_seg[4:0] !== 5'd0) begin $display("ERR_SEQ_CLEAR"); err = err + 1; end
        a_seq = 1'b0;
        if (err == 0) $display("SEQ_CHECK_OK");

        // TLC: A stays green while TA = 1; then S0 -> S1 -> S2 (held by TB) -> S3 -> S0.
        a_tlc = 1'b1;
        pulse(3'd0);                                   // fast mode: 15 ticks per state
        ticks(40);
        if (tlc_seg[11:10] !== 2'd0 || tlc_led[13] !== 1'b1) begin $display("ERR_TLC_HOLD_A st=%0d", tlc_seg[11:10]); err = err + 1; end
        pulse(3'd2);                                   // TB = 1
        pulse(3'd1);                                   // TA = 0
        ticks(1);
        if (tlc_seg[11:10] !== 2'd1) begin $display("ERR_TLC_S1 st=%0d", tlc_seg[11:10]); err = err + 1; end
        ticks(16);
        if (tlc_seg[11:10] !== 2'd2 || tlc_led[0] !== 1'b1 || tlc_led[15] !== 1'b1) begin $display("ERR_TLC_S2 st=%0d", tlc_seg[11:10]); err = err + 1; end
        ticks(40);
        if (tlc_seg[11:10] !== 2'd2) begin $display("ERR_TLC_HOLD_B st=%0d", tlc_seg[11:10]); err = err + 1; end
        pulse(3'd2);                                   // TB = 0
        ticks(1);
        if (tlc_seg[11:10] !== 2'd3) begin $display("ERR_TLC_S3 st=%0d", tlc_seg[11:10]); err = err + 1; end
        ticks(16);
        if (tlc_seg[11:10] !== 2'd0) begin $display("ERR_TLC_S0 st=%0d", tlc_seg[11:10]); err = err + 1; end
        a_tlc = 1'b0;
        if (err == 0) $display("TLC_CHECK_OK");

        load_sine(440.0);
        @(negedge clk); fstart = 1'b1; @(negedge clk); fstart = 1'b0;
        @(posedge fdone);
        repeat (2) @(posedge clk);
        $display("TONE_440 fft_bin=%0d bcd=%h mag=%0d", pk_bin, pk_bcd, pk_mag);
        if (pk_bin != 7'd11) begin $display("ERR_FFT_440 bin=%0d", pk_bin); err = err + 1; end

        load_sine(1000.0);
        @(negedge clk); fstart = 1'b1; @(negedge clk); fstart = 1'b0;
        @(posedge fdone);
        repeat (2) @(posedge clk);
        $display("TONE_1000 fft_bin=%0d bcd=%h mag=%0d", pk_bin, pk_bcd, pk_mag);
        if (pk_bin != 7'd26) begin $display("ERR_FFT_1000 bin=%0d", pk_bin); err = err + 1; end

        bsw = 16'hFFFF; solo = 1'b0;
        @(negedge clk); fstart = 1'b1; @(negedge clk); fstart = 1'b0;
        @(posedge fdone);
        repeat (2) @(posedge clk);
        $display("MUTE_ALL fft_bin=%0d bcd=%h", pk_bin, pk_bcd);
        if (pk_bcd != 16'd0) begin $display("ERR_MUTE_ALL bcd=%h", pk_bcd); err = err + 1; end

        if (err == 0) $display("PROJECT_SIM_PASS");
        else          $display("PROJECT_SIM_FAIL err=%0d", err);
        $finish;
    end
endmodule
