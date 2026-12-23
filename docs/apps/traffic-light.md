# Traffic Light Controller (S11)

This app is the other great textbook machine: a traffic-light controller for a crossing of street A (north-south) and street B (east-west), each with its own car sensor (`TA`, `TB`). It is a four-state Moore machine, and it doubles as the smallest FSMD on the board: one state register for control, one timer as the datapath. The four states and their transitions follow the traffic-light example in EES4725 Lecture 6 (Dr. Chua Dingjuan); the timer length, fast mode and OLED drawing are our additions.

<img src="../img/s11_tlc.png" width="384" alt="Traffic light screen with TB set and street A turning yellow">

## Controls

| Button | Action |
| :--- | :--- |
| `btnL` | Toggle sensor `TA` (cars waiting on street A) |
| `btnR` | Toggle sensor `TB` (cars waiting on street B) |
| `btnU` | Fast mode: each state lasts `0.5 s` instead of `2 s` |

The sensors start at `TA = 1`, `TB = 0`. Holding `btnC` for `0.6 s` returns to HOME, as in every app.

## On the board

- **OLED**: the crossing on the left, with road A vertical, road B horizontal, one three-lamp light per street, and a waiting car drawn wherever a sensor reports traffic. On the right, the state table itself (`S0 AG`, `S1 AY`, `S2 BG`, `S3 BY`) with the current row highlighted in orange; below it a timer bar that empties as the state ages, plus the raw `A`/`B` sensor readings.
- **LEDs**: `led[15:13]` are street A red/yellow/green, `led[2:0]` are street B red/yellow/green, `led[8]` is `TA`, `led[7]` is `TB`.
- **7-segment**: `S` plus the state number, a decimal point, then `TA` and `TB` (for example `S0.10`: in `S0`, cars on street A only).

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    state "S0<br/>A green, B red" as S0
    state "S1<br/>A yellow, B red" as S1
    state "S2<br/>A red, B green" as S2
    state "S3<br/>A red, B yellow" as S3
    [*] --> S0
    S0 --> S0: TA = 1 (cars on A)
    S0 --> S1: timer done and TA = 0
    S1 --> S2: timer done
    S2 --> S2: TB = 1 (cars on B)
    S2 --> S3: timer done and TB = 0
    S3 --> S0: timer done
```

| State | Street A | Street B | Leave when | Next |
| :--- | :--- | :--- | :--- | :--- |
| `S0` | green | red | timer done and `TA = 0` | `S1` |
| `S1` | yellow | red | timer done | `S2` |
| `S2` | red | green | timer done and `TB = 0` | `S3` |
| `S3` | red | yellow | timer done | `S0` |

The six lamps are pure Moore outputs: `a_g = (state == S0)`, `a_y = (state == S1)`, `a_r = state[1]`, and the mirrored expressions for street B. Change the state and the lights change; nothing else can drive them.

Read the transition conditions closely and the whole design philosophy appears:

- **Green states look at their own sensor.** `S0` leaves only when the timer is done and `TA = 0`. While cars keep coming on street A, the green holds: the timer reaches zero, `t_done` stays high, but the condition `!ta` is false, so the machine waits. The same rule serves street B in `S2` with `TB`. A green light never cuts off traffic that is still flowing.
- **Yellow states look at nothing.** `S1` and `S3` always advance when the timer is done. A yellow light is a clearance interval: the cars that matter are already inside the junction, while the sensors only report cars waiting to enter. Letting waiting traffic shorten or extend yellow would help no one, so the machine gives yellow a fixed, guaranteed length. This asymmetry, with sensors consulted in exactly two of the four states, is the point of the example.

The green-hold rule has a cost. If street A never runs out of cars, `S0` never ends and street B starves at a red light. Real controllers solve this with a maximum green time; the **Try it** section asks you to add one.

The machine runs only while its app is open: `active` is driven by the top-level `system_fsm` as `sys_state == 4'd11`, and the state register updates only under `active`, so leaving the app freezes the lights mid-cycle and coming back resumes them (see [Architecture](../architecture.md)).

## Inside the FSMD

```mermaid
flowchart LR
    subgraph CU["Control: state register S0..S3"]
        NS["next-state logic"]
    end
    subgraph DP["Datapath"]
        T["timer<br/>60 ticks (2 s), or 15 in fast mode"]
        SEN["sensor flags TA, TB<br/>btnL / btnR toggle"]
    end
    T -- "t_done" --> NS
    SEN -- "TA, TB" --> NS
    NS -- "state changed: reload timer" --> T
    CU -- "Moore outputs" --> L["six lamps, LEDs, OLED"]
```

Split the design along the classic FSMD line and each half becomes trivial:

- **Control unit**: the state register `state` plus the combinational next-state logic. Its inputs are the status signals `t_done`, `ta`, `tb`; its outputs are the six lamps and the decision to move or stay.
- **Datapath**: one down counter, `timer`. Whenever the machine actually changes state on a `tick_30hz` (`next != state`), the timer reloads with `period`; otherwise it decrements once per tick until it reaches zero. The flag `t_done = (timer == 0)` is the status signal sent back into the next-state logic, closing the loop between datapath and controller.

`period` is `60` ticks, which at `30` ticks per second gives `2 s` per state. Fast mode (`btnU`) swaps the reload value to `15` ticks (`0.5 s`) and changes nothing else: same states, same transitions, same lights, only a datapath constant differs. That separation is exactly why the FSMD view pays off: timing is data, sequencing is control, and each can be edited without touching the other.

## Try it

1. **Starve street B on the board.** The sensors start at `TA = 1`, `TB = 0`. Press `btnR` to raise `TB` and watch the state table: nothing happens while `TA` stays `1`. Then press `btnL` to drop `TA` and follow the machine through `S1` into `S2`, where it holds because `TB` is still `1`. Press `btnR` again to bring `TB` back to `0`, and follow the machine through `S3` and back to `S0`. Which lamp changes first, and what does the timer bar do at each transition?
2. **Add a maximum green time.** Modify `src/app_tlc.v` so a green light must end even while its sensor is still `1`, for example by counting how many full timer periods the green state has survived. Which register do you add, which transition conditions change, and what do you expect `led[15:13]` to do during a long rush hour on street A?
3. **Give yellow its own period.** The reload value `period` is shared by all four states. Change the datapath so `S1` and `S3` reload with a shorter count than `S0` and `S2`, then predict the new behavior of the timer bar in fast mode. Does the state diagram change? Should it?

[Sequence Detector](seq.md) · [README](../../README.md) · [Architecture](../architecture.md)
