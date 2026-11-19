extends SceneTree
const PartyFixture = preload("res://dev/party_setup_fixture.gd")
const Battle = preload("res://scenes/battle/battle_scene.gd")
const RecoveryFixture = preload("res://dev/battle_regeneration_cleanse_fixture.gd")
const Timeline = preload("res://core/battle/battle_timeline.gd")
class ControllerFixture extends Battle:
	func _create_initial_state(context: BattleEntryContext, definitions: DataRegistry) -> Dictionary:
		return BattleState.from_snapshot(get_meta("snapshot")) if has_meta("snapshot") else super._create_initial_state(context, definitions)
	func _create_roll_provider() -> BattleRolls:
		var sequence: Array[int] = []
		for index: int in range(100):
			sequence.append(100)
		return BattleRolls.fixed(sequence)
	func _create_ai_roll_provider() -> BattleAiRolls:
		var units: Array[float] = []
		for index: int in range(100):
			units.append(float(get_meta("unit", 0.99)))
		return BattleAiRolls.fixed(units)

var _passed: int = 0
var _failed: int = 0
var _time: float = 0
var _session: Node
var _router: Node
var _registry: DataRegistry
var _definitions: Dictionary
var _owned_before: Dictionary
var _ai: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _process(delta: float) -> bool:
	_time += delta
	if _time > 100:
		_check(false, "effects/AI harness watchdog")
		quit(1)
	return false

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", message)

func _actor(id: String, kind: String = "player", hp: float = 100) -> BattleActor:
	return BattleActor.from_snapshot({"id": id, "kind": kind, "name": id, "level": 1, "stats": {"maxHp": 100, "atk": 17, "def": 5, "cri": 0},
		"currentHp": hp, "activeEffects": [], "skillIds": ["S_00", "S_01", "S_02", "S_03", "S_04", "S_05", "S_06", "S_07"]})["actor"]

func _state(actors: Array[BattleActor]) -> BattleState:
	var state: BattleState = BattleState.create(actors)["state"]
	state.active_actor_id = actors[0].id
	return state

func _effect(id: String, turns: int = 3, source: String = "P") -> Dictionary:
	return {"effectId": id, "sourceActorId": source, "remainingTurns": turns}

func _apply(actor: BattleActor, id: String, source: String = "P") -> BattleActor:
	return BattleEffects.apply(actor, _definitions[id], source)["actor"]

