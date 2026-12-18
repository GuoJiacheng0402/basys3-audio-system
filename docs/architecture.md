# System Architecture: A Tree of State Machines

Read this system as a tree of state machines. A top-level machine decides which app owns the screen. Inside each app, a smaller machine runs that app's own logic. A few more machines never look at the screen at all and run all the time. This is the same controller-plus-datapath organization a processor uses: one part decides what happens next, the other part does the work.

```mermaid
flowchart TB
    RST["reset_ctrl<br/>power-on pulse, 3 s reboot"] --> SYS
    DEB["btn_debounce x5<br/>15 ms, press pulses"] --> SYS
    HOLD["hold_timer_fsm<br/>IDLE / COUNT / WAIT"] -- hold_home --> SYS
    SYS["system_fsm<br/>S0 BOOT, S1 HOME, S2..S11"]
    SYS -- "sys_state == 2..4" --> AUD["VU / SPECTRUM / SCOPE<br/>view modes"]
    SYS -- "sys_state == 5" --> DUO["fire_ice_game<br/>TITLE / PLAY / WIN / DEAD"]
    SYS -- "sys_state == 6" --> RUN["contra_game<br/>TITLE / PLAY / WIN / OVER"]
    SYS -- "sys_state == 7" --> CAL["binary_calc<br/>BCD converter FSM"]
    SYS -- "sys_state == 10" --> SEQ["app_seq<br/>S0..S4 detector"]
    SYS -- "sys_state == 11" --> TLC["app_tlc<br/>S0..S3 lights"]
    subgraph ALWAYS["always running, whatever the state"]
        FFT["fft_256_engine<br/>16-state controller"]
        TRIG["scope trigger<br/>ARM / WAIT / POST / COPY"]
        UART["uart_telemetry<br/>IDLE / START / DATA / STOP"]
        OLED["Oled_Display<br/>32-state SSD1331 driver"]
    end
    SYS -. "selects what is drawn" .-> OLED
```

## The top-level `system_fsm`

```mermaid
flowchart LR
    START(( )) -->|"power on, or btnC held 3 s"| S0
    S0(["S0 BOOT"]) -->|"boot timer 1.5 s, or btnC"| S1(["S1 HOME"])
    S1 -->|"btnL / btnR / btnU / btnD: move sel_app"| S1
    S1 -->|"btnC: go to S(2 + sel_app)"| APPS
    APPS -->|"btnC held 0.6 s (hold_home)"| S1
    subgraph APPS["Apps"]
        direction TB
        S2(["S2 VU"]) ~~~ S3(["S3 SPECTRUM"]) ~~~ S4(["S4 SCOPE"]) ~~~ S5(["S5 FIRE and ICE"]) ~~~ S6(["S6 CONTRA"])
        S7(["S7 BIN CALC"]) ~~~ S8(["S8 SETTINGS"]) ~~~ S9(["S9 ABOUT"]) ~~~ S10(["S10 SEQ"]) ~~~ S11(["S11 TLC"])
    end
```

The top machine is a Moore machine with `12` states. Its transition list is short on purpose.

| State | Name | Leaves when |
| :--- | :--- | :--- |
| `S0` | `BOOT` | boot timer reaches `1.5 s`, or `btnC` skips |
| `S1` | `HOME` | `btnC` opens the app under the cursor |
| `S2`–`S11` | Apps: cell `k` is `S(k+2)` | `btnC` held `0.6 s` (`hold_home`) |

Any state also returns to `S0` when `btnC` is held for `3 s`; that path belongs to the reset machine described below.

Because it is a Moore machine, every output is a function of the state alone. `in_boot` marks the boot screen, `in_app` marks any app state, and `cal_boot` tells the audio front end to calibrate the microphone noise floor while the boot screen is up. The most important output is `sys_state` itself, the number every other block uses to decide what to do.

`HOME` is a `4×2` grid of tiles, eight cells per page across two pages. Page 1 holds `S2`–`S9`; page 2 holds `S10`, `S11`, and six empty slots drawn as dashed boxes with a gray plus sign, reserved for apps added later. The left or right half of screen row `9` lights up to show which page you are on. The cursor rules: `btnR` moves to the next cell, `btnL` to the previous one, wrapping around at both ends and turning the page automatically; `btnU` and `btnD` jump between the two rows of the same page and stay put when the target cell is empty; `btnC` opens the app. Notice that moving the cursor is a self-loop on `S1`: the machine stays in `HOME` while the register `sel_app` changes. That register is the top level's small datapath. The mapping is fixed: `HOME` cell `k` (k = 0..9) corresponds to system state `S(k+2)`, and the `4`-bit state register has room for `14` apps (`S2`–`S15`).

