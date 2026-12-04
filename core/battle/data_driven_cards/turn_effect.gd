@tool
## Turn the unit to the facing cell.
class_name TurnEffect
extends CardEffect

func apply(_ctx: BattleContext, _user: BattleUnit, _target: Vector2i) -> void:
	_ctx.turn(_user, Grid.facing_of(_target))

func describe() -> String:
	return "Turn Creature"
