# Sequence Detector (S10)

This app is the classic textbook sequence detector: you type a stream of bits on the buttons, and the machine raises its output `Z` every time the pattern `1011` appears, with overlaps allowed. It is the cleanest Moore machine on the board: five states, one input bit, one output bit, and a tiny datapath that only records history and counts detections. The idea comes from the "robotic snail" exercise in the EES4725 sequential-logic practice questions (after Harris & Harris, Example 3.7); this version looks for `1011` instead and adds the button input, the counter and the live state diagram.

<img src="../img/s10_seq.png" width="384" alt="Sequence detector screen after typing 1 1 0 1 1, sitting in S4">

## Controls

| Button | Action |
| :--- | :--- |
| `btnL` | Input bit `0` |
| `btnR` | Input bit `1` |
| `btnU` | Clear: back to `S0`, history and counter reset |

Holding `btnC` for `0.6 s` returns to HOME, as in every app.

## On the board

- **OLED**: the five states drawn as circles in a row, joined by a link line. The current state is filled (orange; green for `S4`), and `S4` carries a double circle, the standard notation for an accepting state. Below, the `IN` line shows the last eight input bits (oldest on the left, `-` where nothing has been typed yet), then `Z=0`/`Z=1`, the word `FOUND` while the pattern is matched, and the target string `1011` in gray on the right.
- **LEDs**: `led[7:0]` mirror the last eight input bits, newest in `led[0]`; `led[15]` is `Z` itself, so it lights exactly while the machine sits in `S4`.
- **7-segment**: `S` plus the state number, a decimal point, then the running detection count `00` to `99` (for example `S4.02`: in `S4`, two detections so far).

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    state "S0 / Z=0" as S0
    state "S1 / Z=0<br/>seen 1" as S1
    state "S2 / Z=0<br/>seen 10" as S2
    state "S3 / Z=0<br/>seen 101" as S3
    state "S4 / Z=1<br/>seen 1011" as S4
    [*] --> S0
    S0 --> S0: 0
    S0 --> S1: 1
    S1 --> S1: 1
    S1 --> S2: 0
    S2 --> S3: 1
    S2 --> S0: 0
    S3 --> S4: 1
    S3 --> S2: 0
    S4 --> S1: 1
    S4 --> S2: 0
```

Each state remembers exactly one thing: the longest suffix of the input stream so far that is also a prefix of the target pattern `1011`. The pattern has five prefixes (`""`, `"1"`, `"10"`, `"101"`, `"1011"`), so the machine has five states.

| Present state | Meaning (longest matched suffix) | Next if input = 0 | Next if input = 1 | `Z` |
| :--- | :--- | :--- | :--- | :---: |
| `S0` | nothing matched | `S0` | `S1` | 0 |
| `S1` | `"1"` | `S2` | `S1` | 0 |
| `S2` | `"10"` | `S0` | `S3` | 0 |
| `S3` | `"101"` | `S2` | `S4` | 0 |
| `S4` | `"1011"` (found) | `S2` | `S1` | 1 |

The design method is mechanical, and it lets you derive any row of the table from scratch:

1. Take the suffix the present state stands for.
2. Append the new input bit.
3. Find the longest suffix of that string which is again a prefix of `1011`.
4. That suffix names the next state.

Two transitions deserve special attention, and both come from the same rule:

- **`S3` on `0` goes to `S2`, not `S0`.** The stream so far ends in `"101"`, and the new `0` makes it `"...1010"`. That string ends in `"10"`, which is a prefix of the pattern, so two characters of progress survive. Throwing them away would miss a detection that starts at the third bit.
- **`S4` keeps working after a hit.** On `1` it goes to `S1`: the stream ends in `"...10111"`, whose longest useful suffix is `"1"`. On `0` it goes to `S2`: the stream ends in `"...10110"`, suffix `"10"`. This is what "overlapping allowed" means in hardware: the last `1` of one match is free to serve as the first `1` of the next.

This is a **Moore** machine: `Z` depends on the state only (`assign z = (state == S4);`), never on the input directly. The price is the fifth state. A Mealy version needs only four states (`S0` to `S3`): it drops `S4` and instead asserts `Z` on the transition out of `S3` with input `1`, so `Z` shows up one beat earlier, in the same cycle as the last input bit, and falls again as soon as the input changes. The Moore version here holds `Z` high until the next input arrives, which can be seconds later, so it shows clearly on `led[15]` and is easy to count reliably.

In the RTL (`src/app_seq.v`) each button press arrives as a one-clock pulse: `in_valid = active && (btn_l_p || btn_r_p)` qualifies the press, and `in_bit = btn_r_p` is the bit value. The combinational `case` computes `next`, and the state register updates only while `in_valid` is high. The whole machine is gated by `active`, which the top-level `system_fsm` drives with `sys_state == 4'd10`; when you leave the app the detector freezes and resumes where you left it (see [Architecture](../architecture.md)).

A full example. Type `1 0 1 1 0 1 1` and watch:

| Step | Input | State after | `Z` |
| ---: | :---: | :--- | :---: |
| 1 | 1 | `S1` | 0 |
| 2 | 0 | `S2` | 0 |
| 3 | 1 | `S3` | 0 |
| 4 | 1 | `S4` | 1 |
| 5 | 0 | `S2` | 0 |
| 6 | 1 | `S3` | 0 |
| 7 | 1 | `S4` | 1 |

The pattern is found at step 4 and again at step 7. The second detection borrows the trailing `1` of the first: that is the `S4` to `S1` transition doing its job.

## Inside the datapath

Two small registers support the FSM. `hist[7:0]` is an eight-bit shift register holding the most recent inputs, newest in bit 0; every valid press shifts in `in_bit` (`hist <= {hist[6:0], in_bit}`), and `nbits` counts how many positions are filled so the empty slots draw as `-`. Detections are counted in two BCD digits, `cnt_t` and `cnt_o` (`00` to `99`): they increment whenever `next == S4`, that is on the press that completes the pattern, and roll over from `99` back to `00`. The 7-segment display and the `FOUND` line both read from this datapath, not from the FSM states directly.

The drawing code renders the Moore structure literally. Each state is a bubble; the bubble whose index equals `state` is filled, orange for `S0` to `S3` and green for `S4`; and `S4` gets a second inner ring, the same double circle your textbook draws around an accepting state. When you can read the screen as a state diagram and the state diagram as a table, the hardware has nothing left to hide.

## Try it

1. **Predict before you press.** Clear with `btnU`, then type `1 1 0 1 1` one bit at a time. Before each press, say which bubble will fill next and what `led[15]` will do. Where does the machine sit after the second `1`, and why is it not back at `S0`?
2. **Detect a different pattern.** In `src/app_seq.v`, change the `next`-state `case` so the machine detects `1101` with overlap. Keep five states, rewrite the meaning column of the table, and update the gray target string in the drawing code. What should the OLED show after typing `1 1 0 1 1 0 1`, and how many times should the counter have incremented?
3. **Turn it into a Mealy machine.** Remove `S4` and put `Z` on the `S3`-with-`1` transition instead. Each input here is a one-clock pulse, so this `Z` is high for only `10 ns`, far too short to see on `led[15]`: watch it in simulation, or register `Z` and hold it until the next input before driving the LED. On which press does `Z` rise now, and how must the detection counter change to stay consistent?

[About](about.md) · [README](../../README.md) · [Architecture](../architecture.md) · [Traffic Light Controller](traffic-light.md)
