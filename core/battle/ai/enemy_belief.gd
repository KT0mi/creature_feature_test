@tool
## What one team BELIEVES about enemies it can't see: for each hidden enemy,
## the cells it may be on (CANDIDATES), each with a weight (how likely).
## Only uses what a player of that team could know:
##   1. last seen    while an enemy is visible, its cell is all there is;
##   2. it moved     after each of its turns (the turn order is public), it
##                   may be anywhere its move cards (its deck is public)
##                   reach from a candidate, twice (2 cards a turn);
##   3. elimination  it can only be where it would be HIDDEN: a cell the
##                   team can see into (no grass, or an ally next to it)
##                   is dropped. This keeps the set small (one grass patch);
##   4. hit by it    if it damages one of the team's units while still
##                   unseen, it must be where one of its attack cards
##                   reaches that unit from.
## If the candidates ever run out (something the team couldn't know moved
## it, e.g. a push into the grass), they're reset to every cell where it
## would be hidden, so the belief never gets stuck.
##
## The AI owns one per team for the whole battle and calls update() before
## deciding; it reads only the NEW log events since last time.
## Units are referred to by INDEX, so the belief works on clones too.
class_name EnemyBelief
extends RefCounted

## Weight of a cell first reached by spreading, relative to the cell it was
## reached from: staying put stays likelier than any single new cell.
const SPREAD_WEIGHT := 0.5

var team: int
## unit index -> { cell (Vector2i): weight (float) }
var candidates := {}
var _read := 0  # battle_log entries already read


## Starts tracking for `p_team`. `from_start`: the battle is just starting,
## so every enemy's start cell is public and is where it is. Started later,
## the team knows nothing yet: a hidden enemy may be on any cell where it
## would be hidden (never its real cell: that would be cheating).
func _init(p_team: int, rules: BattleRules, from_start := true) -> void:
	team = p_team
	for i in rules.state.units.size():
		var u := rules.state.units[i]
		if u.team == team:
			continue
		if from_start or rules.state.can_see(team, u):
			candidates[i] = {u.position: 1.0}
		else:
			candidates[i] = {}
			_eliminate(rules.state, i)  # empty -> every cell it could hide on
	_read = rules.state.battle_log.size()


## Reads the log since last time and the board as it is now.
func update(rules: BattleRules) -> void:
	var s := rules.state
	var log := s.battle_log
	for i in range(_read, log.size()):
		var ev := log[i]
		if ev.unit == null:
			continue
		var index := s.units.find(ev.unit)
		match ev.type:
			BattleEvent.Type.TURN_ENDED:
				# Rule 2: an enemy's turn passed (public). Up to 2 cards.
				if ev.unit.team != team and candidates.has(index):
					for k in CombatRules.MAX_CARDS_PER_TURN:
						_spread(s, index)
			BattleEvent.Type.DAMAGED:
				# Rule 4: hit by an enemy we can't see.
				if ev.unit.team == team and ev.source != null and ev.source.team != team:
					var src := s.units.find(ev.source)
					if candidates.has(src) and not s.can_see(team, ev.source):
						_narrow_to_attackers(s, src, ev.unit.position)
	_read = log.size()
	for index in candidates.keys():
		var u := s.units[index]
		if not u.is_alive():
			candidates.erase(index)
		elif s.can_see(team, u):
			candidates[index] = {u.position: 1.0}  # rule 1
		else:
			_eliminate(s, index)  # rule 3


## The candidates of unit `index` (empty if it's dead or unknown), likeliest
## first, ties row by row (deterministic: replays stay exact).
func cells_of(index: int) -> Array[Vector2i]:
	var weights: Dictionary = candidates.get(index, {})
	var out: Array[Vector2i] = []
	out.assign(weights.keys())
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if weights[a] != weights[b]:
			return weights[a] > weights[b]
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


## Probability of each candidate of unit `index` (weights normalised).
func probability(index: int, cell: Vector2i) -> float:
	var weights: Dictionary = candidates.get(index, {})
	var total := 0.0
	for w in weights.values():
		total += w
	return weights.get(cell, 0.0) / total if total > 0.0 else 0.0


## Indices of enemies the team can't see right now (that it has beliefs
## about), in unit order.
func hidden_units(rules: BattleRules) -> Array[int]:
	var out: Array[int] = []
	var keys: Array = candidates.keys()
	keys.sort()
	for index in keys:
		var u := rules.state.units[index]
		if u.is_alive() and not rules.state.can_see(team, u):
			out.append(index)
	return out


# --------------------------------------------------------------- rules 2-4

## Rule 2: every cell a move card of the unit can reach from a candidate
## (any facing: it's unknown; paths aren't checked, so this may include a
## few cells it couldn't really reach, never miss one it could).
func _spread(s: BattleState, index: int) -> void:
	var u := s.units[index]
	var weights: Dictionary = candidates[index]
	var grown := weights.duplicate()
	for cell in weights:
		for card in u.deck():
			if card.kind != BattleCard.Kind.MOVE or card.move_effect() == null:
				continue
			for offset in card.pattern:
				for facing in 4:
					var to: Vector2i = cell + Grid.rotate(offset, facing)
					if _standable(s, u, to):
						grown[to] = maxf(grown.get(to, 0.0), weights[cell] * SPREAD_WEIGHT)
	candidates[index] = grown


## Rule 3: only cells where the unit would be hidden from the team (and
## that nobody the team can see stands on). Reset if none is left.
func _eliminate(s: BattleState, index: int) -> void:
	var u := s.units[index]
	var weights: Dictionary = candidates[index]
	var kept := {}
	for cell in weights:
		if _could_hide_at(s, u, cell):
			kept[cell] = weights[cell]
	if kept.is_empty():
		# Lost track: anywhere it could be hiding, all equally likely.
		for y in s.size.y:
			for x in s.size.x:
				var c := Vector2i(x, y)
				if _could_hide_at(s, u, c):
					kept[c] = 1.0
	candidates[index] = kept


## Rule 4: keep the candidates from which one of the unit's attack cards
## could reach `victim_cell` (any facing).
func _narrow_to_attackers(s: BattleState, index: int, victim_cell: Vector2i) -> void:
	var u := s.units[index]
	var weights: Dictionary = candidates[index]
	var kept := {}
	for cell in weights:
		for card in u.deck():
			if card.kind != BattleCard.Kind.ATTACK:
				continue
			var reach: Array[Vector2i] = []
			if card.aim == BattleCard.Aim.SELF:
				reach.append(Vector2i.ZERO)
			else:
				reach.append_array(card.pattern)
			for offset in reach:
				for facing in 4:
					var target: Vector2i = cell + Grid.rotate(offset, facing)
					for a in card.area:
						if target + Grid.rotate(a, facing) == victim_cell:
							kept[cell] = weights[cell]
	if not kept.is_empty():
		candidates[index] = kept


func _standable(s: BattleState, u: BattleUnit, cell: Vector2i) -> bool:
	if not s.in_bounds(cell):
		return false
	var t := s.terrain_at(cell)
	return t == null or t.standable(u.is_airborne())


## Could `u` be standing at `cell` without the team seeing it?
func _could_hide_at(s: BattleState, u: BattleUnit, cell: Vector2i) -> bool:
	if not _standable(s, u, cell):
		return false
	var there := s.unit_at(cell)
	if there != null and there != u and s.can_see(team, there):
		return false  # someone we can see stands there
	# Asked about a hypothetical place, so its own "revealed" doesn't count.
	var was := u.revealed
	u.revealed = false
	var hidden := not s.can_see(team, u, {u: cell})
	u.revealed = was
	return hidden
