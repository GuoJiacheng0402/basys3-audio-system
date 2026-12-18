# User Guide

This guide takes a first-time user through one full session with the board, in operating order: what to plug in, how to program it, what happens at boot, how to move around, and how the reset options differ. Each app also has its own page with screenshots and exercises; the links are collected in the quick reference table below.

## What You Need

- Basys 3 board
- Digilent PmodMIC3 microphone
- Digilent Pmod OLEDrgb display
- Micro-USB cable
- Optional: a computer running Chrome or Edge, for the serial telemetry viewer `web/audio_dock.html`

Programming the board uses Vivado Hardware Manager. If the bit file is missing and must be rebuilt from source, the steps are in the README under [Build & Run](../README.md#build--run).

## Wiring

The modules are not hot-pluggable. Turn the board off before plugging or unplugging anything.

1. Set the power switch SW16 to OFF.
2. Plug the PmodMIC3 into the top row of header JA. It uses 6 pins.
3. Plug the Pmod OLEDrgb into header JB. It uses all 12 pins, both rows, with the glass screen facing up.

The complete connector and pin table is in the README under [Hardware & Wiring](../README.md#hardware--wiring).

## Power Up and Program

1. Connect the Micro-USB cable between the computer and the PROG port.
2. Set SW16 to ON.
3. Open Vivado Hardware Manager, connect to the board, and program `build/Top_Student.bit`.

Programming goes over JTAG and is volatile: the design disappears as soon as the board loses power. Reprogram `build/Top_Student.bit` after every power cycle, unless the bit file has been written into the onboard Flash.

## Boot

The board opens with the BOOT screen, which runs for about 1.5 s. It shows the crest, the title, the authors, and a progress bar. While the bar fills, the microphone measures the ambient noise floor and stores it as the zero reference for the volume meter and the spectrum, so keep the room quiet during boot. Pressing `btnC` skips the animation; the calibration then runs for a shorter time.

## Buttons, Switches, and Displays

The board exposes five push buttons, sixteen slide switches, sixteen LEDs, a 4-digit 7-segment display, and the OLED screen. All five buttons pass through a debouncer; a press must last about 15 ms to register.

| Control | General meaning |
| :--- | :--- |
| `btnU` / `btnD` | up / down: rows on HOME, menu rows in SETTINGS, gain in SCOPE, jump / crouch in games |
| `btnL` / `btnR` | left / right or previous / next: cursor on HOME, movement in games, options and timebases |
| `btnC` | confirm and open; short press is the app's main action; hold 0.6 s returns to HOME; hold 3 s reboots |
| `sw15..sw0` | sixteen slide switches; global roles below, dedicated roles in SPECTRUM and BIN CALC |
| LED15–LED0 | live volume bar with a peak dot in most states; health, gems, and gates in the games |
| 7-segment display | four digits of per-state readout: level, peak Hz, score, settings row, and more |

Outside the games and the BOOT screen, the OLED keeps a header bar on its top rows. It shows the app name in the app's own color, a 4-block mini volume meter, a UART activity dot, and the current state number `S<n>`, with `S10` and `S11` printed as three characters.

## Navigating HOME

HOME is a 4×2 grid of app tiles spread over two pages. Page 1 holds S2 through S9. Page 2 holds S10 and S11; its remaining six slots are empty placeholders, drawn as a dashed frame with a grey plus sign, reserved for apps added later.

- `btnR` moves the cursor to the next tile and `btnL` to the previous one. The cursor wraps around at the ends, and the page turn happens automatically.
- `btnU` and `btnD` jump between the two rows of the current page. When the target slot is empty, the cursor does not move.
- `btnC` opens the app under the cursor.

Screen row `9` (counting from `0`) is the page indicator: its left half lights up on page 1 and its right half on page 2.

## Returning to HOME and Resetting

This design has no dedicated reset switch; `btnC` is the reset key, and the press duration selects what happens. The red PROG button at the top right of the board does something different again: it clears the FPGA configuration itself. Three kinds of reset, side by side:

| Action | What happens | What is kept |
| :--- | :--- | :--- |
| Hold `btnC` for 0.6 s | an orange progress bar fills row 9 (rows 0–1 in FIRE & ICE and CONTRA), then the screen returns to HOME | the app keeps its state; games are paused, not reset |
| Hold `btnC` for 3 s | full soft reset: the OLED re-initializes, the BOOT screen replays, SETTINGS return to defaults, both games go back to their title screens, and the calculator resets | nothing; the same reset runs automatically at power-on |
| Press the red PROG button, or cycle SW16 off and on | clears the FPGA configuration; a design loaded over JTAG is gone | only a design stored in the onboard Flash comes back |

In the menu-style apps (VU METER, SPECTRUM, SCOPE, SETTINGS, SEQ, TLC) a short `btnC` press acts when you release it, so holding `btnC` to leave never changes a setting on the way out. In the games, `btnC` acts on press, so a hold fires one shot in CONTRA before returning to HOME.

Release `btnC` once the row 9 bar fills to stay on HOME; keep holding to 3 s and the board reboots. Do not use PROG as a reset button: after it, the bitstream must be programmed again over JTAG, or reloaded from the onboard Flash if it was saved there.

## App Quick Reference

Ten apps live on HOME. Every row below links to that app's page, which describes its screen, its state machine, and a few exercises.

| App | State | Buttons | Switches |
| :--- | :---: | :--- | :--- |
| [VU METER](apps/vu-meter.md) | `S2` | `btnC` switches layout, `btnR` recalibrates | `sw0` draws the border |
| [SPECTRUM](apps/spectrum.md) | `S3` | `btnC` cycles views, `btnD` toggles MUTE/SOLO, `btnR` recalibrates | `sw15..sw0` control the 16 bands |
| [SCOPE](apps/scope.md) | `S4` | `btnC` hold/run, `btnL`/`btnR` timebase or pan, `btnU`/`btnD` gain | global only |
| [FIRE & ICE](apps/fire-and-ice.md) | `S5` | `btnC` start/restart, `btnL`/`btnR` move, `btnU` jump, `btnD` switch character | global only |
| [CONTRA](apps/contra.md) | `S6` | `btnC` shoot/start, `btnL`/`btnR` run, `btnU` jump, `btnD` crouch | global only |
| [BIN CALC](apps/bin-calc.md) | `S7` | `btnL`/`btnR` pick the operation, `btnU` LED mode, `btnD` DEC/HEX | `sw15–8` = A, `sw7–0` = B |
| [SETTINGS](apps/settings.md) | `S8` | `btnU`/`btnD` pick a row, `btnC`/`btnR` change it, `btnL` changes it back | global only |
| [ABOUT](apps/about.md) | `S9` | any of `btnU`/`btnD`/`btnL`/`btnR` flips the page | global only |
| [SEQ](apps/seq.md) | `S10` | `btnL` enters 0, `btnR` enters 1, `btnU` resets | global only |
| [TLC](apps/traffic-light.md) | `S11` | `btnL` toggles TA, `btnR` toggles TB, `btnU` fast mode | global only |

## Global Switches

Outside SPECTRUM and BIN CALC, three switches keep the same meaning in every state: `sw0` draws the VU border, `sw1` replaces the microphone with the built-in 440 Hz test tone, and `sw15` enables the UART telemetry stream. The test tone and the UART stream can also be turned on persistently in SETTINGS.

## UART Telemetry

With `sw15` up (or UART TX enabled in SETTINGS), the board streams telemetry over the USB serial connection: 115,200 baud, transmit only, 30 frames per second, 61 bytes per frame. Open [`web/audio_dock.html`](../web/audio_dock.html) in Chrome or Edge and connect to the Basys 3 serial port. The viewer shows a larger live spectrum, the LED strip, and the FSM status.

## Troubleshooting

**The screen stays black.**
Check that the OLED sits in JB with all 12 pins connected and the screen facing up, and reprogram the bitstream. If the design is clearly running (the LEDs move with sound) but the screen is dark, hold `btnC` for 3 s: the reboot re-initializes the OLED.

**The level bars do not fall to zero in a quiet room.**
Redo the noise-floor calibration. Either hold `btnC` for 3 s in a quiet environment so the boot calibration runs again, press `btnR` inside VU METER or SPECTRUM, or run CAL MIC from SETTINGS.

**Nothing reacts to sound.**
Check that the PmodMIC3 sits on the top row of JA. Then check `sw1`: when it is up, the 440 Hz test tone replaces the microphone input, so the board only hears the tone.

**Button presses do nothing.**
A press must last about 15 ms to pass the debouncer. In the games, a short `btnC` press shoots or starts, while holding `btnC` returns to HOME.

---

[README](../README.md) · [Architecture](architecture.md)
