extends SceneTree
const Battle = preload("res://scenes/battle/battle_scene.gd")
class ControllerFixture extends Battle:
	func _create_initial_state(context: BattleEntryContext, definitions: DataRegistry) -> Dictionary:
		return BattleState.from_snapshot(get_meta("snapshot")) if has_meta("snapshot") else super._create_initial_state(context, definitions)
	func _create_roll_provider() -> BattleRolls:
		var sequence: Array[Dictionary] = []
		for index: int in range(100):
			sequence.append({"hitRoll": 1, "criticalRoll": 100, "damageRoll": 100})
		return BattleRolls.fixed(sequence)
	func _create_ai_roll_provider() -> BattleAiRolls:
		var units: Array[float] = []
		for index: int in range(100):
			units.append(float(get_meta("unit", 0.99)))
		return BattleAiRolls.fixed(units)

var _passed: int = 0
var _failed: int = 0
var _parity_count: int = 0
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

func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func _actor(id: String, kind: String = "player", hp: float = 100, dex: int = 10) -> BattleActor:
	return BattleActor.from_snapshot({"id": id, "kind": kind, "name": id, "level": 1, "stats": {"maxHp": 100, "maxSp": 50, "str": 7, "vit": 7, "dex": dex, "int": 5, "atk": 17, "def": 5, "cri": 20},
		"currentHp": hp, "currentSp": 12, "isGuarding": false, "activeEffects": [], "skillIds": ["S_00", "S_01", "S_02", "S_03", "S_04", "S_05", "S_06", "S_07"]})["actor"]

func _state(actors: Array[BattleActor]) -> BattleState:
	return BattleState.create(actors)["state"]

func _bundle(hit: float = 1, critical: float = 100) -> Dictionary:
	return {"hitRoll": hit, "criticalRoll": critical, "damageRoll": 100}

func _effect(id: String, turns: int = 3, source: String = "P") -> Dictionary:
	return {"effectId": id, "sourceActorId": source, "remainingTurns": turns}

func _apply(actor: BattleActor, id: String, source: String = "P") -> BattleActor:
	return BattleEffects.apply(actor, _definitions[id], source)["actor"]

func _execute(state: BattleState, skill_id: String, ids: Array[String], sequence: Array[Dictionary]) -> Dictionary:
	return BattleActionExecutor.execute_skill(state, _registry.get_skill(skill_id), ids, BattleRolls.fixed(sequence), _definitions)

