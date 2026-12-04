@tool
## Turn the unit to the facing cell.
class_name TurnEffect
extends CardEffect

## The user is the one affected, not the unit on the target cell: without
## this, a card that can't hit allies (hits_allies off) would skip the
## effect when an ally stands on the target.
func acts_on_user() -> bool:
	return true


func apply(ctx: BattleContext, user: BattleUnit, target: Vector2i) -> void:
	# The DIRECTION from the user to the target (the target alone is a
	# position on the board, not a direction).
	var facing := Grid.facing_of(target - user.position)
	if facing != -1:
		ctx.turn(user, facing)

func describe() -> String:
	return "Turn to face the target"
