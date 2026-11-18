extends SceneTree
var _passed: int = 0
var _failed: int = 0
var _registry: DataRegistry
var _session: Node
var _router: Node

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", message)

func _actor(id: String, kind: String = "player", hp: int = 100) -> BattleActor:
	var input: Dictionary = {"id": id, "kind": kind, "name": id, "level": 1,
		"stats": {"maxHp": 100, "atk": 23, "def": 0, "cri": 20}, "currentHp": hp,
		"activeEffects": [], "skillIds": ["S_00", "S_01", "S_02", "S_03", "S_04", "S_05", "S_07"]}
	return BattleActor.from_snapshot(input)["actor"]

func _state(entries: Array[BattleActor], active_id: String = "P") -> BattleState:
	var state: BattleState = BattleState.create(entries)["state"]
	state.active_actor_id = active_id
	return state

func _skill(id: String) -> Dictionary:
	return _registry.get_skill(id)

func _self_contained() -> void:
	var p: BattleActor = _actor("P", "player", 30)
	var q: BattleActor = _actor("Q", "summon", 60)
	var a: BattleActor = _actor("A", "monster")
	var b: BattleActor = _actor("B", "boss")
	var state: BattleState = _state([p, q, a, b], "")
	_check(state.get_active_actor() == null and state.actors[0].id == "P", "fresh battle retains roster order and awaits timeline winner")
	state = state.start_turn("P")["state"]
	var prior: Dictionary = state.to_snapshot()
	_check(BattleState.from_snapshot(prior)["state"].get_active_actor().id == "P", "timeline owner survives snapshot round trip")
	var summon: Dictionary = BattleActorFactory.create_summon(_registry.get_player("PLAYER_01"))
	_check(summon["ok"] and summon["actor"].kind == "summon" and summon["actor"].is_ally(), "summon kind representation")
	_check(not _state([_actor("P", "player", 0), a]).start_turn("P")["ok"], "timeline may not select a defeated actor")
	_check(_state([_actor("P", "player", 0), _actor("A", "monster", 0)], "").get_result() == "victory", "empty-side priority")
	_check(_state([_actor("P", "player", 0)]).get_result() == "defeat" and _state([_actor("A", "monster", 0)], "").get_result() == "victory", "side existence checks")
	_check(BattleTargeting.target_ids(state, "A", "enemy_all")["ids"] == ["P", "Q"] and BattleTargeting.target_ids(state, "P", "enemy_all")["ids"] == ["A", "B"], "original target order")
	for target: String in ["ally_one", "ally_all", "enemy_one", "enemy_all", "self"]:
		_check(BattleTargeting.target_ids(state, "Q", target)["ok"], "summon target compatibility " + target)
	var pool: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 12}})
	var heal: Dictionary = BattleActionExecutor.execute_skill(state, _skill("S_02"), ["P"], null, {}, pool)
	_check(heal["executed"] and heal["state"].get_actor("P").current_hp == 60 and heal["partyResources"].allies.sp == 9 and pool.allies.sp == 12, "self healing and staged cost commit")
	_check(heal["feedbacks"] == [{"kind": "heal", "targetActorId": "P", "value": 30.0}], "structured actual recovery")
	var group: Dictionary = BattleActionExecutor.execute_skill(state, _skill("S_05"), ["P", "Q"], null, {}, pool)
	_check(group["executed"] and group["partyResources"].allies.sp == 7 and group["state"].get_actor("P").current_hp == 50 and group["state"].get_actor("Q").current_hp == 80, "group heal charges once")
	_check(group["state"].get_active_actor().id == "P", "timeline owner remains active during presentation")
	_check(state.to_snapshot() == prior and p.current_hp == 30, "action transitions leave input state untouched")
	var changed: BattleActor = heal["state"].get_actor("P")
	changed.stats["atk"] = 999
	changed.skill_ids.clear()
	var snapshot: Dictionary = heal["state"].to_snapshot()
	snapshot["actors"][0]["stats"]["atk"] = 888
	_check(heal["state"].get_actor("P").stats["atk"] == 23 and not heal["state"].get_actor("P").skill_ids.is_empty(), "actor query and snapshot isolate nested data")
	var damaged_target: BattleActor = _actor("A", "monster", 99)
	var capped: Dictionary = BattleResolver.resolve(p, damaged_target, _skill("S_02"))
	_check(capped["feedbacks"][0]["value"] == 1, "healing capped to missing HP")
	var fractional_skill: Dictionary = _skill("S_02")
	fractional_skill["power"] = 0.5
	var fraction: Dictionary = BattleResolver.resolve(p, damaged_target, fractional_skill)
	_check(fraction["defenderAfter"].current_hp == 99.5 and fraction["feedbacks"][0]["value"] == 0.5, "fractional heal power is preserved")
	_rejections(state, pool)
	_assembly_checks()


