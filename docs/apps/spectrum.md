# Spectrum Analyzer (S3)

The spectrum analyzer shows which frequencies are present in the sound, as sixteen bar groups, as a 48-band view, or as a scrolling waterfall. It carries two state machines worth studying: a three-state view selector you can draw from memory, and a 16-state FFT controller that is the most complete FSMD in this project.

<img src="../img/s3_spectrum.png" width="384" alt="Spectrum analyzer screen with 16 band groups">

## Controls

| Button | Action |
| :--- | :--- |
| `btnC` | Cycle the view: 16 groups → 48 bands → waterfall |
| `btnD` | Toggle MUTE / SOLO |
| `btnR` | Recalibrate the noise floor (press while the room is quiet) |
| `sw15..sw0` | One switch per band group, `sw15` = lowest frequency. MUTE: a raised switch silences its group. SOLO: only raised groups are shown |

## On the board

- **OLED**: the 16-group view draws `5 px` wide bars with the inferno color map and a slowly falling peak line; the 48-band view shows the merged bands directly; the waterfall scrolls `96` columns of history. Two status rows at the bottom mark each group's mute/solo state.
- **LEDs**: live volume bar with a peak-hold dot, so loudness stays visible while you study the spectrum.
- **7-segment**: the peak frequency in Hz, computed after the switch filter, so muted groups cannot win.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    state "16 GROUPS" as V0
    state "48 BANDS" as V1
    state "WATERFALL" as V2
    [*] --> V0
    V0 --> V1: btnC
    V1 --> V2: btnC
    V2 --> V0: btnC
```

The view selector is a three-state Moore machine. Each press pulse `bc_r` advances the register `fft_sub` in `src/Top_Student.v` (`0 → 1 → 2 → 0`) while `sys_state == 4'd3` holds this app `active`. What is drawn depends only on the state. A second register, `fft_solo`, is toggled by `bd_r` and selects MUTE or SOLO. `active` comes from the top-level `system_fsm`; see [the architecture page](../architecture.md). Leaving the app freezes both registers, and re-entering resumes the view you left.

### The FFT controller

```mermaid
stateDiagram-v2
    direction TB
    [*] --> F_IDLE
    F_IDLE --> LOAD: start (every 256 new samples)
    state "LOAD: window and bit-reverse, 256 x 3 cycles" as LOAD {
        F_LD_RD --> F_LD_M
        F_LD_M --> F_LD_WR
        F_LD_WR --> F_LD_RD: n_cnt not yet 255
    }
    LOAD --> BFLY: n_cnt == 255
    state "BUTTERFLY: 8 stages x 128, 5 cycles each" as BFLY {
        F_BF_RD --> F_BF_M1
        F_BF_M1 --> F_BF_M2
        F_BF_M2 --> F_BF_WP
        F_BF_WP --> F_BF_WQ
        F_BF_WQ --> F_BF_RD: more butterflies
    }
    BFLY --> MAGN: stg == 7 and bf_cnt == 127
    state "MAGNITUDE and log2, 128 bins x 3 cycles" as MAGN {
        F_MAG --> F_MAG1
        F_MAG1 --> F_MAG2
        F_MAG2 --> F_MAG: m_idx not yet 127
    }
    MAGN --> BANDS: m_idx == 127
    state "BANDS: max over each of 48 bands" as BANDS {
        F_BAND --> F_BAND1
        F_BAND1 --> F_BAND: more bins in this band
        F_BAND1 --> F_BAND2: band finished
        F_BAND2 --> F_BAND: b_idx not yet 47
    }
    BANDS --> F_DONE: b_idx == 47
    F_DONE --> F_IDLE
```

The controller inside `src/fft_256_engine.v` is a textbook FSMD. The states issue addresses and write enables; counters in the datapath report back when each phase is finished, and those status signals feed the next-state logic. Every `256` new `10 kHz` samples, `hop_tick` starts one frame from `F_IDLE`. The four phases:

- **Load** (`F_LD_RD → F_LD_M → F_LD_WR`), `3` cycles per sample: read one sample from the ring buffer, multiply it by the Hann window coefficient, and write it into `re_mem` at the bit-reversed address `bitrev_n` with a zero imaginary part. `n_cnt == 255` ends the phase.
- **Butterfly** (`F_BF_RD → F_BF_M1 → F_BF_M2 → F_BF_WP → F_BF_WQ`), `5` cycles per butterfly: read operands `P`, `Q` and the twiddle factor; two multiply cycles build the complex product; then write `P`, then `Q`. `bf_cnt` counts the `128` butterflies per stage and `stg` counts the `8` stages; `stg == 7 && bf_cnt == 127` ends the phase.
- **Magnitude and log2** (`F_MAG → F_MAG1 → F_MAG2`), `3` cycles per bin: approximate `|X|` as `max + min/4` from the real and imaginary parts, then take log2 with `2` fractional bits. The largest bin is tracked for the peak readout. `m_idx == 127` ends the phase.
- **Band merge** (`F_BAND → F_BAND1 → F_BAND2`): scan the bins of each of the `48` log-spaced bands, keep the maximum, subtract the noise floor, clamp to `0–31`, and write the band memory, one waterfall column, and the 16-group summaries. `b_idx == 47` sends the machine through `F_DONE` back to `F_IDLE`.

One frame costs about `6.6k` clock cycles, roughly `66 µs`, while frames start `25.6 ms` apart. A single time-shared FFT core is therefore fast enough, and the machine sits in `F_IDLE` for most of each frame gap.

Note the division of labor: the controller decides what happens on each clock, and the counters `n_cnt`, `bf_cnt`, `stg`, `m_idx`, `b_idx` plus the RAMs and multipliers do the arithmetic. That is the control-unit/datapath split from lecture, drawn for the whole system on [the architecture page](../architecture.md). The controller runs in every system state, so the waterfall keeps an unbroken history even while you look at another app; only its display is gated by `active`.

**MUTE/SOLO acts after the merge.** During `F_BAND`, the engine samples the switches (`band_sw`, passed through only in SPECTRUM) and forms `g_muted_r` for the current group. A muted group stores `0` in place of its band value; in SOLO mode every non-raised group is treated as muted. Because the zeroing happens once, at band-write time, the bar views, the waterfall memory, and the post-filter peak detector (`filt_pk_v` / `filt_pk_b`) all see the same filtered spectrum.

## Inside the datapath

- `20 kHz` microphone samples pass a `7`-tap half-band FIR with coefficients `[−1, 0, 9, 16, 9, 0, −1]/32`, then decimate to `10 kHz` into a `2048`-entry ring buffer.
- Every `256` new samples, the engine computes a `256`-point radix-2 decimation-in-time FFT with `Q14` twiddle factors; every stage divides by `2` to prevent overflow.
- Bin spacing is `39.06 Hz`; bins `1–127` cover `39–4961 Hz`. The display refreshes at about `39` frames per second.

## Try it

- Hum a steady note, then whistle. Predict which of the three views separates the two sounds most clearly, then check on the board.
- Open SETTINGS, turn on TEST TONE, and come back to SPECTRUM. Mute the tone's group with one switch and watch the 7-segment peak frequency. Explain, using the controller diagram, why the readout changes only after the `F_DONE` state.
- In `src/fft_256_engine.v`, change the magnitude approximation from `max + min/4` to `max + min/2`. Rebuild and describe the effect on bar heights and on the peak readout.

---

[Previous: VU Meter (S2)](vu-meter.md) · [README](../../README.md) · [Architecture](../architecture.md) · [Next: Oscilloscope (S4)](scope.md)