func _pure() -> void:
	var p: BattleActor = _actor("P")
	var a: BattleActor = _actor("A", "monster")
	p = _apply(_apply(_apply(p, "poison"), "attack_up"), "defense_down")
	var before: Dictionary = p.to_snapshot()
	var refreshed: BattleActor = _apply(p, "attack_up", "B")
	_check(refreshed.active_effects.size() == 3 and refreshed.active_effects[1] == _effect("attack_up", 3, "B") and p.to_snapshot() == before, "refresh replaces duration/source in original slot without stacking")
	var copy: BattleActor = refreshed.copy()
	copy.active_effects[0]["remainingTurns"] = 1
	var snapshot: Dictionary = refreshed.to_snapshot()
	snapshot["activeEffects"][1]["sourceActorId"] = "CHANGED"
	_check(refreshed.active_effects[0]["remainingTurns"] == 3 and refreshed.active_effects[1]["sourceActorId"] == "B", "nested actor/snapshot effect copies")
	var state: BattleState = _state([refreshed, a])
	var state_snapshot: Dictionary = state.to_snapshot()
	state_snapshot["actors"][0]["activeEffects"][0]["remainingTurns"] = 99
	state.get_actor("P").active_effects[0]["remainingTurns"] = 88
	_check(state.actors[0].active_effects[0]["remainingTurns"] == 3, "state queries/snapshots copy nested effects")
	_check(BattleEffects.remove(p, "poison").active_effects.size() == 2 and BattleEffects.clear_actor(p).active_effects.is_empty() and p.active_effects.size() == 3, "remove/clear are copied and idempotent")
	var derived: Dictionary = BattleEffects.derive(p, _definitions)
	_check(is_equal_approx(derived["stats"]["atk"], 20.4) and derived["stats"]["def"] == 4 and p.stats["atk"] == 17 and p.stats["def"] == 5, "fractional effective stats are preserved until damage rounding")
	_check(state.get_active_actor().id == "P", "effects preserve the active timeline owner")
	_check(BattleEffects.indicators(p, _definitions).map(func(d: Dictionary) -> String: return d["id"]) == ["attack_up", "defense_down", "poison"], "indicator buff/debuff/status then ID order")

	p = _actor("P")
	state = _state([p, a])
	var rolls: BattleRolls = BattleRolls.fixed([])
	var focus: Dictionary = BattleActionExecutor.execute_skill(state, _registry.get_skill("S_06"), ["P"], rolls, _definitions)
	var focused: BattleActor = focus["state"].get_actor("P")
	_check(focus["executed"] and focused.active_effects == [_effect("attack_up", 2)] and rolls.consumed_rolls == 0,
		"Focus self-merges and its duration ages once on completion")
	var armor: Dictionary = _registry.get_skill("S_07")
	var result: Dictionary = BattleResolver.resolve(p, a, armor, rolls, _definitions)
	_check(result["damage"] == 0 and result["defenderAfter"].active_effects[0]["effectId"] == "defense_down"
		and rolls.consumed_rolls == 0, "legal Armor Break applies without rolling")
	var protected: BattleActor = _apply(a, "protection", "A")
	result = BattleResolver.resolve(p, protected, armor, rolls, _definitions)
	_check(result["defenderAfter"].active_effects.is_empty() and rolls.consumed_rolls == 0
		and result["feedbacks"][0]["kind"] == "application_blocked", "Protection stops a legal debuff and consumes its charge")
	var sting: Dictionary = _registry.get_skill("S_03")
	result = BattleResolver.resolve(p, a, sting, BattleRolls.fixed([100]), _definitions)
	_check(result["defenderAfter"].active_effects[0]["effectId"] == "poison", "Sting applies poison on surviving hit")
	a.current_hp = 1
	var lethal: Dictionary = BattleResolver.resolve(p, a, sting, BattleRolls.fixed([100]), _definitions)
	a.damage_profile = {"resistances": {"physical": "null"}}
	var immune: Dictionary = BattleResolver.resolve(p, a, sting, rolls, _definitions)
	_check(lethal["defenderAfter"].current_hp == 0 and lethal["defenderAfter"].active_effects.is_empty()
		and immune["outcome"] == "immune" and immune["defenderAfter"].active_effects.size() == 1, "lethal hit skips poison; damage-only immunity allows application")
	var poisoned: BattleActor = _apply(_actor("P", "player", 20), "poison")
	_check(BattleResolver.resolve(p, poisoned, _registry.get_skill("S_02"), rolls, _definitions)["defenderAfter"].active_effects.size() == 1, "healing does not cleanse")
	a = _apply(_actor("A", "monster", 0.5), "poison")
	var start: Dictionary = BattleEffects.start_actor(a, _definitions)
	_check(start["actor"].current_hp == 0 and start["feedbacks"][0]["value"] == 0.5, "lethal fractional poison reports actual loss")
	a = _actor("A", "monster", 1)
	a.stats["maxHp"] = 19
	a = _apply(a, "poison")
	_check(BattleEffects.start_actor(a, _definitions)["feedbacks"][0]["value"] == 1, "poison retains its one-damage minimum")
	p = _apply(_actor("P"), "attack_up")
	p.active_effects[0]["remainingTurns"] = 1
	var b: BattleActor = _apply(_actor("B", "monster", 1), "poison")
	var waited: Dictionary = BattleActionExecutor.execute_wait(_state([p, a, b]), _definitions)
	_check(waited["state"].get_active_actor().id == "P" and waited["state"].get_actor("P").active_effects.is_empty()
		and "expired from P" in waited["messages"][1], "timeline Wait completes only the selected actor's turn")
	start = waited["state"].start_turn("A", _definitions)
	_check(start["state"].get_active_actor().id == "A" and start["feedbacks"][0]["value"] == 1
		and start["state"].get_actor("B").active_effects[0]["remainingTurns"] == 3, "poison resolves before A acts, without aging B")
	start = start["state"].start_turn("B", _definitions)
	_check(start["state"].get_result() == "victory" and start["state"].get_actor("B").active_effects.is_empty(), "last poisoned enemy resolves victory and clears effects")
	var unknown: Dictionary = sting.duplicate(true)
	unknown["appliedEffectId"] = "UNKNOWN"
	state = _state([_actor("P"), _actor("A", "monster")])
	before = state.to_snapshot()
	var rejected: Dictionary = BattleActionExecutor.execute_skill(state, unknown, ["A"], rolls, _definitions)
	_check(not rejected["executed"] and rolls.consumed_rolls == 0 and rejected["state"].to_snapshot() == before, "unknown effect definition rejection is atomic")
	var invalid_defs: Dictionary = _definitions.duplicate(true)
	invalid_defs["poison"]["startOfTurn"]["kind"] = "UNSUPPORTED"
	rejected = BattleActionExecutor.execute_skill(state, sting, ["A"], rolls, invalid_defs)
	_check(not rejected["executed"] and rolls.consumed_rolls == 0 and rejected["state"].to_snapshot() == before, "unsupported mechanic rejection is atomic")
	rejected = BattleActionExecutor.execute_skill(state, sting, ["A"], rolls, _definitions)
	_check(not rejected["executed"] and rejected["reason"] == "Not enough party SP" and rolls.consumed_rolls == 0, "unaffordable effect skill consumes nothing")
	var overflow_defs: Dictionary = _definitions.duplicate(true)
	overflow_defs["attack_up"]["statModifiers"]["atkPercent"] = 1.0e308
	var overflow_state: BattleState = _state([_apply(_actor("P"), "attack_up"), _actor("A", "monster")])
	rejected = BattleActionExecutor.execute_skill(overflow_state, _registry.get_skill("S_00"), ["A"], rolls, overflow_defs)
	_check(not rejected["executed"] and rejected["reason"] == "invalid_derived_stat" and rolls.consumed_rolls == 0
		and rejected["state"].to_snapshot() == overflow_state.to_snapshot(), "overflow modifier is rejected before rolling")
	var native_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var native_units: BattleAiRolls = BattleAiRolls.new()
	var bounded: bool = true
	for sample: int in range(100):
		var integer: int = native_rng.randi()
		var value: Dictionary = native_units.next_unit()
		bounded = bounded and integer >= 0 and integer <= 4294967295 and value["ok"] and value["value"] >= 0 and value["value"] < 1
	_check(bounded and native_units.consumed == 100, "installed RNG integer and production half-open unit bounds")
	var pattern: Array = [{"action": "attack", "rate": 2}, {"action": "skill", "skillId": "S_01", "rate": 3}, {"action": "attack", "rate": 0}, {"action": "attack", "rate": -9}]
	for unit: float in [0.0, 0.4 - 0.000001, 0.4, 1.0 - 0.000001]:
		var weighted: Dictionary = BattleEnemyAi.select_weighted(pattern, BattleAiRolls.fixed([unit]))
		_check(weighted["ok"] and weighted["entry"]["action"] == ("attack" if unit < 0.4 else "skill"), "half-open non-100 weight boundary " + str(unit))
	_check(BattleAiRolls.unit_from_uint32(0) == 0 and BattleAiRolls.unit_from_uint32(4294967295) < 1, "uint32 production endpoints are half-open")
	for unit: float in [-0.1, 1.0, NAN, INF]:
		_check(not BattleEnemyAi.select_weighted(pattern, BattleAiRolls.fixed([unit]))["ok"], "invalid unit roll diagnosed " + str(unit))
	var ai_rolls: BattleAiRolls = BattleAiRolls.fixed([])
	_check(BattleEnemyAi.select_weighted([], ai_rolls)["entry"].is_empty() and ai_rolls.consumed == 0, "empty pattern does not draw AI roll")
	var monster: BattleActor = BattleActorFactory.create_monster(_registry.get_monster("MON_03"), {"id": "hornet"})["actor"]
	state = _state([monster, _actor("P")])
	before = state.to_snapshot()
	ai_rolls = BattleAiRolls.fixed([0.99])
	var plan: Dictionary = BattleEnemyAi.choose(state, monster.id, _ai["monsters"], _ai["skills"], ai_rolls, _definitions)
	_check(plan["ok"] and plan["hasPlan"] and plan["skill"]["id"] == "S_00" and ai_rolls.consumed == 1 and state.to_snapshot() == before, "unaffordable Sting is filtered before weighting and planning is read-only")
	var missing: Dictionary = _ai["skills"].duplicate(true)
	missing.erase("S_00")
	missing.erase("S_03")
	plan = BattleEnemyAi.choose(state, monster.id, _ai["monsters"], missing, BattleAiRolls.fixed([0.99]), _definitions)
	_check(plan["ok"] and not plan["hasPlan"], "failed fallback returns legitimate no plan")
	monster.data_id = "UNKNOWN"
	plan = BattleEnemyAi.choose(_state([monster, _actor("P")]), monster.id, _ai["monsters"], _ai["skills"], BattleAiRolls.fixed([0]), _definitions)
	_check(not plan["ok"], "unknown monster dataId diagnosed before planning")

