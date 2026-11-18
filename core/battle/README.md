# Battle core: effects and weighted AI (T11)

Pure typed RefCounted rules. No Nodes, SceneTree, Autoload reads, textures, timers,
second registry or persistent progress live here. Existing actor IDs, base stats,
initiative, combat rounding, hit/critical comparisons, guard and SP contracts remain.

## Definition ownership and additive APIs

BattleEffects.from_registry(registry) and BattleEnemyAi.from_registry(registry)
produce deep copied definition maps from the owned validated registry. Callers
retain them locally and pass them explicitly; helpers never reload the registry.
Effects are not hardcoded by ID/duration/modifier. Weighted rates use aiPattern.

Backward-compatible effect-free callers can omit the added final definitions map:
- BattleResolver.skill_capability(skill, effects = {}) -> {ok,error}.
- BattleResolver.resolve(attacker, defender, skill, rolls, cost_override = null,
  effects = {}) -> {ok,error,...source action fields}.
- BattleActionExecutor.execute_skill(state, skill, target_ids, BattleRolls,
  effects = {}) -> {state,executed,reason,messages,feedbacks,appliedTargetCount}.
- execute_guard(state, effects = {}) returns the same shape.
- BattleState.complete_turn(effects = {}) -> {ok,state,messages,feedbacks,error?}.
  messages is an additive transition delta; state.messages remains full history.

Effect-bearing inputs require their complete referenced definitions. Missing,
unknown, structurally invalid or unsupported mechanics reject atomically. The
executor validates the full state before combat rolls and restores the provider
checkpoint on later failure. Unsupported kinds, invalid targets/cost/SP/provider
do not alter caller state. Each applied target still consumes one bundle of three
integer 1..100 combat rolls, including heal/buff/debuff branches.

## Actor/state snapshots and factories

BattleActor.active_effects entries contain effectId, sourceActorId and positive
integer remainingTurns. Actor snapshot validation checks shape, IDs/source/duration
and duplicates. Definition-aware validation belongs to BattleEffects/state/resolve.
Actor/state copy(), queries, snapshot imports/exports and action records deep copy
nested effect entries. ActorFactory always starts new actors with empty effects and
guard=false. Runtime fixtures import through BattleActor/BattleState.from_snapshot.

BattleState preserves actor array/party order and calculates initiative once from
base DEX descending with original-index ties. Effects do not recalculate initiative.
get_actor/get_active_actor/living return copies. party_runtime() returns only original
ordered playerId/currentHp/currentSp, keeps zero HP, and preserves fractional HP if
nonintegral. No effects/guard/summons/enemies enter the persistent party transport.

## BattleEffects

- apply(actor, definition, source_id) -> {ok,actor,error}: refresh the existing same
  ID in its slot, replace duration/source, append a new ID, never stack/reorder.
- remove(actor,id), clear_actor(actor), clear_state(state) return defensive copies.
- ordered(actor) uses effect-ID order for evaluation, independent of display.
- derive(actor,effects) -> {ok,stats,error}: copy base stats, floor each ordered
  multiplicative ATK/DEF modifier separately, clamp final values >=0. Percentages
  remain floating point. Nonfinite/overflow derived values diagnose rejection.
- complete_actor(actor) -> {actor,expiredEffectIds}: age only the affected actor.
- start_actor(actor,effects) -> {ok,actor,messages,feedbacks,error}: ordered periodic
  max-HP percentage damage, minimum one, actual lost HP feedback, stop at death.
  No combat/AI RNG, DEF/critical/guard mitigation or guard consumption.
- indicators(actor,effects): copied definitions in buff/debuff/status category order
  then effect ID. Remaining turns stay in snapshots, not indicator text.

Current data: attack_up +20% ATK, defense_down -20% DEF, poison 5% max HP at turn
start. All default to three affected-actor completions with refresh stacking.
Values come from validated JSON, not these documentation constants.

## Resolution and the single completion pipeline

S_00/S_01/S_02/S_04/S_05 retain damage/heal behavior. S_03 is physical special
damage with poison applied only to a surviving hit. S_06 is guaranteed self buff;
S_07 is hostile debuff with normal hit check, no damage/critical. Debuff miss spends
SP/clears caster guard but preserves target effects/guard. Effect application itself
does not consume defender guard. Heal does not cleanse effects.

