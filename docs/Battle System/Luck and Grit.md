---
tags: [battle-system]
created: 2026-11-21
status: implemented (grit edges: branches claude/luck-and-grit-generalization, claude/battle-ui)
---
# Luck and Grit

Back to [[Battle System Overview]]. Why: see [[Luck as Gameplay and Balancing Method]] (David and Goliath).

## Rolls
Every attack rolls **per victim**, after the `ATTACKED` reactions:
1. **Miss?** A missed victim is untouched by **every** effect of the card (no damage, push, status). Event `MISSED`.
2. If it hits: **crit?** The attack's damage × the attacker's crit multiplier (1.5 by default). `DAMAGED` with `critical = true`.

Build tilts the odds towards the lighter creature (`CombatRules`, tunable):
| | Formula | Build cap | Total cap |
|---|---|---|---|
| Miss | 5% + 1% per build point the attacker is **heavier** than the victim | 50% | `max_miss_chance` (90%) |
| Crit | 5% + 1% per build point the attacker is **lighter** than the victim | 50% | `max_crit_chance` (80%) |
| Crit damage | 1.5× | | min 1× |

Statuses (and attributes) add to them with the **Luck** fields on `StatusEffect`: the attacker's `miss_chance`, `crit_chance`, `crit_damage` (e.g. Blind) and the victim's `incoming_miss_chance`, `incoming_crit_chance` (e.g. Flying). The build part is capped first, then the statuses are added and the total is capped.

All rolls use the battle's seeded RNG, so replays stay exact.

## Grit (edges)
- 0–3 per creature (`CombatRules.MAX_GRIT`), starts at 0.
- **One verb:** `BattleRules.focus()` (the flame button, or **G**) spends 1 grit and makes the creature **Focused** (`GritEdge` status). What it does next decides the use:
  - **plays a card:** every luck roll of that action is rolled twice and the result **best for it** counts (all victims of an area attack, traps stepped on during a move). The Focus is removed when the action ends, used or not: a gamble.
  - **ends its turn Focused:** it becomes **Guarded** until its next turn start: the next roll made **against** it is rolled twice and the result **worst for the attacker** counts. Used up by that roll.
  - **Both sides of a roll have an edge:** the creature **whose turn it is** wins; the other edge isn't used up.
- **Limits:** at most **1 grit per turn** (`BattleUnit.grit_used_this_turn`), so a creature can't focus an attack and also end the turn Guarded.
- Odds with an edge, from one roll's miss *m* and crit *c* (= (1 − m) × crit chance):
  - own edge: miss = m², crit = 1 − (1 − c)²; target's edge: miss = 1 − (1 − m)², crit = c².
  - e.g. 50% miss → 25% Focused, 75% against a Guarded target (measured over 3000 rolls each).
- **Olive branch:** a missed attack gives the attacker +1 grit, **unless it was Focused** (grit spent on an attack that still misses isn't refunded).
- **Traps and other statuses** roll with `BattleContext.roll_luck(source, target)` (`ROLL_MISS` / `ROLL_HIT` / `ROLL_CRIT`), and edges apply to them too.
- `BattleAction.use_grit` = focus right before that action (used by the AI). Events `GRIT_USED`, `GRIT_CHANGED`, `EDGE_USED`.
- **Cards:** `GainGritEffect` (amount, to self or to the target).
- **AI:** tries every action with and without grit (values banked grit at `BattleAI.GRIT_VALUE`, 2 HP), and ends its turn Guarded when an enemy is within 3 cells and it has 2+ grit or is below half HP (`wants_guard`).

## AI
The AI simulates options on clones; a clone has the same RNG position, so real rolls would let it foresee them. Simulations run in **EXPECTED** luck mode: no rolls, every attack hits, damage × expected value `hit + crit × mult` (with the edge odds; grit is spent and Guards are used up in the simulation too).

## Battle scene
- Hovering a target shows **Hit % / Crit % (×mult)** in the hint, "(Focused)" / "(target Guarded)" when an edge applies.
- Floating "Miss", "−N CRIT!", "Grit!", "Focused!" / "Guarded!" (an edge tilted a roll), "±1 grit"; grit in the creature info and in the flame button.

## First results (500 battles, seed 1)
| | Higher build wins | Lower build wins, diff 21–40 | diff 41+ |
|---|---|---|---|
| Luck off (`--luck off`) | 71% | 8% | 9% |
| Luck on | 64% | 23% | 45% (22 battles) |

Misses ≈ 10% and crits ≈ 11% of attacks.

## Attribute recipes
Attributes from conditions on the whole creature, checked when the `CombatProfile` is built: `AttributeRecipe` resources in `res://creatures/recipes/attribute_recipes/`.
- Conditions: no part of type X, has a part of type X, at least / at most N parts of type X (both halves of pairs count), has / lacks a tag, has a part id. Scripts can override `matches(genome)`.
- Example: **Blind** = a permanent StatusEffect (miss +0.2, crit damage +0.5) + a recipe "no part of type `eye`".