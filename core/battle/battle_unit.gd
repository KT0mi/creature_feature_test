@tool
## One creature on the battle board: its CombatProfile plus everything that
## changes during a battle (position, HP, facing, cooldowns, armed
## reactions). Plain data; the rules engine changes it.
## Statuses include attributes (permanent, from parts) and armed reactions
## (ReactionStatus), so "does it have a reaction ready?" is computed from
## them (has_reaction_ready) rather than stored separately.
class_name BattleUnit
extends RefCounted

var profile: CombatProfile
## Display name (from CreatureNamer), for logs and the HUD.
var display_name: String = ""
## 0 = player side, 1 = enemy side.
var team: int = 0
var position: Vector2i
var facing: Grid.Facing = Grid.Facing.RIGHT
var hp: int = 0
## deck slot (index in profile.battle_cards) -> turns left before it can be
## played again. Missing or 0 = ready. Per SLOT, not per card id, so two
## copies of the same card cool down independently.
var cooldowns: Dictionary = {}
## Grit (0..CombatRules.MAX_GRIT): spent to become Focused (see GritEdge).
var grit: int = CombatRules.START_GRIT
## Grit already spent this turn: at most ONE per turn (reset at the start
## of the unit's turn).
var grit_used_this_turn: bool = false
## Statuses, attributes and armed reactions currently on this unit.
var statuses: Array[StatusInstance] = []
## Only in an AI's simulation (BattleAI): an enemy the AI can't see
## (hidden in tall grass). unit_at() ignores it, so the simulation can't
## target, block or bump into it.
var absent: bool = false
## Seen by everyone even on terrain that hides it (tall grass): set when it
## attacks (or is bumped into), cleared when it moves by itself. "Attacking
## from the grass gives you away until you move."
var revealed: bool = false
## Only in an AI's simulation: this enemy is hidden, and the AI GUESSED it
## stands here; `candidates` = every cell the AI thinks it may be on
## (EnemyBelief). The AI's score approaches / searches those cells.
var guessed: bool = false
var candidates: Array[Vector2i] = []
## Cards played this turn, to enforce the 2-card budget (max 1 attack).
var played_this_turn: Array[BattleCard] = []


func _init(p_profile: CombatProfile = null, p_team: int = 0) -> void:
	profile = p_profile
	team = p_team
	if profile:
		hp = profile.hp  # every battle starts at full HP

func is_alive() -> bool:
	return hp > 0

## True if the card in deck slot `slot` is off cooldown.
func is_slot_ready(slot: int) -> bool:
	return cooldowns.get(slot, 0) <= 0

## The unit's cards (its deck), by slot.
func deck() -> Array[BattleCard]:
	return profile.battle_cards

## The StatusInstance of status `id`, or null.
func get_status(id: StringName) -> StatusInstance:
	for s in statuses:
		if s.status.id == id:
			return s
	return null


func has_status(id: StringName) -> bool:
	return get_status(id) != null

## True while a status makes it airborne (Flying): it moves through the
## air (see StatusEffect.airborne).
func is_airborne() -> bool:
	for s in statuses:
		if s.status.airborne:
			return true
	return false


## True if an armed reaction is waiting to fire. The battle view shows this
## to the opponent (as "!" or similar) unless the reaction is fully HIDDEN.
func has_reaction_ready() -> bool:
	for s in statuses:
		if s.status.is_reaction():
			return true
	return false


## What a unit of team `viewer_team` can see of this unit's statuses.
## Own team: everything. Opponents: SHOWN statuses in full; HIDDEN_DETAILS
## ones come back too, and the view must only show "something is there"
## (e.g. "reaction ready") for them; HIDDEN ones are left out.
func statuses_visible_to(viewer_team: int) -> Array[StatusInstance]:
	if viewer_team == team:
		return statuses.duplicate()
	var out: Array[StatusInstance] = []
	for s in statuses:
		if s.status.reveal != StatusEffect.Reveal.HIDDEN:
			out.append(s)
	return out


## Stats whose PartStats field (used by StatusEffect.stat_modifiers) has a
## different name than in CombatProfile / stat_overrides.
const MODIFIER_FIELDS := {&"build": &"build_weight"}

## Stat `stat` ("phys_dmg", "def"...) with status modifiers applied: the
## profile value plus each status's stat_modifiers (once per status).
func effective_stat(stat: StringName) -> int:
	var base = profile.get(stat)
	if base == null:
		push_error("BattleUnit.effective_stat: unknown stat '%s'." % stat)
		return 0
	var value: int = base
	# stat_modifiers are PartStats, where some stats have another name
	# (build -> build_weight). A stat PartStats doesn't have adds nothing.
	var field: StringName = MODIFIER_FIELDS.get(stat, stat)
	for s in statuses:
		if s.status.stat_modifiers != null:
			var modifier = s.status.stat_modifiers.get(field)
			if modifier != null:
				value += modifier
	# Overrides win over everything (the last status applied wins if two
	# set the same stat).
	for s in statuses:
		if s.status.stat_overrides.has(stat):
			value = s.status.stat_overrides[stat]
	return value

## Sum of a luck field ("miss_chance", "crit_chance", "crit_damage") over
## all of this unit's statuses (attributes included).
func luck_modifier(field: StringName) -> float:
	var total := 0.0
	for s in statuses:
		total += s.status.get(field)
	return total

func label() -> String:
	return display_name if display_name != "" else "unit(team %d)" % team