func _ai_resources() -> void:
	var monster: BattleActor = BattleActorFactory.create_monster(_registry.get_monster("MON_02"), {"id": "GOBLIN"})["actor"]
	var state: BattleState = _state([monster, _actor("P")])
	var monsters: Dictionary = _ai["monsters"].duplicate(true)
	monsters["MON_02"]["aiPattern"] = [{"action":"skill", "skillId":"S_01", "rate":100}]
	var pool: BattlePartyResources = BattlePartyResources.new({"enemies":{"starting":10}})
	var provider: BattleAiRolls = BattleAiRolls.fixed([0.99])
	var plan: Dictionary = BattleEnemyAi.choose(state, monster.id, monsters, _ai["skills"], provider, _definitions, pool, 7.0)
	_check(plan["hasPlan"] and plan["skill"]["id"] == "S_01" and provider.consumed == 1, "affordable weighted enemy skill is selected")
	var ids: Array[String] = plan["targetIds"]
	var output: Dictionary = BattleActionExecutor.execute_skill(state, plan["skill"], ids, BattleRolls.fixed([100]), _definitions, pool, 7.0)
	_check(output["executed"] and output["partyResources"].enemies.sp == 0
		and output["partyResources"].remaining("GOBLIN", "S_01", 7.0) == 4.0, "AI plan executes with common cost and cooldown")
	provider = BattleAiRolls.fixed([])
	pool.start_cooldown(monster.id, plan["skill"], 7.0)
	plan = BattleEnemyAi.choose(state, monster.id, monsters, _ai["skills"], provider, _definitions, pool, 8.0)
	_check(plan["hasPlan"] and plan["skill"]["id"] == "S_00" and provider.consumed == 0, "cooldown filters the only weighted entry before rolling and falls back to Attack")
	var empty_skills: Dictionary = _ai["skills"].duplicate(true)
	empty_skills.erase("S_00")
	plan = BattleEnemyAi.choose(state, monster.id, monsters, empty_skills, provider, _definitions, pool, 8.0)
	_check(plan["ok"] and not plan["hasPlan"] and BattleActionExecutor.execute_wait(state, _definitions)["executed"], "no eligible skill or legal Attack falls back to Wait")

