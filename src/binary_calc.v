`timescale 1ns / 1ps

module binary_calc (
    input             clk,
    input             rst,
    input             active,
    input             btn_l_p,
    input             btn_r_p,
    input             btn_u_p,
    input             btn_d_p,
    input      [15:0] sw,
    output reg [2:0]  op_sel    = 3'd0,
    output reg        led_mode  = 1'b0,
    output reg        seg_hex   = 1'b0,
    output     [7:0]  op_a,
    output     [7:0]  op_b,
    output reg [15:0] result    = 16'd0,
    output reg [19:0] res_bcd   = 20'd0,
    output reg [11:0] a_bcd     = 12'd0,
    output reg [11:0] b_bcd     = 12'd0,
    output     [15:0] led_out
);
    assign op_a = sw[15:8];
    assign op_b = sw[7:0];

    reg [7:0]  a_r    = 8'd0;
    reg [7:0]  b_r    = 8'd0;
    reg [15:0] prod_r = 16'd0;

    always @ (posedge clk) begin
        a_r    <= op_a;
        b_r    <= op_b;
        prod_r <= a_r * b_r;
        if (active) begin
            if (btn_r_p) op_sel   <= op_sel + 3'd1;
            if (btn_l_p) op_sel   <= op_sel - 3'd1;
            if (btn_u_p) led_mode <= ~led_mode;
            if (btn_d_p) seg_hex  <= ~seg_hex;
        end
        case (op_sel)
            3'd0: result <= {8'd0, a_r} + {8'd0, b_r};
            3'd1: result <= {8'd0, a_r} - {8'd0, b_r};
            3'd2: result <= prod_r;
            3'd3: result <= {8'd0, a_r & b_r};
            3'd4: result <= {8'd0, a_r | b_r};
            3'd5: result <= {8'd0, a_r ^ b_r};
            3'd6: result <= {8'd0, a_r} << b_r[2:0];
            3'd7: result <= {8'd0, a_r} >> b_r[2:0];
        endcase
        if (rst) begin
            op_sel   <= 3'd0;
            led_mode <= 1'b0;
            seg_hex  <= 1'b0;
        end
    end

    reg [1:0]  which = 2'd0;
    reg [4:0]  step  = 5'd0;
    reg [15:0] s_in  = 16'd0;
    reg [19:0] s_bcd = 20'd0;

    wire [3:0] b0 = (s_bcd[3:0]   >= 4'd5) ? (s_bcd[3:0]   + 4'd3) : s_bcd[3:0];
    wire [3:0] b1 = (s_bcd[7:4]   >= 4'd5) ? (s_bcd[7:4]   + 4'd3) : s_bcd[7:4];
    wire [3:0] b2 = (s_bcd[11:8]  >= 4'd5) ? (s_bcd[11:8]  + 4'd3) : s_bcd[11:8];
    wire [3:0] b3 = (s_bcd[15:12] >= 4'd5) ? (s_bcd[15:12] + 4'd3) : s_bcd[15:12];
    wire [3:0] b4 = (s_bcd[19:16] >= 4'd5) ? (s_bcd[19:16] + 4'd3) : s_bcd[19:16];

    always @ (posedge clk) begin
        if (step == 5'd0) begin
            s_bcd <= 20'd0;
            step  <= 5'd1;
            case (which)
                2'd0: s_in <= result;
                2'd1: s_in <= {8'd0, op_a};
                default: s_in <= {8'd0, op_b};
            endcase
        end else if (step <= 5'd16) begin
            s_bcd <= {b4[2:0], b3, b2, b1, b0, s_in[15]};
            s_in  <= {s_in[14:0], 1'b0};
            step  <= step + 5'd1;
        end else begin
            step <= 5'd0;
            case (which)
                2'd0: begin res_bcd <= s_bcd; which <= 2'd1; end
                2'd1: begin a_bcd   <= s_bcd[11:0]; which <= 2'd2; end
                default: begin b_bcd <= s_bcd[11:0]; which <= 2'd0; end
            endcase
        end
    end

    assign led_out = led_mode ? sw : result;
endmodule
