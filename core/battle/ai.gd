@tool
## Plays turns for a team, using only the public rules (legal_actions,
## apply, clone), exactly like a player would.
##
##   RANDOM  picks random legal actions (baseline for balance tests).
##   GREEDY  for each card slot of the turn, simulates every legal action on
##           a clone of the battle, scores the result, and plays the best
##           one, or stops if nothing beats doing nothing. (One step at a
##           time, not every 2-card combination: much faster, still decent.)
##
## Note: simulating on a clone means the AI "sees" hidden reactions. Fine
## for now; a fairer AI would ignore statuses it can't see.
class_name BattleAI
extends RefCounted

enum Mode { RANDOM, GREEDY }

const GRIT_VALUE := 2.0
## wants_guard(): an enemy this close (cells, without diagonals) may attack
## next turn, so guarding is worth it. Roughly one move + one attack.
const GUARD_DISTANCE := 3

var mode: Mode
var rng := RandomNumberGenerator.new()


func _init(p_mode: Mode = Mode.GREEDY, seed: int = 0) -> void:
	mode = p_mode
	rng.seed = seed


## Plays the active team's whole turn (every living unit, up to 2 cards
## each), then ends the turn.
func play_turn(rules: BattleRules) -> void:
	var team := rules.state.active_team
	for i in rules.state.units.size():
		var u := rules.state.units[i]
		if u.team == team and u.is_alive():
			play_unit(rules, i)
	if not rules.state.is_over():
		var active := rules.state.active_unit
		if wants_guard(rules, active):
			rules.focus(active)  # ending the turn Focused = Guarded
		rules.end_turn()


## Plays up to 2 cards for one unit. Returns the actions taken.
func play_unit(rules: BattleRules, unit_index: int) -> Array[BattleAction]:
	var taken: Array[BattleAction] = []
	for i in CombatRules.MAX_CARDS_PER_TURN:
		if rules.state.is_over():
			break
		var options := rules.legal_actions(unit_index)
		if options.is_empty():
			break
		var choice := _choose(rules, unit_index, options)
		if choice == null:
			break  # doing nothing scored best
		rules.apply(choice)
		taken.append(choice)
	return taken

## The action the AI would play next for unit `unit_index`, or null if it
## would stop (no options, or doing nothing scores best). Doesn't apply it:
## the battle scene applies it itself so it can animate each action.
func choose_action(rules: BattleRules, unit_index: int) -> BattleAction:
	var options := rules.legal_actions(unit_index)
	if options.is_empty():
		return null
	return _choose(rules, unit_index, options)


func _choose(rules: BattleRules, unit_index: int, options: Array[BattleAction]) -> BattleAction:
	if mode == Mode.RANDOM:
		return options[rng.randi_range(0, options.size() - 1)]
	var team := rules.state.units[unit_index].team
	var best: BattleAction = null
	# Baseline: doing nothing, scored with the same knowledge as the options.
	var best_score := score(_believed(rules, team).state, team)
	# Every action is also tried WITH grit (Focused for that action), if
	# the unit can spend some: the simulation shows what the edge is worth.
	if rules.can_focus(unit_index):
		var with_grit: Array[BattleAction] = []
		for option in options:
			var g := BattleAction.new(option.unit_index, option.slot, option.target)
			g.use_grit = true
			with_grit.append(g)
		options = options.duplicate()  # don't modify the caller's array
		options.append_array(with_grit)
	for option in options:
		var sim := _believed(rules, team)
		# Expected values instead of rolls: the clone has the same RNG
		# position, so real rolls would let the AI foresee misses/crits.
		sim.luck = BattleRules.Luck.EXPECTED
		sim.apply(option)
		var s := score(sim.state, team)
		if s > best_score + 0.001:
			best_score = s
			best = option
	return best

## Should unit `unit_index` spend grit before ending its turn (so it ends
## the turn Focused and becomes Guarded)? A cheap rule instead of a
## simulation of the enemy's turn: only if it can, an enemy is close
## enough to attack it next turn (GUARD_DISTANCE cells), and it can spare
## the grit (at least 2) or is badly hurt (below half HP).
func wants_guard(rules: BattleRules, unit_index: int) -> bool:
	if mode == Mode.RANDOM or not rules.can_focus(unit_index):
		return false
	var u := rules.state.units[unit_index]
	var nearest := _nearest_enemy(rules.state, u)
	if nearest == null:
		return false
	var d := nearest.position - u.position
	if absi(d.x) + absi(d.y) > GUARD_DISTANCE:
		return false
	return u.grit >= 2 or u.hp * 2 < u.profile.hp


