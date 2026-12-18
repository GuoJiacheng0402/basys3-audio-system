# Settings (S8)

Settings holds six global options behind one cursor. It teaches the simplest useful FSM shape after the two-state toggle: a ring. It also shows how a whole-system reset returns every option to its default.

<img src="../img/s8_settings.png" width="384" alt="Settings screen with the cursor on the first row">

## Controls

| Button | Action |
| :--- | :--- |
| `btnU` / `btnD` | Move the cursor up / down the 6 rows (wraps around) |
| `btnC` / `btnR` | Change the item under the cursor |
| `btnL` | Change it the other way |

Hold `btnC` for `0.6 s` to return to HOME. A short `btnC` press changes the item when you release it, and a hold leaves before any release, so leaving SETTINGS never changes the item under the cursor.

## On the board

- **OLED**: six rows, one per item, with the cursor row highlighted. The top strip carries the app name, the mini volume meter, the UART dot, and `S8`.
- **LEDs**: live volume bar with peak dot, so loudness stays visible while you edit.
- **7-segment**: `SEt` plus the cursor row number, `1` to `6`.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    THEME --> BRIGHT: btnD
    BRIGHT --> GAIN: btnD
    GAIN --> TONE: btnD
    TONE --> UART: btnD
    UART --> CAL: btnD
    CAL --> THEME: btnD
    note right of THEME: btnU walks the same ring backwards. btnC or btnR changes the item under the cursor, btnL changes it the other way.
```

The cursor is a 6-state ring. `btnD` steps forward through THEME, BRIGHT, GAIN, TONE, UART, CAL, and back to THEME; `btnU` walks the same ring backwards. It is a Moore machine: the highlighted row depends only on the state. Buttons act only while the top-level `system_fsm` holds `active = (sys_state == 4'd8)`; see [Architecture](../architecture.md). Leave the app and the cursor freezes where it is, then resumes when you come back.

The six option registers form the datapath around the ring. The cursor state selects which one a button press edits.

## The six items

| Item | Values | Effect |
| :--- | :--- | :--- |
| THEME | `BLUE` / `GRN` / `AMB` / `ICE` | Recolors the whole GUI |
| BRIGHT | `100%` / `50%` | Dims the OLED |
| MIC GAIN | `1X` / `2X` / `LOW` / `4X` | Sensitivity of the audio front end |
| TEST TONE | off / on | `440 Hz` test tone replaces the microphone |
| UART TX | off / on | Telemetry stream to the web viewer |
| CAL MIC | runs on press | Re-calibrates the noise floor; shows `DONE` for `1 s` |

A whole-system reset, power-on or `btnC` held for `3 s`, restores every item to its default and sends the cursor back to the first row.

## Try it

- Set MIC GAIN to `1X`, open VU METER, and hum a steady note. Repeat at `4X`. What changes on the meter, and what stays the same?
- In `src/Top_Student.v`, find the block that runs while `sys_state` is `4'd8` and change the ring so it wraps after four rows instead of six. Which rows become unreachable, and what does the 7-segment read?

---

[← Binary Calculator](bin-calc.md) · [README](../../README.md) · [Architecture](../architecture.md) · [About →](about.md)
