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

- **Movement**: WALK / DASH need every cell of the path enterable (`BattleRules.can_enter`: on the board, no unit, not a wall, not a hole unless airborne); JUMP / TELEPORT only the landing cell. Walking still only takes shortest (Manhattan) paths: to get past an obstacle, step around it or jump.
- **Airborne**: `StatusEffect.airborne` (Flying has it). `STEPPED` events carry `airborne`, so terrain can ignore flyers.
- **Behaviour**: terrain whose script overrides `reacts_to` gets events after unit and cell statuses (`BattleState.terrain_instances`, row by row).
- **Visibility**: `BattleState.can_see(viewer_team, unit)`. View: hidden enemies aren't drawn, have no hover info, odds or floating text, and their log lines are skipped; your own hidden creatures are drawn see-through.
- **Attacking reveals**: a creature that plays an attack card is `revealed` (`REVEALED` event) and seen by all until it moves by itself. Pushed or falling, it stays revealed.
- **Bumps, no leaks**: card targets and paths are planned as the mover's team knows the board (`can_enter_seen`: hidden enemies don't block), so the cells you may move to never give a hidden creature away. Walking up to one, you end next to it and simply see it; landing a jump or teleport on its cell is a **bump** (`BUMPED`): the move fails and the hidden creature is revealed.
- **AI**: see [[AI and Balance Testing#Hidden enemies]].
- **Not yet**: `blocks_lines`, `ends_movement`, `occupant_modifiers`, tile art (each terrain has a placeholder `color`; `tile` takes the art), the AI simulating `end_turn()` for end-of-turn terrain.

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
