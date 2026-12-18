# Contra (S6)

Contra is a side-scrolling run-and-gun shooter. You run, jump, and shoot through a `384 px` wide level, destroy **4 turrets**, pick up a spread-shot capsule, and face a boss at the end. The app teaches two ideas at once: a four-state game FSM, and a three-beat sequencer that spreads one frame of game logic over three clocks so the logic meets `100 MHz` timing.

<table>
  <tr>
    <td><img src="../img/s6_contra.png" width="288" alt="Contra title screen"></td>
    <td><img src="../img/s6_contra_play.png" width="288" alt="Contra during play"></td>
  </tr>
</table>

## Controls

| Button | Action |
| :--- | :--- |
| `btnC` | Start / restart; shoot in `PLAY` |
| `btnL` / `btnR` | Run left / right |
| `btnU` | Jump |
| `btnD` | Crouch (on the ground; you cannot move while crouched) |

## On the board

- **OLED**: a side-scrolling view of the `384 px` wide level, with the camera following the player. The top left shows **3 HP** cells; near the boss a boss HP bar appears at the top. Player bullets are cyan and turn yellow once you own the spread shot.
- **LEDs**: HP, the spread-shot flag, and the score; near the boss they switch to a boss HP bar.
- **7-segment**: HP `.` three-digit score, so `3.025` means 3 HP and 25 points.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    [*] --> TITLE
    TITLE --> PLAY: btnC
    PLAY --> WIN: boss hp == 0
    PLAY --> OVER: hp == 0, or a pit at hp == 1
    WIN --> PLAY: btnC (restart level)
    OVER --> PLAY: btnC (restart level)
```

The game FSM lives in `g_state` with four states:

- `TITLE`: waits for `btn_c_p`, then enters `PLAY`.
- `PLAY`: moves to `WIN` when `boss_hp` reaches `0`, and to `OVER` when `hp` reaches `0` or the player falls into a pit at `hp == 1`. A pit fall with more HP left costs one heart and puts the player back on safe ground.
- `WIN` and `OVER`: both wait for `btn_c_p` and restart the level from the beginning.

Like [Fire & Ice](fire-and-ice.md), this is a Moore machine: the title, play, win, and game-over screens depend only on `g_state`. Transitions test `btn_c_p`, `tick_30hz`, `boss_hp`, `hp`, and the `in_pit` status from the datapath. `Top_Student.v` drives `active` as `sys_state == 4'd6`, so the machine advances only while the top-level `system_fsm` sits in S6 (see [Architecture](../architecture.md)). Leaving the app freezes the game mid-frame; coming back resumes it.

### Three clocks per frame

```mermaid
stateDiagram-v2
    direction LR
    state "wait for tick (30 Hz)" as W
    state "P1: timers, move, camera" as P1
    state "P2: gravity, platforms, player shots" as P2
    state "P3: hits, enemy fire, enemy shots" as P3
    [*] --> W
    W --> P1: tick_30hz
    P1 --> P2: next clock (tp1)
    P2 --> P3: next clock (tp2)
    P3 --> W
```

Each `30 Hz` frame runs as three one-clock beats. The `tick_30hz` pulse raises `tp1`; the next clock sees `tp1` high and raises `tp2`; the clock after that runs the third beat. Each of `tp1` and `tp2` is high for exactly one clock; together the two flag bits form a small beat sequencer that walks the frame through its three clocks (between frames both flags sit low).

- Beat 1 (the tick clock): timers (`invuln`, `fcd`), horizontal movement, and the camera (`cam_x`).
- Beat 2 (`tp1` high): gravity and jumping, platform collision, the capsule pickup, the player's own fire, and the player bullets, including the hits they score on the boss (`+5`) and on the capsule.
- Beat 3 (`tp2` high): the remaining hit detection (player bullets against turrets, enemy bullets against the player), enemy fire, and the enemy bullets.

One long beat could do all of this work, but every statement scheduled on the same clock joins the same worst-case combinational path. Splitting the frame over three clocks keeps each clock's logic short, and that is how the game meets the `100 MHz` budget. The player never notices the subdivision: one frame finishes in three clocks, far faster than the `30 Hz` game tick and the `60 Hz` OLED refresh.

## Inside the rules

- The player has **3 HP** and is invulnerable for **45 ticks** after each hit (`invuln`).
- There are **6 player bullet slots**; bullets fly at `±3 px` per tick with a cooldown of **6 ticks** (`fcd`).
- The `S` capsule grants the spread shot: 2 extra bullets that drift one up and one down.
- **4 turrets** have 2 HP each, score `+10` when destroyed, and fire every **50 ticks** (`en_cd`).
- The boss has **20 HP** (`boss_hp`), scores `+5` per hit, and fires 2 bullets every **42 ticks** (`boss_cd`).
- The level has **2 pits**.

## Try it

- On the board: hold `btnD` to crouch under enemy fire and try to move; watch the 7-segment HP and score while you play.
- On the board: shoot the `S` capsule, pick it up, and fire again; watch the bullet color and count per shot.
- In the code: open `src/contra_game.v` and change the boss HP constant `20`. It appears twice (lines 87 and 134), and both copies must change together. Predict how the boss HP bar on the OLED and LEDs changes before you rebuild, and keep in mind that the LED bar saturates at `16`, so values above `15` cannot be shown in full.

---
← [FIRE & ICE (S5)](fire-and-ice.md) · [README](../../README.md) · [Architecture](../architecture.md) · [BIN CALC (S7)](bin-calc.md) →
