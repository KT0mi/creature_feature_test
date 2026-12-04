@tool
## Brambles: every time a unit steps INTO this cell on the ground (walking,
## dashing, landing a jump, or being pushed in), it loses `power` HP (not
## an attack: def/res don't apply). Airborne units (Flying) pass over it.
class_name TerrainBrambles
extends TerrainDef


func reacts_to(_ctx: BattleContext, _owner: BattleUnit, instance: StatusInstance,
		event: BattleEvent) -> bool:
	return event.type == BattleEvent.Type.STEPPED and event.to == instance.cell \
		and not event.airborne


func react(ctx: BattleContext, _owner: BattleUnit, _instance: StatusInstance,
		event: BattleEvent) -> void:
	ctx.lose_hp(event.unit, power)
