`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// TLC app (system state S11): traffic-light controller, a Moore FSM with a timer
// (control unit + datapath). Street A runs north-south, street B east-west.
//
//   btnL = toggle car sensor TA (cars waiting on A)
//   btnR = toggle car sensor TB (cars waiting on B)
//   btnU = fast mode (each state lasts 0.5 s instead of 2 s)
//
//   state  lights           leave when                next
//   S0     A green, B red    timer done and TA = 0      S1
//   S1     A yellow, B red   timer done                 S2
//   S2     A red, B green    timer done and TB = 0      S3
//   S3     A red, B yellow   timer done                 S0
//
// The timer reloads on every state change, so each state lasts at least one
// period; a green light stays green while its street still has cars.
// OLED: the crossing with both lights and any waiting cars, and the state table
// with the current row highlighted. LEDs: led[15:13] = A red/yellow/green,
// led[2:0] = B red/yellow/green, led[8] = TA, led[7] = TB.
// 7-segment: "S" + state, then TA and TB.
//////////////////////////////////////////////////////////////////////////////////
module app_tlc (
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
    output     [23:0] seg
);
    // ------------------------------------------------------------------ the FSM
    localparam [1:0] S0 = 2'd0, S1 = 2'd1, S2 = 2'd2, S3 = 2'd3;

    reg [1:0] state = S0;
    reg [1:0] next;
    reg       ta = 1'b1, tb = 1'b0;            // car sensors
    reg       fast = 1'b0;
    reg [5:0] timer = 6'd0;                    // counts 30 Hz ticks down to 0
    wire      t_done = (timer == 6'd0);

    always @ (*) begin
        next = state;
        case (state)
            S0: if (t_done && !ta) next = S1;
            S1: if (t_done)        next = S2;
            S2: if (t_done && !tb) next = S3;
            S3: if (t_done)        next = S0;
        endcase
    end

    // Moore outputs: the lights depend on the state only.
    wire a_g = (state == S0), a_y = (state == S1), a_r = state[1];
    wire b_g = (state == S2), b_y = (state == S3), b_r = !state[1];

    // ------------------------------------------------------------------ datapath
    wire [5:0] period = fast ? 6'd15 : 6'd60;

    always @ (posedge clk) begin
        if (rst) begin
            state <= S0;
            timer <= 6'd0;
            ta    <= 1'b1;
            tb    <= 1'b0;
            fast  <= 1'b0;
        end else if (active) begin
            if (btn_l_p) ta   <= ~ta;
            if (btn_r_p) tb   <= ~tb;
            if (btn_u_p) fast <= ~fast;
            if (tick_30hz) begin
                if (next != state) begin
                    state <= next;
                    timer <= period;
                end else if (!t_done) begin
                    timer <= timer - 6'd1;
                end
            end
        end
    end

    assign led = {a_r, a_y, a_g, 4'd0, ta, tb, 4'd0, b_r, b_y, b_g};
    assign seg = {4'b0100, 5'd19, {3'd0, state}, {4'd0, ta}, {4'd0, tb}};

    // ------------------------------------------------------------------ drawing
    reg [6:0] x1 = 7'd0;
    reg [5:0] y1 = 6'd0;
    always @ (posedge clk) begin
        x1 <= px;
        y1 <= py;
    end

    // Crossing (left part, x 0..55): road A is x 20..35, road B is y 30..43.
    wire road_a = (x1 >= 7'd20) && (x1 <= 7'd35) && (y1 >= 6'd10);
    wire road_b = (y1 >= 6'd30) && (y1 <= 6'd43) && (x1 <= 7'd55);
    wire centre = road_a && road_b;
    wire dash_a = road_a && !road_b && (x1 == 7'd27 || x1 == 7'd28) && y1[2];
    wire dash_b = road_b && !road_a && (y1 == 6'd36 || y1 == 6'd37) && x1[2];

    // Light A: housing x 40..46, y 12..28; lamps x 41..45 (red, yellow, green).
    wire box_a  = (x1 >= 7'd40) && (x1 <= 7'd46) && (y1 >= 6'd12) && (y1 <= 6'd28);
    wire lam_ax = (x1 >= 7'd41) && (x1 <= 7'd45);
    wire la_r   = lam_ax && (y1 >= 6'd13) && (y1 <= 6'd16);
    wire la_y   = lam_ax && (y1 >= 6'd18) && (y1 <= 6'd21);
    wire la_g   = lam_ax && (y1 >= 6'd23) && (y1 <= 6'd26);
    // Light B: housing x 2..20, y 46..52; lamps y 47..51 (red, yellow, green).
    wire box_b  = (x1 >= 7'd2) && (x1 <= 7'd20) && (y1 >= 6'd46) && (y1 <= 6'd52);
    wire lam_by = (y1 >= 6'd47) && (y1 <= 6'd51);
    wire lb_r   = lam_by && (x1 >= 7'd3)  && (x1 <= 7'd7);
    wire lb_y   = lam_by && (x1 >= 7'd9)  && (x1 <= 7'd13);
    wire lb_g   = lam_by && (x1 >= 7'd15) && (x1 <= 7'd19);
    // Waiting cars.
    wire car_a  = ta && (x1 >= 7'd23) && (x1 <= 7'd32) && (y1 >= 6'd14) && (y1 <= 6'd24);
    wire car_b  = tb && (x1 >= 7'd3)  && (x1 <= 7'd14) && (y1 >= 6'd32) && (y1 <= 6'd41);

    // State table (right part): 6-px text grid from x = 60, rows at y 12/21/30/39,
    // timer bar at y 49..51, sensor line at y 55..61.
    wire [6:0]  gx   = x1 - 7'd60;
    wire [11:0] gmul = gx * 12'd43;
    wire [3:0]  gcol = gmul[11:8];
    wire [2:0]  gsub = gx - {gcol, 2'd0} - {gcol, 1'b0};
    wire        in_tbl = (x1 >= 7'd58) && (y1 >= 6'd11) && (y1 <= 6'd46);
    wire [5:0]  ty   = y1 - 6'd11;
    wire [1:0]  trow = (ty < 6'd9) ? 2'd0 : (ty < 6'd18) ? 2'd1 : (ty < 6'd27) ? 2'd2 : 2'd3;
    wire [5:0]  tyr  = ty - {trow, 3'd0} - {4'd0, trow};       // 0..8 inside a row
    wire        hl   = in_tbl && (trow == state) && (tyr <= 6'd8);
    wire        bar  = (x1 >= 7'd60) && (x1 <= 7'd93) && (y1 >= 6'd49) && (y1 <= 6'd51);
    wire [9:0]  t9      = {4'd0, timer} + {1'b0, timer, 3'd0};          // 9 * timer
    wire [7:0]  bar_len = fast ? t9[9:2] : {2'd0, t9[9:4]};             // timer as 0..34 px

    reg [7:0]  ch;
    reg [2:0]  ch_row, ch_col;
    reg        ch_on;
    reg [15:0] ch_rgb;
    always @ (*) begin
        ch = " "; ch_row = 3'd0; ch_col = 3'd0; ch_on = 1'b0;
        ch_rgb = (trow == state) ? 16'h0000 : 16'hFFFF;
        if (in_tbl && x1 >= 7'd60 && tyr >= 6'd1 && tyr <= 6'd7 && gsub < 3'd5) begin
            ch_on  = 1'b1;
            ch_row = tyr - 6'd1;
            ch_col = gsub;
            case (gcol)
                4'd0: ch = "S";
                4'd1: ch = 8'd48 + {6'd0, trow};
                4'd3: ch = trow[1] ? "B" : "A";
                4'd4: begin
                    ch = trow[0] ? "Y" : "G";
                    if (trow != state) ch_rgb = trow[0] ? 16'hFFE0 : 16'h07E0;
                end
                default: ch_on = 1'b0;
            endcase
        end else if (y1 >= 6'd55 && y1 <= 6'd61 && x1 >= 7'd60 && gsub < 3'd5) begin
            ch_on  = 1'b1;
            ch_row = y1 - 6'd55;
            ch_col = gsub;
            ch_rgb = 16'h8410;
            case (gcol)
                4'd0: ch = "A";
                4'd1: begin ch = ta ? "1" : "0"; ch_rgb = ta ? 16'h07FF : 16'h8410; end
                4'd3: ch = "B";
                4'd4: begin ch = tb ? "1" : "0"; ch_rgb = tb ? 16'hFD20 : 16'h8410; end
                default: ch_on = 1'b0;
            endcase
        end
    end

    reg        s_ch_on = 1'b0;
    reg [7:0]  s_ch = 8'd32;
    reg [2:0]  s_row = 3'd0, s_col = 3'd0;
    reg [15:0] s_ch_rgb = 16'h0000;
    reg [15:0] s_bg = 16'h0000;
    always @ (posedge clk) begin
        s_ch_on  <= ch_on;
        s_ch     <= ch;
        s_row    <= ch_row;
        s_col    <= ch_col;
        s_ch_rgb <= ch_rgb;
        if (car_a)                  s_bg <= 16'h07FF;
        else if (car_b)             s_bg <= 16'hFD20;
        else if (la_r)              s_bg <= a_r ? 16'hF800 : 16'h3000;
        else if (la_y)              s_bg <= a_y ? 16'hFFE0 : 16'h3180;
        else if (la_g)              s_bg <= a_g ? 16'h07E0 : 16'h0180;
        else if (lb_r)              s_bg <= b_r ? 16'hF800 : 16'h3000;
        else if (lb_y)              s_bg <= b_y ? 16'hFFE0 : 16'h3180;
        else if (lb_g)              s_bg <= b_g ? 16'h07E0 : 16'h0180;
        else if (box_a || box_b)    s_bg <= 16'h2104;
        else if (dash_a || dash_b)  s_bg <= 16'hC618;
        else if (centre)            s_bg <= 16'h39E7;
        else if (road_a || road_b)  s_bg <= 16'h31A6;
        else if (hl)                s_bg <= 16'hFD20;
        else if (in_tbl && x1 >= 7'd60 && tyr == 6'd8 && trow != 2'd3) s_bg <= 16'h2104;
        else if (bar)               s_bg <= ({1'b0, x1 - 7'd60} < bar_len) ? 16'hFD20 : 16'h2104;
        else                        s_bg <= 16'h0000;
    end

    wire [4:0] fbits;
    font5x7 u_font (.ch(s_ch), .row(s_row), .bits(fbits));

    always @ (posedge clk) begin
        if (s_ch_on && fbits[3'd4 - s_col]) rgb <= s_ch_rgb;
        else                                rgb <= s_bg;
    end
endmodule
