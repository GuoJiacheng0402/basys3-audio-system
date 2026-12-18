`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Top-level system FSM (Moore).
//
//   S0 BOOT  --(boot timer done | btnC)-->  S1 HOME
//   S1 HOME  --(btnC)-->                    S(2 + sel_app)       one state per app
//   S2..S15  --(btnC held, hold_home)-->    S1 HOME
//   any      --(reset)-->                   S0 BOOT
//
// App k on the HOME grid is system state k + 2, so adding an app means raising
// NUM_APPS and giving the new state something to do (see docs/add-an-app.md).
// The 4-bit state register allows up to 14 apps. HOME shows 8 tiles per page:
// apps 0..7 on page 1, apps 8..15 on page 2.
//////////////////////////////////////////////////////////////////////////////////
module system_fsm #(
    parameter integer BOOT_CYCLES = 150_000_000,
    parameter integer NUM_APPS    = 10            // 1..14
) (
    input             clk,
    input             reset,
    input             btn_u,
    input             btn_d,
    input             btn_l,
    input             btn_r,
    input             btn_c,
    input             hold_home,
    input             frame_tick,
    output reg [3:0]  state      = 4'd0,
    output reg [3:0]  sel_app    = 4'd0,
    output reg [7:0]  boot_prog  = 8'd0,
    output            in_boot,
    output            in_app,
    output            cal_boot
);
    localparam [3:0] S_BOOT   = 4'd0;
    localparam [3:0] S_HOME   = 4'd1;
    localparam [3:0] S_APP0   = 4'd2;        // first app state; app k is S_APP0 + k
    localparam [3:0] LAST_APP = NUM_APPS - 1;

    reg [3:0]  nextstate;
    reg [27:0] boot_cnt  = 28'd0;
    wire       boot_done = (boot_cnt >= BOOT_CYCLES - 1);

    // next-state logic
    always @ (*) begin
        nextstate = state;
        case (state)
            S_BOOT: if (boot_done || btn_c) nextstate = S_HOME;
            S_HOME: if (btn_c)              nextstate = S_APP0 + sel_app;
            default: if (hold_home)         nextstate = S_HOME;
        endcase
    end

    // HOME cursor: R/L step through the apps (wrapping), U/D jump between the
    // two rows of the current page when that tile holds an app.
    wire [3:0] sel_row = sel_app ^ 4'd4;

    always @ (posedge clk) begin
        if (reset) begin
            state     <= S_BOOT;
            boot_cnt  <= 28'd0;
            boot_prog <= 8'd0;
            sel_app   <= 4'd0;
        end else begin
            state <= nextstate;
            if (state == S_BOOT) begin
                if (boot_cnt < BOOT_CYCLES) boot_cnt <= boot_cnt + 28'd1;
                if (frame_tick && boot_prog < 8'd72) boot_prog <= boot_prog + 8'd1;
            end else begin
                boot_cnt  <= 28'd0;
                boot_prog <= 8'd72;
            end
            if (state == S_HOME) begin
                if (btn_r)       sel_app <= (sel_app == LAST_APP) ? 4'd0 : sel_app + 4'd1;
                else if (btn_l)  sel_app <= (sel_app == 4'd0) ? LAST_APP : sel_app - 4'd1;
                else if ((btn_u || btn_d) && sel_row <= LAST_APP) sel_app <= sel_row;
            end
        end
    end

    assign in_boot  = (state == S_BOOT);
    assign in_app   = (state >= S_APP0);
    assign cal_boot = (state == S_BOOT);
endmodule
