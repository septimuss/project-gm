extends SceneTree
var _passed: int = 0
var _failed: int = 0
var _parity_cases: int = 0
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

func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func _actor(id: String, kind: String = "player", hp: int = 100, dex: int = 10) -> BattleActor:
	var input: Dictionary = {"id": id, "kind": kind, "name": id, "level": 1,
		"stats": {"maxHp": 100, "maxSp": 50, "str": 7, "vit": 7, "dex": dex, "int": 5, "atk": 17, "def": 5, "cri": 20},
		"currentHp": hp, "currentSp": 12, "isGuarding": false, "activeEffects": [],
		"skillIds": ["S_00", "S_01", "S_02", "S_04", "S_05"]}
	return BattleActor.from_snapshot(input)["actor"]

func _state(entries: Array[BattleActor]) -> BattleState:
	return BattleState.create(entries)["state"]

func _fixed(hit: float = 1, critical: float = 100, damage: float = 100) -> Dictionary:
	return {"hitRoll": hit, "criticalRoll": critical, "damageRoll": damage}

func _skill(id: String) -> Dictionary:
	return _registry.get_skill(id)

func _resolve_snapshot(result: Dictionary) -> Dictionary:
	var snapshot: Dictionary = result.duplicate()
	snapshot.erase("ok")
	snapshot.erase("error")
	for field: String in ["hpDelta", "damageType", "immunityReason", "healed", "events"]:
		snapshot.erase(field)
	for key: String in ["attacker", "attackerAfter", "defenderBefore", "defenderAfter"]:
		snapshot[key] = result[key].to_snapshot()
	return snapshot

func _state_from(snapshot: Dictionary) -> BattleState:
	var result: Dictionary = BattleState.from_snapshot(snapshot)
	if not result["ok"]:
		_check(false, "parse source state: " + str(result["error"]))
		return null
	return result["state"]

