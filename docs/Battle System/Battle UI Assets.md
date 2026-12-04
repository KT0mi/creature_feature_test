---
tags: [battle-system, ui, art]
created: 2026-11-29
status: layout implemented with placeholders (branch claude/battle-ui); art to do
---
# Battle UI Assets

Back to [[Battle View]]. What art the battle UI needs, at what size, and where it plugs in. Until a piece exists, the UI draws a placeholder for it in code, so pieces can be made and tested one at a time.

## Pixel density and screen size
- The game renders at **960 × 540** (`display/window/size/viewport_*`) and scales up by **whole numbers** only (`stretch/mode = viewport`, `scale_mode = integer`), with nearest filtering: **2× on 1080p, 4× on 4K**, every art pixel the same size.
- `stretch/aspect = expand`: a screen of another shape shows a bit more of the game instead of black bars: a 20:9 phone at 2× is 1200 × 540, a 16:10 monitor 960 × 600. Layouts must follow the real size (`get_viewport_rect()`, `size_changed`): the HUD and the board do.
- **Desktop**: starts **fullscreen** (`window/size/mode = 3`), because a window with a title bar can't be a full 1920 × 1080 on a 1080p monitor and would drop to 1×. **F11 / Alt+Enter** (action `toggle_fullscreen`, autoload `Settings`) switch to a window of the biggest whole multiple of 960 × 540 that fits the monitor, and back. **Android**: always fullscreen, landscape either way up (`window/handheld/orientation = 4`); turn on Immersive Mode in the Android export preset.
- **From the editor**: Godot runs the game **embedded in the Game tab** by default, where it can't go fullscreen or grow: turn off "Embed Game on Next Play" in the Game tab to test this (or run an export).
- The camera is at zoom 1: one creature pixel = one game pixel, and the UI is drawn at the same density: **every size below is the size to draw at, 1:1** (a 112 × 160 card on a 112 × 160 canvas). At 2× it shows as 224 × 320 on a 1080p screen.
- **Board tiles**: `BattleScene.cell_size`, now **80 × 40** (the isometric diamond's box): that fits maps up to about 7 × 7 between the top bar and the cards. Draw tile art at that size.
- Import settings: Godot's defaults for this project already use nearest filtering. Keep mipmaps off.

## Where the art goes
A **`BattleUISkin`** resource (`core/battle/view/ui/battle_ui_skin.gd`) holds every slot. Create one (FileSystem → New Resource → BattleUISkin), fill the slots you have art for, and set it on the **BattleScene** node's `ui_skin` export. Empty slots stay placeholders.

## Layout (960 × 540; wider or taller screens add room at the sides / middle)
```
y 0   ┌────────────────────────────────────────────────────────────┐
      │ ▼ Creature Info     ●──●──●──●──●──●──●──●     Battle Log ▼ │  top bar, 48 tall
y 48  ├────────────────────────────────────────────────────────────┤
      │ [info panel 320×250]       Turn 3 - YOU    [log panel 320×250] (dropdowns)
      │                           (board, top at y 150)
      │                        hint line (y ≈ 522)
y 548 │  Move                                            Attack
      │  ┌───┐┌───┐┌───┐          Cards 0/2          ┌───┐┌───┐┌───┐
      │  │   ││   ││   │            (flame)          │   ││   ││   │
      │  │   ││   ││   │          [End Turn]         │   ││   ││   │
y 768 └────────────────────────────────────────────────────────────┘
       x 40 ─ hand 400 ─ 440                  640 ─ hand 400 ─ 1040
```
Constants to tweak are at the top of `battle_hud.gd` (`BAR_HEIGHT`, `HAND_WIDTH`, `HAND_HEIGHT`, `END_TURN_SIZE`...) and `card_hand.gd` (lift on hover/selection, arc, gap).

## The pieces
| Piece | Skin slot | Size (px) | Notes |
|---|---|---|---|
| UI frame | `frame_texture` (+ `frame_margins`, `frame_padding`, `frame_text_color`) | any (now 36 × 36) | **One 9-slice for every box**: top bar (1080 × 48), dropdown panels, result panel and **tooltips**. Corners stay as drawn, edges and centre stretch: keep all shading inside the margins (left, top, right, bottom; 10, 11, 8, 12 for `nine_slice.ase`). Text on it uses `frame_text_color`. |
| Top bar | `top_bar` (StyleBox, optional) | 1080 × 48 | Only if the bar should differ from the shared frame. Keep the centre ~480 px calm: the turn queue sits there. |
| Dropdown tabs | (text for now) | 240 × 48 each | "▼ Creature Info" / "Battle Log ▼". The arrow flips when open. An arrow icon (12 × 12 or 16 × 16) can come later. |
| Dropdown panels | `panel` (StyleBox, optional) | 320 × 250 | Only if the panels should differ from the shared frame. Also used by the end-of-battle result panel (320 × 140). |
| Tooltips | `tooltip` (StyleBox, optional) | fits the text | Only if tooltips should differ from the shared frame (Godot's `TooltipPanel` theme type). |
| Queue marker, you | `queue_you` | 16 × 16 | Mockup: green. Could later become a tiny head icon of your creature. |
| Queue marker, enemy | `queue_enemy` | 16 × 16 | Mockup: red. |
| Queue "now" ring | `queue_current` | 24 × 24 | Drawn **under** the first marker (the turn happening now): a ring or glow that frames a 16 × 16 marker. |
| Queue line | (drawn) | 2 px tall | Drawn in code between the first and last marker; can become a texture later. |
| Move card frame | `card_move` | 112 × 160 | The whole card. Text is drawn on top (see the card layout below). |
| Attack card frame | `card_attack` | 112 × 160 | Same layout, other colours. |
| Selected card | `card_selected` | 112 × 160 | Mostly transparent: an outline / glow drawn over the selected card. |
| Grit button | `flame_outline`, `flame_outline_hover`, `flame_outline_broken`, `flame_levels`, `flame_gain`, `flame_break`, `flame_mend`, `flame_fps` | 144 × 144 frames | Layers, animations and their state machine: see [[Grit Button]]. Strips of square frames, played at `flame_fps`. |
| End Turn button | (Godot button for now) | 140 × 44 | Needs 4 states: normal, hover, pressed, disabled. The natural fit is a `Theme` with 4 `StyleBoxTexture`s (9-slice, e.g. 24 × 24 with 8 px margins). Not in the skin yet. |
| Font | `font` | — | A pixel font used at its native size (e.g. 8 or 16 px tall glyphs). Text sizes in use: 10 (card text, queue letters), 13–14 (titles, hint), 16–18 (tabs, End Turn), 24 (result). With a pixel font these should become multiples of its native size. |

### Card layout (112 × 160)
Where the code draws text on the card today. Design the frame around these areas, or tell me your layout and I'll move the text:
```
 0,0 ┌──────────────────────┐
     │ 4,4   title band     │  name, 13 px text, baseline y 19 (band 104 × 20)
     │ 8,28 ┌────────────┐  │  art window 96 × 52 (empty for now; card art later)
     │      │            │ ⓒ│  cooldown badge 20 × 20 at (86, 30), shown when > 0
     │      └────────────┘  │
     │ 8,96  kind           │  "Move" / "Attack, area", 10 px
     │ 8,112 effect text    │  up to 4 lines, 10 px, width 96
     │                      │
     └──────────────────────┘ 112,160
```
- Not playable: the card is darkened in code (no extra art needed).
- Hover: the card rises 24 px; selected: 32 px (it stays up).

### Optional / later
- **Focused flame**: today the flame flickers in code when Focused. An animated overlay (e.g. 4 frames of 64 × 80) would look better.
- **Card art**: a 96 × 52 picture per card in the art window. That would need a `BattleCard.art` field; ask when you want it.
- **Card back** (112 × 160), if cards should ever be shown face down (enemy hands, draw animations).
- **Status icons** in the creature info panel (`StatusEffect.icon` already exists; 16 × 16 fits the panel's text lines).
- **Hand tilt**: `CardHand.fan_degrees` tilts the cards like the mockup, but rotated pixel art gets jagged edges, so it's 0. If you want the tilt, the cleanest pixel-art way is to **draw** the tilted cards (one frame per position) rather than rotate them in code.

## Code map
- `core/battle/view/battle_hud.gd`: layout and the API the scene uses (`set_turn_queue`, `set_cards`, `set_grit`, `set_unit_info`, `add_log`...). Hotkeys **I** (creature info) and **L** (log).
- `core/battle/view/ui/`: `turn_queue.gd`, `card_view.gd`, `card_hand.gd`, `grit_flame.gd`, `dropdown_panel.gd`, `battle_ui_skin.gd`.