func _regeneration_clock(registry: DataRegistry, effects: Dictionary) -> void:
	var caster: BattleActor = _actor("Caster")
	caster.skill_ids.append("S_901")
	caster.sp_role = "healer"
	var holder: BattleActor = _actor("Holder", "player", 40)
	var enemy: BattleActor = _actor("Enemy", "monster")
	var state: BattleState = _state([caster, holder, enemy])
	var skill: Dictionary = registry.get_skill("S_901")
	skill["spReward"] = {"trigger": "on_heal", "amount": 5}
	var pool: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 10}})
	var cast: Dictionary = BattleActionExecutor.execute_skill(state, skill, [holder.id], null, effects, pool)
	var applied: BattleState = cast["state"]
	var entry: Dictionary = {"effectId": "regeneration", "sourceActorId": caster.id, "expiresAt": 4.0, "nextTickAt": 1.0}
	_check(cast["executed"] and applied.get_actor(holder.id).active_effects == [entry]
		and applied.get_actor(holder.id).current_hp == 40 and cast["events"].is_empty()
		and cast["partyResources"].allies.sp == 7 and cast["partyResources"].remaining(caster.id, skill["id"], 0.0) == 4.0,
		"regeneration casts immediately with ordinary cost/cooldown and no healing reward or trigger")

	holder = applied.get_actor(holder.id)
	holder.skill_ids.append("S_901")
	var refresh_state: BattleState = applied.update_actor(holder)
	refresh_state.active_actor_id = holder.id
	var refreshed: Dictionary = BattleActionExecutor.execute_skill(refresh_state, skill, [holder.id], null, effects, pool, 0.5)
	var refreshed_state: BattleState = refreshed["state"]
	_check(refreshed["executed"] and refreshed_state.get_actor(holder.id).active_effects == [
		{"effectId": "regeneration", "sourceActorId": holder.id, "expiresAt": 4.5, "nextTickAt": 1.5}],
		"refresh replaces source, expiry and first tick in one instance")
	var refresh_clock: Timeline = Timeline.new(refreshed_state.actors)
	refresh_clock.elapsed_seconds = 0.5
	var early: Dictionary = refresh_clock.advance_battle(0.5, refreshed_state, effects)
	_check(early["feedbacks"].is_empty() and early["state"].get_actor(holder.id).current_hp == 40, "recast cancels the old tick")

	caster.current_hp = 0.0
	state = applied.update_actor(caster)
	var clock: Timeline = Timeline.new(state.actors)
	for second: int in range(1, 5):
		var step: Dictionary = clock.advance_battle(1.25, state, effects)
		state = step["state"]
		var recovered: BattleActor = state.get_actor(holder.id)
		_check(step["ok"] and clock.elapsed_seconds == float(second) and recovered.current_hp == 40 + 8 * second
			and step["feedbacks"] == [{"kind": "heal", "targetActorId": holder.id, "value": 8.0}],
			"regeneration ticks on schedule after caster defeat at second %d" % second)
	_check(state.get_actor(holder.id).active_effects.is_empty()
		and state.messages[-2] == "Holder recovered 8 HP from Regeneration."
		and state.messages[-1] == "Regeneration expired from Holder.", "tick resolves before its simultaneous expiry")

	holder.current_hp = 100.0
	state = applied.update_actor(holder)
	clock = Timeline.new(state.actors)
	var silent: Dictionary = clock.advance_battle(1.0, state, effects)
	state = silent["state"]
	holder = state.get_actor(holder.id)
	_check(silent["feedbacks"].is_empty() and silent["messages"].is_empty() and holder.active_effects[0]["nextTickAt"] == 2.0,
		"full HP advances the scheduled cursor silently")
	holder.current_hp = 97.0
	var capped: Dictionary = clock.advance_battle(1.0, state.update_actor(holder), effects)
	_check(capped["state"].get_actor(holder.id).current_hp == 100.0
		and capped["feedbacks"] == [{"kind": "heal", "targetActorId": holder.id, "value": 3.0}],
		"periodic feedback reports the capped gain")

	var lesser: Dictionary = effects["regeneration"].duplicate(true)
	lesser["id"] = "lesser_regeneration"
	lesser["intervalHeal"] = {"seconds": 0.5, "amount": 2}
	effects = effects.duplicate()
	effects[lesser["id"]] = lesser
	holder = BattleEffects.apply(applied.get_actor(holder.id), lesser, caster.id)["actor"]
	state = applied.update_actor(holder)
	clock = Timeline.new(state.actors)
	var first: Dictionary = clock.advance_battle(1.0, state, effects)
	var second: Dictionary = clock.advance_battle(1.0, first["state"], effects)
	_check(first["feedbacks"] == [{"kind": "heal", "targetActorId": holder.id, "value": 2.0}]
		and second["feedbacks"] == [{"kind": "heal", "targetActorId": holder.id, "value": 8.0},
			{"kind": "heal", "targetActorId": holder.id, "value": 2.0}], "distinct effects tick independently in instance order")

	holder = _actor("Holder", "player", 3)
	holder = BattleEffects.apply(holder, effects["ignite"], enemy.id)["actor"]
	holder = BattleEffects.apply(holder, effects["regeneration"], caster.id)["actor"]
	enemy.current_hp = 50.0
	enemy = BattleEffects.apply(enemy, effects["regeneration"], enemy.id)["actor"]
	state = _state([caster, holder, enemy])
	clock = Timeline.new(state.actors)
	var lethal: Dictionary = clock.advance_battle(1.0, state, effects)
	_check(lethal["state"].get_actor(holder.id).current_hp == 0.0 and lethal["feedbacks"].size() == 2
		and lethal["feedbacks"][0]["kind"] == "damage" and lethal["feedbacks"][0]["targetActorId"] == holder.id
		and lethal["feedbacks"][1] == {"kind": "heal", "targetActorId": enemy.id, "value": 8.0},
		"a lethal earlier tick skips the holder's heal and the next actor still ticks")