Apps never jump to each other directly; every trip goes through `HOME`. That choice keeps each app simple: it watches exactly one enable signal, `active = (sys_state == n)` for its own state number `n`. While `active` is low, the sub-machine holds its state registers and stops advancing, so leaving an app freezes it and coming back resumes where you left off. A game pauses instead of resetting. Only a whole-system reset returns every sub-machine to its initial state.

## Three helper machines around the buttons

Five buttons feed the system, and three small machines make them usable.

**Debounce.** Each button gets a `btn_debounce` instance: a two-state machine (`RELEASED`, `PRESSED`) plus a `15 ms` timer.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> RELEASED
    RELEASED --> PRESSED: input high for 15 ms / pulse rise_p
    PRESSED --> RELEASED: input low for 15 ms / pulse fall_p
```

It produces two outputs. A one-clock press pulse drives the menus and the apps. A clean level drives game movement and a single hold timer, `hold_timer_fsm`; `reset_ctrl` instead watches the raw, undebounced `btnC`, passed through two synchronizing flip-flops.

**Hold to go home.** `hold_timer_fsm` watches `btnC` whenever you are inside an app.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> IDLE
    IDLE --> COUNT: in an app and btnC down
    COUNT --> IDLE: btnC released early
    COUNT --> WAIT: progress reached 96 steps (0.6 s) / pulse hold_done
    WAIT --> IDLE: btnC released
```

In `COUNT` it ticks through `96` steps of `6.25 ms`, which is `0.6 s`, while a progress bar grows on screen row `9` (rows `0`–`1` in FIRE & ICE and CONTRA). When the count completes, the machine emits a single-clock `hold_done` on the `COUNT`→`WAIT` edge. That output is Mealy: it depends on the state (`COUNT`) and on an input (the timer reached `96`), so it fires for exactly one clock. `WAIT` then idles until you release the button; without it, one long press would trigger a second time.

**Reset.** `reset_ctrl` issues a `1 µs` reset pulse at power-on. While `btnC` is held it counts to `3 s`, issues the same pulse, sets a `fired` flag, and waits for the button to come back up.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> PULSE: power on
    PULSE --> IDLE: 1 us elapsed
    IDLE --> COUNTING: btnC down
    COUNTING --> IDLE: btnC released before 3 s
    COUNTING --> PULSE: btnC held 3 s (sets fired)
    note right of PULSE: rst = 1 resets the system FSM, the OLED driver, the games, the calculator and the settings
```

So two machines watch the same `btnC` in parallel: `0.6 s` takes you to `HOME`, `3 s` reboots the board.

## FSMD: controller plus datapath

```mermaid
flowchart LR
    subgraph CU["Control unit (FSM)"]
        ST["state register<br/>F_IDLE .. F_DONE"]
        NS["next-state logic"]
        ST --> NS --> ST
    end
    subgraph DP["Datapath"]
        CNT["counters<br/>n_cnt, bf_cnt, stg, m_idx, b_idx"]
        MEM["RAMs<br/>re_mem, im_mem, band_mem"]
        ALU["multipliers and adders<br/>butterfly, magnitude, log2"]
    end
    ST -- "control signals:<br/>addresses, write enables" --> DP
    DP -- "status signals:<br/>n_cnt == 255, stg == 7, b_idx == 47" --> NS
