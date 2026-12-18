# Add an App

`HOME` page 2 still has six empty slots, and the `4`-bit state register has room for `14` apps (`S2`–`S15`). A new app is a plug-in module with a fixed interface. You write one Verilog file, register it in a few places, and the compositor, the top FSM, and the buttons handle the rest.

## The plug-in interface

```verilog
module app_myapp (
    input             clk,
    input             rst,        // whole-system reset (power-on, or btnC held 3 s)
    input             active,     // 1 while the system FSM is in this app's state
    input             tick_30hz,  // one-clock pulse, 30 times a second
    input             btn_u_p,    // one-clock pulse per press
    input             btn_d_p,
    input             btn_l_p,
    input             btn_r_p,
    input             btn_c_p,    // short press only: holding btnC returns to HOME
    input      [15:0] sw,
    input      [6:0]  px,         // pixel being drawn, x = 0..95
    input      [5:0]  py,         // y = 0..63; the app owns rows 10..63
    output reg [15:0] rgb,        // RGB565 colour of (px, py), exactly 3 clocks later
    output     [15:0] led,
    output     [23:0] seg         // {dp mask[3:0], d3, d2, d1, d0}, 5-bit digit codes
);
```

Every app uses the same ports. The conventions:

| Port | Direction | Convention |
| :--- | :--- | :--- |
| `clk` | input | the `100 MHz` system clock; all of your logic runs here |
| `rst` | input | whole-system reset (power-on, or `btnC` held `3 s`); send your FSM to its initial state |
| `active` | input | high while the system FSM sits in your app's state; advance your state only while high |
| `tick_30hz` | input | one-clock pulse, `30` times a second; use it for game logic and timers |
| `btn_u_p` … `btn_c_p` | input | one-clock pulses; `btn_u_p`/`btn_d_p`/`btn_l_p`/`btn_r_p` fire on press, `btn_c_p` fires on release of a short `btnC` press that started inside the app (`bc_tap` in `Top_Student.v`), so a hold that returns to `HOME` never reaches the app |
| `sw[15:0]` | input | the `16` slide switches |
| `px[6:0]`, `py[5:0]` | input | the pixel being drawn; `x = 0..95`, `y = 0..63`; your app owns rows `10`–`63` |
| `rgb[15:0]` | output | RGB565 color of `(px, py)`, exactly `3` clocks later |
| `led[15:0]` | output | the `16` LEDs |
| `seg[23:0]` | output | `{dp mask[3:0], d3, d2, d1, d0}`, one `5`-bit code per digit |

The `3`-clock rule for `rgb` is the one that bites. The compositor hands you a pixel and samples your answer three clocks later; a color path that is shorter or longer shifts your picture sideways. Register your pixel logic to land on exactly three.

The `seg` digit codes:

| Code | Shows |
| :--- | :--- |
| `0`–`15` | the hex digit |
| `16` | `-` |
| `17` | `L` |
| `18` | `P` |
| `19` | `S` |
| `20` | `U` |
| `21` | `H` |
| `22` | `t` |
| `23` | `r` |
| `24` | `o` |
| `31` | blank |

The `4`-bit mask turns on each digit's decimal point.

## The smallest useful FSM

```verilog
// the smallest useful pattern: state register + next-state logic + Moore outputs
localparam [1:0] S0 = 2'd0, S1 = 2'd1;
reg [1:0] state = S0;
reg [1:0] next;

always @ (*) begin
    next = state;
    case (state)
        S0: if (btn_r_p) next = S1;
        S1: if (btn_l_p) next = S0;
    endcase
end

always @ (posedge clk) begin
    if (rst)         state <= S0;
    else if (active) state <= next;
end

assign led = {15'd0, state == S1};
```

The pattern has three parts. A state register holds the current state. Combinational next-state logic computes `next` from the state and the inputs. Outputs come from the state alone, which keeps the machine Moore. The line `else if (active) state <= next;` is what makes the app freeze when you leave it: with `active` low the state stops changing, and the app resumes where it stopped when you come back. `rst` still applies, so a whole-system reset sends every app back to its initial state.

