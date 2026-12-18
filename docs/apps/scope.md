# Oscilloscope (S4)

The oscilloscope draws the live microphone waveform on a `96`-column grid, with a rising-edge trigger, freeze, four timebases, panning, and gain. Its trigger is a four-state machine with hysteresis: the standard answer to detecting each edge exactly once, without re-firing on noise.

<img src="../img/s4_scope.png" width="384" alt="Oscilloscope screen with waveform">

## Controls

| Button | Action |
| :--- | :--- |
| `btnC` | HOLD: freeze / run |
| `btnL` / `btnR` | Running: change the timebase (`1/2/4/8` samples per column). Frozen: hold to pan, `12` samples per `1/30 s` |
| `btnU` / `btnD` | Vertical gain, `4` settings, cyclic |

## On the board

- **OLED**: `96` waveform columns with adjacent points joined by vertical lines, a dotted grid, and the center line. `HOLD` appears while frozen.
- **LEDs**: live volume bar with a peak-hold dot.
- **7-segment**: `HOLd` while frozen, otherwise the peak frequency in Hz.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    [*] --> ARM
    ARM --> WAIT: sample below -hyst
    WAIT --> POST: sample at or above +hyst (rising edge)
    POST --> COPY: post-trigger samples collected
    ARM --> COPY: timeout 1023 samples (auto)
    WAIT --> COPY: timeout 1023 samples (auto)
    COPY --> ARM: 96 columns copied
    COPY --> COPY: HOLD on (keep copying for panning)
    ARM --> COPY: HOLD
    WAIT --> COPY: HOLD
    POST --> COPY: HOLD
```

The trigger FSM lives in `src/audio_frontend.v` as `trig_state`, with four states:

- **T_ARM**: wait until the signal falls below `−hyst`. The trigger is now armed.
- **T_WAIT**: wait until the signal climbs back to `+hyst` or above. That full below-then-above crossing is the rising edge.
- **T_POST**: collect the post-trigger samples that fill the screen to the right of the trigger point.
- **T_COPY**: copy `96` columns from the ring buffer into the display buffer `scope_y`, then return to `T_ARM`.

Why does WAIT exist? Hysteresis needs two levels, and two levels need two states. A single-threshold detector fires on every noise wiggle across its level, so one real edge would produce a burst of triggers and a jittery display. Requiring the signal to commit below `−hyst` first, and then to climb through `+hyst`, means any noise smaller than the gap between the two levels cannot retrigger. The gap adapts to the signal: `hyst = max(24, vpp/8)`, where the peak-to-peak amplitude `vpp` is re-measured every `50 ms`. A loud signal gets a wide, safe gap; a quiet signal still gets a usable one.

Two more transitions keep the screen alive. If no qualified edge arrives within `1023` samples (`≈ 51 ms`), ARM and WAIT jump straight to COPY and the scope free-runs, like the AUTO mode of a lab oscilloscope, so a flat line still refreshes. And whenever `scope_hold` is set (`btnC`), every state falls into COPY and stays there, looping, so the pan controls can slide the frozen window across the stored samples.

The sequencing is Moore-style: the outputs (buffer addresses and writes) are functions of the state, while the transitions watch datapath status: the `20 kHz` sample tick, the timeout counter `t_timeout`, the post-trigger counter `post_cnt`, and the sample value compared with `±hyst`. The trigger runs in every system state, but `scope_hold` is forced to `0` outside S4, and the waveform is drawn only while `sys_state == 4'd4` holds this app `active`. That gating comes from the top-level `system_fsm`; see [the architecture page](../architecture.md).

## Inside the datapath

- A `2048`-entry ring buffer `ring20k` stores `20 kHz` samples continuously; writes pause while `scope_hold` is set.
- The timebase register `scope_stride` selects `1`, `2`, `4`, or `8` samples per column, so one screen spans `4.8`, `9.6`, `19.2`, or `38.4 ms`.
- COPY is a small FSMD of its own: per column it presents the read address, waits one cycle for the BRAM read latency, then scales the sample by `scope_gain` and writes `scope_y[cp_idx]`. Three cycles times `96` columns is `288` cycles per screen, counted out by `cp_idx` and the sub-state `cp_st`.
- While frozen, the copy window `base_ptr` is shifted by the register `scope_pan` instead of tracking the newest samples, so holding `btnL` / `btnR` walks the view back and forth through the stored waveform, `12` samples per `1/30 s` tick.

## Try it

- Whistle a steady tone and step the timebase with `btnR` until a handful of cycles fill the screen. Count columns per cycle, convert to a frequency using the current ms-per-screen value, and compare with the 7-segment peak readout.
- Freeze with `btnC`, then hold `btnL` and `btnR` in turn. On the state diagram, trace why panning requires the machine to sit in COPY and keep re-running its three-cycle loop.
- In `src/audio_frontend.v`, lower the hysteresis floor from `24` to `4`. Rebuild, feed the scope a quiet signal, and describe how the trigger stability changes.

---

[Previous: Spectrum Analyzer (S3)](spectrum.md) · [README](../../README.md) · [Architecture](../architecture.md) · [Next: Fire & Ice (S5)](fire-and-ice.md)
