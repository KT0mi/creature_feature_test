@tool
## Something that happened in a battle
## Plain data. Fields that don't apply to a type are left at their defaults.
class_name BattleEvent
extends RefCounted

enum Type {
	MOVED,     ## a move FINISHED: unit went from `from` to `to` (where it
			   ## actually ended). `interrupted` = it didn't reach the cell
			   ## it was going to (blocked, stopped by a reaction, killed...)
	TURNED,    ## unit's facing changed to `amount` (a Grid.Facing)
	PUSHED,    ## a push FINISHED: unit was pushed from `from` to `to` by
			   ## `source` (where it actually ended)
	COLLIDED,  ## unit was pushed into something at `to` (and stopped)
	DAMAGED,   ## unit lost `amount` HP, dealt by `source`
	HEALED,    ## unit gained `amount` HP
	CARD_PLAYED, ## `source` played `card` on cell `to`
	REACTED,   ## `card` (a reaction armed on `unit`) fired
	DIED,      ## unit reached 0 HP
	TURN_STARTED,    ## `unit`'s side starts its turn (one event per unit)
	TURN_ENDED,      ## `unit`'s side ends its turn (one event per unit)
	ATTACKED,        ## `source` played an attack card on `unit` (sent even
					 ## if no damage follows; "whenever you're attacked")
	HP_LOST,         ## unit lost `amount` HP without being attacked
					 ## (e.g. poison); attack reactions don't see this
	STATUS_APPLIED,  ## `status` applied to unit by `source`; `amount` = count added
	STATUS_EXPIRED,  ## `status` removed from unit (count 0, fired, cleansed)
	MOVE_STARTED,    ## unit starts moving from `from`, intending to reach `to`
	STEPPED,         ## unit entered cell `to` from `from` (one per cell walked
					 ## or pushed). `forced` = pushed, not its own move
	MISSED,          ## `source`'s attack missed `unit` (nothing happens to it)
	GRIT_USED,       ## `unit` spent 1 grit: it becomes Focused (GritEdge)
	GRIT_CHANGED,    ## `unit` gained (amount > 0) or spent (< 0) grit
	BATTLE_ENDED,    ## 'amount' = winning team (-2 = draw)
	FELL,            ## `unit` fell into the hole at `to` (lost Flying over
					 ## it); collision damage and a MOVED out follow
	REVEALED,        ## `unit` gave its hiding place away (attacked, or was
					 ## bumped into): seen by all until it moves
	BUMPED,          ## `unit` tried to move into `to`, where `source` was
					 ## hiding: the move stops, `source` is REVEALED
	EDGE_USED,       ## `unit`'s grit edge (`status`: Focused / Guarded)
					 ## tilted a luck roll against / by `source`
}

var type: Type
## The unit the event is about.
var unit: BattleUnit
## Who caused it (attacker, pusher, card user), if anyone.
var source: BattleUnit
var from: Vector2i
var to: Vector2i
## Damage, healing, or a Grid.Facing for TURNED.
var amount: int = 0
## The card involved (CARD_PLAYED, REACTED), if any.
var card: BattleCard
## The status involved (STATUS_APPLIED, STATUS_EXPIRED), if any. For a
## status on a CELL, `unit` is null and `to` is the cell.
var status: StatusEffect
## DAMAGED: the hit was a critical one.
var critical: bool = false
## STEPPED: the unit was pushed rather than moving by itself.
var forced: bool = false
## STEPPED: the unit was airborne (Flying): terrain that acts on steps
## (brambles) ignores it.
var airborne: bool = false
## MOVED / PUSHED: the unit stopped before reaching where it was going.
var interrupted: bool = false
## How deep in a reaction chain this event happened (0 = caused directly
## by an action). Events deeper than CombatRules.MAX_CHAIN_DEPTH still
## happen but nothing reacts to them.
var depth: int = 0


func _init(p_type: Type = Type.MOVED, p_unit: BattleUnit = null) -> void:
	type = p_type
	unit = p_unit


## Short readable form for logs, e.g. "DAMAGED Catwurm 3".
func describe() -> String:
	var who := unit.label() if unit else "-"
	match type:
		Type.MOVED, Type.PUSHED:
			return "%s %s %s -> %s%s" % [Type.keys()[type], who, from, to,
				" (interrupted)" if interrupted else ""]
		Type.MOVE_STARTED, Type.STEPPED:
			return "%s %s %s -> %s%s" % [Type.keys()[type], who, from, to, " (forced)" if forced else ""]
		Type.DAMAGED, Type.HEALED, Type.HP_LOST:
			return "%s %s %d%s" % [Type.keys()[type], who, amount, " (critical)" if critical else ""]
		Type.GRIT_CHANGED:
			return "%s %s %+d" % [Type.keys()[type], who, amount]
		Type.CARD_PLAYED, Type.REACTED:
			return "%s %s %s" % [Type.keys()[type], who, card.id if card else &"?"]
		Type.EDGE_USED:
			return "%s %s %s vs %s" % [Type.keys()[type], who, status.id if status else &"?",
				source.label() if source else "-"]
		Type.STATUS_APPLIED, Type.STATUS_EXPIRED:
			var where := who if unit else "cell %s" % to
			return "%s %s %s" % [Type.keys()[type], where, status.id if status else &"?"]
	return "%s %s" % [Type.keys()[type], who]