```

Most real machines in this project are FSMDs. The state register and next-state logic form the control unit; counters, RAMs, multipliers, and adders form the datapath. Two bundles of wires connect them. Control signals flow from the machine into the datapath: addresses, write enables, operand selects. Status signals flow back: `n_cnt == 255`, `stg == 7`, `b_idx == 47`. The machine only decides what this clock does; the datapath does the arithmetic and reports when a loop is done.

The FFT engine is the fullest example. Its datapath holds counters (`n_cnt`, `bf_cnt`, `stg`, `m_idx`, `b_idx`), RAMs (`re_mem`, `im_mem`, `band_mem`), and the butterfly, magnitude, and log2 arithmetic; [SPECTRUM](apps/spectrum.md) walks through it. The smallest example is [TLC](apps/traffic-light.md): one state register plus one timer at the core, with small support registers such as the `TA` and `TB` toggles around it.

## Machines that never sleep

Four machines keep running whatever the screen shows:

- the FFT controller (`16` states),
- the scope trigger (`ARM`, `WAIT`, `POST`, `COPY`),
- the UART transmitter (`IDLE`, `START`, `DATA`, `STOP`; `115 200` baud, `30` frames per second, `61` bytes per frame),
- the course-provided OLED driver `Oled_Display` (`32` states).

```mermaid
stateDiagram-v2
    direction LR
    state "Power-up and init<br/>27 states: delays, reset, SSD1331 commands" as INIT
    state "Frame loop" as LOOP {
        PrepareNextFrame --> SetColAddress
        SetColAddress --> SetRowAddress
        SetRowAddress --> WaitNextFrame
        WaitNextFrame --> SendPixel: frame_begin (60 Hz)
        SendPixel --> PrepareNextFrame: pixel_index == 6143
    }
    [*] --> INIT: reset
    INIT --> LOOP: DisplayOn, 100 ms
```

`Oled_Display` rewards a closer look at its state encoding. The `32` states use a `5`-bit Gray code along the initialization chain, so adjacent states there differ by exactly one bit and each transition toggles a single flip-flop; inside the frame loop, `SendPixel`→`PrepareNextFrame` toggles two. The initialization runs `27` states (`PowerUp`…`DisplayOn`): `PowerUp`, `Reset`, `ReleaseReset`, and `VccEn` only wait or drive pins, and each of the others sends one SSD1331 command. Then the machine enters its frame loop: prepare, set column address, set row address, wait for the `60 Hz` frame start, send `6144` pixels, repeat.

Two other blocks look like state machines and fail the test. The 7-segment display scan is a modulo-4 counter that dwells about `655 µs` per digit, and the course-provided microphone driver `Audio_Capture` is a counter-timed SPI sequence with no state register at all. The test itself is simple: does the block branch on an input, or does every transition just say "count reached N"? With no input-dependent branch, you are looking at a counter rather than a decision machine.

## How a frame reaches the screen

The `oled_compositor` is a multi-stage pipeline in the `100 MHz` domain. It selects what to draw by `sys_state`, hands each plug-in app the current pixel coordinates `(px, py)`, and expects the RGB565 color of that pixel back exactly `3` clocks later. The app owns rows `10`–`63`. The compositor draws the top title bar itself: the app name strip in the app's own color, a 4-cell mini volume meter, a UART indicator dot, and the state number `S<n>` (three digits for `S10` and `S11`).

## The app directory

| App | State | Page | Main FSM idea |
| :--- | :--- | :--- | :--- |
| VU METER | `S2` | [`apps/vu-meter.md`](apps/vu-meter.md) | two-state layout toggle |
| SPECTRUM | `S3` | [`apps/spectrum.md`](apps/spectrum.md) | three-state view cycle; `16`-state FFT controller |
| SCOPE | `S4` | [`apps/scope.md`](apps/scope.md) | four-state trigger: `ARM`→`WAIT`→`POST`→`COPY` |
| FIRE & ICE | `S5` | [`apps/fire-and-ice.md`](apps/fire-and-ice.md) | `TITLE`/`PLAY`/`WIN`/`DEAD`, plus a character select |
| CONTRA | `S6` | [`apps/contra.md`](apps/contra.md) | `TITLE`/`PLAY`/`WIN`/`OVER` on a three-beat frame |
| BIN CALC | `S7` | [`apps/bin-calc.md`](apps/bin-calc.md) | three-state BCD converter, time-shared |
| SETTINGS | `S8` | [`apps/settings.md`](apps/settings.md) | six-state cursor ring |
| ABOUT | `S9` | [`apps/about.md`](apps/about.md) | two-state page flip |
| SEQ | `S10` | [`apps/seq.md`](apps/seq.md) | five-state Moore sequence detector |
| TLC | `S11` | [`apps/traffic-light.md`](apps/traffic-light.md) | four-state Moore machine with a timer |

To add your own app to the tree, follow [Add an app](add-an-app.md).

---

[README](../README.md) · [Add an app](add-an-app.md)