## Seven steps

1. Copy `src/app_seq.v` to a new file and rename the module. Write your own state machine and draw your own screen, using rows `10`–`63` only. The shared font `src/font5x7.v` covers `5×7` glyphs for ASCII space through `_`: uppercase letters, digits, and the common symbols.
2. Instantiate your module in the "plug-in apps" section of `src/Top_Student.v`. Wire `active` to `sys_state == 4'd12`, the next free state number.
3. In the same section, add one line to the `case (sys_state)` multiplexer so your `rgb`, `led`, and `seg` reach the compositor.

```verilog
// src/Top_Student.v, "plug-in apps" section
wire [15:0] my_rgb, my_led;
wire [23:0] my_seg;

app_myapp u_my (
    .clk(clk), .rst(sys_rst), .active(sys_state == 4'd12), .tick_30hz(tick_30hz),
    .btn_u_p(bu_r), .btn_d_p(bd_r), .btn_l_p(bl_r), .btn_r_p(br_r), .btn_c_p(bc_r),
    .sw(sw), .px(g_px), .py(g_py), .rgb(my_rgb), .led(my_led), .seg(my_seg)
);

// one more row in the plug-in mux
            4'd12:   begin plug_rgb = my_rgb; plug_led = my_led; plug_seg = my_seg; end
```

4. Change `NUM_APPS` in `src/Top_Student.v` from `10` to `11`. The system FSM and the compositor both take this parameter.

```verilog
// src/Top_Student.v
localparam integer NUM_APPS = 11;   // was 10
```

5. Add three small tables in `src/oled_compositor.v`: the three-letter tile label for the `HOME` grid (the `ci_hl_r` case), the header name of up to ten characters (the `ci_d2_r` case), and the app color (the `app_col` function).

```verilog
// src/oled_compositor.v: 3-letter tile label (HOME grid)
4'd10:   case (ci_hl_r) 0:ch_ask_w="M";1:ch_ask_w="Y";2:ch_ask_w="A"; default:ch_en_w=0; endcase
// header name (up to 10 characters)
4'd10:   case (ci_d2_r) 0:ch_ask_w="M";1:ch_ask_w="Y";3:ch_ask_w="A";4:ch_ask_w="P";5:ch_ask_w="P"; default:ch_en_w=0; endcase
// app colour (function app_col)
4'd10:   app_col = 16'h07FF;
```

6. Draw the `16×10` icon in `mem/icons_8x16.mem`, rows `(k×16+1)` to `(k×16+10)`. Each row is four hex digits, most significant bit on the left. `k` is the tile number; a new app takes `k = 10`, where the plus icons sit today.
7. Add a self-check for your state machine in `sim/tb_dsp_check.v`, then run `scripts/build.tcl`.

Capacity check: the `4`-bit state register tops out at `14` apps, while the two `HOME` pages offer `16` tiles, so the register fills first.

## Before you call it done

Three checks, in order:

- **Self-check simulation.** `sim/tb_dsp_check.v` prints `FSM_CHECK_OK` (page-turn and empty-slot checks on both `HOME` pages), `SEQ_CHECK_OK` (overlapping `1011` detection and clear), `TLC_CHECK_OK` (green held while cars wait, full `S0`→`S1`→`S2`→`S3`→`S0` cycle), the FFT single-tone and all-muted checks, and finally `PROJECT_SIM_PASS`. `scripts/build.tcl` runs this testbench first and stops on any failure.
- **Screen simulation.** `scripts/sim_screens.sh` renders every screen to PNG under `docs/img/`. It runs in three parallel segments and takes about `30` minutes.
- **Vivado timing.** The build script checks the implemented design against the timing constraints and exits with an error when they are not met.

## Start from the template

The template is `src/app_seq.v` itself. Read the walkthrough in [SEQ](apps/seq.md) first, then copy the file and make it yours.

---

[README](../README.md) · [Architecture](architecture.md)