func _rejections(state: BattleState, pool: BattlePartyResources) -> void:
	var prior: Dictionary = state.to_snapshot()
	var rolls: BattleRolls = BattleRolls.fixed([1])
	for id: String in ["S_03", "S_07"]:
		var output: Dictionary = BattleActionExecutor.execute_skill(state, _skill(id), ["A"], rolls, {}, pool)
		_check(not output["executed"] and str(output["reason"]).begins_with("unknown_effect") and output["state"].to_snapshot() == prior, "missing effect definition rejects " + id)
	var output: Dictionary = BattleActionExecutor.execute_skill(state, _skill("S_01"), ["A"], rolls)
	_check(not output["executed"] and output["reason"] == "Not enough party SP" and rolls.consumed_rolls == 0, "unaffordable action consumes no rolls")
	for invalid_ids: Array in [[], ["MISSING"], ["Q"]]:
		var ids: Array[String] = []
		ids.assign(invalid_ids)
		output = BattleActionExecutor.execute_skill(state, _skill("S_00"), ids, rolls, {}, pool)
		_check(not output["executed"] and rolls.consumed_rolls == 0 and output["state"].to_snapshot() == prior, "target rejection leaves state and rolls untouched")
	var sweep: Dictionary = _skill("S_04")
	output = BattleActionExecutor.execute_skill(state, sweep, ["A", "B"], rolls, {}, pool)
	_check(not output["executed"] and output["reason"] == "insufficient_critical_rolls" and rolls.consumed_rolls == 0
		and pool.allies.sp == 12 and pool.remaining("P", "S_04", 0.0) == 0.0 and output["state"].to_snapshot() == prior,
		"exhausted critical rolls roll back all targets, resources, and cooldown")
	var invalid: BattleRolls = BattleRolls.fixed([101])
	output = BattleActionExecutor.execute_skill(state, sweep, ["A", "B"], invalid, {}, pool)
	_check(not output["executed"] and output["reason"] == "invalid_critical_roll" and invalid.consumed_rolls == 0, "out-of-range critical roll rejects atomically")
	var broken: BattleState = state.copy()
	broken.actors[0].active_effects = [{"effectId":"poison", "sourceActorId":"A", "remainingTurns":0}]
	output = BattleActionExecutor.execute_skill(broken, _skill("S_00"), ["A"], rolls)
	_check(not output["executed"] and output["reason"] == "invalid_effect_entry" and not broken.complete_turn()["ok"], "invalid effect contract is enforced before execution and turn completion")


