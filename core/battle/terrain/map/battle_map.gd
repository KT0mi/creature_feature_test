@tool
## A battle map: its size, the terrain of every cell and where each team's
## creatures start. Lives as a .tres in res://creatures/maps/.
##
## The terrain is written as text, one string per row, one character per
## cell, using each TerrainDef's `symbol` (see res://creatures/terrain/):
##   rows = [".....",
##           ".#..g",
##           "..o.g",
##           ".b...",
##           "....."]
## Row 0 is the top row (y = 0), character 0 the left cell (x = 0), as in
## Grid. Unknown symbols (or missing cells) are plain.
##
## Spawns: one cell per creature, in team order (the first creature of team
## 0 starts on spawns_team_0[0]...). Team 0 faces right, team 1 left.
class_name BattleMap
extends Resource

## Stable unique id.
@export var id: StringName
@export var name: String
## Where it is (Biome, res://creatures/biomes/): the background and music
## around the board, and which look each terrain uses (its biome_tiles).
## Empty: the default look and background.
@export var biome: Biome
## Relative chance of being picked when maps are chosen at random.
@export var weight: float = 1.0
@export var rows: PackedStringArray = PackedStringArray([".....", ".....", ".....", ".....", "....."])
@export var spawns_team_0: Array[Vector2i] = [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 3)]
@export var spawns_team_1: Array[Vector2i] = [Vector2i(4, 2), Vector2i(4, 1), Vector2i(4, 3)]


## Width x height in cells: the longest row x the number of rows.
func size() -> Vector2i:
	var w := 0
	for r in rows:
		w = maxi(w, r.length())
	return Vector2i(w, rows.size())


## The terrain symbol at `cell` ("." if the row is shorter).
func symbol_at(cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[cell.y].length():
		return "."
	return rows[cell.y][cell.x]


func spawns(team: int) -> Array[Vector2i]:
	return spawns_team_0 if team == 0 else spawns_team_1


## Problems with this map, for the registry to report: spawns off the
## board or on cells nobody can stand on (needs the terrain by symbol).
func problems(terrain_by_symbol: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var s := size()
	if s.x == 0 or s.y == 0:
		out.append("has no cells")
	for team in 2:
		for cell in spawns(team):
			if cell.x < 0 or cell.y < 0 or cell.x >= s.x or cell.y >= s.y:
				out.append("team %d spawn %s is off the board" % [team, cell])
				continue
			var t: TerrainDef = terrain_by_symbol.get(symbol_at(cell))
			if t != null and not t.standable(false):
				out.append("team %d spawn %s is on '%s'" % [team, cell, t.id])
	for y in rows.size():
		for x in rows[y].length():
			if not terrain_by_symbol.has(rows[y][x]):
				out.append("unknown terrain symbol '%s' at %s" % [rows[y][x], Vector2i(x, y)])
	return out
