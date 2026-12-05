@tool
## A kind of ground a board cell is made of: plain, rock, hole, tall grass,
## brambles... Every cell of a battle has exactly one (BattleState.terrain).
##
## Terrain = a STATUS for its behaviour + plain FIELDS for its properties:
##   BEHAVIOUR  it extends StatusEffect, so a script can override
##              reacts_to() / react() like any status (brambles hurt whoever
##              steps in). Events are offered to the terrain of every cell
##              that has a behaviour, after unit and cell statuses; `owner`
##              is null and `instance.cell` is the cell.
##   PROPERTIES things the rules must know IN ADVANCE (paths, legal
##              targets, pushes, the AI, visibility), so they're fields the
##              rules read directly, never reactions.
##
## Lives as a .tres in res://creatures/terrain/ (any sub-folders). Maps
## (BattleMap) are written with each terrain's one-character `symbol`.
class_name TerrainDef
extends StatusEffect

## What a cell of this terrain lets through.
enum Ground {
	OPEN,  ## anyone can walk on it and stand on it (plain, grass, brambles)
	HOLE,  ## nothing on the ground: walking units can't enter it, jumps
		   ## can't land in it; airborne units (Flying) cross it and may
		   ## hover over it. Pushed into it: a collision at its edge.
	WALL,  ## nothing enters it, not even airborne units (rock): like the
		   ## board's edge, pushes collide with it
}

## One character used for this terrain in BattleMap.rows ("." plain, "#"
## rock...). Must be unique among terrains.
@export var symbol: String = "."
@export var ground: Ground = Ground.OPEN
## A unit pushed into this cell (HOLE / WALL) takes collision damage x
## this (a hole: 2, a rock: 1). A unit that FALLS into a hole (loses Flying
## over it) takes the same.
@export var collision_multiplier: float = 1.0
## Hides whoever stands here (tall grass): enemies don't see it unless one
## of them is within `reveal_distance` cells (without diagonals; 1 = the 4
## cells around it).
@export var hides_occupant: bool = false
@export_range(0, 5) var reveal_distance: int = 1

@export_group("Board view")
## Drawn on the cell (one cell's size, the board's diamond). Optional;
## `autotile` replaces it.
@export var tile: Texture2D
## AUTOTILE sheet: 9 pieces in a 3 x 3 grid, each piece one cell big (or
## taller, then drawn bottom-aligned), placed where it shows on the cell:
##     [ NW side     ][ top corner    ][ NE side     ]
##     [ left corner ][ base          ][ right corner ]
##     [ SW side     ][ bottom corner ][ SE side     ]
## Every cell draws the BASE (what's seamless between joined cells, e.g. a
## pit's darkness), then each SIDE whose neighbour doesn't join it (a pit's
## wall or rim there), then each CORNER where both sides around it join
## but the diagonal cell doesn't (fills that notch). So joined cells look
## like one piece, whatever their shape. Empty pieces draw nothing.
@export var autotile: Texture2D
## Terrain ids this one joins up with, besides itself (e.g. a "deep hole"
## joining "hole"). Out of the board never joins.
@export var connects_with: Array[StringName] = []
## Placeholder colour of the cell while there's no tile art.
@export var color: Color = Color(0.33, 0.36, 0.42)
@export_group("")


## Does a cell of this terrain join up with a neighbour of `other` (same
## terrain, or listed in connects_with)?
func connects_to(other: TerrainDef) -> bool:
	return other != null and (other == self or other.id == id or connects_with.has(other.id))


## True if this terrain reacts to events (a script overrides reacts_to),
## so the rules only offer events to cells that need them.
func has_behaviour() -> bool:
	return get_script() != TerrainDef


## Can a unit stand on this terrain? `airborne`: it's flying.
func standable(airborne: bool) -> bool:
	match ground:
		Ground.WALL:
			return false
		Ground.HOLE:
			return airborne
	return true
