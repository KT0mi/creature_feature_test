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
## HIDDEN ENEMIES (tall grass): the AI never uses where they really are.
## It keeps an EnemyBelief per team (cells each hidden enemy may be on,
## from public information only) and decides over up to MAX_WORLDS
## "worlds": copies of the battle with each hidden enemy placed on one of
## its likeliest cells. Each option's score is the weighted average over
## the worlds (options that can't touch any candidate cell are simulated
## once). Its score also SEARCHES: it approaches the candidate cells and
## gains a little for every candidate it rules out (seen into).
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
## Most placements of hidden enemies an option is scored over.
const MAX_WORLDS := 3
## Score per candidate cell of a hidden enemy the AI still can't see into:
## a small push to look (step next to the grass) rather than wait.
const SEARCH_WEIGHT := 0.08

var mode: Mode
var rng := RandomNumberGenerator.new()
## team -> EnemyBelief, kept for the whole battle (use ONE BattleAI per
## battle, or the beliefs start over).
var beliefs := {}
## Counters for the balance report: decisions made with hidden enemies,
## their candidate cells (sum), worlds used, option simulations run.
var stats := {"hidden_decisions": 0, "candidates": 0, "worlds": 0, "sims": 0}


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


## Starts tracking hidden enemies for `team` NOW. Call it when the battle
## starts, while every start cell is still public: a belief started later
## would begin from where the enemies really are.
func watch(rules: BattleRules, team: int) -> void:
	beliefs[team] = EnemyBelief.new(team, rules)


## The belief of `team` about hidden enemies, up to date with `rules`.
## Without watch() it starts here, knowing nothing about hidden enemies
## (any cell they could hide on).
func belief(rules: BattleRules, team: int) -> EnemyBelief:
	if not beliefs.has(team):
		beliefs[team] = EnemyBelief.new(team, rules, false)
	var b: EnemyBelief = beliefs[team]
	b.update(rules)
	return b


func _choose(rules: BattleRules, unit_index: int, options: Array[BattleAction]) -> BattleAction:
	if mode == Mode.RANDOM:
		return options[rng.randi_range(0, options.size() - 1)]
	var team := rules.state.units[unit_index].team
	var bel := belief(rules, team)
	var worlds := _worlds(rules, team, bel)
	# Every candidate cell of every hidden enemy: options that touch none of
	# them score the same in every world, so they're simulated once.
	var candidate_cells := {}
	for index in bel.hidden_units(rules):
		for c in bel.cells_of(index):
			candidate_cells[c] = true
	if not candidate_cells.is_empty():
		stats.hidden_decisions += 1
		stats.candidates += candidate_cells.size()
		stats.worlds += worlds.size()
	var best: BattleAction = null
	# Baseline: doing nothing (the same in every world).
	var best_score := score(worlds[0].rules.state, team)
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
		var everywhere := worlds.size() > 1 and _touches(rules, option, candidate_cells)
		var s := 0.0
		for w in (worlds if everywhere else [worlds[0]]):
			var sim: BattleRules = w.rules.clone()
			# Expected values instead of rolls: the clone has the same RNG
			# position, so real rolls would let the AI foresee misses/crits.
			sim.luck = BattleRules.Luck.EXPECTED
			if not sim.is_legal(option):
				continue  # (can't happen: worlds agree on what's legal)
			sim.apply(option)
			stats.sims += 1
			s += (w.weight if everywhere else 1.0) * score(sim.state, team)
		if s > best_score + 0.001:
			best_score = s
			best = option
	return best


