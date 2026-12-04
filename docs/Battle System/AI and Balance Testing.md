---
tags: [battle-system, plan]
created: 2026-11-14
---
# AI and Balance Testing

Back to [[Battle System Overview]]

## Enemy AI (first version)
Greedy search with the same functions the player uses:
1. For each combination of up to 2 legal cards (any order, at most 1 attack), `apply` them to a **copy** of the state.
2. Score the result: damage dealt, kills, damage the enemy can deal back next turn, own position (cornered = bad).
3. Play the best one.

On a 5×5 grid with a handful of cards this is cheap. Difficulty can come from randomness in the choice, or from looking further ahead.

Reactions make the AI's predictions imperfect (it might not know which reactions the player armed), which is fine and even good.

## Headless balance testing
Because the rules are pure and seeded, a script can run thousands of battles without graphics:
- random genomes (or fixed test creatures), AI vs AI, many seeds;
- report win rate against **number of parts**, **build**, specific **cards**, specific **parts**, creature size.

The key check: **does more parts mean more wins?** If yes, build (or the stat formulas) needs tuning. This is the fastest way to tune numbers. Do it before polishing the battle scene.

Also useful in the creature lab: a key that auto-battles the two selected creatures and prints the result.

## Hidden enemies
(Tall grass, see [[Terrain]].) The AI never uses where a hidden enemy really is.
- **`EnemyBelief`** (`core/battle/enemy_belief.gd`), one per AI team for the whole battle (`BattleAI.watch(rules, team)` at the start; the battle scene and the balance sim do it). For each hidden enemy it keeps **candidate cells** with weights, from public information only, reading just the new log events each time:
  1. **last seen**: visible = its cell;
  2. **it moved**: after each of its turns, every cell its move cards reach from a candidate (any facing), twice;
  3. **elimination**: only cells where it would be hidden (so usually one grass patch);
  4. **hit by it**: damaged by it while unseen = only cells from which one of its attack cards reaches the victim.
  Lost track (e.g. it was pushed while unseen): reset to every cell it could hide on. A belief started late (no `watch`) begins the same way, never from the real cell.
- **Deciding**: up to `MAX_WORLDS` (3) copies of the battle with each hidden enemy placed on one of its likeliest cells (`guessed`, with its candidates attached); each option's score is the weighted average over them. Options that can't touch a candidate cell (attack area, move target or path) are simulated once, so the extra cost only applies to the few options that matter.
- **Score**: approach = walking steps to the nearest visible enemy or candidate cell; **search** = `SEARCH_WEIGHT` less per candidate cell it still can't see into (it steps next to the grass to look). `wants_guard` counts candidate cells as threats.
- **Checks**: over 200 AI-vs-AI battles (half on Meadow) the real cell was always among the candidates (194 / 194). Meadow, 300 battles: 29 draws → 0, 9.7 → 5.1 rounds, same run time; ~1.5 candidate cells per hidden decision. The balance sim's **HIDING** section (with `--map`) reports decisions with a hidden enemy, candidates, worlds, reveals, bumps and simulations.

