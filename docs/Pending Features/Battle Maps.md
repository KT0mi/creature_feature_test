---
tags: [battle-system, pending]
created: 2026-11-15
status: implemented, with a map editor in the creature tools plugin (branch claude/map-paint-tool)
---
# Battle Maps

Pending feature, needs [[Terrain]].

## Implemented (Dec 2026)
`BattleMap` (`core/battle/map/battle_map.gd`), library `res://creatures/maps/`:
```
id, name, biome, weight
rows = [".....",          # one string per row, one TerrainDef symbol per cell
        ".#.o.",          # any size: the longest row x the number of rows
        ...]
spawns_team_0 / spawns_team_1: Array[Vector2i]   # in team order
```
- `BattleRules.new_battle(a, b, seed, names_a, names_b, map, PartRegistry.map_terrain(map))`; no map = the plain 5×5 board as before.
- The battle scene uses its `map` export, else `PartRegistry.random_map(seed)` (by weight, deterministic). The board view draws any size, centred.
- The registry warns about unknown symbols and spawns off the board or on rock/holes.
- Balance: `balance_sim.gd -- --map random` (or a map id) adds a **MAPS** table (battles, first-team win rate, draws, rounds per map).
- Maps so far: Meadow (grass), Quarry (rocks, holes), Thorn Hollow (brambles around a hole, grass), Ravine (6×4). The board has room on screen for about 5×5 (or 6×4) at the current tile size.

## Idea
A battle is fought on a **map**: the 5×5 board with a terrain in each cell, chosen per battle (e.g. by the roguelike's current area).

## Proposed model
```
BattleMap (Resource, res://creatures/maps/)
	@export var id: StringName
	@export var biome: StringName            # e.g. "swamp", "volcano"
	@export var terrain: Array[StringName]   # 25 terrain ids, row by row
	@export var spawn_team_0: Array[Vector2i]
	@export var spawn_team_1: Array[Vector2i]
	@export var weight: float = 1.0          # for random picking per biome
```
- `BattleRules.new_battle(..., map)` places units on the map's spawn cells instead of the fixed columns.
- Deterministic like everything else: the map is chosen from the battle seed.

## Biomes
`Biome` (`core/battle/terrain/map/biome.gd`), library `res://creatures/biomes/` (the registry checks ids): what a place looks and sounds like around the board.
- `background` (a picture covering the screen) or `background_colors` (the scrolling checker's two colours), `music` (looped during battles there); more biome-wide things can go here later (ambient tint, weather, which creatures appear).
- `BattleMap.biome` points to one; terrains can have a look per biome (`TerrainDef.biome_tiles`, see [[Terrain]]).
- Biomes so far: **Grassland** (the pink checker; Meadow) and **Mountains** (an example, grey-blue checker; Ravine).

## Tools
**Map editor (implemented)**: select a map `.tres` and a panel appears on top of the inspector (`addons/creature_tools/map/`):
- tool buttons: one per terrain (its symbol, name, colour; hover for its description), then **Spawn A** / **Spawn B**;
- the grid, top-down: **left click / drag** paints the tool's terrain, **right click / drag** paints plain; with a spawn tool, left click adds a spawn (the next creature of that team starts there) or removes it, right click removes any spawn; a cell is never both teams' spawn;
- **Size** (up to 12 × 12): rows are padded with plain or cut, spawns off the board are dropped;
- warnings (unknown symbols, spawns off the board or on rock / holes, a team without spawns) and an **isometric preview** drawn by the battle's own `BoardView` (spawns labelled A1… / B1…);
- every stroke, and every resize, is one undo step (Ctrl+Z).

Originally planned:
- A **map paint tool** in the Creature Tools plugin: click cells to paint terrain, preview spawns. The part editor's canvas (zoom, grid, click/drag) can be reused.

## Balance
- The balance script ([[AI and Balance Testing]]) should run on several maps and report per-map results (first-team win rate per map, draws…).
