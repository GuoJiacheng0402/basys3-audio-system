# Binary Calculator (S7)

The binary calculator turns the 16 slide switches into two 8-bit operands and applies one of 8 operations to them. It is the cleanest FSMD story in the project: a tiny control FSM timeshares one BCD converter across three numbers, and Vivado recodes that FSM into one-hot form.

<img src="../img/s7_bin_calc.png" width="384" alt="Binary Calculator screen with A = 0x2A and B = 0x0F">

## Controls

| Button | Action |
| :--- | :--- |
| `sw15`–`sw8` | Operand `A` |
| `sw7`–`sw0` | Operand `B` |
| `btnL` / `btnR` | Previous / next operation (`+ - * & | ^ << >>`) |
| `btnU` | LEDs show the result / the raw switches |
| `btnD` | 7-segment shows the result in decimal / hexadecimal |

Hold `btnC` for `0.6 s` to return to HOME.

## On the board

- **OLED**: the top strip carries the app name, the mini volume meter, the UART dot, and `S7`. Below it, row `A` shows 8 bit blocks plus the hex and decimal forms; the operator bar highlights the selected operation with a blinking border; row `B` follows the same layout as `A`. The result appears as 4 hex digits, 5 decimal digits, and a row of 16 bit blocks.
- **LEDs**: the 16 result bits. Press `btnU` to show the raw switch positions instead.
- **7-segment**: the result in decimal. Press `btnD` for hexadecimal.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    state "CONV_RES: result to 5 BCD digits" as R
    state "CONV_A: A to 3 BCD digits" as A
    state "CONV_B: B to 3 BCD digits" as B
    [*] --> R
    R --> A: step == 17
    A --> B: step == 17
    B --> R: step == 17
    note right of R: inside each state a step counter runs 18 clocks (load, 16 x add-3-and-shift, store)
```

The FSM has three states, `CONV_RES`, `CONV_A`, and `CONV_B`, and it visits them in that fixed order, forever. Inside each state a step counter in the datapath runs 18 clocks: step 0 loads the input, steps 1–16 run the double-dabble "add 3 to any digit at 5 or more, then shift left", and step 17 stores the digits. The counter reports `step == 17` back to the next-state logic, and that status signal is the only transition condition. The split is a textbook FSMD: the state register decides what this clock does, the datapath does it and answers "done".

The outputs never look at a button. Which number gets loaded and which BCD register gets stored are decided by the state together with the step counter: the load happens at step `0`, the store at step `17`. Buttons act only while the top-level `system_fsm` holds `sys_state` at this app, that is, `active = (sys_state == 4'd7)`; see [Architecture](../architecture.md). The converter loop itself runs whether or not the screen is visible, so every readout is already current the moment the app opens.

Why three states for one job? Time-multiplexing. The result, `A`, and `B` all need binary-to-decimal conversion, and one shared double-dabble circuit serves all three in turn. The design pays 18 clocks per number and saves the area of two more converters.

A note on state encoding: synthesis tools commonly recode a small FSM like this one into one-hot form, one flip-flop per state, when it helps timing. The RTL names only the three states; the final encoding is the tool's choice.

## Inside the datapath

The 8 operations: add, subtract (16-bit wraparound), 8×8 multiply, AND, OR, XOR, and shifts of `A` left or right by `B[2:0]` bits. The multiplier is a two-stage pipeline: it registers the two operands on one clock and the product on the next, so the result mux never sees a long combinational path.

Each double-dabble step looks at every BCD digit, adds 3 to any digit holding 5 or more, then shifts the whole chain one bit left and pulls in the top bit of the binary input. After 16 such steps the binary input is empty and the BCD digits spell the decimal value. The screenshot shows `A = 0x2A` and `B = 0x0F`; the OLED prints both in hex and decimal, and the decimal forms come out of this shared converter.

## Try it

- Work out which switches must be up for `A = 0x2A` and `B = 0x0F`, set them, and press `btnR` through all 8 operations. Write down each result in hex before you check it against the OLED.
- Press `btnU` so the LEDs show the raw switches, then move any switch and watch the LEDs. Press `btnU` again and move the same switch. Explain the difference.
- In `src/binary_calc.v`, find the case statement that computes the result and change the subtract so it saturates at 0 instead of wrapping around 16 bits. With `A = 0x0F` and `B = 0x2A`, what do you expect on the 7-segment?

---

[← Contra](contra.md) · [README](../../README.md) · [Architecture](../architecture.md) · [Settings →](settings.md)