func _cleanse_casts(registry: DataRegistry, effects: Dictionary) -> void:
	var caster: BattleActor = _actor("Caster")
	caster.skill_ids.append_array(["S_902", "S_903"])
	caster.sp_role = "supporter"
	var holder: BattleActor = _actor("Holder", "player", 40)
	for id: String in ["regeneration", "defense_down", "poison", "ignite", "shock", "freeze", "fire_exposure", "protection"]:
		holder = BattleEffects.apply(holder, effects[id], caster.id)["actor"]
	holder.element = "fire"
	holder.element_stacks = 2
	var state: BattleState = _state([caster, holder, _actor("Defeated", "player", 0), _actor("Enemy", "monster")])
	var before: Dictionary = state.to_snapshot()
	var skill: Dictionary = registry.get_skill("S_902")
	skill["spReward"] = {"trigger": "on_use", "amount": 2}
	var pool: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 10}})
	var options: Dictionary = BattleActionExecutor.availability(state, caster, skill, pool, 0.0, effects)
	_check(options["ids"] == [caster.id, holder.id], "group cleanse includes clean or stunned allies and excludes the defeated")
	var output: Dictionary = BattleActionExecutor.execute_skill(state, skill, options["ids"], null, effects, pool)
	if not output["executed"]:
		_check(false, "group cleanse executes: " + output["reason"])
		return
	var next: BattleState = output["state"]
	var cleaned: BattleActor = next.get_actor(holder.id)
	_check(state.to_snapshot() == before and next.formation.slot_id(holder.id) == state.formation.slot_id(holder.id)
		and cleaned.active_effects == [holder.active_effects[0], holder.active_effects[-1]]
		and cleaned.element == "fire" and cleaned.element_stacks == 2, "cleanse retains formation, elemental stacks, buff order, cursor and charges")
	_check(output["events"].is_empty() and output["feedbacks"] == [{"kind": "cleanse", "targetActorId": holder.id}]
		and output["messages"].has("Caster has no effects to cleanse.")
		and output["messages"].has("Holder was cleansed of Defense Down, Poison, Ignite, Shock, Freeze, Fire Exposure."),
		"plain cleanse reports named removals only once for the affected target")
	var balance: BattlePartyResources = output["partyResources"]
	_check(balance.allies.sp == 9 and pool.allies.sp == 10 and balance.remaining(caster.id, skill["id"], 0.0) == 4.0
		and output["hpChanges"].all(func(change: Dictionary) -> bool:
			return change["outcome"] == "hit" and change["damage"] == 0.0 and change["healed"] == 0.0),
		"group commits cost, cooldown, supporter and on-use awards once with no HP change")
	var clock: Timeline = Timeline.new(next.actors)
	var tick: Dictionary = clock.advance_battle(1.0, next, effects)
	var playout: Dictionary = tick["state"].start_turn(holder.id, effects)
	_check(tick["feedbacks"] == [{"kind": "heal", "targetActorId": holder.id, "value": 8.0}]
		and playout["ok"] and playout["feedbacks"].is_empty()
		and BattleEffects.derive(cleaned, effects)["stats"]["def"] == holder.stats["def"],
		"cleansed holder can act with base DEF and no poison or ignite tick")

	var single: Dictionary = registry.get_skill("S_903")
	var clean_cast: Dictionary = BattleActionExecutor.execute_skill(next, single, [caster.id], null, effects, pool)
	_check(clean_cast["executed"] and clean_cast["feedbacks"].is_empty() and clean_cast["partyResources"].allies.sp == 8
		and clean_cast["partyResources"].remaining(caster.id, single["id"], 0.0) == 4.0,
		"single-target cleanse on a clean actor still commits once")

	var gated: Dictionary = effects.duplicate(true)
	gated["protection"]["blocks"]["skillKinds"] = ["cleanse"]
	gated["shock"]["blocks"] = {"kinds": ["element"], "consume": "never", "skillKinds": ["cleanse"]}
	single.merge({"appliedEffectId": "defense_down", "appliedElement": "fire", "timelineShift": 10}, true)
	var optional: Dictionary = BattleActionExecutor.execute_skill(state, single, [holder.id], null, gated, pool)
	var optional_state: BattleState = optional["state"]
	cleaned = optional_state.get_actor(holder.id)
	_check(optional["executed"] and cleaned.active_effects == [holder.active_effects[0]] and cleaned.element_stacks == 3
		and optional["timelineMoves"] == [{"actorId": holder.id, "delta": 10.0}]
		and optional["feedbacks"].map(func(item: Dictionary) -> String: return item["kind"]) == ["cleanse", "application_blocked", "element"],
		"removal precedes secondary applications, retained wards still gate and timeline shift resolves")


