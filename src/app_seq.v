`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// SEQ app (system state S10): Moore sequence detector for the pattern 1011,
// overlapping detections allowed.
//
//   btnL = input bit 0, btnR = input bit 1, btnU = clear (back to S0).
//
//   state  meaning (longest suffix matched)   on 0   on 1   output Z
//   S0     nothing                              S0     S1     0
//   S1     "1"                                  S2     S1     0
//   S2     "10"                                 S0     S3     0
//   S3     "101"                                S2     S4     0
//   S4     "1011"  (pattern found)              S2     S1     1
//
// OLED: the five states as bubbles (current one filled, S4 in green), the last
// eight input bits and Z. LEDs: led[7:0] = last eight bits, led[15] = Z.
// 7-segment: "S" + state, then the number of detections (00..99).
//
// Plug-in app interface (copy this module to start a new app):
//   active      high while the system FSM is in this app's state
//   tick_30hz   one-clock pulse 30 times a second (for timers and animation)
//   btn_*_p     one-clock pulses: U/D/L/R on press, C on release of a short press
//               (holding btnC returns to HOME and never produces btn_c_p)
//   px, py      pixel being drawn; rgb must follow px/py by exactly 3 clocks
//   led, seg    board LEDs and the four 7-segment digits while the app is open
//////////////////////////////////////////////////////////////////////////////////
module app_seq (
    input             clk,
    input             rst,
    input             active,
    input             tick_30hz,
    input             btn_u_p,
    input             btn_d_p,
    input             btn_l_p,
    input             btn_r_p,
    input             btn_c_p,
    input      [15:0] sw,
    input      [6:0]  px,
    input      [5:0]  py,
    output reg [15:0] rgb = 16'h0000,
    output     [15:0] led,
    output     [23:0] seg      // {dp mask[3:0], d3, d2, d1, d0} in seg7_mux codes
);
    // ------------------------------------------------------------------ the FSM
    localparam [2:0] S0 = 3'd0, S1 = 3'd1, S2 = 3'd2, S3 = 3'd3, S4 = 3'd4;

    reg [2:0] state = S0;
    reg [2:0] next;
    wire      in_valid = active && (btn_l_p || btn_r_p);
    wire      in_bit   = btn_r_p;

    always @ (*) begin
        case (state)
            S0:      next = in_bit ? S1 : S0;
            S1:      next = in_bit ? S1 : S2;
            S2:      next = in_bit ? S3 : S0;
            S3:      next = in_bit ? S4 : S2;
            default: next = in_bit ? S1 : S2;   // S4
        endcase
    end

    wire z = (state == S4);                    // Moore output: depends on state only

    // ------------------------------------------------------------------ datapath
    reg [7:0] hist  = 8'd0;                    // last eight input bits, newest in bit 0
    reg [3:0] nbits = 4'd0;                    // how many of them are valid (0..8)
    reg [3:0] cnt_t = 4'd0, cnt_o = 4'd0;      // detections, two BCD digits

    always @ (posedge clk) begin
        if (rst || (active && btn_u_p)) begin
            state <= S0;
            hist  <= 8'd0;
            nbits <= 4'd0;
            cnt_t <= 4'd0;
            cnt_o <= 4'd0;
        end else if (in_valid) begin
            state <= next;
            hist  <= {hist[6:0], in_bit};
            if (nbits != 4'd8) nbits <= nbits + 4'd1;
            if (next == S4) begin
                if (cnt_o == 4'd9) begin
                    cnt_o <= 4'd0;
                    cnt_t <= (cnt_t == 4'd9) ? 4'd0 : cnt_t + 4'd1;
                end else cnt_o <= cnt_o + 4'd1;
            end
        end
    end

    assign led = {z, 7'd0, hist};
    assign seg = {4'b0100, 5'd19, {2'd0, state}, {1'b0, cnt_t}, {1'b0, cnt_o}};

    // ------------------------------------------------------------------ drawing
    // Stage 1: register the pixel position.
    reg [6:0] x1 = 7'd0;
    reg [5:0] y1 = 6'd0;
    always @ (posedge clk) begin
        x1 <= px;
        y1 <= py;
    end

    // Which bubble column (19 px each, centres at 9, 28, 47, 66, 85).
    wire [2:0] bi = (x1 < 7'd19) ? 3'd0 : (x1 < 7'd38) ? 3'd1 : (x1 < 7'd57) ? 3'd2 :
                    (x1 < 7'd76) ? 3'd3 : 3'd4;
    wire [6:0] cx = {bi, 4'd0} + {2'd0, bi, 1'b0} + {4'd0, bi} + 7'd9;   // 19*bi + 9
    wire [6:0] adx = (x1 >= cx) ? (x1 - cx) : (cx - x1);
    wire [5:0] ady = (y1 >= 6'd24) ? (y1 - 6'd24) : (6'd24 - y1);
    wire       near = (adx <= 7'd9) && (ady <= 6'd9);
    wire [7:0] d2   = adx[3:0] * adx[3:0] + ady[3:0] * ady[3:0];
    wire       disc = near && (d2 <= 8'd72);
    wire       ring = disc && (d2 >= 8'd50);
    wire       ring2 = disc && (bi == S4) && (d2 >= 8'd36) && (d2 <= 8'd46);   // accepting state: double circle
    wire       link = (y1 == 6'd24) && !disc && (x1 >= 7'd9) && (x1 <= 7'd85);

    // Text: bubble labels "S0".."S4" (x = cx-5..cx+5, y = 21..27) and two
    // 6-px-grid lines at y = 41..47 ("IN" + last eight bits) and y = 52..58.
    wire [6:0] lx    = x1 + 7'd5 - cx;                  // 0..10 inside a label
    wire       in_lb = (y1 >= 6'd21) && (y1 <= 6'd27) && (x1 + 7'd5 >= cx) && (lx <= 7'd10) && (lx != 7'd5);
    wire [6:0] gx    = x1 - 7'd2;
    wire [11:0] gmul = gx * 12'd43;
    wire [3:0] gcol  = gmul[11:8];                      // gx / 6 for gx < 126
    wire [2:0] gsub  = gx - {gcol, 2'd0} - {gcol, 1'b0};
    wire       line1 = (y1 >= 6'd41) && (y1 <= 6'd47) && (x1 >= 7'd2) && (gsub < 3'd5);
    wire       line2 = (y1 >= 6'd52) && (y1 <= 6'd58) && (x1 >= 7'd2) && (gsub < 3'd5);

    reg [7:0] ch;
    reg [2:0] ch_row, ch_col;
    reg       ch_on;
    reg [15:0] ch_rgb;
    always @ (*) begin
        ch = " "; ch_row = 3'd0; ch_col = 3'd0; ch_on = 1'b0; ch_rgb = 16'hFFFF;
        if (in_lb) begin
            ch_on  = 1'b1;
            ch_row = y1 - 6'd21;
            ch_col = (lx < 7'd5) ? lx[2:0] : (lx - 7'd6);
            ch     = (lx < 7'd5) ? "S" : (8'd48 + {5'd0, bi});
            ch_rgb = (bi == state) ? 16'h0000 : 16'hFFFF;
        end else if (line1) begin
            ch_on  = 1'b1;
            ch_row = y1 - 6'd41;
            ch_col = gsub;
            ch_rgb = 16'hFFFF;
            case (gcol)
                4'd0: begin ch = "I"; ch_rgb = 16'h8410; end
                4'd1: begin ch = "N"; ch_rgb = 16'h8410; end
                4'd3, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8, 4'd9, 4'd10: begin
                    // oldest bit on the left, newest on the right; '-' if not entered yet
                    if ((4'd10 - gcol) < nbits) ch = hist[4'd10 - gcol] ? "1" : "0";
                    else begin ch = "-"; ch_rgb = 16'h4208; end
                end
                default: ch_on = 1'b0;
            endcase
        end else if (line2) begin
            ch_on  = 1'b1;
            ch_row = y1 - 6'd52;
            ch_col = gsub;
            ch_rgb = z ? 16'h07E0 : 16'h8410;
            case (gcol)
                4'd0: ch = "Z";
                4'd1: ch = "=";
                4'd2: ch = z ? "1" : "0";
                4'd4: if (z) ch = "F"; else ch_on = 1'b0;
                4'd5: if (z) ch = "O"; else ch_on = 1'b0;
                4'd6: if (z) ch = "U"; else ch_on = 1'b0;
                4'd7: if (z) ch = "N"; else ch_on = 1'b0;
                4'd8: if (z) ch = "D"; else ch_on = 1'b0;
                4'd11: begin ch = "1"; ch_rgb = 16'h4208; end
                4'd12: begin ch = "0"; ch_rgb = 16'h4208; end
                4'd13: begin ch = "1"; ch_rgb = 16'h4208; end
                4'd14: begin ch = "1"; ch_rgb = 16'h4208; end
                default: ch_on = 1'b0;
            endcase
        end
    end

    // Stage 2: register shapes and the character to look up.
    reg        s_ring2 = 1'b0;
    reg        s_disc = 1'b0, s_ring = 1'b0, s_link = 1'b0, s_cur = 1'b0, s_acc = 1'b0;
    reg        s_ch_on = 1'b0;
    reg [7:0]  s_ch = 8'd32;
    reg [2:0]  s_row = 3'd0, s_col = 3'd0;
    reg [15:0] s_ch_rgb = 16'h0000;
    always @ (posedge clk) begin
        s_disc   <= disc;
        s_ring   <= ring;
        s_ring2  <= ring2;
        s_link   <= link;
        s_cur    <= (bi == state);
        s_acc    <= (bi == S4);
        s_ch_on  <= ch_on;
        s_ch     <= ch;
        s_row    <= ch_row;
        s_col    <= ch_col;
        s_ch_rgb <= ch_rgb;
    end

    wire [4:0] fbits;
    font5x7 u_font (.ch(s_ch), .row(s_row), .bits(fbits));

    // Stage 3: colour.
    always @ (posedge clk) begin
        if (s_ch_on && fbits[3'd4 - s_col])  rgb <= s_ch_rgb;
        else if (s_ring2)                    rgb <= s_cur ? 16'h0000 : 16'h03E0;
        else if (s_disc && s_cur)            rgb <= s_acc ? 16'h07E0 : 16'hFD20;
        else if (s_ring)                     rgb <= s_acc ? 16'h03E0 : 16'h8410;
        else if (s_link)                     rgb <= 16'h4208;
        else                                 rgb <= 16'h0000;
    end
endmodule
