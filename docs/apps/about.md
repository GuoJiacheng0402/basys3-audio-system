# About (S9)

About shows two pages of credits and key build facts. Behind them sits the smallest state machine in the project: two states and one toggle, the same skeleton that [Add an App](../add-an-app.md) starts from.

<table>
  <tr>
    <td><img src="../img/s9_about_p1.png" width="288" alt="About page 1: crest and course credits"></td>
    <td><img src="../img/s9_about_p2.png" width="288" alt="About page 2: board and design facts"></td>
  </tr>
</table>

## Controls

| Button | Action |
| :--- | :--- |
| `btnU` / `btnD` / `btnL` / `btnR` | Flip between page 1 and page 2 |

Hold `btnC` for `0.6 s` to return to HOME.

## On the board

- **OLED**: page 1 shows the school crest and the credits: NUSRI, SUZHOU, EES4725, DR CHUA DINGJUAN, GUO JIACHENG, OU YANG. Page 2 lists the build: BASYS 3 AUDIO, FPGA: XC7A35T, CLK: 100 MHZ, FFT: 256-PT R2, FSM: S0 - S11. The top strip shows `S9`.
- **LEDs**: live volume bar with peak dot.
- **7-segment**: `4725`.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    [*] --> PAGE1
    PAGE1 --> PAGE2: btnU / btnD / btnL / btnR
    PAGE2 --> PAGE1: btnU / btnD / btnL / btnR
```

Two states, PAGE1 and PAGE2. Every direction button toggles between them, so the same transition shape appears four times, once per button. The output is Moore: the page on screen depends only on the state, not on which button was pressed.

Like every app, it is enabled by `active = (sys_state == 4'd9)` from the top-level `system_fsm`; see [Architecture](../architecture.md). Leave the app and the page register holds its value; a whole-system reset returns it to page 1.

This two-state machine is the smallest useful pattern: a state register, next-state logic, and Moore outputs. Compare it line by line with the skeleton in [Add an App](../add-an-app.md) before you write your own app.

## Try it

- Leave ABOUT on page 2, hold `btnC` for `0.6 s` to return HOME, then open ABOUT again. Which page do you expect, and why?
- In `src/Top_Student.v`, find the single statement that toggles the About page and change it so only `btnR` flips the page. Predict what `btnL` does afterwards, then check on the board.

---

[← Settings](settings.md) · [README](../../README.md) · [Architecture](../architecture.md) · [Seq →](seq.md)
