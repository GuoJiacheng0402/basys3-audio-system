# Fire & Ice (S5)

Fire & Ice is a two-character puzzle platformer. You guide a fire character and an ice character across **3 levels** to their exit doors, switching control between them with one button. The app teaches a layered game FSM: a four-state main machine, a level sub-state inside it, and a second two-state machine that picks the active character.

<table>
  <tr>
    <td><img src="../img/s5_fire_ice.png" width="288" alt="Fire &amp; Ice title screen"></td>
    <td><img src="../img/s5_fire_ice_play.png" width="288" alt="Fire &amp; Ice during play"></td>
  </tr>
</table>

## Controls

| Button | Action |
| :--- | :--- |
| `btnC` | Start from the title screen; restart after `CLEAR` or `RETRY` |
| `btnL` / `btnR` | Move the current character left / right |
| `btnU` | Jump |
| `btnD` | Switch between the fire and ice characters |

## On the board

- **OLED**: a `96×64` map of `12×8` tiles, each `8 px`. The fire character is red, the ice character is cyan, and a blinking pointer sits above the one you control. Two exit doors stand at the top right, with **4 gems** along the way. On the title, win, and death screens the map dims and an overlay shows `DUO`, `CLEAR`, or `RETRY` plus `PRESS C`.
- **LEDs**: `LED15`–`LED12` light while the fire character is active, `LED7`–`LED4` show collected gems, and `LED1` shows the gate open.
- **7-segment**: `L` level `.` gems, so `L1.02` means level 1 with 2 gems collected.

## The state machine

```mermaid
stateDiagram-v2
    direction LR
    [*] --> TITLE
    TITLE --> PLAY: btnC (level 1)
    PLAY --> PLAY: both at their doors on level 1 or 2 / next level
    PLAY --> WIN: both at their doors on level 3
    PLAY --> DEAD: a character touches the wrong pool or goo
    WIN --> PLAY: btnC (back to level 1)
    DEAD --> PLAY: btnC (same level)
```

The main machine is a four-state Moore FSM held in `g_state`:

- `TITLE`: waits for `btn_c_p`, then enters `PLAY` on level 1.
- `PLAY`: runs the game. A second register `level` acts as a sub-state and counts levels 1, 2, 3. When both characters stand at their own doors (`both_in_r`), levels 1 and 2 increment `level` and re-enter `PLAY`; on level 3 the machine moves to `WIN`.
- `DEAD`: reached from `PLAY` when a character touches the wrong pool. Fire dies in water and ice dies in lava (`f_dead_r`, `w_dead_r`); the green goo kills both.
- `WIN` and `DEAD`: both wait for `btn_c_p` and re-enter `PLAY`. The two re-entries differ in one registered action: coming from `DEAD` the machine keeps the current `level` (same level again), while coming from `WIN` or `TITLE` it loads level 1.

The outputs are Moore: the dim overlay (`DUO`, `CLEAR`, `RETRY`) depends only on `g_state`. Transitions test inputs and datapath status (`btn_c_p`, `tick_30hz`, `both_in_r`, `f_dead_r`, `w_dead_r`).

```mermaid
stateDiagram-v2
    direction LR
    [*] --> FIRE
    FIRE --> WATER: btnD
    WATER --> FIRE: btnD
```

A second two-state machine held in `who` selects the character: `FIRE` or `WATER`, toggled by `btn_d_p`. It runs in parallel with the main machine, so `btnD` works anywhere inside `PLAY`. The move and jump logic reads `who` to decide which character responds.

The whole game is gated by `active`. `Top_Student.v` drives `active` as `sys_state == 4'd5`, so the game FSM is enabled only while the top-level `system_fsm` sits in S5 (see [Architecture](../architecture.md)). When you leave the app, `active` drops and every register freezes; the game resumes where it paused when you come back. Only a full system reset (hold `btnC` for `3 s`) returns it to `TITLE`.

## Inside the frame

Each `30 Hz` frame takes two clocks. The `tick_30hz` clock does horizontal motion and gem pickup: it moves the selected character `1 px` left or right after checking the tiles ahead for solid blocks, and collects any gem the character reaches. The next clock (flagged by `tp1`) does vertical physics: a jump starts at velocity `-12`, gravity adds `+1` per tick up to a fall speed of `10`, all in units of `1/4 px`, so a full jump clears about `19 px`. The pressure-plate gate updates on every clock, opening while a character stands on the plate. Gems are optional; each character can collect 2.

The map is a function, `map_tile(level, tx, ty)`, that returns a tile code for each of the `12×8` positions. Solid tiles, pools, goo, the plate, and the gate all come from this table, so all three levels live in one case statement.

## Try it

- On the board: press `btnD` and watch `LED15`–`LED12` and the blinking pointer. Then leave the app mid-jump (hold `btnC` for `0.6 s`) and re-open it; the game resumes in mid-air.
- On the board: park one character on the pressure plate, switch with `btnD`, and walk the other character through the open gate.
- In the code: open `src/fire_ice_game.v` and change the jump velocity constant `-12` to a smaller magnitude. Predict the new jump height in pixels before you rebuild.

---
← [SCOPE (S4)](scope.md) · [README](../../README.md) · [Architecture](../architecture.md) · [CONTRA (S6)](contra.md) →
