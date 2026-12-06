@tool
## Bridge: every time a unit steps ONTO this cell on the ground (walking,
## dashing, landing a jump, or being pushed on), it has `fall_chance` of
## falling through: collision damage (from its own build) x
## collision_multiplier, then it climbs out next to the bridge (on other
## terrain if there's any). A walk stops there. Airborne units (Flying)
## never fall.
## The roll is BattleContext.chance(): seeded, and a grit edge (Focused /
## Guarded) makes it roll twice: a focused creature crosses more safely.
class_name TerrainBridge
extends TerrainDef

## Chance of falling at each step onto it (0.1 = 10%).
@export_range(0.0, 1.0, 0.01) var fall_chance: float = 0.1


func reacts_to(_ctx: BattleContext, _owner: BattleUnit, instance: StatusInstance,
		event: BattleEvent) -> bool:
	return event.type == BattleEvent.Type.STEPPED and event.to == instance.cell \
		and not event.airborne


func react(ctx: BattleContext, _owner: BattleUnit, _instance: StatusInstance,
		event: BattleEvent) -> void:
	if ctx.chance(fall_chance, event.unit):
		ctx.fall(event.unit, collision_multiplier)
