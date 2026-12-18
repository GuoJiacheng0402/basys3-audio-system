# VU Meter (S2)

The VU meter turns loudness into a 16-segment bar graph, shown at the same time on the OLED, on the 16 LEDs, and on the 7-segment display. Its own state machine is minimal: two layout states and one toggle input. That makes this app the right place to study the datapath half of an FSMD, and to see a Moore output of the top-level FSM drive that datapath during boot calibration.

<img src="../img/s2_vu_meter.png" width="384" alt="VU meter screen with vertical bar">

## Controls

| Button | Action |
| :--- | :--- |
| `btnC` | Toggle vertical / horizontal layout |
| `btnR` | Recalibrate the noise floor (press while the room is quiet) |
| `sw0` | Draw a border frame around the bar |

## On the board

- **OLED**: a 16-segment level bar, `3 px` per segment in the vertical layout and `5 px` in the horizontal one. Segments `0–4` are green, `5–10` yellow, `11–15` red; the peak segment is marked in the text color, and a two-digit level sits next to the bar. The header row shows the app name, a mini volume meter, and `S2`.
- **LEDs**: all 16 LEDs mirror the volume bar, plus a peak-hold dot that lingers and falls slowly.
- **7-segment**: the current level, a decimal point, then the peak, for example `07.12`.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    [*] --> VERTICAL
    VERTICAL --> HORIZONTAL: btnC
    HORIZONTAL --> VERTICAL: btnC
```

The layout toggle is a two-state Moore machine built from a single register, `vu_horiz`, in `src/Top_Student.v`. Each debounced press pulse `bc_r` flips it. In `VERTICAL` the compositor draws the bar bottom-up; in `HORIZONTAL` it draws the same level left-to-right. The output (the drawing direction) depends only on the state, never directly on the input, so the machine is Moore.

With one input and two states, the full state table has only four rows. Write it out before reading further, then check it against the diagram above.

`vu_horiz` updates only while `sys_state == 4'd2`, and that comparison is this app's `active` signal. The top-level Moore machine `system_fsm` owns `sys_state`; holding `btnC` for `0.6 s` raises `hold_home` and returns the system to HOME, which clears `active`. The layout register then freezes, so re-entering the app resumes with the layout you left. Only a full system reset (hold `btnC` for `3 s`) forces it back to vertical. The hierarchy is drawn on [the architecture page](../architecture.md).

## Inside the datapath

The real work of this app is a fixed arithmetic chain in `src/audio_frontend.v`, advanced by the `20 kHz` sample tick:

```mermaid
flowchart LR
    MIC["PmodMIC3<br/>12-bit, 20 kHz"] --> DC["DC removal<br/>leaky average"]
    DC --> ENV["envelope<br/>fast attack, slow release"]
    ENV --> NF["minus noise floor<br/>calibrated at boot"]
    NF --> GAIN["sensitivity<br/>x1 / x2 / x0.5 / x4"]
    GAIN --> Q["17-level quantiser<br/>0 .. 16"]
    Q --> OUT["OLED bar, 16 LEDs,<br/>7-seg level.peak"]
```

1. **DC removal.** A leaky integrator `dc_acc` adds about `1/256` of the error per sample and tracks the microphone's DC offset. Subtracting it yields the AC signal `mic_ac`.
2. **Envelope.** A fast-attack, slow-release follower. When the rectified sample rises above `env_est`, the accumulator `env_acc` grows by `difference/32`; when it falls below, the accumulator decays by `difference/1024`. A clap jumps the reading up within a few samples, and the decay afterwards stays smooth.
3. **Noise floor.** A second integrator `nf_acc` estimates the quiet-room envelope. The displayed signal is `env_est − nf_est`, clamped at zero, so a silent room reads `0` regardless of microphone offset or hiss.
4. **Sensitivity.** The gain from SETTINGS scales the result by `×1`, `×2`, `×0.5`, or `×4`.
5. **Quantizer.** A threshold ladder maps the scaled signal onto `17` levels (`0–16`). The level register `vol_level` updates about every `12.5 ms`, and `vol_peak` holds its maximum for about `18` updates, then falls one level per `6` updates.

Boot calibration is a Moore output driving this datapath. While `system_fsm` sits in `S0 BOOT`, its output `cal_boot` is high, and `cal_boot` is OR-ed into the frontend's calibration request (`cal_req = cal_boot || cal_active`). During the first `1.5 s` after power-on, `nf_acc` is therefore loaded with the current envelope plus a small margin. The output depends on the state alone, which is exactly the Moore definition, and it reaches deep into the datapath. Pressing `btnR` in this app (or CAL MIC in SETTINGS) raises `cal_active` and repeats the same load. Between calibrations the floor keeps tracking slow changes by itself.

## Try it

- Press `btnC`. Before pressing, predict for each of the three displays (bar, LEDs, 7-segment) whether its layout changes. Then check.
- Clap once, watch the peak on the 7-segment display, and estimate how long the peak needs to fall back to the current level. Compare with the numbers in step 5 above.
- In `src/audio_frontend.v`, speed up the envelope release (decay by `difference/512` instead of `difference/1024`). Rebuild and describe how the bar's fall time and the peak readout change.

---

[README](../../README.md) · [Architecture](../architecture.md) · [Next: Spectrum Analyzer (S3)](spectrum.md)
