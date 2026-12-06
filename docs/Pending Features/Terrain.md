---
tags: [battle-system, pending]
created: 2026-11-15
status: implemented (branch claude/terrain-and-maps): ground, collisions, tall grass, brambles; occupant modifiers, blocks_lines, ends_movement not yet
---
# Terrain

Pending feature. Builds on statuses on cells ([[Statuses and Attributes#Statuses on cells (traps)]]), which exist already.

## Implemented (Dec 2026)
`TerrainDef extends StatusEffect` (`core/battle/terrain/terrain_def.gd`); the library is `res://creatures/terrain/` (the registry checks unique ids and one-character `symbol`s).

| Terrain | Symbol | Ground | Rules |
|---|---|---|---|
| Plain | `.` | OPEN | — |
| Rock | `#` | WALL | Nothing enters it (not even Flying). Pushed into it: collision damage ×1, like the board's edge. |
| Hole | `o` | HOLE | Can't be walked into; jumps can't land in it but **jump over** it. Airborne units (Flying) cross it and may hover over it. Pushed into it: stops at its edge, collision ×2. Losing Flying over it: **falls** (`FELL`), collision ×2, climbs out onto the nearest standable cell. |
| Tall grass | `g` | OPEN | `hides_occupant`: invisible to enemies unless one of them is within `reveal_distance` (1 = the 4 cells around; diagonals don't count). |
| Brambles | `b` | OPEN | Script: 2 HP lost (`lose_hp`) every time a unit steps in **on the ground** (walk, dash, jump landing, pushed in). Airborne units pass over. |
| Bridge | `=` | OPEN | Script (`TerrainBridge`): every step onto it on the ground has `fall_chance` (10%) of **falling through**: `FELL`, collision damage × `collision_multiplier`, then it climbs out **off** the bridge (nearest standable cell of other terrain); a walk stops there. Airborne units never fall. Rolled with `BattleContext.chance()`: seeded, and a grit edge (Focused / Guarded) rolls twice (≈1% at 10%). AI simulations never fall (the AI doesn't weigh the risk yet). |

- **Movement**: WALK / DASH need every cell of the path enterable (`BattleRules.can_enter`: on the board, no unit, not a wall, not a hole unless airborne); JUMP / TELEPORT only the landing cell. Walking still only takes shortest (Manhattan) paths: to get past an obstacle, step around it or jump.
- **Airborne**: `StatusEffect.airborne` (Flying has it). `STEPPED` events carry `airborne`, so terrain can ignore flyers.
- **Context tools for terrain scripts**: `ctx.chance(probability, unit)` (something happening to `unit`; seeded; its grit edge rolls twice; never in AI simulations) and `ctx.fall(unit, multiplier)` (the hole fall, usable by any terrain).
- **Behaviour**: terrain whose script overrides `reacts_to` gets events after unit and cell statuses (`BattleState.terrain_instances`, row by row).
- **Visibility**: `BattleState.can_see(viewer_team, unit)`. View: hidden enemies aren't drawn, have no hover info, odds or floating text, and their log lines are skipped; your own hidden creatures are drawn see-through.
- **Attacking reveals**: a creature that plays an attack card is `revealed` (`REVEALED` event) and seen by all until it moves by itself. Pushed or falling, it stays revealed.
- **Bumps, no leaks**: card targets and paths are planned as the mover's team knows the board (`can_enter_seen`: hidden enemies don't block), so the cells you may move to never give a hidden creature away. Walking up to one, you end next to it and simply see it; landing a jump or teleport on its cell is a **bump** (`BUMPED`): the move fails and the hidden creature is revealed.
- **AI**: see [[AI and Balance Testing#Hidden enemies]].
- **Not yet**: `blocks_lines`, `ends_movement`, `occupant_modifiers`, tile art (each terrain has a placeholder `color`; `tile` takes the art), the AI simulating `end_turn()` for end-of-turn terrain.

## Tile art, biomes and autotiling
A terrain's **behaviour** stays on its `TerrainDef`; its **look** is a `TerrainTiles` (`core/battle/terrain/terrain_tiles.gd`):
- `TerrainDef.tiles`: the default look; `TerrainDef.biome_tiles`: `Biome → TerrainTiles`, its look in particular biomes (a plain in the mountains isn't a plain in the grassland). A biome without an entry uses the default. All of a terrain's art stays together in its `.tres`.
- The board draws each terrain in the map's biome (`BattleMap.biome`, see [[Battle Maps]]).
- A `TerrainTiles` is drawn as, first match wins:
  1. **`autotile`**: a **9-piece sheet**, so cells of the same terrain **join up** (a 2×2 hole reads as one pit);
  2. **`tile`**: one picture per cell;
  3. nothing: a placeholder in its `color` (it joins up the same way as an autotile).
- **`variants`**: extra looks for the plain middle (alternatives to the sheet's base piece, or to the tile), one cell each; every cell picks one from its position (always the same, no flicker), so big areas don't look stamped.
- **Verticality**: tiles can be little **iso-cubes** (a top face, the plane units stand on, and side faces below it). `TerrainTiles.plane_center` = the pixel of the art (and of each sheet piece) at the **middle of the top face**: it goes on the cell's centre. (-1, -1) = flat art (centred, plane at the bottom). Cells are drawn back to front, so a cube's front faces show only where the cell in front of it is missing.
- **Holes draw nothing**: the front faces of the cubes behind a hole are its far wall, the cubes in front hide the near one, and the background shows at the bottom (give the hole a darker, lower tile if you want a floor). Placeholders are cubes too (`BoardView.PLACEHOLDER_DEPTH`).
- **Autotile layers**: the sheet's **top row** (NW side, top corner, NE side: the north pieces) is drawn **behind** the base (z −1), then the base, then the middle row's corners, then the **bottom row** in front.
- **Preview tool**: selecting a terrain (or a TerrainTiles) shows the **Terrain tiles** panel on top of the inspector: pick the look (default or a biome's), see the **plane** on the art (the cell's diamond where `plane_center` puts it; **click the art to set it**, undoable; **Flat** resets it), the sheet cut into its labelled pieces (empty ones marked) and the variants, warnings (sheet not 3 × 3, pieces not the cell's width) and a live preview board with test patterns (shapes, a big field, a checkerboard).

**The 9-piece sheet**: one PNG, 3 × 3 pieces, all pieces the same size, each one cell wide (the board's `cell_size`, now 128 × 64) and as tall as the art needs (a cube with 64 px faces: 128 × 128 pieces, a 384 × 384 sheet); every piece is placed by `plane_center`, like a tile. Each piece sits where it shows on the cell:
```
[ NW side     ][ top corner    ][ NE side      ]
[ left corner ][ base          ][ right corner ]
[ SW side     ][ bottom corner ][ SE side      ]
```
- **base**: always drawn: what's seamless between joined cells (a pit: the darkness; grass: the grass).
- **sides**: drawn where the neighbour across that side **doesn't** join. A pit's **back** sides (NW, NE) are its far walls going down; its **front** sides (SW, SE) only the lip of the near rim (you can't see the near wall).
- **corners**: drawn where **both** sides around the corner join but the **diagonal** cell doesn't: they fill the notch on the inside of a bend (e.g. the top corner: the end of the far wall).
- Neighbours, on the grid: NE side = (x, y−1), SE = (x+1, y), SW = (x, y+1), NW = (x−1, y); corners: top = (x−1, y−1), right = (x+1, y−1), bottom = (x+1, y+1), left = (x−1, y+1). Off the board never joins.
- `connects_with`: other terrain ids that count as "the same" (e.g. a "deep hole" joining "hole").
- Pieces you leave empty draw nothing; every combination of neighbours (256) comes out of these 9.
- The board draws back to front, so taller pieces overlap the cells behind them. The map editor's preview uses the same drawing.

## Idea
Terrain = **a status for its behavior, a tile for its properties.**

### Behavior → reactions (fits statuses as they are)
| Terrain | Reacts to | Does |
|---|---|---|
| Lava | `STEPPED` into it, `TURN_ENDED` while standing on it | `lose_hp` (not an attack) |
| Healing spring | `TURN_STARTED` while standing on it | `heal` |
| Poison swamp | `STEPPED` into it | apply Poisoned 1 |
| Brambles | `STEPPED` into it | `ctx.stop_move()` |

### Properties → plain fields the rules read directly
Things the rules must know **in advance** (pathfinding, legal targets, pushes, AI previews), so they must not be implemented as reactions:
- **passable**: walls, rocks, pits;
- **blocks lines**: a pillar stops line attacks and pushes;
- **ends movement**: mud (entering it ends a walk), known to the path search;
- **occupant modifiers**: cover / high ground, e.g. def +1 for whoever stands there;
- **tile**: what the board view draws.

## Proposed model
```
TerrainDef extends StatusEffect      # inherits reacts_to/react, reveal, power…
	@export var passable := true
	@export var blocks_lines := false
	@export var ends_movement := false
	@export var occupant_modifiers: PartStats
	@export var tile: Texture2D

Cell (in BattleState)
	terrain: TerrainDef                # exactly one, default "plain"
	statuses: Array[StatusInstance]    # any number: traps, fire… (exists already)
```
- **Two layers per cell**: terrain is the base layer, one per cell, never removed, only **replaced** (fire turns grass into ash). Cell statuses (traps…) sit on top.
- Terrain is a **slot**, not a `permanent` flag: attributes can never be removed, terrain can change.

## What changes in the code
- `BattleState`: a terrain per cell (default plain).
- `Grid.find_path` / `BattleCard.targets` / `push`: read `passable`, `blocks_lines`, `ends_movement`.
- `BattleUnit.effective_stat`: add the occupied cell's `occupant_modifiers`.
- Event dispatch: also offer events to each cell's terrain (after unit statuses, with cell statuses).
- `tick_on`: maybe ROUND_START / ROUND_END for things that belong to no unit.
- Terrain library: `res://creatures/terrain/`, registry checks like cards and statuses.

## Things to fix with it
- **AI**: the greedy AI scores the board right after its action, so it can't see end-of-turn damage (lava, poison). It should also simulate `end_turn()` when scoring.

See also [[Battle Maps]].