func _critical_damage() -> void:
	var p: BattleActor = _actor("P")
	var a: BattleActor = _actor("A", "monster")
	var b: BattleActor = _actor("B", "monster")
	var defs: Dictionary = BattleEffects.from_registry(_registry)
	var pool: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 15}, "enemies": {"starting": 15}})
	for id: String in ["S_00", "S_01", "S_11"]:
		var skill: Dictionary = _skill(id)
		skill["power"] = 50
		p.follow_up_skill_id = "S_11"
		for roll: int in [20, 21]:
			var rolls: BattleRolls = BattleRolls.fixed([roll])
			var out: Dictionary = BattleActionExecutor.execute_skill(_state([p, a]), skill, ["A"], rolls, defs, pool, 0.0, "P" if id == "S_11" else "")
			var critical: bool = roll == 20
			_check(out["executed"] and out["hpChanges"][0]["damage"] == (17 if critical else 11)
				and out["feedbacks"][0]["isCritical"] == critical and rolls.consumed_rolls == 1, id + " raw 11.5, critical threshold and final floor")
	var multi: Dictionary = _skill("S_04")
	multi["power"] = 50
	a.stats["cri"] = 100
	var enemy: Dictionary = BattleActionExecutor.execute_skill(_state([p, a], "A"), multi, ["P"], BattleRolls.fixed([100]), defs, pool)
	_check(enemy["executed"] and enemy["feedbacks"][0]["isCritical"] and enemy["hpChanges"][0]["damage"] == 17, "enemy uses its own 100 percent critical chance")
	var rolls: BattleRolls = BattleRolls.fixed([20, 21])
	var group: Dictionary = BattleActionExecutor.execute_skill(_state([p, a, b]), multi, ["A", "B"], rolls, defs, pool)
	_check(group["executed"] and group["feedbacks"][0]["isCritical"] and not group["feedbacks"][1]["isCritical"]
		and group["hpChanges"][0]["damage"] == 17 and group["hpChanges"][1]["damage"] == 11 and rolls.consumed_rolls == 2, "multi-target critical rolls are independent")
	p.stats["cri"] = 0
	var direct: Dictionary = _skill("S_00")
	direct["power"] = 50
	var result: Dictionary = BattleResolver.resolve(p, a, direct, BattleRolls.fixed([1]), defs)
	_check(result["damage"] == 11 and not result["feedbacks"][0]["isCritical"], "zero percent never critical")
	p.stats["cri"] = 100
	a.current_hp = 3
	result = BattleResolver.resolve(p, a, direct, BattleRolls.fixed([100]), defs)
	_check(result["damage"] == 3 and result["feedbacks"][0]["isCritical"], "critical actual loss clamps to remaining HP")
	a.current_hp = 100
	var fixed: Dictionary = direct.duplicate(true)
	fixed.merge({"damageType":"fixed", "fixedDamage":11}, true)
	rolls = BattleRolls.fixed([])
	result = BattleResolver.resolve(p, a, fixed, rolls, defs)
	_check(result["damage"] == 11 and not result["feedbacks"][0]["isCritical"] and rolls.consumed_rolls == 0, "fixed damage at 100 percent consumes no roll")
	direct["power"] = 0
	result = BattleResolver.resolve(p, a, direct, rolls, defs)
	_check(result["damage"] == 0 and rolls.consumed_rolls == 0, "zero raw damage consumes no roll")
	direct["power"] = 50
	a.damage_profile = {"blocks": ["physical"]}
	result = BattleResolver.resolve(p, a, direct, rolls, defs)
	_check(result["outcome"] == "immune" and rolls.consumed_rolls == 0, "profile immunity consumes no roll")
	a.damage_profile = {}
	var shielded: BattleActor = BattleEffects.apply(a, defs["invulnerability"], "A")["actor"]
	result = BattleResolver.resolve(p, shielded, direct, rolls, defs)
	_check(result["immunityReason"] == "effect_block" and rolls.consumed_rolls == 0, "effect gate consumes no critical roll")
	var periodic: Dictionary = BattleResolver.periodic_damage(p, a.copy(), defs["ignite"], defs)
	_check(periodic["loss"] == 5 and not periodic["isCritical"], "Ignite at source cri 100 stays at five")
	var poisoned: BattleActor = BattleEffects.apply(a, defs["poison"], "P")["actor"]
	var start: Dictionary = _state([p, poisoned], "").start_turn("A", defs)
	_check(start["feedbacks"][0]["value"] == 5 and not start["feedbacks"][0].has("isCritical"), "max HP damage stays ordinary at source cri 100")
	var provider: BattleRolls = BattleRolls.new()
	var valid: bool = true
	for index: int in range(128):
		var value: int = provider.next_critical()["value"]
		valid = valid and value >= 1 and value <= 100
	_check(valid and provider.consumed_rolls == 128, "production single integer roll range 1 to 100")

