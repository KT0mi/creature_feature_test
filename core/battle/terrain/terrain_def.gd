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
## How this terrain looks (TerrainTiles: tile / 9-piece autotile / variants
## / placeholder colour): the default, used in any biome without its own.
@export var tiles: TerrainTiles
## Its look in particular biomes: Biome -> TerrainTiles (a plain in the
## mountains isn't a plain in the grassland). Biomes not listed use `tiles`.
@export var biome_tiles: Dictionary[Biome, TerrainTiles] = {}
## Terrain ids this one joins up with, besides itself (e.g. a "deep hole"
## joining "hole"), for autotiling. Off the board never joins.
@export var connects_with: Array[StringName] = []
@export_group("")


## This terrain's look in `biome`: its own entry in biome_tiles (matched by
## the resource, or by id in case the biome was loaded twice), else the
## default `tiles` (null if there's none).
func tiles_for(biome: Biome) -> TerrainTiles:
	if biome != null:
		if biome_tiles.has(biome):
			return biome_tiles[biome]
		for b in biome_tiles:
			if b != null and b.id == biome.id:
				return biome_tiles[b]
	return tiles


## The colour that stands for this terrain in `biome` (its look's
## placeholder colour), for tools and lists: grey if it has no look.
func color_for(biome: Biome) -> Color:
	var look := tiles_for(biome)
	return look.color if look else Color(0.5, 0.5, 0.5)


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