func _pure() -> void:
	var p: BattleActor = _actor("P")
	var a: BattleActor = _actor("A", "monster", 100, 9)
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
	_check(state.turn_order_actor_ids == ["P", "A"], "effects preserve fixed base DEX order")
	_check(BattleEffects.indicators(p, _definitions).map(func(d: Dictionary) -> String: return d["id"]) == ["attack_up", "defense_down", "poison"], "indicator buff/debuff/status then ID order")

	p = _actor("P")
	p.is_guarding = true
	state = _state([p, a])
	var rolls: BattleRolls = BattleRolls.fixed([_bundle(100)])
	var focus: Dictionary = BattleActionExecutor.execute_skill(state, _registry.get_skill("S_06"), ["P"], rolls, _definitions)
	var focused: BattleActor = focus["state"].get_actor("P")
	_check(focus["executed"] and focused.active_effects == [_effect("attack_up", 2)] and not focused.is_guarding and focused.current_sp == 12 and rolls.consumed_bundles == 0, "Focus guaranteed self merge and immediate duration 3 to 2 without a roll")
	print("FOCUS_TRACE applied=3; after Focus completion=", focused.active_effects[0]["remainingTurns"])
	var armor_hit: Dictionary = BattleResolver.resolve(p, a, _registry.get_skill("S_07"), _bundle(), null, _definitions)
	a.is_guarding = true
	var armor_miss: Dictionary = BattleResolver.resolve(p, a, _registry.get_skill("S_07"), _bundle(100, 1), null, _definitions)
	_check(armor_hit["damage"] == 0 and armor_hit["criticalChance"] == 0 and armor_hit["defenderAfter"].active_effects[0]["effectId"] == "defense_down", "Armor Break applies normal hostile hit with no damage/critical")
	_check(armor_miss["outcome"] == "miss" and armor_miss["defenderAfter"].is_guarding and armor_miss["defenderAfter"].active_effects.is_empty() and not armor_miss["attackerAfter"].is_guarding, "debuff miss clears caster guard but preserves target guard/effects")
	var sting: Dictionary = BattleResolver.resolve(p, a, _registry.get_skill("S_03"), _bundle(), null, _definitions)
	_check(sting["defenderAfter"].active_effects[0]["effectId"] == "poison" and not sting["defenderAfter"].is_guarding and sting["attackerAfter"].current_sp == 10, "Poison Sting applies on surviving hit, costs SP and consumes target guard")
	a.current_hp = 1
	var lethal: Dictionary = BattleResolver.resolve(p, a, _registry.get_skill("S_03"), _bundle(), null, _definitions)
	a.damage_profile = {"resistances": {"physical": "null"}}
	var immune: Dictionary = BattleResolver.resolve(p, a, _registry.get_skill("S_03"), {}, null, _definitions)
	_check(lethal["defenderAfter"].current_hp == 0 and lethal["defenderAfter"].active_effects.is_empty()
		and immune["outcome"] == "immune" and immune["defenderAfter"].active_effects.size() == 1, "lethal hit skips poison; damage-only immunity allows it")
	var poisoned: BattleActor = _apply(_actor("P", "player", 20), "poison")
	var healed: Dictionary = BattleResolver.resolve(p, poisoned, _registry.get_skill("S_02"), _bundle(), null, _definitions)
	_check(healed["defenderAfter"].active_effects.size() == 1, "healing does not cleanse")

	p = _apply(_actor("P"), "attack_up")
	a = _actor("A", "monster", 1, 9)
	a.is_guarding = true
	a = _apply(a, "poison")
	var b: BattleActor = _apply(_actor("B", "monster", 1, 8), "poison")
	var c: BattleActor = _actor("C", "monster", 100, 7)
	state = _state([p, a, b, c])
	var guarded: Dictionary = BattleActionExecutor.execute_guard(state, _definitions)
	_check(guarded["executed"] and guarded["state"].get_active_actor().id == "C" and guarded["feedbacks"].size() == 2 and guarded["feedbacks"][0]["value"] == 1 and guarded["feedbacks"][1]["value"] == 1, "bounded multiple poisoned-death skips and actual loss feedback")
	_check(guarded["state"].get_actor("A").is_guarding and guarded["state"].get_actor("P").active_effects[0]["remainingTurns"] == 2, "poison ignores/preserves guard and only completed actor ages")
	a = _apply(_actor("A", "monster", 0.5, 9), "poison")
	var start: Dictionary = BattleEffects.start_actor(a, _definitions)
	_check(start["actor"].current_hp == 0 and start["feedbacks"][0]["value"] == 0.5, "lethal fractional poison reports actual loss without negative HP")
	a = _actor("A", "monster", 1, 9)
	a.stats["maxHp"] = 19
	a = _apply(a, "poison")
	_check(BattleEffects.start_actor(a, _definitions)["feedbacks"][0]["value"] == 1, "poison minimum one damage")
	p = _apply(_actor("P"), "attack_up")
	p.active_effects[0]["remainingTurns"] = 1
	a = _apply(_actor("A", "monster", 1, 9), "poison")
	guarded = BattleActionExecutor.execute_guard(_state([p, a]), _definitions)
	_check(guarded["state"].get_result() == "victory" and guarded["state"].get_actor("P").active_effects.is_empty() and guarded["state"].get_actor("A").active_effects.is_empty() and "expired from P" in guarded["messages"][1] and guarded["feedbacks"][0]["value"] == 1, "Guard expires and poison determines terminal result with ordered messages/cleanup")
	print("POISON_TRACE next A: HP 1->0; active result=", guarded["state"].get_result(), "; feedback=", guarded["feedbacks"])
	var unknown: Dictionary = _registry.get_skill("S_03")
	unknown["appliedEffectId"] = "UNKNOWN"
	state = _state([_actor("P"), _actor("A", "monster")])
	before = state.to_snapshot()
	rolls = BattleRolls.fixed([_bundle()])
	var rejected: Dictionary = BattleActionExecutor.execute_skill(state, unknown, ["A"], rolls, _definitions)
	_check(not rejected["executed"] and rolls.consumed_bundles == 0 and rejected["state"].to_snapshot() == before, "unknown effect definition rejection atomic")
	var invalid_defs: Dictionary = _definitions.duplicate(true)
	invalid_defs["poison"]["startOfTurn"]["kind"] = "UNSUPPORTED"
	rejected = BattleActionExecutor.execute_skill(state, _registry.get_skill("S_03"), ["A"], rolls, invalid_defs)
	_check(not rejected["executed"] and rolls.consumed_bundles == 0 and rejected["state"].to_snapshot() == before, "unsupported mechanic rejection atomic")
	state.actors[0].current_sp = 0
	rejected = BattleActionExecutor.execute_skill(state, _registry.get_skill("S_03"), ["A"], rolls, _definitions)
	_check(not rejected["executed"] and rejected["reason"] == "insufficient_sp" and rolls.consumed_bundles == 0, "effect skill SP rejection consumes nothing")
	var multi: BattleState = _state([_actor("P"), _actor("A", "monster"), _actor("B", "monster", 100, 8)])
	rolls = BattleRolls.fixed([_bundle()])
	var debuff: Dictionary = _registry.get_skill("S_07")
	debuff["target"] = "enemy_all"
	rejected = BattleActionExecutor.execute_skill(multi, debuff, ["A", "B"], rolls, _definitions)
	_check(not rejected["executed"] and rolls.consumed_bundles == 0 and rejected["state"].to_snapshot() == multi.to_snapshot(), "multi roll checkpoint rolls back entire action")

	var overflow_defs: Dictionary = _definitions.duplicate(true)
	overflow_defs["attack_up"]["statModifiers"]["atkPercent"] = 1.0e308
	var overflow_state: BattleState = _state([_apply(_actor("P"), "attack_up"), _actor("A", "monster")])
	rolls = BattleRolls.fixed([_bundle()])
	rejected = BattleActionExecutor.execute_skill(overflow_state, _registry.get_skill("S_00"), ["A"], rolls, overflow_defs)
	_check(not rejected["executed"] and rejected["reason"] == "invalid_derived_stat" and rolls.consumed_bundles == 0 and rejected["state"].to_snapshot() == overflow_state.to_snapshot(), "overflow modifier rejected with full roll/state rollback")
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
	monster.current_sp = 0
	state = _state([monster, _actor("P")])
	before = state.to_snapshot()
	ai_rolls = BattleAiRolls.fixed([0.99])
	var plan: Dictionary = BattleEnemyAi.choose(state, monster.id, _ai["monsters"], _ai["skills"], ai_rolls, _definitions)
	_check(plan["ok"] and plan["hasPlan"] and plan["skill"]["id"] == "S_00" and ai_rolls.consumed == 1 and state.to_snapshot() == before, "selected exhausted Sting falls back once; planning readonly")
	var missing: Dictionary = _ai["skills"].duplicate(true)
	missing.erase("S_00")
	missing.erase("S_03")
	plan = BattleEnemyAi.choose(state, monster.id, _ai["monsters"], missing, BattleAiRolls.fixed([0.99]), _definitions)
	_check(plan["ok"] and not plan["hasPlan"], "failed fallback returns legitimate no plan")
	monster.data_id = "UNKNOWN"
	plan = BattleEnemyAi.choose(_state([monster, _actor("P")]), monster.id, _ai["monsters"], _ai["skills"], BattleAiRolls.fixed([0]), _definitions)
	_check(not plan["ok"], "unknown monster dataId diagnosed before planning")