func _assembly_checks() -> void:
	var party: Array[Dictionary] = [{"playerId": "PLAYER_01", "currentHp": 12}, {"playerId": "PLAYER_02", "currentHp": 0}, {"playerId": "PLAYER_03", "currentHp": 44}]
	var before: Array[Dictionary] = party.duplicate(true)
	for id: String in ["ENC_001", "ENC_002", "ENC_BOSS_001"]:
		var result: Dictionary = BattleActorFactory.assemble(party, _registry.get_encounter(id), _registry)
		_check(result["ok"] and result["state"].party_runtime() == party, "real entry HP, zero-HP actor, and order: " + id)
		var enemy: BattleActor = result["state"].actors[3]
		_check(enemy.id == enemy.data_id + "_1" and enemy.has_data_id and enemy.name == _registry.get_monster(enemy.data_id)["name"], "singleton enemy ID/dataId/name")
	var encounter: Dictionary = {"enemies": [{"monsterId": "MON_01"}, {"monsterId": "MON_02", "count": 1}, {"monsterId": "MON_01", "count": 27}]}
	var created: Dictionary = BattleActorFactory.assemble(party, encounter, _registry)
	_check(created["ok"], "synthetic repeated-monster count default")
	var actors: Array[BattleActor] = created["state"].actors
	_check(actors[3].id == "MON_01_1" and actors[4].id == "MON_02_1" and actors[5].id == "MON_01_2" and actors[3].name.ends_with(" A") and actors[29].name.ends_with(" 26") == false and actors[30].name.ends_with(" 27") and actors[31].name.ends_with(" 28"), "per-monster source order/naming A-Z then numeric")
	_check(actors[29].name.ends_with(" Z"), "index 26 suffix Z")
	_check(party == before, "assembly never modifies entry snapshot")
	for count: Variant in [null, 0, 1.5]:
		_check(not BattleActorFactory.assemble(party, {"enemies": [{"monsterId": "MON_01", "count": count}]}, _registry)["ok"], "invalid explicit count rejects without partial state")
	var duplicate: Array[Dictionary] = [party[0], party[0]]
	_check(not BattleActorFactory.assemble(duplicate, encounter, _registry)["ok"], "duplicate entry party rejects")
	_check(not BattleActorFactory.assemble(party, {"enemies": [{"monsterId": "MON_MISSING"}]}, _registry)["ok"], "unknown monster rejects")
	var definition: Dictionary = _registry.get_player("PLAYER_01")
	definition["currentHp"] = -3
	var clamped: BattleActor = BattleActorFactory.create_player(definition)["actor"]
	_check(clamped.current_hp == 0 and not clamped.has_data_id, "factory initial clamps, no fabricated dataId")

func _key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _wait_scene(name: String) -> bool:
	var begin: int = Time.get_ticks_msec()
	for frame: int in range(12000):
		if not _router.is_busy() and current_scene != null and current_scene.name == name and current_scene.is_node_ready():
			return true
		if Time.get_ticks_msec() - begin > 4000:
			break
		await process_frame
	_check(false, "bounded actual scene readiness: " + name)
	return false

func _integration() -> void:
	_check(_router.start_new_game(), "actual T07 new-game route")
	if not await _wait_scene("FieldScene"):
		return
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12}]), "actual entry partial HP fixture")
	_key(KEY_ENTER)
	if not await _wait_scene("BattleScene"):
		return
	var entry: BattleEntryContext = _router.get_battle_entry()
	var entry_before: Dictionary = entry.to_dictionary()
	var before: Dictionary = _session.get_session_snapshot()
	var created: Dictionary = BattleActorFactory.create_from_entry(entry, _registry)
	_check(created["ok"] and created["state"].actors[0].current_hp == 12 and created["state"].actors[3].data_id == "MON_02", "explicit core creation from actual T07 entry/encounter")
	var core: BattleState = created["state"]
	core.actors[0].current_hp = 1
	core.actors[0].stats["atk"] = 999
	entry.get_party_snapshot()[0]["currentHp"] = 999
	_check(_session.get_session_snapshot() == before and entry.to_dictionary() == entry_before and _router.get_battle_entry().to_dictionary() == entry_before, "core mutations never change GameSession or active entry")
	_check(current_scene.name == "BattleScene" and "ENC_001" in current_scene.get_node("EntryDiagnostic").text, "Battle local UI preserves the actual encounter entry")
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return
	_check(_session.get_party_snapshot() == before["party"] and not _router.has_active_battle(), "cleanup uses established escape policy, no fixture result writeback")

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	var definitions: Dictionary = _registry.get_dataset_snapshot()
	_self_contained()
	_critical_damage()
	await _integration()
	_check(_registry.get_dataset_snapshot() == definitions, "core and routing integration preserve registry definitions")
	print("Battle core smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

