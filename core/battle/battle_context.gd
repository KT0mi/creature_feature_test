@tool
## The ONLY way cards and effects act on a battle.
## Cards do not affect BattleState directly but call context methods
## This way, all that cards can do is funneled through these methods
## and can therefore be recorded as events, can be logged, animated
## cancelled, reacted to, etc.
class_name BattleContext
extends RefCounted

## The target cell of the card being played right now (set by the rules
## engine). Area effects use it as the CENTER of the area, e.g.
## PushEffect AWAY_FROM_CENTER. For aim SELF cards it's the user's cell.
var action_target: Vector2i

# ------------------------------------------------------------------ queries

## The living unit on `cell`, or null.
func unit_at(_cell: Vector2i) -> BattleUnit:
	return _todo("unit_at")


## True if a and b are on different teams.
func is_enemy(a: BattleUnit, b: BattleUnit) -> bool:
	return a != null and b != null and a.team != b.team


## True if `cell` is on the board (the map's size; 5x5 without a map).
func in_bounds(cell: Vector2i) -> bool:
	return Grid.in_bounds(cell)


## The terrain of `cell`, or null for plain ground.
func terrain_at(_cell: Vector2i) -> TerrainDef:
	return null


## True if `cell` is on the board, nobody stands on it, and its terrain
## isn't a wall (rock). Says nothing about holes: see can_enter().
func is_free(cell: Vector2i) -> bool:
	return in_bounds(cell) and unit_at(cell) == null


## Can `unit` move into / stand on `cell`? Free (see is_free) and, for a
## hole, only if the unit is airborne (Flying). Paths and movement cards
## use this.
func can_enter(_unit: BattleUnit, cell: Vector2i) -> bool:
	return is_free(cell)

## Like can_enter, but as `unit`'s team KNOWS the board: enemies it can't
## see (hidden in tall grass) don't block. Card targets and path planning
## use this, so nobody learns where a hidden creature is from which cells
## they're allowed to move to; moving into one bumps it (see move()).
func can_enter_seen(unit: BattleUnit, cell: Vector2i) -> bool:
	return can_enter(unit, cell)

## Can `viewer_team` see `unit`? False for an enemy hidden in tall grass
## with none of the viewer's units close by (see BattleState.can_see).
func can_see(_viewer_team: int, _unit: BattleUnit) -> bool:
	return true


# ------------------------------------------------------------------ actions
# Each records the matching BattleEvent(s) and lets reactions respond.

## Moves `unit` to `cell` by its own movement, using `mode` (see
## Grid.MoveMode). WALK and DASH go cell by cell: each step is a STEPPED
## event that reactions answer at once, and may stop the move. Records
## MOVE_STARTED, the STEPPED events, then MOVED (where it really ended).
## `face_movement`: turn the unit towards its last step at the end.
## Returns true if it reached `cell`; false if it couldn't start (no path,
## cell taken) or was interrupted on the way.
func move(_unit: BattleUnit, _cell: Vector2i, _mode: Grid.MoveMode = Grid.MoveMode.WALK,
		_face_movement: bool = true) -> bool:
	return _todo("move")


## Asks a unit that is moving or being pushed right now to stop after the
## step it just took (for reactions such as "root", "trap: stops you").
## Does nothing if it isn't moving.
func stop_move(_unit: BattleUnit) -> void:
	_todo("stop_move")


## Turns `unit` to `facing`.
func turn(_unit: BattleUnit, _facing: Grid.Facing) -> void:
	_todo("turn")


## Pushes `unit` up to `distance` cells along `direction` (a unit step).
## Stops at the board edge or another unit (a collision).
func push(_source: BattleUnit, _unit: BattleUnit, _direction: Vector2i, _distance: int) -> void:
	_todo("push")


## `source` deals `power` damage of `type` to `target`; the rules apply the
## stats (phys_dmg vs def, spc_dmg vs res).
func damage(_source: BattleUnit, _target: BattleUnit, _power: int, _type: DamageEffect.Type) -> void:
	_todo("damage")


## `unit` gains `amount` grit (negative = spends), within 0..MAX_GRIT.
## Records GRIT_CHANGED if it changed.
func gain_grit(_unit: BattleUnit, _amount: int) -> void:
	_todo("gain_grit")

## Results of a luck roll, ordered worst to best for the roller.
const ROLL_MISS := 0
const ROLL_HIT := 1
const ROLL_CRIT := 2

## One luck roll of `source` against `target` outside an attack, e.g. a
## trap (source = who placed it) against the unit stepping in:
##   ROLL_MISS  dodged it;  ROLL_HIT  normal;  ROLL_CRIT  hits hard
##   (x CombatRules.crit_damage(source) is the usual meaning).
## Uses the normal odds (CombatRules.miss_chance / crit_chance) and grit
## edges: a Focused unit walking into a trap, or a Guarded one, gets the
## result worse for the trap. In AI simulations it always returns ROLL_HIT.
func roll_luck(_source: BattleUnit, _target: BattleUnit) -> int:
	return _todo("roll_luck")


## Something happening TO `unit` with `probability` (0..1), e.g. a bridge
## giving way under it. Seeded (replays stay exact); a grit edge on `unit`
## makes it roll twice (it happens only if both rolls say so). Never in AI
## simulations.
func chance(_probability: float, _unit: BattleUnit = null) -> bool:
	return _todo("chance")


## `unit` falls (into a hole, through a bridge): FELL, its collision damage
## x `multiplier`, then it climbs out onto the nearest cell it can stand on
## (other terrain than where it fell, if there's any). Not airborne units.
func fall(_unit: BattleUnit, _multiplier: float = 1.0) -> void:
	_todo("fall")


## True if the attack being played right now MISSED `unit` (its effects
## then skip that unit). Always false outside an attack.
func attack_missed(_unit: BattleUnit) -> bool:
	return false


## Heals `target` by `amount`, up to its max HP.
func heal(_target: BattleUnit, _amount: int) -> void:
	_todo("heal")

## `unit` loses `amount` HP directly: not an attack, ignores def/res
## (statuses like Poisoned subtract what they need first). Records HP_LOST.
func lose_hp(_unit: BattleUnit, _amount: int) -> void:
	_todo("lose_hp")


## `source` applies `amount` of `status` to `target`, following the
## status's stack_rule if it's already there. Records STATUS_APPLIED.
func apply_status(_source: BattleUnit, _target: BattleUnit, _status: StatusEffect, _amount: int) -> void:
	_todo("apply_status")


## Removes a status instance (not attributes), from a unit or from a cell
## (then `unit` may be null). Records STATUS_EXPIRED.
func remove_status(_unit: BattleUnit, _instance: StatusInstance) -> void:
	_todo("remove_status")


## `source` places `amount` of `status` on `cell` (a trap...), following
## its stack_rule if it's already there. Records STATUS_APPLIED with
## unit = null and to = cell.
func apply_cell_status(_source: BattleUnit, _cell: Vector2i, _status: StatusEffect, _amount: int) -> void:
	_todo("apply_cell_status")


## Statuses on `cell`.
func cell_statuses(_cell: Vector2i) -> Array:
	return _todo("cell_statuses")

func _todo(what: String) -> Variant:
	push_error("BattleContext.%s() is implemented by the rules engine." % what)
	return null