## How good `state` is for `team`. Higher = better.
##   + own HP, - enemy HP (enemy HP weighs a bit more: be aggressive)
##   +/- 20 per living unit (kills matter most)
##   - small penalty per cell of distance to the nearest enemy (approach)
##   + small bonus for facing the nearest enemy and for armed reactions
static func score(state: BattleState, team: int) -> float:
	if state.winner == team:
		return 10000.0
	if state.winner != -1 and state.winner != -2:
		return -10000.0
	var s := 0.0
	for u in state.units:
		if not u.is_alive():
			continue
		if u.team == team:
			s += u.hp + 20.0 + u.grit * GRIT_VALUE
			if u.has_reaction_ready():
				s += 0.5
			# Approach: steps to the nearest enemy it can see, walking around
			# rocks and holes; with none in sight (hidden in the grass), head
			# for the middle of the board to find them.
			var steps := _walk_distances(state, u)
			var nearest := _nearest_enemy(state, u, steps)
			var goal := nearest.position if nearest != null else Vector2i(state.size / 2)
			s -= 0.1 * _steps_to(steps, u.position, goal)
			if nearest != null and Grid.facing_of(nearest.position - u.position) == u.facing:
				s += 0.05
		else:
			s -= u.hp * 1.2 + 20.0
	return s


## What `team` believes the battle is: a copy where the enemies it can't
## see (hidden in tall grass) are ABSENT, so the AI can't aim at them,
## walk around them or be drawn towards them. It only knows what a player
## in its place would. (One leak remains: its legal moves come from the
## real battle, so a cell holding a hidden enemy isn't offered as a move.)
static func _believed(rules: BattleRules, team: int) -> BattleRules:
	var sim := rules.clone()
	for u in sim.state.units:
		if not sim.state.can_see(team, u):
			u.absent = true
	return sim


## Steps `u` needs to walk to each cell of the board (cell -> steps),
## around terrain it can't cross (rocks; holes unless it's airborne).
## Other units don't block (they move). A breadth-first search: the board
## is small, and the AI only scores a handful of options.
static func _walk_distances(state: BattleState, u: BattleUnit) -> Dictionary:
	var airborne := u.is_airborne()
	var dist := {u.position: 0}
	var queue: Array[Vector2i] = [u.position]
	var i := 0
	while i < queue.size():
		var cell := queue[i]
		i += 1
		for step in Grid.STEPS:
			var next: Vector2i = cell + step
			if dist.has(next) or not state.in_bounds(next):
				continue
			var t := state.terrain_at(next)
			if t != null and not t.standable(airborne):
				continue
			dist[next] = dist[cell] + 1
			queue.append(next)
	return dist


## Steps from `from` to `goal` in `steps` (from _walk_distances). A goal it
## can't walk to (a unit across a hole...) counts as its straight-line
## distance plus a penalty, so it still prefers getting closer.
static func _steps_to(steps: Dictionary, from: Vector2i, goal: Vector2i) -> int:
	if steps.has(goal):
		return steps[goal]
	# Next best: the closest reachable cell next to the goal.
	var best := -1
	for step in Grid.STEPS:
		var c: Vector2i = goal + step
		if steps.has(c) and (best == -1 or steps[c] + 1 < best):
			best = steps[c] + 1
	if best != -1:
		return best
	return absi(goal.x - from.x) + absi(goal.y - from.y) + 10


## The closest enemy of `u` that `u`'s team can see (not absent, not
## hidden), or null. Distance in walking steps if `steps` is given
## (see _walk_distances), else in a straight line.
static func _nearest_enemy(state: BattleState, u: BattleUnit, steps: Dictionary = {}) -> BattleUnit:
	var best: BattleUnit = null
	var best_d := 1 << 30
	for other in state.units:
		if other.is_alive() and other.team != u.team and not other.absent \
				and state.can_see(u.team, other):
			var d := _steps_to(steps, u.position, other.position) if not steps.is_empty() \
				else absi(other.position.x - u.position.x) + absi(other.position.y - u.position.y)
			if d < best_d:
				best_d = d
				best = other
	return best