func _resolve_snapshot(result: Dictionary) -> Dictionary:
	var value: Dictionary = result.duplicate(true)
	value.erase("ok")
	value.erase("error")
	for field: String in ["hpDelta", "damageType", "immunityReason", "healed", "events"]:
		value.erase(field)
	for key: String in ["attacker", "attackerAfter", "defenderBefore", "defenderAfter"]:
		value[key] = result[key].to_snapshot()
	return value

func _parity(path: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	_check(file != null, "independent source baseline opens")
	if file == null:
		return
	var baseline: Dictionary = JSON.parse_string(file.get_as_text())
	var replaced: int = 0
	for fixture: Dictionary in baseline["cases"]:
		var input: Dictionary = fixture["input"]
		if fixture["op"] in ["derive", "execute_effect", "plan"] or (fixture["op"] == "resolve_effect" and input["skill"]["effectKind"] in ["damage", "special"]):
			replaced += 1
			continue
		var definitions: Dictionary = input.get("definitions", _definitions)
		var actor: BattleActor = BattleActor.from_snapshot(input["actor"])["actor"] if input.has("actor") else null
		var actual: Variant
		match fixture["op"]:
			"apply": actual = BattleEffects.apply(actor, input["definition"], input["source"])["actor"].to_snapshot()
			"remove": actual = BattleEffects.remove(actor, input["id"]).to_snapshot()
			"clear": actual = BattleEffects.clear_actor(actor).to_snapshot()
			"derive": actual = BattleEffects.derive(actor, definitions)["stats"]
			"age":
				var value: Dictionary = BattleEffects.complete_actor(actor)
				actual = {"actor": value["actor"].to_snapshot(), "expiredEffectIds": value["expiredEffectIds"]}
			"start":
				var value: Dictionary = BattleEffects.start_actor(actor, definitions)
				actual = {"actor": value["actor"].to_snapshot(), "messages": value["messages"], "feedbacks": value["feedbacks"]}
			"resolve_effect":
				var attacker: BattleActor = BattleActor.from_snapshot(input["attacker"])["actor"]
				var defender: BattleActor = BattleActor.from_snapshot(input["defender"])["actor"]
				var value: Dictionary = BattleResolver.resolve(attacker, defender, input["skill"], input, null, definitions)
				_check(value["ok"], "parity resolver accepted " + fixture["name"])
				if not value["ok"]:
					continue
				actual = _resolve_snapshot(value)
			"complete":
				var state: BattleState = BattleState.from_snapshot(input["state"])["state"]
				var value: Dictionary = state.complete_turn(definitions)
				actual = {"state": value["state"].to_snapshot(), "feedbacks": value["feedbacks"]}
			"execute_effect", "guard_effect":
				var state: BattleState = BattleState.from_snapshot(input["state"])["state"]
				var ids: Array[String] = []
				ids.assign(input["targetIds"])
				var sequence: Array[Dictionary] = []
				sequence.assign(input["bundles"])
				var rolls: BattleRolls = BattleRolls.fixed(sequence)
				var value: Dictionary = BattleActionExecutor.execute_guard(state, definitions) if fixture["op"] == "guard_effect" else BattleActionExecutor.execute_skill(state, input["skill"], ids, rolls, definitions)
				actual = {"state": value["state"].to_snapshot(), "executed": value["executed"], "feedbacks": value["feedbacks"], "consumed": rolls.consumed_bundles, "result": value["state"].get_result()}
			"weighted":
				var value: Dictionary = BattleEnemyAi.select_weighted(input["pattern"], BattleAiRolls.fixed([float(input["unit"])]))
				actual = null if value["entry"].is_empty() else value["entry"]
			"plan":
				var state: BattleState = BattleState.from_snapshot(input["state"])["state"]
				var value: Dictionary = BattleEnemyAi.choose(state, input["actorId"], input["monsters"], input["skills"], BattleAiRolls.fixed([float(input["unit"])]), definitions)
				_check(value["ok"], "parity planner accepted " + fixture["name"])
				if not value["ok"]:
					continue
				actual = {"skill": value["skill"], "targetId": value["targetId"]} if value["hasPlan"] else null
			_:
				_check(false, "unknown source parity op")
				continue
		_check(_json(actual) == fixture["expected"], "source parity " + fixture["name"])
		_parity_count += 1
	print("Independent effect/AI source comparisons: ", _parity_count, "; legacy effect/damage/target cases superseded by T03: ", replaced)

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

func _guard() -> void:
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_ENTER)