func _baseline(path: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_check(false, "source baseline opens: " + path)
		return
	var baseline: Variant = JSON.parse_string(file.get_as_text())
	if typeof(baseline) != TYPE_DICTIONARY or not baseline.has("cases"):
		_check(false, "source baseline shape")
		return
	var replaced: int = 0
	for fixture: Dictionary in baseline["cases"]:
		var input: Dictionary = fixture["input"]
		if fixture["op"] in ["formula", "critical", "execute"] or (fixture["op"] == "resolve" and input["skill"]["effectKind"] == "damage"):
			replaced += 1
			continue
		var actual: Variant
		match fixture["op"]:
			"assemble":
				var party: Array[Dictionary] = []
				for member: Dictionary in input["party"]:
					party.append(member)
				var created: Dictionary = BattleActorFactory.assemble(party, input["encounter"], _registry)
				_check(created["ok"], "source assembly accepted: " + fixture["name"])
				if not created["ok"]:
					continue
				actual = created["state"].to_snapshot()
				# The archived Phaser snapshot predates Godot's T02 role metadata.
				var archived_actors: Array = fixture["expected"]["actors"]
				for index: int in range(actual["actors"].size()):
					var actor: Dictionary = actual["actors"][index]
					actor.erase("spRole")
					actor.erase("damageProfile")
					# The current player loadout is content data, independent of the archived formation/HP/SP comparison.
					if actor["kind"] == "player" and index < archived_actors.size():
						actor["skillIds"] = archived_actors[index]["skillIds"]
			"state":
				var actors: Array[BattleActor] = []
				for entry: Dictionary in input["actors"]:
					actors.append(BattleActor.from_snapshot(entry)["actor"])
				var state: BattleState = _state(actors)
				var active: BattleActor = state.get_active_actor()
				actual = {"state": state.to_snapshot(), "result": state.get_result(), "active": active.to_snapshot() if active != null else null}
			"advance":
				actual = _state_from(input["state"]).advance_turn().to_snapshot()
			"targets":
				actual = BattleTargeting.target_ids(_state_from(input["state"]), input["attackerId"], input["skill"]["target"])["ids"]
			"accuracy":
				var chance: int = BattleFormula.hit_chance(int(input["attacker"]["stats"]["dex"]), int(input["defender"]["stats"]["dex"]))
				actual = {"chance": chance, "hit": BattleFormula.is_hit(chance, float(input["roll"]))}
			"resolve":
				var attacker: BattleActor = BattleActor.from_snapshot(input["attacker"])["actor"]
				var defender: BattleActor = BattleActor.from_snapshot(input["defender"])["actor"]
				var resolved: Dictionary = BattleResolver.resolve(attacker, defender, input["skill"], input)
				_check(resolved["ok"], "source resolve accepted: " + fixture["name"])
				if not resolved["ok"]:
					continue
				actual = _resolve_snapshot(resolved)
			"execute", "guard":
				var state: BattleState = _state_from(input["state"])
				var output: Dictionary
				var consumed: int = 0
				if fixture["op"] == "guard":
					output = BattleActionExecutor.execute_guard(state)
				else:
					var ids: Array[String] = []
					var bundles: Array[Dictionary] = []
					for id: String in input["targetIds"]:
						ids.append(id)
					for bundle: Dictionary in input["bundles"]:
						bundles.append(bundle)
					var provider: BattleRolls = BattleRolls.fixed(bundles)
					output = BattleActionExecutor.execute_skill(state, input["skill"], ids, provider)
					consumed = provider.consumed_bundles
				var next: BattleState = output["state"]
				actual = {"state": next.to_snapshot(), "executed": output["executed"], "result": next.get_result()}
				if fixture["expected"].has("feedbacks"):
					actual["feedbacks"] = output["feedbacks"]
				if fixture["expected"].has("reason"):
					actual["reason"] = output["reason"]
				if fixture["expected"].has("consumed"):
					actual["consumed"] = consumed
			_:
				_check(false, "unknown baseline operation")
				continue
		_check(_json(actual) == fixture["expected"], "independent TS parity: " + fixture["name"])
		_parity_cases += 1
	print("Independent TS comparisons: ", _parity_cases, "; legacy damage/roll cases superseded by T03: ", replaced)

func _self_contained() -> void:
	var p: BattleActor = _actor("P", "player", 30)
	var q: BattleActor = _actor("Q", "summon", 60)
	var a: BattleActor = _actor("A", "monster", 9)
	var b: BattleActor = _actor("B", "boss", 100, 12)
	p.is_guarding = true
	a.is_guarding = true
	var state: BattleState = _state([p, q, a, b])
	_check(state.turn_order_actor_ids == ["B", "P", "Q", "A"] and state.actors[0].id == "P", "base DEX stable ties without sorting actor array")
	var changed_dex: BattleState = state.copy()
	changed_dex.actors[2].stats["dex"] = 999
	_check(changed_dex.advance_turn().turn_order_actor_ids == state.turn_order_actor_ids, "turn order remains fixed after actor stat changes")
	var summon_input: Dictionary = _registry.get_player("PLAYER_01")
	var summon: Dictionary = BattleActorFactory.create_summon(summon_input)
	_check(summon["ok"] and summon["actor"].kind == "summon" and summon["actor"].is_ally(), "summon kind representation without acquisition system")
	var dead: BattleActor = _actor("DEAD", "player", 0, 200)
	var initially_dead: BattleState = _state([dead, p, a])
	_check(initially_dead.get_active_actor().id == "DEAD" and initially_dead.advance_turn().get_active_actor().id == "P", "initial defeated actor retained; bounded advance skips it")
	_check(_state([]).advance_turn().to_snapshot() == _state([]).to_snapshot(), "empty state bounded advance")
	_check(_state([_actor("P", "player", 0), _actor("A", "monster", 0)]).get_result() == "victory", "simultaneous empty-side priority")
	_check(_state([_actor("P", "player", 0)]).get_result() == "defeat" and _state([_actor("A", "monster", 0)]).get_result() == "victory", "side existence checks")
	_check(BattleTargeting.target_ids(state, "A", "enemy_all")["ids"] == ["P", "Q"] and BattleTargeting.target_ids(state, "P", "enemy_all")["ids"] == ["A", "B"], "attacker-relative original target order")
	for target: String in ["ally_one", "ally_all", "enemy_one", "enemy_all", "self"]:
		_check(BattleTargeting.target_ids(state, "Q", target)["ok"], "summon target compatibility " + target)
	_check(BattleFormula.hit_chance(0, 999) == 5 and BattleFormula.hit_chance(999, 0) == 100 and BattleFormula.is_hit(5, 5) and not BattleFormula.is_hit(5, 6), "accuracy clamps and inclusive equality")
	var hit: Dictionary = BattleResolver.resolve(p, a, _skill("S_01"), _fixed(100, 1, 1))
	_check(hit["outcome"] == "hit" and not hit["isCritical"] and hit["damage"] == a.current_hp
		and hit["defenderAfter"].current_hp == 0 and not hit["defenderAfter"].is_guarding
		and hit["feedbacks"][0]["value"] == a.current_hp, "damage ignores legacy rolls, keeps Guard, and reports actual loss")
	_check(hit["attackerAfter"].current_sp == 10 and not hit["attackerAfter"].is_guarding, "resolved attack pays SP and clears caster guard")
	state.turn_index = state.turn_order_actor_ids.find("P")
	var prior: Dictionary = state.to_snapshot()
	var heal: Dictionary = BattleActionExecutor.execute_skill(state, _skill("S_02"), ["P"], BattleRolls.fixed([_fixed(100, 100, 1)]))
	_check(heal["executed"] and heal["state"].get_actor("P").current_hp == 60 and heal["state"].get_actor("P").current_sp == 9 and not heal["state"].get_actor("P").is_guarding, "self heal merges HP/post-cost SP and guard")
	_check(heal["feedbacks"] == [{"kind": "heal", "targetActorId": "P", "value": 30.0}], "structured actual recovered heal")
	var group_rolls: BattleRolls = BattleRolls.fixed([_fixed(), _fixed()])
	var group: Dictionary = BattleActionExecutor.execute_skill(state, _skill("S_05"), ["P", "Q"], group_rolls)
	_check(group["executed"] and group["state"].get_actor("P").current_sp == 7 and group["state"].get_actor("P").current_hp == 50 and group["state"].get_actor("Q").current_hp == 80 and group_rolls.consumed_bundles == 0, "group heal charges once and uses no roll")
	var sweep_rolls: BattleRolls = BattleRolls.fixed([_fixed(100), _fixed(1, 1, 1)])
	var sweep_skill: Dictionary = _skill("S_04")
	var sweep: Dictionary = BattleActionExecutor.execute_skill(state, sweep_skill, ["A", "B"], sweep_rolls)
	_check(sweep["executed"] and sweep["state"].get_actor("P").current_sp == p.current_sp - int(sweep_skill["spCost"]) and sweep["hpChanges"][0]["targetId"] == "A" and sweep["hpChanges"][1]["targetId"] == "B" and sweep_rolls.consumed_bundles == 0, "multi-target damage charges once and keeps order without rolls")
	_check(sweep["state"].turn_index == 2, "whole multi action completes turn once")
	var guarded: Dictionary = BattleActionExecutor.execute_guard(state)
	_check(guarded["executed"] and guarded["state"].get_actor("P").is_guarding and guarded["state"].turn_index == 2, "Guard persists past turn completion")
	_check(state.to_snapshot() == prior and p.current_hp == 30 and p.current_sp == 12 and p.is_guarding, "all action transitions leave prior actors/state untouched")
	var changed: BattleActor = heal["state"].get_actor("P")
	changed.stats["atk"] = 999
	changed.skill_ids.clear()
	var snapshot: Dictionary = heal["state"].to_snapshot()
	snapshot["actors"][0]["stats"]["atk"] = 888
	_check(heal["state"].get_actor("P").stats["atk"] == 17 and not heal["state"].get_actor("P").skill_ids.is_empty(), "actor query and nested snapshot isolation")
	var damaged_target: BattleActor = _actor("A", "monster", 99)
	damaged_target.is_guarding = true
	var capped: Dictionary = BattleResolver.resolve(p, damaged_target, _skill("S_02"), _fixed())
	_check(capped["feedbacks"][0]["value"] == 1 and capped["defenderAfter"].is_guarding, "healing capped actual recovery and target guard intact")
	var fractional_skill: Dictionary = _skill("S_02")
	fractional_skill["power"] = 0.5
	var fraction: Dictionary = BattleResolver.resolve(p, damaged_target, fractional_skill, _fixed())
	_check(fraction["defenderAfter"].current_hp == 99.5 and fraction["feedbacks"][0]["value"] == 0.5, "fractional heal power is preserved")
	_rejections(state)
	_assembly_checks()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 12345
	var provider: BattleRolls = BattleRolls.new(rng)
	var in_range: bool = true
	for index: int in range(256):
		var bundle: Dictionary = provider.next_bundle()["rolls"]
		for key: String in ["hitRoll", "criticalRoll", "damageRoll"]:
			in_range = in_range and typeof(bundle[key]) == TYPE_INT and int(bundle[key]) >= 1 and int(bundle[key]) <= 100
	_check(in_range and provider.consumed_bundles == 256, "local production integer bundle range without statistical threshold")
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 987
	rng_b.seed = 987
	var a_rolls: BattleRolls = BattleRolls.new(rng_a)
	var b_rolls: BattleRolls = BattleRolls.new(rng_b)
	var equal: bool = true
	for repeat: int in range(20):
		equal = equal and a_rolls.next_bundle()["rolls"] == b_rolls.next_bundle()["rolls"]
	_check(equal, "seed repeatability within selected Godot only")
	var replay: Dictionary = BattleActionExecutor.execute_skill(state, _skill("S_02"), ["P"], BattleRolls.fixed([_fixed(100, 100, 1)]))
	_check(replay["state"].to_snapshot() == heal["state"].to_snapshot() and replay["feedbacks"] == heal["feedbacks"], "fixed bundle replay repeatability")

func _rejections(state: BattleState) -> void:
	var prior: Dictionary = state.to_snapshot()
	for id: String in ["S_03", "S_06", "S_07"]:
		var rolls: BattleRolls = BattleRolls.fixed([_fixed()])
		var output: Dictionary = BattleActionExecutor.execute_skill(state, _skill(id), ["A"], rolls)
		_check(not output["executed"] and str(output["reason"]).begins_with("unknown_effect") and rolls.consumed_bundles == 0 and output["state"].to_snapshot() == prior, "effect skill without explicit definitions is rejected atomically: " + id)
	var effect_state: BattleState = state.copy()
	effect_state.actors[0].active_effects.append({"effectId": "poison", "remainingTurns": 3})
	var rolls: BattleRolls = BattleRolls.fixed([_fixed()])
	var output: Dictionary = BattleActionExecutor.execute_skill(effect_state, _skill("S_00"), ["A"], rolls)
	_check(not output["executed"] and output["reason"] == "invalid_effect_entry" and rolls.consumed_bundles == 0 and output["state"].to_snapshot() == effect_state.to_snapshot(), "malformed effect input rejected without silently clearing it")
	_check(effect_state.advance_turn() == null and not effect_state.complete_turn()["ok"] and not BattleTargeting.target_ids(effect_state, "P", "enemy_one")["ok"] and not BattleActionExecutor.execute_guard(effect_state)["executed"], "effect contract applies to turn/targeting/Guard")
	for raw_ids: Array in [[], ["UNKNOWN"], ["P"]]:
		var ids: Array[String] = []
		ids.assign(raw_ids)
		rolls = BattleRolls.fixed([_fixed()])
		output = BattleActionExecutor.execute_skill(state, _skill("S_00"), ids, rolls)
		_check(not output["executed"] and rolls.consumed_bundles == 0 and output["state"].to_snapshot() == prior, "missing/wrong-side target precondition")
	var poor: BattleState = state.copy()
	poor.actors[0].current_sp = 0
	rolls = BattleRolls.fixed([_fixed()])
	output = BattleActionExecutor.execute_skill(poor, _skill("S_01"), ["A"], rolls)
	_check(not output["executed"] and output["reason"] == "insufficient_sp" and rolls.consumed_bundles == 0 and output["state"].to_snapshot() == poor.to_snapshot(), "insufficient SP no execution/advance/roll")
	var debuff: Dictionary = _skill("S_07")
	debuff["target"] = "enemy_all"
	var definitions: Dictionary = BattleEffects.from_registry(_registry)
	rolls = BattleRolls.fixed([_fixed()])
	output = BattleActionExecutor.execute_skill(state, debuff, ["A", "B"], rolls, definitions)
	_check(not output["executed"] and output["reason"] == "insufficient_rolls" and rolls.consumed_bundles == 0 and output["state"].to_snapshot() == prior, "exhausted injected sequence rolls back entire local action")
	rolls = BattleRolls.fixed([{"hitRoll": "bad", "criticalRoll": 1, "damageRoll": 1}])
	output = BattleActionExecutor.execute_skill(state, debuff, ["A"], rolls, definitions)
	_check(not output["executed"] and rolls.consumed_bundles == 0, "malformed hostile debuff roll does not mutate")
	_check(not BattleState.create([state.actors[0], state.actors[0]])["ok"], "duplicate runtime ID state rejection")
	var invalid: Dictionary = state.actors[0].to_snapshot()
	invalid["stats"]["dex"] = 1.5
	_check(not BattleActor.from_snapshot(invalid)["ok"], "fractional raw stat rejected before conversion")
	invalid = state.actors[0].to_snapshot()
	invalid["activeEffects"] = [{"effectId": "poison"}]
	_check(BattleActor.from_snapshot(invalid)["error"] == "invalid_effect_entry", "actor creation malformed effect rejection")
	var dead: BattleState = _state([_actor("P", "player", 0, 200), _actor("Q"), _actor("A", "monster")])
	rolls = BattleRolls.fixed([_fixed()])
	_check(not BattleActionExecutor.execute_skill(dead, _skill("S_00"), ["A"], rolls)["executed"] and rolls.consumed_bundles == 0, "initial dead actor requires explicit controller advance")

func _assembly_checks() -> void:
	var party: Array[Dictionary] = [{"playerId": "PLAYER_01", "currentHp": 12, "currentSp": 3}, {"playerId": "PLAYER_02", "currentHp": 0, "currentSp": 14}, {"playerId": "PLAYER_03", "currentHp": 44, "currentSp": 6}]
	var before: Array[Dictionary] = party.duplicate(true)
	for id: String in ["ENC_001", "ENC_002", "ENC_BOSS_001"]:
		var result: Dictionary = BattleActorFactory.assemble(party, _registry.get_encounter(id), _registry)
		_check(result["ok"] and result["state"].party_runtime() == party, "real entry HP/SP/zero actor/order: " + id)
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
	definition["currentSp"] = 999
	var clamped: BattleActor = BattleActorFactory.create_player(definition)["actor"]
	_check(clamped.current_hp == 0 and clamped.current_sp == 8 and not clamped.has_data_id, "factory initial clamps, no fabricated dataId")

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
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12, "currentSp": 3}]), "actual entry partial HP/SP fixture")
	_key(KEY_ENTER)
	if not await _wait_scene("BattleScene"):
		return
	var entry: BattleEntryContext = _router.get_battle_entry()
	var entry_before: Dictionary = entry.to_dictionary()
	var before: Dictionary = _session.get_session_snapshot()
	var created: Dictionary = BattleActorFactory.create_from_entry(entry, _registry)
	_check(created["ok"] and created["state"].actors[0].current_hp == 12 and created["state"].actors[0].current_sp == 3 and created["state"].actors[3].data_id == "MON_02", "explicit core creation from actual T07 entry/encounter")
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
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--source-baseline" in args:
		var index: int = args.find("--source-baseline")
		if index + 1 >= args.size():
			_check(false, "source baseline argument needs a path")
		else:
			_baseline(args[index + 1])
	await _integration()
	_check(_registry.get_dataset_snapshot() == definitions, "core/parity/integration preserve registry definitions")
	print("Battle core smoke: %d passed, %d failed; %d independent TS cases" % [_passed, _failed, _parity_cases])
	quit(0 if _failed == 0 else 1)

