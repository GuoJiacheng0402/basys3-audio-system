# Basys 3 Audio System

> Hand-written 256-point Radix-2 FFT spectrum analyzer, 16-band switch filter, triggered oscilloscope, VU meter, binary calculator, two retro games, and two state-machine teaching apps (sequence detector, traffic light) on a single Basys 3 FPGA, every app with a state-diagram page (no black-box DSP IP cores).

[![FPGA](https://img.shields.io/badge/FPGA-Xilinx%20Artix--7%20XC7A35T-003D7C?style=flat-square)](https://digilent.com/reference/programmable-logic/basys-3/start)
[![HDL](https://img.shields.io/badge/HDL-Verilog--2001-EF7C00?style=flat-square)](src/)
[![Vivado](https://img.shields.io/badge/Vivado-2024.2-2b7de9?style=flat-square)](scripts/build.tcl)
[![Timing](https://img.shields.io/badge/Timing-WNS%20%2B0.126%20ns-22c55e?style=flat-square)](#resource-utilization--timing)
[![License](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-64748b?style=flat-square)](LICENSE)

Developed for **EES4725: Digital Circuits and FPGA Design** (December 2026) at the **National University of Singapore (Suzhou) Research Institute (NUSRI)** by **Guo Jiacheng** and **Ou Yang** (Instructor: **Dr. Chua Dingjuan**).

---

## Screens

All fifteen screens below are rendered pixel-by-pixel from RTL simulation and enlarged `6×` — no photographs involved; the generation flow is documented under Build & Run.

<table>
  <tr>
    <td><img src="docs/img/s0_boot.png" width="240"><br><code>BOOT</code></td>
    <td><img src="docs/img/s1_home.png" width="240"><br><code>HOME (page 1)</code></td>
    <td><img src="docs/img/s1_home_p2.png" width="240"><br><code>HOME (page 2)</code></td>
  </tr>
  <tr>
    <td><img src="docs/img/s2_vu_meter.png" width="240"><br><code>VU METER</code></td>
    <td><img src="docs/img/s3_spectrum.png" width="240"><br><code>SPECTRUM</code></td>
    <td><img src="docs/img/s4_scope.png" width="240"><br><code>SCOPE</code></td>
  </tr>
  <tr>
    <td><img src="docs/img/s5_fire_ice.png" width="240"><br><code>FIRE &amp; ICE</code></td>
    <td><img src="docs/img/s5_fire_ice_play.png" width="240"><br><code>FIRE &amp; ICE (playing)</code></td>
    <td><img src="docs/img/s6_contra.png" width="240"><br><code>CONTRA</code></td>
  </tr>
  <tr>
    <td><img src="docs/img/s6_contra_play.png" width="240"><br><code>CONTRA (playing)</code></td>
    <td><img src="docs/img/s7_bin_calc.png" width="240"><br><code>BIN CALC</code></td>
    <td><img src="docs/img/s8_settings.png" width="240"><br><code>SETTINGS</code></td>
  </tr>
  <tr>
    <td><img src="docs/img/s9_about_p1.png" width="240"><br><code>ABOUT</code></td>
    <td><img src="docs/img/s10_seq.png" width="240"><br><code>SEQ (1011 found)</code></td>
    <td><img src="docs/img/s11_tlc.png" width="240"><br><code>TLC (A turns yellow)</code></td>
  </tr>
</table>

---

## Features

- **Two-Page 4×2 OLED GUI (`96×64` RGB565)**: 10 apps across two 4×2 grid pages, page 2 holding 6 dashed empty slots for future apps, with 4-way D-pad navigation, the 4-layer cursor highlight (colored border, blinking corner brackets, bright icon, inverted label pill), and a 0.6 s hold-to-home return (`btnC`).
- **Hand-Written 256-Point Radix-2 DIT FFT**: Pure Verilog butterfly engine (Hann window, bit-reversal, 16-bit fixed-point arithmetic, 10 kHz half-band decimated input, 0–5 kHz coverage, 48 log-spaced bands, and scrolling waterfall spectrogram). Zero Xilinx IP cores.
- **Interactive 16-Band FFT Switch Filter (`MUTE` / `SOLO`)**: Inside `SPECTRUM`, the 16 slide switches map 1:1 left-to-right (`sw[15]` lowest frequency → `sw[0]` highest frequency) onto the 16-band bar view (`16 × 6 px = 96 px`). Flipping a switch suppresses that band in the spectrum, waterfall, UART stream, and post-filter peak-frequency detector on the 7-segment display.
- **Triggered Oscilloscope & VU Meter**: Rising-edge hysteresis trigger, hold/run freeze, horizontal timebase (`1x/2x/4x/8x`), waveform panning while held, vertical gain, and a 16-level 3-color volume meter with peak hold.
- **Two Pure 5-Button Games**:
  - **`FIRE & ICE`**: 3-level dual-character puzzle platformer (hazards, pressure plate & gate, gems, exit doors).
  - **`CONTRA`**: Side-scrolling run-and-gun shooter (platforms, enemies, spread-shot power-up, boss fight).
- **Two State-Machine Teaching Apps**:
  - **`SEQ`**: Classic Moore `1011` sequence detector with overlap allowed; the screen draws the five state circles and fills the current state live as bits arrive.
  - **`TLC`**: Traffic-light controller with a reloadable countdown timer and vehicle sensors `TA`/`TB`: a Moore machine and the smallest FSMD example on the board.
- **16-Switch Binary Calculator**: `sw[15:8]` = Operand `A`, `sw[7:0]` = Operand `B`, live bit blocks + HEX + DEC display on OLED, 8 operations (`+`, `-`, `*`, `&`, `|`, `^`, `<<`, `>>`), toggleable LED and 7-segment radix.
- **Full Peripheral Utilization**:
  - **16 LEDs**: Live 16-level volume bar + peak-hold dot across Home, VU, Spectrum, Scope, Settings, and About (so loudness remains visible even when viewing the spectrum or waveform).
  - **4-Digit 7-Segment Display**: Context-aware readout (live level, current/peak VU, post-filter peak Hz, `HOLD`, game level/gems/HP/score, calculator DEC/HEX, settings index, `4725`).
- **Settings & About**: 4 color themes, brightness dimmer, mic gain, built-in `440 Hz` test tone, UART TX toggle, noise-floor calibration, and a 2-page About screen featuring a custom `24×30` RGB565 NUSRI shield crest.
- **Optional WebSerial Telemetry Viewer**: Open [`web/audio_dock.html`](web/audio_dock.html) in Chrome/Edge at `115,200` baud (TX-only, 61 bytes/frame, XOR checksum) for a larger live 48-band spectrum, LED strip, and FSM status view. Includes an offline **Preview Sim** button.

---

## Learn State Machines from This Project

The whole system is a tree of state machines. The top-level `system_fsm` is a Moore machine that moves from `BOOT` to `HOME` and into one of ten apps, and every app runs its own smaller state machine underneath. Each app has a page here with screens, controls, the state diagram, and exercises.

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

| App | State | Page | FSM idea |
| :--- | :---: | :--- | :--- |
| `VU METER` | `S2` | [vu-meter](docs/apps/vu-meter.md) | Two-state vertical/horizontal layout toggle |
| `SPECTRUM` | `S3` | [spectrum](docs/apps/spectrum.md) | Three-view loop plus 16-state FFT controller |
| `SCOPE` | `S4` | [scope](docs/apps/scope.md) | Four-state trigger (`ARM`, `WAIT`, `POST`, `COPY`) |
| `FIRE & ICE` | `S5` | [fire-and-ice](docs/apps/fire-and-ice.md) | `TITLE`–`PLAY`–`WIN`/`DEAD` loop + character select |
| `CONTRA` | `S6` | [contra](docs/apps/contra.md) | `TITLE`–`PLAY`–`WIN`/`OVER`, three-beat pipeline |
| `BIN CALC` | `S7` | [bin-calc](docs/apps/bin-calc.md) | Three-state double-dabble BCD converter, time-shared |
| `SETTINGS` | `S8` | [settings](docs/apps/settings.md) | Six-state cursor ring |
| `ABOUT` | `S9` | [about](docs/apps/about.md) | Two-state page flip |
| `SEQ` | `S10` | [seq](docs/apps/seq.md) | Moore `1011` sequence detector with overlap |
| `TLC` | `S11` | [traffic-light](docs/apps/traffic-light.md) | Moore machine with timer and vehicle sensors |

How the layers, helper FSMs, and the FSMD pattern (controller plus datapath) fit together is covered in [Architecture](docs/architecture.md); [Add an App](docs/add-an-app.md) shows how to plug in your own.

---

## Hardware & Wiring

> **Power off the Basys 3 (`SW16 = OFF`) before plugging or unplugging Pmod modules.**

Hold the board with the **16 switches at the bottom** and USB/VGA ports at the top:

| Component | Basys 3 Port | Placement & Orientation | FPGA Pins |
| :--- | :--- | :--- | :--- |
| **Digilent PmodMIC3** (6-pin) | **`JA`** (top-left) | **Top row** (pins 1–6, away from desk). PCB label & gold mic capsule facing **UP**. | `SS=J1`, `MISO=J2`, `SCK=G2` |
| **Digilent PmodOLEDrgb** (12-pin) | **`JB`** (top-right) | **All 12 pins** (both rows). Glass OLED screen facing **UP**. | `cs=A14, sdin=A16, sclk=B16, d_cn=A15, resn=A17, vccen=C15, pmoden=C16` |
| **USB-UART** (optional) | Micro-USB `PROG` | Standard programming cable | `RsTx=A18` (`115,200` 8N1, TX-only) |

---

## Architecture

```text
PmodMIC3 (SPI) ─► Audio_Capture ─► audio_frontend (DC block, half-band FIR 20k→10k, env/peak, scope trigger)
                                         │
                                         ├─► fft_256_engine (256-pt Radix-2 DIT FFT + 16-band filter + waterfall)
                                         │         │
5 Buttons ─► btn_debounce ─► system_fsm (S0–S11)   ├─► uart_telemetry (115,200 baud TX) ─► web/audio_dock.html
16 Switches ─► 2-FF sync ─┬─► binary_calc          │
                          ├─► fire_ice_game        ▼
                          ├─► app_seq, app_tlc (plug-in FSM apps)
                          ├─► contra_game ──► oled_compositor (6-stage 100 MHz pipeline) ─► Oled_Display (6.25 MHz)
                          └─► 16-LED bar & seg7_mux (4-digit 7-segment display)
```

All custom pixel processing and DSP arithmetic run in the single `100 MHz` `sys_clk_pin` domain; `oled_compositor` uses a 6-cycle registered pipeline (`60 ns`, well within the `160 ns` `6.25 MHz` pixel latch window of `Oled_Display`), eliminating all combinational division.

---

## FSM & Controls (`S0`–`S11`)

| State | Mode | Buttons | 16 LEDs | 7-Segment |
| :---: | :--- | :--- | :--- | :--- |
| `S0` | `BOOT` | `C`: skip (auto 1.5 s) | Boot sweep | `4725` |
| `S1` | `HOME` | `U/D/L/R`: move cursor, `C`: open app | Live volume bar + peak | `L 08` |
| `S2` | [`VU METER`](docs/apps/vu-meter.md) | `C`: vertical/horizontal, `R`: calibrate mic | Live volume bar + peak | `08.12` (vol / peak) |
| `S3` | [`SPECTRUM`](docs/apps/spectrum.md) | `C`: `16-BAND` / `48-BAND` / `WATERFALL`, `D`: `MUTE`/`SOLO`, `R`: calibrate | Live volume bar + peak | Peak Hz (post-filter) |
| `S4` | [`SCOPE`](docs/apps/scope.md) | `C`: hold/run, `L/R`: timebase (or pan when held), `U/D`: gain | Live volume bar + peak | Peak Hz / `HOLD` |
| `S5` | [`FIRE & ICE`](docs/apps/fire-and-ice.md) | `L/R`: move, `U`: jump, `D`: switch char, `C`: start/restart | Active char + gems + gate | `L1.02` (lvl / gems) |
| `S6` | [`CONTRA`](docs/apps/contra.md) | `L/R`: run, `U`: jump, `D`: crouch, `C`: shoot/start | HP + score (or Boss HP) | `3.025` (HP / score) |
| `S7` | [`BIN CALC`](docs/apps/bin-calc.md) | `L/R`: op, `U`: LED result/input, `D`: 7-seg DEC/HEX | 16-bit result / raw `sw` | Result (DEC / HEX) |
| `S8` | [`SETTINGS`](docs/apps/settings.md) | `U/D`: select row, `L/R/C`: edit / run calibrate | Live volume bar + peak | `SEt1`–`SEt6` |
| `S9` | [`ABOUT`](docs/apps/about.md) | `U/D/L/R`: flip Page 1 / Page 2 | Live volume bar + peak | `4725` |
| `S10` | [`SEQ`](docs/apps/seq.md) | `L`: input `0`, `R`: input `1`, `U`: clear | `LED7`–`LED0` last 8 inputs, `LED15` = `Z` | `S` + state + found count |
| `S11` | [`TLC`](docs/apps/traffic-light.md) | `L`: toggle `TA`, `R`: toggle `TB`, `U`: fast mode | `LED15`–`LED13` A R/Y/G, `LED2`–`LED0` B R/Y/G, `LED8`/`LED7` = `TA`/`TB` | `S` + state + `TA` + `TB` |

- **Return Home**: Hold `btnC` for `0.6 s` in any app.
- **System Reset**: Hold `btnC` for `3 s` to reboot: the OLED re-initializes, the FSM replays the `BOOT` animation, all `SETTINGS` options restore defaults, both games return to their title screens, and the calculator's operation and display radix reset. The same reset runs at power-on.
- **Switches**:
  - In **`SPECTRUM`**: `sw[15]` (low) → `sw[0]` (high) control the 16 filter bands (all down = full pass-through in default `MUTE` mode; `sw[12]` targets `~391–508 Hz` around the `440 Hz` test tone).
  - In **`BIN CALC`**: `sw[15:8]` = `A`, `sw[7:0]` = `B`.
  - Elsewhere: `sw[0]` = VU border, `sw[1]` = `440 Hz` test tone, `sw[15]` = UART TX. (Test tone and UART can also be enabled persistently in `SETTINGS`.)

---

## Resource Utilization & Timing

Synthesized and implemented in **Vivado 2024.2** targeting **`xc7a35tcpg236-1`** (`100 MHz`, `10.0 ns` period):

| Metric | Used | Available | Utilization |
| :--- | ---: | ---: | ---: |
| Slice LUTs | 7,178 | 20,800 | **34.51%** |
| Slice Registers (FFs) | 2,405 | 41,600 | **5.78%** |
| Block RAM Tiles | 4 | 50 | **8.00%** |
| DSP48E1 Slices | 5 | 90 | **5.56%** |

- **Timing**: All user-specified timing constraints met — `WNS = +0.126 ns`, `TNS = 0.000 ns`, `WHS = +0.077 ns`, `THS = 0.000 ns`, `WPWS = +3.750 ns` (`0 / 9,037` failing endpoints).
- **Implementation & Bitstream**: `0 Errors`, `0 Critical Warnings`, `0 Warnings`.
- **Behavioral Simulation (`sim/tb_dsp_check.v`)**: Passed (`FSM_CHECK_OK`, `SEQ_CHECK_OK`, `TLC_CHECK_OK`, `440 Hz` → bin `11` / `0430`, `1000 Hz` → bin `26` / `1016`, `MUTE_ALL` → `0000`).
- **Screen Simulation (`sim/tb_screens.v`)**: Passed (`ALL CHECKS PASSED`) — every app screen rendered from the SSD1331 SPI stream to PNG, each opened by simulated button presses, plus the long-press restart check.

---

## User Guide

First time with the board? Read [`docs/user-guide.md`](docs/user-guide.md) first: wiring, power-up, HOME navigation, the 0.6 s hold-to-HOME and 3 s restart, why the PROG button is not a reset key, and troubleshooting.

---

## Build & Run

```bash
# Run simulation, synthesis, implementation, and bitstream generation
vivado -mode batch -nojournal -nolog -source scripts/build.tcl
```

The bitstream is written to `build/Top_Student.bit`. The script checks the self-test simulation for `PROJECT_SIM_PASS` and exits with an error on any failure or unmet timing, and runs `phys_opt_design` (`AggressiveExplore`) after placement and routing because `100 MHz` game-logic slack is tight. Vivado runs on Windows and Linux only.

The screen simulation feeds the PmodMIC3 model a `440 Hz` sine, reconstructs SSD1331 frames from SPI, opens each app by button press, saves PNGs to `docs/img/`, and checks the long-press restart. It needs Icarus Verilog ≥ 11 and Python 3 + Pillow, taking about 30 minutes.

```bash
scripts/sim_screens.sh   # Render all screens to docs/img/ and check the long-press restart
```

To replace the boot/about crest with your own PNG image (`24×30` RGB565 padded to 1024 entries):

```bash
python3 scripts/img_to_rgb565_mem.py path/to/logo.png mem/nusri_logo.mem
```

<p align="left">
  <img src="docs/nusri_logo_preview.png" alt="24x30 RGB565 crest preview" width="120" />
</p>

---

## Repository Structure

```text
├── src/                # Original Verilog-2001 RTL (Top_Student, FFT, DSP, GUI, games, UART, teaching apps, plug-in template)
│   └── drivers/        # Unmodified starter drivers (Audio_Capture.v, Oled_Display.v)
├── mem/                # Precomputed hex ROM tables (twiddles, Hann window, font, icons, logo)
├── constraints/        # Basys 3 pinout, 100 MHz clock & three derived clocks (basys3_audio.xdc)
├── sim/                # Self-checking testbench (tb_dsp_check.v) & screen simulation (tb_screens.v)
├── web/                # Optional TX-only WebSerial telemetry viewer (audio_dock.html)
├── scripts/            # Vivado build, screen-sim & render scripts, RGB565 icon converter
└── docs/               # Rendered app screens, architecture notes, per-app FSM study pages
```

---

## Authors

Built by **[Guo Jiacheng](https://github.com/GuoJiacheng0402)** and **Ou Yang** for **EES4725: Digital Circuits and FPGA Design** (December 2026) at **NUSRI**, taught by **Dr. Chua Dingjuan**. The sister repo [basys3-sound-display-lab](https://github.com/GuoJiacheng0402/basys3-sound-display-lab) covers the course-manual 3.2–3.3 starter labs with closed-loop simulation and teaching notes — read it first. If you are currently taking this course, use this repository as reference and study material; submitted work must be your own, per course rules.

---

## AI Disclosure

During development, Anthropic's Claude Opus 5.5 model assisted with coding (RTL, testbenches, and simulation scripts), code review, and state-diagram drawing. The documentation text was drafted by Moonshot AI's Kimi model from outlines provided by the authors. System design, on-board testing, and all final decisions were made by the two authors, who take full responsibility for everything in this repository.

---

## Attribution & License

- Original RTL, simulation, scripts, web viewer, documentation, and images are licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
- If you copy or adapt this work, you must give credit (author, title, repository link, license name) and note what you changed; you may not use it commercially; adaptations must be released under the same license. See `LICENSE` for the exact attribution fields.
- `src/drivers/Oled_Display.v` is adapted from [jhol/otl-icoboard-pmodoledrgb-demo](https://github.com/jhol/otl-icoboard-pmodoledrgb-demo) and remains under its original BSD-3-Clause license (`Copyright (c) 2017 Joel Holdsworth`).
- `src/drivers/Audio_Capture.v` is the unmodified starter SPI capture module provided for EES4725/EE2026.
- `mem/nusri_logo.mem` contains a downsampled `24×30` rendering of the NUS/NUSRI shield emblem included strictly for academic coursework attribution; all rights to the university emblem belong to the National University of Singapore.