func _controller() -> void:
	_check(_router.to_title(), "real Title request")
	await _scene("TitleScene")
	_key(KEY_ENTER)
	if not await _scene("FieldScene") or not await _move("P_BATTLE_01"):
		return
	var battle: Node = await _fixture()
	var persistent: Dictionary = _session.get_session_snapshot()
	_skill(battle, "S_06")
	_check(battle.state.get_actor("PLAYER_01").active_effects[0]["remainingTurns"] == 2 and "attack_up" in battle.view.actors["PLAYER_01"].effect_ids, "actual Focus UI self merge 3->2 and indicator")
	var armor_used: bool = false
	var sting_used: bool = false
	var heal_used: bool = false
	var observed_poison: bool = false
	var end: float = _time + 25
	for frame: int in range(12000):
		for message: String in battle.state.messages:
			observed_poison = observed_poison or "damage from Poison" in message
		if battle.phase == Battle.Phase.RESULT:
			break
		if battle.phase == Battle.Phase.COMMAND:
			var actor: BattleActor = battle.state.get_active_actor()
			if actor.id == "PLAYER_01" and not armor_used:
				_skill(battle, "S_07")
				armor_used = true
			elif actor.id == "PLAYER_01" and not sting_used:
				_skill(battle, "S_03")
				sting_used = true
			elif actor.id == "PLAYER_02" and armor_used and not heal_used:
				_skill(battle, "S_02")
				heal_used = true
			elif actor.id == "PLAYER_03" and armor_used and not sting_used:
				_guard()
			else:
				_key(KEY_ENTER)
				_key(KEY_ENTER)
		if _time >= end:
			break
		await process_frame
	_check(battle.phase == Battle.Phase.RESULT and battle.state.get_result() == "victory" and armor_used and sting_used and observed_poison, "ordinary unchanged production encounter/effect actions produce poison-bearing victory")
	_check(_session.get_session_snapshot() == persistent and battle.enemy_timer.is_stopped(), "no pre-confirm writeback after effects/terminal")
	for actor: BattleActor in battle.state.actors:
		_check(actor.active_effects.is_empty(), "terminal clears local effects " + actor.id)
	var runtime: Array[Dictionary] = battle.state.party_runtime()
	print("EFFECT_GAMEPLAY entry=", JSON.stringify(battle.entry.get_party_snapshot()), " result=", JSON.stringify(runtime))
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	if not await _scene("FieldScene"):
		return
	_check(_session.get_party_snapshot() == runtime and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"], "T10 writes actual effect-battle HP/SP once")
	if not await _move("P_BATTLE_02"):
		return
	battle = await _fixture()
	for actor: BattleActor in battle.state.actors:
		_check(actor.active_effects.is_empty() and not actor.is_guarding, "next entry starts fresh effects/guard " + actor.id)
	_check(battle.entry.get_party_snapshot() == runtime and battle.state.get_active_actor().id == "MON_03_1", "normal Hornet encounter receives committed party")
	if not await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		return
	var hp: float = battle.state.get_actor("PLAYER_01").current_hp
	_check(battle.state.get_actor("MON_03_1").current_sp == 0 and "poison" in battle.view.actors["PLAYER_01"].get_meta("effect_ids") and "damage from Poison" in "\n".join(battle.state.messages), "weighted Hornet Sting applies poison then one turn-start tick")
	var resolved: Dictionary = battle.state.to_snapshot()
	var draws: int = battle.rolls.consumed_bundles
	for index: int in range(3):
		battle._refresh()
		_key(KEY_ENTER)
		_key(KEY_ESCAPE)
	_check(battle.state.to_snapshot() == resolved and battle.rolls.consumed_bundles == draws, "redraw and resolution input cannot repeat poison")
	await _phase(battle, Battle.Phase.COMMAND)
	_guard()
	await _phase(battle, Battle.Phase.COMMAND)
	_guard()
	await _phase(battle, Battle.Phase.COMMAND)
	_guard()
	await _phase(battle, Battle.Phase.ENEMY_WAIT) # Slime waits after player feedback.
	await _phase(battle, Battle.Phase.ACTION_FEEDBACK) # Slime action.
	await _phase(battle, Battle.Phase.ENEMY_WAIT) # Hornet waits after Slime feedback.
	await _phase(battle, Battle.Phase.ACTION_FEEDBACK) # Hornet fallback.
	_check(battle.state.get_actor("MON_03_1").current_sp == 0 and "Hornet used Attack." in battle.recent_messages and battle.state.get_actor("PLAYER_01").current_hp < hp, "exhausted selected Hornet skill falls back to Attack; later periodic damage retained")
	await _phase(battle, Battle.Phase.COMMAND)
	var alive: BattleActor = battle.state.get_actor("PLAYER_01")
	alive = BattleEffects.apply(alive, _definitions["attack_up"], "PLAYER_01")["actor"]
	alive = BattleEffects.apply(alive, _definitions["defense_down"], "PLAYER_01")["actor"]
	battle.state = battle.state.update_actor(alive)
	battle._refresh()
	var effect_ids: Array = battle.view.actors["PLAYER_01"].get_meta("effect_ids")
	_check(effect_ids == ["attack_up", "defense_down", "poison"] and battle.view.actors["PLAYER_01"].icons.size() == 5, "fixture badge display order separate from runtime order; no duration numbers")
	var nodes: Array[Node] = battle.view.get_children()
	resolved = battle.state.to_snapshot()
	battle._refresh()
	_check(nodes == battle.view.get_children() and resolved == battle.state.to_snapshot(), "effect UI controls reused and readonly")
	# Rejected Escape preserves effects/local HP; accepted Escape clears only effects.
	_router._locked = true
	battle._request_return()
	_router._locked = false
	_check(battle.state.to_snapshot() == resolved, "rejected Escape cannot clear effects or local HP")
	_key(KEY_ESCAPE)
	_check(battle.state.get_actor("PLAYER_01").active_effects.is_empty() and battle.state.get_actor("PLAYER_01").current_hp == alive.current_hp, "accepted Escape cleanup preserves local poison damage until disposal")
	await _scene("FieldScene")
	_check(_session.get_party_snapshot() == runtime and not _session.get_field_snapshot()["panelStates"]["P_BATTLE_02"]["cleared"], "escape discards poison HP/SP and leaves panel uncleared")

	# Isolated current-HP fixture: periodic kills both enemies before any AI scheduling.
	_key(KEY_ENTER) # Field's valid outgoing target may be P_BATTLE_01; navigate explicitly below.
	if current_scene.name == "FieldScene":
		for step: int in range(8):
			if _session.get_field_snapshot().get("selectedTargetPanelId", "") == "P_BATTLE_02":
				break
			_key(KEY_DOWN)
		_key(KEY_ENTER)
	if not await _scene("BattleScene"):
		return
	battle = current_scene
	var snapshot: Dictionary = battle.state.to_snapshot()
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] in ["monster", "boss"]:
			actor["currentHp"] = 1
			actor["activeEffects"] = [_effect("poison", 3, "PLAYER_03")]
	for actor: Dictionary in snapshot["actors"]:
		if actor["id"] == "PLAYER_03":
			actor["activeEffects"] = [_effect("poison", 3, "MON_03_1")]
	snapshot["turnIndex"] = snapshot["turnOrderActorIds"].find("PLAYER_02")
	battle = await _fixture(snapshot)
	_guard()
	_check(battle.state.get_actor("PLAYER_03").current_hp == 42 and battle.feedbacks[0]["value"] == 2 and battle.rolls.consumed_bundles == 0, "scoped incoming player poison damage precedes action and persists in core HP")
	await _phase(battle, Battle.Phase.COMMAND)
	_guard()
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.state.get_result() == "victory" and battle.rolls.consumed_bundles == 0 and battle.ai_rolls.consumed == 0 and battle.feedbacks.size() == 2, "scoped multiple periodic deaths finish core victory without enemy/combat rolls")
	print("PERIODIC_CONTROLLER_TRACE ", battle.feedbacks)
	var stale: Callable = battle._feedback_callback
	await _phase(battle, Battle.Phase.RESULT)
	resolved = battle.state.to_snapshot()
	stale.call()
	_check(battle.state.to_snapshot() == resolved and battle.enemy_timer.is_stopped() and battle.executed_actions == 2, "late duplicate feedback cannot repeat tick/schedule defeated actor")
	runtime = battle.state.party_runtime()
	_key(KEY_ENTER)
	await _scene("FieldScene")
	_check(_session.get_party_snapshot() == runtime and _session.get_field_snapshot()["panelStates"]["P_BATTLE_02"]["cleared"] and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"], "periodic result commits exact ordered party/matching panel and previous clear")

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	_owned_before = _registry.get_dataset_snapshot()
	_definitions = BattleEffects.from_registry(_registry)
	_ai = BattleEnemyAi.from_registry(_registry)
	_pure()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--source-baseline" in args:
		_parity(args[args.find("--source-baseline") + 1])
	await _controller()
	_check(_registry.get_dataset_snapshot() == _owned_before, "pure/controller fixtures never mutate definitions or JSON")
	print("Battle effects/AI smoke: %d passed, %d failed; %d independent source cases" % [_passed, _failed, _parity_count])
	quit(0 if _failed == 0 else 1)