The resolver reads derived copied stats for formulas without overwriting base stats.
Self-target merge retains defenderAfter effects/HP plus caster post-cost SP/cleared
guard. Action completion ages Focus immediately from 3 to 2, matching source.

complete_turn() is the only periodic/duration pipeline:
1. Validate all referenced definitions/state; terminal input clears effects with no
   new aging or periodic damage.
2. Age the completed living actor; append expiration messages in insertion order.
3. Advance the fixed initiative to a living actor.
4. Tick that actor's start effects once; append periodic messages/actual damage
   feedback, then check result.
5. If poison defeats it while battle continues, advance again. Scan is bounded by
   initiative length.
6. Return a living actionable state, or a terminal state with effects cleared and
   all transition feedback/messages preserved. Source victory priority remains.

Skill and Guard executors call this once. Group actions charge the first applied
target only, evaluate later targets against updated state, then complete once.
Return feedback is action feedback followed by transition feedback. Returned message
delta similarly includes action messages then expiration/periodic messages.

Controller readiness/redraw/menu/feedback completion never ticks effects. Initial
production actors have none; bounded initial defeated-actor recovery uses cursor-only
advance_turn(), deliberately without an extra first-turn poison tick.

## Weighted enemy planner and separate randomness

BattleEnemyAi.choose(state, actor_id, monsters_map, skills_map, BattleAiRolls,
effects = {}) -> {ok,hasPlan,skill,targetId,targetIds,error}.
from_registry() supplies copied monsters/skills maps; no global access occurs.

For monster/boss with dataId, select_weighted(pattern,provider) filters positive
rates in original order, uses the actual total (not a fixed 100), and compares
roll < weight while subtracting previous weights. Pick once. Resolve attack=S_00
or selected skillId, check availability/SP/relative living targets, and fall back
once to S_00 without resampling. Unresolved/unaffordable selected skills are not
redistributed. Empty positive pattern falls back without drawing a weighted roll.

Non-monster fallback preserves source: first affordable damage skill in original
skill_ids order, else S_00. Targets are first living relative actor in original
array order. targetIds contains the complete list for enemy_all/ally_all; execution
does not shrink it to the planner's first target. Legitimate no-plan is distinct
from invalid actor/state/definition/provider diagnostics.

BattleAiRolls owns a local production RandomNumberGenerator, separate from combat
BattleRolls. Production unit = randi()/4294967296.0: randi's inclusive uint32 bounds
become [0,1), avoiding randf's inclusive 1 endpoint. fixed(Array[float]) permits
explicit deterministic boundaries. Invalid/nonfinite/out-of-range injection fails
without consuming a combat bundle. Godot and JavaScript seeds/streams are not equal.

Current JSON patterns are Slime 100 attack, Goblin 75 attack/25 Guard Break,
Hornet 70 attack/30 Poison Sting, Goblin King 60 attack/40 Guard Break. The planner
reads them instead of switching on monster IDs.

## Verification and source evidence

Source baseline: 702e045aa251da95d72ed0e3d3991a042abf5598. Current local source
matched it with a clean Git status. Actual TS modules/data execute read-only after
in-memory transpilation; no dependency installation/source build/Phaser app launch.
The private weighted helper is AST-extracted from actual BattleEnemyAi.ts.

External t11_source_baseline.cjs retains 713 effect-free cases and adds 119 effect/AI
cases. Explicit combat bundles and scoped Math.random/definition export overrides
are restored. Files/revision/hashes and separate JSON baselines are saved outside
the game; they are verification artifacts, not runtime dependencies.

dev/battle_effects_ai_smoke.gd checks copied state/effects, stats, refresh/expiration,
Focus self merge, debuff/Sting/miss/guard/atomic behavior, poison death skips/cleanup,
weighted boundaries/fallback and actual controller/committed gameplay. It optionally
reads --source-baseline <external t11_effects_ai_baseline.json>.
dev/battle_core_smoke.gd preserves the 713 previous independent comparisons with
--source-baseline <external t11_effectfree_baseline.json>. Former effect rejections
now test absent definitions/malformed entries instead of rejecting supported skills.

RNG reference: https://docs.godotengine.org/en/stable/classes/class_randomnumbergenerator.html
