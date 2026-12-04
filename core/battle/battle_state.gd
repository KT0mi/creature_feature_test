@tool
##Data about a battle in progress.
class_name BattleState
extends  RefCounted

##All units in a fixed order
var units: Array[BattleUnit] = []

## Team of the unit whose turn it is.
var active_team: int = 0

var round: int = 1

##Team that took first turn
var first_team: int = 0

##-1 while fighting, else the winning team; -2 = draw (after MAX_ROUNDS).
var winner: int = -1

## ACTIVE_TIME only:
## Index of the unit whose turn it is (-1 before the battle starts).
var active_unit: int = -1
## The battle clock: the tick the current turn started at.
var clock: int = 0
## Per unit (same index as `units`): the tick of its next turn.
var next_turn_at: Array[int] = []
## Per unit: a seeded random number, last tie-breaker when two units are
## due at the same tick with the same build (keeps replays exact).
var tiebreak: Array[int] = []
## Unit turns taken so far (rounds are counted from this).
var turns_taken: int = 0

## Board size in cells (the map's), Grid.SIZE x Grid.SIZE without a map.
var size := Vector2i(Grid.SIZE, Grid.SIZE)
## The terrain of every cell, row by row (index y * size.x + x). Empty =
## all plain (a battle without a map). Shared by clones: replace the whole
## array (or one entry of a duplicate) to change terrain, never edit a
## TerrainDef.
var terrain: Array[TerrainDef] = []
## Cells whose terrain has a behaviour (reacts to events, e.g. brambles):
## cell -> StatusInstance (on_cell, no source). Only these get events.
var terrain_instances: Dictionary = {}

## Statuses placed on cells (traps, burning ground...): cell (Vector2i) ->
## Array[StatusInstance]. Cells without any aren't in the dictionary.
var cell_statuses: Dictionary = {}

##Every event so far
var battle_log: Array[BattleEvent] = []

##The battle's only source of randomness (seeded).
var rng := RandomNumberGenerator.new()

func is_over() -> bool:
	return winner != -1

## Sets the board: its size and the terrain of every cell, row by row
## (`cells` may be empty: all plain).
func set_terrain(p_size: Vector2i, cells: Array[TerrainDef]) -> void:
	size = p_size
	terrain = cells
	terrain_instances.clear()
	for i in terrain.size():
		var t := terrain[i]
		if t != null and t.has_behaviour():
			var cell := Vector2i(i % size.x, i / size.x)
			var inst := StatusInstance.new(t, 1, null)
			inst.on_cell = true
			inst.cell = cell
			terrain_instances[cell] = inst


## True if `cell` is on the board.
func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


## The terrain of `cell`, or null for plain ground (no map, or no terrain
## given there). Off the board: null too (callers check in_bounds first).
func terrain_at(cell: Vector2i) -> TerrainDef:
	if terrain.is_empty() or not in_bounds(cell):
		return null
	return terrain[cell.y * size.x + cell.x]


## Can `viewer_team` see `other`? Always its own side; an enemy unless it
## stands on terrain that hides it (tall grass) with none of the viewer's
## units within that terrain's reveal_distance. Dead units are "seen".
## `positions` (unit -> cell, optional) overrides where units are: the
## battle view uses it while replaying moves, when the views aren't where
## the units ended up yet.
func can_see(viewer_team: int, other: BattleUnit, positions: Dictionary = {}) -> bool:
	if other.team == viewer_team or not other.is_alive() or other.revealed:
		return true  # its own side, the dead, and creatures that gave themselves away
	var at: Vector2i = positions.get(other, other.position)
	var t := terrain_at(at)
	if t == null or not t.hides_occupant:
		return true
	for u in units:
		if u.team == viewer_team and u.is_alive():
			var pos: Vector2i = positions.get(u, u.position)
			var d := (pos - at).abs()
			if d.x + d.y <= t.reveal_distance:
				return true
	return false

## Statuses on `cell` (empty array if none). Don't modify the result.
func statuses_at(cell: Vector2i) -> Array:
	return cell_statuses.get(cell, [])


## Cell statuses a unit of `viewer_team` can see: everything placed by its
## own team; for the other team's, SHOWN and HIDDEN_DETAILS ones (the view
## shows only "something is there" for the latter). HIDDEN ones (traps)
## are left out.
func cell_statuses_visible_to(cell: Vector2i, viewer_team: int) -> Array[StatusInstance]:
	var out: Array[StatusInstance] = []
	for inst in statuses_at(cell):
		var placer: BattleUnit = inst.source
		if (placer != null and placer.team == viewer_team) \
				or inst.status.reveal != StatusEffect.Reveal.HIDDEN:
			out.append(inst)
	return out


## Cells that hold statuses, in a fixed order (row by row), so they react
## in the same order every time.
func status_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(cell_statuses.keys())
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return cells


## The living unit on `cell`, or null. Units marked `absent` (hidden
## enemies in an AI's simulation) are ignored.
func unit_at(cell: Vector2i) -> BattleUnit:
	for u in units:
		if u.is_alive() and u.position == cell and not u.absent:
			return u
	return null


func living(team: int) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u in units:
		if u.team == team and u.is_alive():
			out.append(u)
	return out


## Independent copy: units, statuses (sources remapped to the copied
## units), cooldowns, RNG position. Profiles and cards are shared (they're
## read-only during a battle). The log isn't copied.
func clone() -> BattleState:
	var copy := BattleState.new()
	copy.active_team = active_team
	copy.round = round
	copy.first_team = first_team
	copy.active_unit = active_unit
	copy.clock = clock
	copy.next_turn_at = next_turn_at.duplicate()
	copy.tiebreak = tiebreak.duplicate()
	copy.turns_taken = turns_taken
	copy.winner = winner
	copy.rng.seed = rng.seed
	copy.rng.state = rng.state
	copy.size = size
	copy.terrain = terrain  # shared: terrain is replaced, never edited
	for cell in terrain_instances:
		var t: StatusInstance = terrain_instances[cell]
		var c := StatusInstance.new(t.status, t.count, null)
		c.on_cell = true
		c.cell = cell
		copy.terrain_instances[cell] = c
	var mapping := {}
	for u in units:
		var c := BattleUnit.new(u.profile, u.team)
		c.display_name = u.display_name
		c.position = u.position
		c.facing = u.facing
		c.hp = u.hp
		c.grit = u.grit
		c.grit_used_this_turn = u.grit_used_this_turn
		c.cooldowns = u.cooldowns.duplicate()
		c.played_this_turn = u.played_this_turn.duplicate()
		c.absent = u.absent
		c.revealed = u.revealed
		c.guessed = u.guessed
		c.candidates = u.candidates.duplicate()
		copy.units.append(c)
		mapping[u] = c
	for i in units.size():
		for s in units[i].statuses:
			copy.units[i].statuses.append(StatusInstance.new(s.status, s.count, mapping.get(s.source)))
	for cell in cell_statuses:
		var list: Array[StatusInstance] = []
		for s in cell_statuses[cell]:
			var c := StatusInstance.new(s.status, s.count, mapping.get(s.source))
			c.on_cell = true
			c.cell = cell
			list.append(c)
		copy.cell_statuses[cell] = list
	return copy