func _cleanse_enemy_ai(registry: DataRegistry, effects: Dictionary) -> void:
	var ai: Dictionary = BattleEnemyAi.from_registry(registry)
	var definition: Dictionary = ai["monsters"]["MON_02"]
	definition["skillIds"].append("S_902")
	definition["aiPattern"] = [{"action": "skill", "skillId": "S_902", "rate": 100}]
	var enemy: BattleActor = BattleActorFactory.create_monster(definition, {"id": "Leader"})["actor"]
	var ally: BattleActor = BattleEffects.apply(_actor("Enemy ally", "monster"), effects["shock"], enemy.id)["actor"]
	var opponent: BattleActor = BattleEffects.apply(_actor("Player"), effects["poison"], enemy.id)["actor"]
	var state: BattleState = _state([enemy, ally, opponent])
	var pool: BattlePartyResources = BattlePartyResources.new({"enemies": {"starting": 9}})
	var plan: Dictionary = BattleEnemyAi.choose(state, enemy.id, ai["monsters"], ai["skills"], BattleAiRolls.fixed([0.0]), effects, pool)
	_check(plan["hasPlan"] and plan["skill"]["id"] == "S_902" and plan["targetIds"] == [enemy.id, ally.id],
		"enemy AI plans group cleanse on its own side")
	var output: Dictionary = BattleActionExecutor.execute_skill(state, plan["skill"], plan["targetIds"], null, effects, pool)
	var next: BattleState = output["state"]
	_check(output["executed"] and next.get_actor(ally.id).active_effects.is_empty()
		and next.get_actor(opponent.id).active_effects == opponent.active_effects
		and output["partyResources"].enemies.sp == 5 and output["partyResources"].allies.sp == 0
		and output["partyResources"].remaining(enemy.id, "S_902", 0.0) == 4.0,
		"enemy cleanse spends and locks only the enemy cast and preserves opponents' effects")


