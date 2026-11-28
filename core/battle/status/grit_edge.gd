@tool
## The EDGE that spending grit buys. Luck rolls (attacks, traps...) that the
## edge's owner is part of are rolled twice, and the result best for the
## owner counts (see BattleRules._roll_luck).
##
## Grit is one verb: BattleRules.focus() spends 1 grit and makes the unit
## FOCUSED. What happens next gives the focus its meaning:
##   * the unit plays a card: Focused covers EVERY roll of that action (all
##     victims of an area attack, every trap stepped on during a move), and
##     is removed when the action ends, used or not;
##   * the unit ends its turn still Focused: it becomes GUARDED, which tilts
##     the next roll made AGAINST it (an enemy attack, a trap it's pushed
##     into...) and is gone at its next turn start if unused.
## If both sides of a roll hold an edge, the edge of the unit whose turn it
## is wins (the other one isn't used up).
##
## Edges are statuses so the HUD lists them, clones copy them (the AI sees
## them) and Guarded expires through the normal tick. Made in code, never
## saved as .tres.
class_name GritEdge
extends StatusEffect

enum Scope {
	FOCUSED,  ## bought for the next action (or turned into GUARDED at turn end)
	GUARDED,  ## until the owner's next turn start; used up by one roll
}

const FOCUSED_ID := &"grit_focused"
const GUARDED_ID := &"grit_guarded"

var scope: Scope = Scope.FOCUSED


static func make(p_scope: Scope) -> GritEdge:
	var e := GritEdge.new()
	e.scope = p_scope
	e.stack_rule = StackRule.REPLACE
	if p_scope == Scope.FOCUSED:
		e.id = FOCUSED_ID
		e.name = "Focused"
		e.description = "Grit spent: the next action's luck rolls are rolled twice, the best result counts. Ending the turn Focused makes it Guarded."
		e.tick_on = Tick.NEVER  # removed by the rules engine (action end / turn end)
	else:
		e.id = GUARDED_ID
		e.name = "Guarded"
		e.description = "The next luck roll against this creature is rolled twice, the result worst for the attacker counts. Lasts until its next turn."
		e.tick_on = Tick.OWNER_TURN_START
	return e
