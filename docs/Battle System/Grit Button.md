---
tags: [battle-system, ui, art]
created: 2026-12-01
status: implemented (branch claude/grit-flame-button); break / mend / hover / flame_3 art to do
---
# Grit Button

Back to [[Battle View]] · rules in [[Luck and Grit]].

The circle with a flame between the two card hands. Click it (or **G**) to spend 1 grit and become Focused. Code: `core/battle/view/ui/grit_flame.gd` (`GritFlame`); art slots: the "Grit flame" group of `BattleUISkin` (`assets/battle_ui_skin.tres`).

## Layers (back to front)
1. **Circle**: `flame_outline` (the black circle). `flame_outline_hover` while the mouse is over a usable button. Broken while grit was already used this turn: `flame_outline_broken`, or the last frame of `flame_break` if that's empty.
2. **Flame**: a looping strip per grit count, `flame_levels[0]` = 1 grit, `[1]` = 2 grit, `[2]` = 3 grit. Nothing at 0 grit. A count without its strip yet uses the highest one there is (so 3 grit shows `flame_2` until `flame_3` exists).
3. **Effects**: `flame_gain`, the burst when grit is gained, drawn over everything.

## State machine
Two kinds of input, kept apart so the button never plays an animation that didn't happen:
- **Steady state**, `set_state(grit, max, focused, usable, spent)`, from the HUD refresh. It's applied right away, without animating. `spent` = grit already used this turn → broken circle.
- **Transitions**, from real battle events of the creature shown. They queue and play one after another:

| Event | Animation | While it plays | After |
|---|---|---|---|
| `GRIT_CHANGED` +N | `flame_gain`, once per point | the flame stays at the old count | the flame grows one level |
| `GRIT_USED` | `flame_break`, instead of the circle | the flame already shows the new count | broken circle for the rest of the turn |
| `TURN_STARTED`, if the circle is broken | `flame_mend`, instead of the circle | | the normal circle is back |

- Hover only lights up while the button can be clicked, and only the circle is clickable (radius 56 px in the 144 px frame), not the frame's empty corners.
- When it can't be used (enemy's turn, no grit) the button is drawn a bit darker, unless the broken circle already says why.
- **Which creature:** yours whose turn it is; during the enemy's turn, yours that acts next. So the flame never shows the enemy's grit.

## Art conventions
- Every texture is **one square frame** or a **horizontal strip of square frames**: frame count = width / height. Your current files are 144 × 144 frames, 12 per strip.
- All animations play at `flame_fps` (10, the 100 ms per frame of `grit_icon.ase`).
- Strips that replace the circle (`flame_break`, `flame_mend`) should start and end on poses that match the circle they come from and go to: break starts as the full circle and ends broken; mend the reverse.
- Missing art is drawn as a placeholder (a dashed circle for broken, a light ring for hover), so each piece can be added on its own: put the PNG in `assets/ui/grit_flame/` and set its slot in `battle_ui_skin.tres`.