func _key(code: Key, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if not echo:
		event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _scene(name: String) -> bool:
	var end: float = _time + 3
	for frame: int in range(12000):
		if not _router.is_busy() and current_scene != null and current_scene.name == name and current_scene.is_node_ready():
			return true
		if _time >= end:
			break
		await process_frame
	_check(false, "bounded scene " + name)
	return false

func _phase(battle: Node, phase: int, seconds: float = 2) -> bool:
	var end: float = _time + seconds
	for frame: int in range(12000):
		if is_instance_valid(battle) and battle.route_ready and battle.phase == phase:
			return true
		if _time >= end:
			break
		await process_frame
	_check(false, "bounded phase " + str(phase))
	return false

func _fixture(snapshot: Dictionary = {}) -> Node:
	var node: Node = load("res://scenes/battle/battle_scene.tscn").instantiate()
	node.set_script(ControllerFixture)
	if not snapshot.is_empty():
		node.set_meta("snapshot", snapshot)
	var packed: PackedScene = PackedScene.new()
	_check(packed.pack(node) == OK, "pack isolated provider/controller")
	node.free()
	_check(change_scene_to_packed(packed) == OK, "scoped provider replacement preserves active entry")
	if not await _scene("BattleScene"):
		return null
	return current_scene

func _move(id: String) -> bool:
	var targets: Array[Dictionary] = FieldNavigation.find_connected_targets(_session.get_field_definition("FIELD_001"), _session.get_field_snapshot()["currentPanelId"])
	for step: int in range(targets.size() + 1):
		if _session.get_field_snapshot().get("selectedTargetPanelId", "") == id:
			break
		_key(KEY_DOWN)
	_check(_session.get_field_snapshot().get("selectedTargetPanelId", "") == id, "ordinary field selection " + id)
	_key(KEY_ENTER)
	return await _scene("BattleScene")

func _skill(battle: Node, id: String) -> void:
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	var options: Array[Dictionary] = battle.skill_options()
	var index: int = -1
	for i: int in range(options.size()):
		if options[i]["id"] == id:
			index = i
	_check(index >= 0 and options[index]["reason"].is_empty(), "ordinary enabled skill " + id)
	for step: int in range(options.size()):
		if battle.skill_index == index:
			break
		_key(KEY_DOWN)
	_key(KEY_ENTER)
	if battle.phase == Battle.Phase.TARGET_SELECT:
		_key(KEY_ENTER)

func _controller() -> void:
	_check(_router.to_title(), "real Title request")
	await _scene("TitleScene")
	_check(PartyFixture.isolate(_router), "isolated Party Setup save")
	_key(KEY_ENTER)
	if not await _scene("PartySetup"):
		return
	PartyFixture.confirm_default()
	if not await _scene("FieldScene") or not await _move("P_BATTLE_01"):
		return
	var snapshot: Dictionary = current_scene.state.to_snapshot()
	snapshot["actors"][0]["skillIds"].append_array(["S_06", "S_07"])
	var battle: Node = await _fixture(snapshot)
	if not await _phase(battle, Battle.Phase.COMMAND, 12.0):
		return
	var persistent: Dictionary = _session.get_session_snapshot()
	_skill(battle, "S_06")
	var effects: Array[Dictionary] = battle.state.get_actor("PLAYER_01").active_effects
	_check(effects.size() == 1 and effects[0]["remainingTurns"] == 2 and "attack_up" in battle.view.actors["PLAYER_01"].effect_ids, "Focus from the skill menu has a visible icon and ages on completion")
	var end: float = _time + 55.0
	var used_armor: bool = false
	var used_enemy_skill: bool = false
	while _time < end and battle.phase != Battle.Phase.RESULT:
		used_enemy_skill = used_enemy_skill or "Goblin used Guard Break." in battle.state.messages
		if battle.phase == Battle.Phase.COMMAND:
			var actor: BattleActor = battle.state.get_active_actor()
			if actor.id == "PLAYER_01" and not used_armor:
				_skill(battle, "S_07")
				used_armor = "defense_down" in battle.view.actors["MON_02_1"].effect_ids
			elif not used_enemy_skill:
				_key(KEY_DOWN)
				_key(KEY_DOWN)
				_key(KEY_ENTER)
			else:
				_key(KEY_ENTER)
				_key(KEY_ENTER)
		await process_frame
	_check(used_armor and used_enemy_skill and battle.phase == Battle.Phase.RESULT and battle.state.get_result() == "victory",
		"routed encounter uses legal Armor Break and enemy-funded Guard Break before victory")
	_check(_session.get_session_snapshot() == persistent and battle.enemy_timer.is_stopped(), "local battle state does not write back before confirmation")
	for actor: BattleActor in battle.state.actors:
		_check(actor.active_effects.is_empty(), "terminal clears local effects " + actor.id)
	var runtime: Array[Dictionary] = battle.state.party_runtime()
	_key(KEY_ENTER)
	if not await _scene("FieldScene"):
		return
	_check(_session.get_party_snapshot() == runtime and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"], "effect victory commits ordered HP")
	if not await _move("P_BATTLE_02"):
		return
	battle = current_scene
	_check(battle.entry.get_party_snapshot() == runtime and battle.party_resources.allies.sp == 0 and battle.party_resources.enemies.sp == 0,
		"next encounter gets committed HP and fresh side budgets")
	_key(KEY_ESCAPE)
	await _scene("FieldScene")
	_check(_session.get_party_snapshot() == runtime and not _session.get_field_snapshot()["panelStates"]["P_BATTLE_02"]["cleared"], "escape leaves HP and clear status unchanged")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	_owned_before = _registry.get_dataset_snapshot()
	_definitions = BattleEffects.from_registry(_registry)
	_ai = BattleEnemyAi.from_registry(_registry)
	_pure()
	_ai_resources()
	var recovery: DataRegistry = DataRegistry.new()
	if recovery.load_from_dataset(RecoveryFixture.dataset(_owned_before)):
		var effects: Dictionary = BattleEffects.from_registry(recovery)
		_regeneration_clock(recovery, effects)
		_cleanse_casts(recovery, effects)
		_cleanse_enemy_ai(recovery, effects)
	else:
		_check(false, "recovery fixture registry: " + str(recovery.get_errors()))
	await _controller()
	_check(_registry.get_dataset_snapshot() == _owned_before, "pure/controller fixtures never mutate definitions or JSON")
	print("Battle effects/AI smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