## The worlds `team` decides over: { "rules": copy, "weight": chance }.
## Nothing hidden: just a copy of the battle. Else up to MAX_WORLDS copies,
## world k putting each hidden enemy on its k-th likeliest cell (never two
## on one cell), marked `guessed`, with all its candidates attached (the
## score uses them to approach and search). An enemy the belief has no
## cell for is `absent`. Weights = product of the placements' chances,
## normalised.
func _worlds(rules: BattleRules, team: int, bel: EnemyBelief) -> Array:
	var hidden := bel.hidden_units(rules)
	if hidden.is_empty():
		return [{"rules": rules.clone(), "weight": 1.0}]
	var count := 1
	for index in hidden:
		count = maxi(count, mini(MAX_WORLDS, bel.cells_of(index).size()))
	var worlds := []
	var total := 0.0
	for k in count:
		var sim := rules.clone()
		var weight := 1.0
		var used := {}
		for index in hidden:
			var u := sim.state.units[index]
			var cells := bel.cells_of(index)
			var pick := Vector2i(-1, -1)
			for j in cells.size():
				var c := cells[(k + j) % cells.size()]
				if not used.has(c):
					pick = c
					break
			if pick == Vector2i(-1, -1):
				u.absent = true
				continue
			used[pick] = true
			u.position = pick
			u.guessed = true
			u.candidates = cells
			weight *= bel.probability(index, pick)
		worlds.append({"rules": sim, "weight": weight})
		total += weight
	for w in worlds:
		w.weight = w.weight / total if total > 0.0 else 1.0 / worlds.size()
	return worlds


## Could `option` affect a candidate cell? An attack whose area covers one,
## or a move whose target / path crosses one (it could bump into it).
func _touches(rules: BattleRules, option: BattleAction, cells: Dictionary) -> bool:
	if cells.is_empty():
		return false
	var user := rules.state.units[option.unit_index]
	var card := user.deck()[option.slot]
	if card.kind == BattleCard.Kind.ATTACK:
		for c in card.affected_cells(rules, user, option.target):
			if cells.has(c):
				return true
		return false
	if cells.has(option.target):
		return true
	var move := card.move_effect()
	if move != null:
		var enter := func(c: Vector2i) -> bool: return rules.can_enter_seen(user, c)
		for c in Grid.find_path(user.position, option.target, move.mode, user.facing, enter):
			if cells.has(c):
				return true
	return false

## Should unit `unit_index` spend grit before ending its turn (so it ends
## the turn Focused and becomes Guarded)? A cheap rule instead of a
## simulation of the enemy's turn: only if it can, an enemy is close
## enough to attack it next turn (GUARD_DISTANCE cells), and it can spare
## the grit (at least 2) or is badly hurt (below half HP).
func wants_guard(rules: BattleRules, unit_index: int) -> bool:
	if mode == Mode.RANDOM or not rules.can_focus(unit_index):
		return false
	var u := rules.state.units[unit_index]
	# Closest threat: a visible enemy, or a cell a hidden one may be on.
	var closest := 1 << 30
	var nearest := _nearest_enemy(rules.state, u)
	if nearest != null:
		closest = absi(nearest.position.x - u.position.x) + absi(nearest.position.y - u.position.y)
	var bel := belief(rules, u.team)
	for index in bel.hidden_units(rules):
		for c in bel.cells_of(index):
			closest = mini(closest, absi(c.x - u.position.x) + absi(c.y - u.position.y))
	if closest > GUARD_DISTANCE:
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
			# Approach: walking steps (around rocks and holes) to the nearest
			# enemy it can see, or to the nearest cell a hidden enemy may be
			# on (EnemyBelief, in an AI world); knowing nothing at all, head
			# for the middle of the board.
			var steps := _walk_distances(state, u)
			var nearest := _nearest_enemy(state, u, steps)
			var dist := _steps_to(steps, u.position, nearest.position) if nearest != null else 1 << 30
			for other in state.units:
				if other.guessed and other.is_alive() and not state.can_see(team, other):
					for c in other.candidates:
						dist = mini(dist, _steps_to(steps, u.position, c))
			if dist == 1 << 30:
				dist = _steps_to(steps, u.position, Vector2i(state.size / 2))
			s -= 0.1 * dist
			if nearest != null and Grid.facing_of(nearest.position - u.position) == u.facing:
				s += 0.05
		else:
			s -= u.hp * 1.2 + 20.0
			# Search: every cell this hidden enemy may still be hiding on
			# (the team can't see into it yet) is a little worse.
			if u.guessed and not state.can_see(team, u):
				for c in u.candidates:
					if not state.can_see(team, u, {u: c}):
						s -= SEARCH_WEIGHT
	return s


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
