`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Full-system screen capture: PmodMIC3 ADC model (440 Hz tone) -> Top_Student ->
// SSD1331 SPI decoder. Walks through every app with the buttons, dumps one OLED
// frame per screen to build/sim/*.hex, then checks the btnC 3 s reboot.
// Run with scripts/sim_screens.sh (it runs vvp inside mem/ so $readmemh finds the ROM files).
//////////////////////////////////////////////////////////////////////////////////
module tb_screens;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg  [15:0] sw = 16'd0;
    reg  btnC = 1'b0, btnU = 1'b0, btnL = 1'b0, btnR = 1'b0, btnD = 1'b0;
    wire [15:0] led;
    wire [6:0]  seg;
    wire        dp, RsTx;
    wire [3:0]  an;
    wire        mic_cs, mic_sclk;
    reg         mic_miso = 1'b0;
    wire        o_cs, o_sdin, o_sclk, o_dcn, o_resn, o_vccen, o_pmoden;

    // Short hold times keep the run fast: reboot after 4 ms, home after ~1 ms.
    Top_Student #(.RESET_HOLD_CYCLES(400_000)) dut (
        .clk(clk), .J_MIC3_Pin3(mic_miso), .J_MIC3_Pin1(mic_cs), .J_MIC3_Pin4(mic_sclk),
        .JB_cs(o_cs), .JB_sdin(o_sdin), .JB_sclk(o_sclk), .JB_d_cn(o_dcn),
        .JB_resn(o_resn), .JB_vccen(o_vccen), .JB_pmoden(o_pmoden), .RsTx(RsTx),
        .btnC(btnC), .btnU(btnU), .btnL(btnL), .btnR(btnR), .btnD(btnD),
        .sw(sw), .led(led), .seg(seg), .dp(dp), .an(an)
    );
    defparam dut.u_bc.DEB_CYCLES    = 2000;
    defparam dut.u_bu.DEB_CYCLES    = 2000;
    defparam dut.u_bd.DEB_CYCLES    = 2000;
    defparam dut.u_bl.DEB_CYCLES    = 2000;
    defparam dut.u_br.DEB_CYCLES    = 2000;
    defparam dut.u_hold.HOLD_STEP   = 1000;

    // ------------------------------------------------------------------ ADC model
    // Silent during BOOT (the VU meter calibrates its noise floor there), tone afterwards.
    real    amp = 0.0, freq = 440.0, bias = 2000.0;
    reg  [15:0] adc_word = 16'd0;
    integer adc_idx = 0, code;
    real    v;
    always @ (negedge mic_cs) begin
        v    = bias + amp * $sin(6.283185307179586 * freq * $realtime * 1.0e-9);
        code = $rtoi(v + 0.5) + ($random % 7);   // +-6 LSB of noise, like a real mic
        if (code < 0)    code = 0;
        if (code > 4095) code = 4095;
        adc_word = {4'b0000, code[11:0]};
        adc_idx  = 15;
        #10 mic_miso = adc_word[15];
    end
    always @ (negedge mic_sclk) begin
        if (!mic_cs) begin
            #10;
            if (adc_idx > 0) adc_idx = adc_idx - 1;
            mic_miso = adc_word[adc_idx];
        end
    end

    // ------------------------------------------------------------------ SSD1331 model
    reg [15:0] fb [0:6143];
    reg [15:0] shreg = 16'd0;
    integer    nbits = 0, ptr = 0, i, frames_done = 0, resets_seen = 0;
    initial for (i = 0; i < 6144; i = i + 1) fb[i] = 16'h0000;
    always @ (posedge o_sclk) begin
        if (!o_cs) begin
            if (o_dcn) begin
                shreg = {shreg[14:0], o_sdin};
                nbits = nbits + 1;
                if (nbits == 16) begin
                    if (ptr < 6144) fb[ptr] = shreg;
                    ptr = ptr + 1; nbits = 0;
                end
            end else begin
                ptr = 0; nbits = 0;
            end
        end
    end
    always @ (negedge o_pmoden) resets_seen = resets_seen + 1;

    reg            dump_req = 1'b0;
    reg [8*48-1:0] dump_name;
    integer        fh;
    always @ (negedge o_dcn) if (ptr > 100) begin
        frames_done = frames_done + 1;
        if (dump_req) begin
            fh = $fopen(dump_name, "w");
            $fwrite(fh, "# ptr=%0d state=%0d sw=%h led=%h\n", ptr, dut.sys_state, sw, led);
            for (i = 0; i < 6144; i = i + 1) $fwrite(fh, "%h\n", fb[i]);
            $fclose(fh);
            $display("[%6.1f ms] %0s state=%0d", $realtime / 1.0e6, dump_name, dut.sys_state);
            dump_req = 1'b0;
        end
    end

    task frames(input integer n);
        integer f0;
        begin f0 = frames_done; wait (frames_done >= f0 + n); end
    endtask

    task grab(input [8*48-1:0] name);
        begin
            frames(2);
            dump_name = name; dump_req = 1'b1;
            wait (dump_req == 1'b0);
        end
    endtask

    // press a button long enough for the shortened debounce
    task press(input [2:0] which);   // 0=C 1=U 2=D 3=L 4=R
        begin
            case (which) 0: btnC = 1; 1: btnU = 1; 2: btnD = 1; 3: btnL = 1; default: btnR = 1; endcase
            #60_000;
            btnC = 0; btnU = 0; btnD = 0; btnL = 0; btnR = 0;
            #60_000;
        end
    endtask

    task go_home;   // hold btnC ~1.5 ms: home timer (shortened) fires, reboot (4 ms) does not
        begin btnC = 1; #1_500_000; btnC = 0; #60_000; end
    endtask

    task open_next;   // HOME cursor stays on the last app: move right once and open
        begin press(4); press(0); end
    endtask

    task open_app(input [3:0] k);   // from HOME: move the cursor to app k and open it
        integer n;
        begin
            n = 0;
            while (dut.sel_app != k && n < 16) begin press(4); n = n + 1; end
            press(0);
        end
    endtask

    task tap_c;   // short btnC tap while other buttons stay as they are
        begin btnC = 1; #60_000; btnC = 0; #60_000; end
    endtask

    // Three independent parts so they can run in parallel (+part=1/2/3; default: all).
    integer errors = 0, part = 0, f;
    initial begin
        if (!$value$plusargs("part=%d", part)) part = 0;
        frames(3);
        if (part == 0 || part == 1) grab("../build/sim/s0_boot.hex");
        if ($test$plusargs("bootonly")) begin frames(30); grab("../build/sim/s0_boot_late.hex"); $finish; end
        if (dut.sys_state != 0) begin $display("FAIL boot state=%0d", dut.sys_state); errors = errors + 1; end

        press(0);   amp = 700.0;
        if ($test$plusargs("spectrum_only")) begin press(4); press(0); frames(4); grab("../build/sim/s3_spectrum.hex"); $finish; end

        if (part == 0 || part == 1) begin
                        grab("../build/sim/s1_home.hex");
            open_app(0); frames(4); grab("../build/sim/s2_vu_meter.hex");
            go_home;
            if (dut.vu_horiz != 1'b0) begin $display("FAIL VU layout toggled by open/leave"); errors = errors + 1; end
            open_app(1); frames(4); grab("../build/sim/s3_spectrum.hex");
            go_home;    open_app(2); grab("../build/sim/s4_scope.hex");
            go_home;
        end

        if (part == 0 || part == 2) begin
            // FIRE & ICE: title, then play: start, run right, switch character, jump
            open_app(3); grab("../build/sim/s5_fire_ice.hex");
            tap_c;
            btnR = 1; frames(14); btnR = 0;
            press(2);                                   // btnD: switch to the other character
            btnR = 1; btnU = 1; frames(6); btnU = 0; frames(8); btnR = 0;
            grab("../build/sim/s5_fire_ice_play.hex");
            if (dut.duo_st != 2'd1) begin $display("FAIL fire&ice not in PLAY (st=%0d)", dut.duo_st); errors = errors + 1; end
            go_home;
            // CONTRA: title, then play: start, run right while firing, one jump
            open_app(4); grab("../build/sim/s6_contra.hex");
            tap_c;
            btnR = 1;
            for (f = 0; f < 6; f = f + 1) begin frames(3); tap_c; end
            btnU = 1; frames(2); btnU = 0;
            for (f = 0; f < 4; f = f + 1) begin frames(2); tap_c; end
            frames(16);                                 // let the start-of-level blink (invuln) end
            grab("../build/sim/s6_contra_play.hex");
            btnR = 0;
            if (dut.run_st != 2'd1) begin $display("FAIL contra not in PLAY (st=%0d)", dut.run_st); errors = errors + 1; end
            go_home;
        end

        if (part == 0 || part == 3) begin
            sw = 16'h2A0F;
            open_app(5); grab("../build/sim/s7_bin_calc.hex");
            sw = 16'h0000;
            go_home;    open_app(6); grab("../build/sim/s8_settings.hex");
            go_home;
            if (dut.set_theme != 2'd0) begin $display("FAIL leaving SETTINGS changed THEME to %0d", dut.set_theme); errors = errors + 1; end
            open_app(7); grab("../build/sim/s9_about_p1.hex");
            press(1);   grab("../build/sim/s9_about_p2.hex");
            // HOME page 2 with the two teaching apps
            go_home;    press(4); grab("../build/sim/s1_home_p2.hex");
            if (dut.sel_app != 4'd8) begin $display("FAIL home page 2 sel=%0d", dut.sel_app); errors = errors + 1; end
            // SEQ: enter 1 1 0 1 1 -> pattern 1011 found
            press(0);
            press(4); press(4); press(3); press(4); press(4);
            grab("../build/sim/s10_seq.hex");
            if (dut.sys_state != 4'd10 || dut.u_seq.state != 3'd4) begin
                $display("FAIL seq state=%0d/%0d", dut.sys_state, dut.u_seq.state); errors = errors + 1; end
            // TLC: car on B, clear A -> A turns yellow
            go_home;    press(4); press(0);
            press(4);   // TB = 1
            press(3);   // TA = 0
            frames(6);  grab("../build/sim/s11_tlc.hex");
            if (dut.sys_state != 4'd11 || dut.u_tlc.state != 2'd1) begin
                $display("FAIL tlc state=%0d/%0d", dut.sys_state, dut.u_tlc.state); errors = errors + 1; end

            // reboot: hold btnC past RESET_HOLD_CYCLES
            i = resets_seen;
            btnC = 1; #5_000_000; btnC = 0;
            if (resets_seen > i && dut.sys_state == 0 && dut.set_theme == 0)
                $display("PASS reboot: OLED re-initialised, FSM back in BOOT");
            else begin
                $display("FAIL reboot: resets_seen=%0d->%0d state=%0d", i, resets_seen, dut.sys_state);
                errors = errors + 1;
            end
            grab("../build/sim/s0_boot_after_reboot.hex");
        end

        if (errors == 0) $display("ALL CHECKS PASSED (part %0d)", part);
        else             $display("%0d CHECK(S) FAILED (part %0d)", errors, part);
        $finish;
    end
endmodule
