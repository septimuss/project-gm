extends SceneTree

const Registry = preload("res://data/data_registry.gd")
const RecoveryFixture = preload("res://dev/battle_regeneration_cleanse_fixture.gd")

var _passed: int = 0
var _failed: int = 0
var _negative_cases: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error("Data smoke assertion failed: " + message)

func _run() -> void:
	var registry: DataRegistry = Registry.new()
	_check(registry.load_and_validate(), "real dataset loads: " + str(registry.get_errors()))
	_check(registry.is_ready(), "real dataset is ready")
	if not registry.is_ready():
		_finish()
		return
	_check(registry.get_errors().is_empty(), "no real-data errors")
	_check(registry.get_warnings().is_empty(), "no real-data warnings")
	var baseline: Dictionary = registry.get_dataset_snapshot()
	var expected_ids: Dictionary = {
		"players": ["PLAYER_01", "PLAYER_02", "PLAYER_03"],
		"monsters": ["MON_01", "MON_02", "MON_03", "BOSS_01"],
		"skills": ["S_00", "S_01", "S_02", "S_03", "S_04", "S_05", "S_06", "S_07", "S_08", "S_09", "S_10", "S_11", "S_12"],
		"battle_effects": ["attack_up", "defense_down", "poison", "ignite", "freeze", "shock", "evasion", "invulnerability", "protection", "fire_ward", "fire_exposure"],
		"encounters": ["ENC_001", "ENC_002", "ENC_BOSS_001"],
		"fields": ["FIELD_001"],
	}
	for category: String in expected_ids:
		var ids: Array[String] = []
		for record: Dictionary in registry.get_definitions(category):
			ids.append(record["id"])
		_check(ids == expected_ids[category], "source counts and ordered IDs: " + category)
	_check(registry.get_party_ids() == ["PLAYER_01", "PLAYER_02", "PLAYER_03"], "party order")
	_check(baseline["assets"].size() == 41, "41 case-correct mapped resources validated")
	_check(registry.get_asset_path("battle_skill_panel").ends_with(".PNG"), "uppercase image extension")
	var field: Dictionary = registry.require_field("FIELD_001")
	_check(field["width"] == 10 and field["height"] == 7 and field["tileSize"] == 48, "field dimensions")
	_check(field["tileLayers"][0]["tiles"].size() == 70 and field["panels"].size() == 6 and field["lines"].size() == 6, "complete field counts")
	_check(field["lines"][2]["id"] == "L_BATTLE_01_TO_BATTLLE_03" and field["lines"][2]["direction"] == "E", "source line spelling and explicit direction retained")
	_check(registry.require_skill("S_06")["power"] == null and registry.require_skill("S_07")["power"] == null, "explicit null power")
	_check(registry.require_battle_effect("attack_up")["statModifiers"]["atkPercent"] == 0.2, "fractional positive modifier")
	_check(registry.require_battle_effect("defense_down")["statModifiers"]["defPercent"] == -0.2, "fractional negative modifier")
	_check(registry.require_battle_effect("poison")["startOfTurn"]["percent"] == 0.05, "poison fraction")
	_check(not registry.require_skill("S_00").has("appliedEffectId"), "omitted optional skill key")
	_check(not registry.require_field("FIELD_001")["panels"][0].has("encounterId"), "omitted optional panel key")
	_check(not registry.require_monster("MON_01")["aiPattern"][0].has("skillId"), "omitted optional AI key")
	_check(not registry.require_battle_effect("poison").has("statModifiers"), "omitted optional modifier object")

	var player: Dictionary = registry.get_player("PLAYER_01")
	player["stats"]["maxHp"] = -1
	player["skillIds"].clear()
	var monster: Dictionary = registry.get_monster("MON_02")
	monster["aiPattern"][0]["rate"] = -1
	var effect: Dictionary = registry.get_battle_effect("attack_up")
	effect["statModifiers"]["atkPercent"] = 0.9
	var encounter: Dictionary = registry.get_encounter("ENC_001")
	encounter["enemies"][0]["monsterId"] = "MISSING"
	field["tileLayers"][0]["tiles"][0]["tileAssetId"] = "MISSING"
	field["panels"][0]["initialRevealState"] = "hidden"
	field["lines"][0]["visualTiles"][0]["lineAssetId"] = "MISSING"
	var party: Array[String] = registry.get_party_ids()
	party.clear()
	var ordered: Array[Dictionary] = registry.get_definitions("skills")
	ordered[0]["name"] = "MUTATED"
	var exposed: Dictionary = registry.get_dataset_snapshot()
	exposed["monsters"][0]["stats"]["maxHp"] = -1
	_check(registry.get_dataset_snapshot() == baseline, "nested getter, ordered-array, party and snapshot mutation isolation")
	_check(registry.load_and_validate() and registry.get_dataset_snapshot() == baseline, "deterministic reload without accumulation")
	_check(registry.get_player("PLAYER_MISSING").is_empty() and registry.get_errors().is_empty(), "optional missing lookup")
	_check(registry.require_player("PLAYER_MISSING").is_empty() and not registry.get_errors().is_empty(), "required missing lookup diagnostic")
	_check("unknown ID" in registry.get_errors()[0], "required missing reason")
	var copied_errors: PackedStringArray = registry.get_errors()
	copied_errors.clear()
	_check(not registry.get_errors().is_empty(), "diagnostics are copied")
	_check(registry.load_and_validate() and registry.get_errors().is_empty(), "reload resets lookup diagnostics")

	var configured: Dictionary = baseline.duplicate(true)
	configured["encounters"][0]["sideSp"] = {"enemies": {"starting": 40, "max": 10}}
	_check(registry.load_from_dataset(configured), "one configured SP side and an omitted side are valid")
	var pools: BattlePartyResources = BattlePartyResources.new(registry.require_encounter("ENC_001")["sideSp"])
	_check(pools.enemies.sp == 10 and pools.enemies.cap == 10 and pools.allies.sp == 0 and pools.allies.cap == 30,
		"configured pool clamps and missing side defaults")

	var omitted_count: Dictionary = baseline.duplicate(true)
	omitted_count["encounters"][0]["enemies"][0].erase("count")
	_check(registry.load_from_dataset(omitted_count), "omitted encounter count is valid")
	var enemy: Dictionary = registry.require_encounter("ENC_001")["enemies"][0]
	_check(not enemy.has("count") and enemy.get("count", 1) == 1, "omitted count retained; source effective default is one")
	omitted_count["encounters"][0]["enemies"][0]["count"] = 2
	_check(not registry.require_encounter("ENC_001")["enemies"][0].has("count"), "input dataset is deep-copied")

	for category: String in expected_ids:
		var duplicate: Dictionary = baseline.duplicate(true)
		duplicate[category].append(duplicate[category][0].duplicate(true))
		_expect_invalid(registry, baseline, duplicate, "duplicate " + category, ["duplicate ID", "property id"])
	var invalid: Dictionary = baseline.duplicate(true)
	invalid["players"][0]["skillIds"][0] = "S_99"
	_expect_invalid(registry, baseline, invalid, "unknown skill", ["PLAYER_01", "skillIds[0]", "S_99"])
	invalid = baseline.duplicate(true)
	invalid["skills"][6]["appliedEffectId"] = "missing_effect"
	_expect_invalid(registry, baseline, invalid, "unknown effect", ["S_06", "appliedEffectId", "missing_effect"])
	invalid = baseline.duplicate(true)
	invalid["fields"][0]["panels"][1]["encounterId"] = "ENC_MISSING"
	_expect_invalid(registry, baseline, invalid, "unknown panel encounter", ["P_BATTLE_01", "encounterId", "ENC_MISSING"])
	invalid = baseline.duplicate(true)
	invalid["fields"][0]["lines"][0]["toPanelId"] = "P_MISSING"
	_expect_invalid(registry, baseline, invalid, "invalid endpoint", ["L_START_TO_BATTLE_01", "toPanelId", "P_MISSING"])
	invalid = baseline.duplicate(true)
	invalid["players"][0]["stats"]["maxHp"] = 3.5
	_expect_invalid(registry, baseline, invalid, "fractional integral stat", ["maxHp", "integer"])
	invalid = baseline.duplicate(true)
	invalid["skills"][0]["spCost"] = 1.25
	_expect_invalid(registry, baseline, invalid, "fractional cost", ["spCost", "integer"])
	invalid = baseline.duplicate(true)
	invalid["skills"][1]["partySpCost"] = 1.5
	_expect_invalid(registry, baseline, invalid, "retired party cost", ["S_01", "partySpCost", "retired"])
	invalid = baseline.duplicate(true)
	invalid["skills"][1]["cooldownSeconds"] = -1
	_expect_invalid(registry, baseline, invalid, "negative cooldown", ["cooldownSeconds", "invalid value"])
	invalid = baseline.duplicate(true)
	invalid["skills"][1]["targetRow"] = "unknown"
	_expect_invalid(registry, baseline, invalid, "invalid row policy", ["targetRow", "unknown"])
	invalid = baseline.duplicate(true)
	invalid["monsters"][0]["damageProfile"]["resistances"]["fire"] = "invalid"
	_expect_invalid(registry, baseline, invalid, "invalid resistance", ["damageProfile", "invalid resistance"])
	invalid = baseline.duplicate(true)
	invalid["skills"][1]["damageType"] = "fixed"
	_expect_invalid(registry, baseline, invalid, "missing fixed damage", ["fixedDamage", "nonnegative integer"])
	invalid = baseline.duplicate(true)
	invalid["skills"][6]["spReward"]["trigger"] = "unknown"
	_expect_invalid(registry, baseline, invalid, "invalid SP reward trigger", ["spReward", "trigger", "unknown"])
	invalid = baseline.duplicate(true)
	invalid["players"][0]["spRole"] = "unknown"
	_expect_invalid(registry, baseline, invalid, "invalid SP role", ["spRole", "unknown"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][0]["partySp"] = {"starting": 0, "max": -1}
	_expect_invalid(registry, baseline, invalid, "retired party pool", ["ENC_001", "partySp", "retired"])
	invalid = baseline.duplicate(true)
	invalid["fields"][0]["panels"][0]["gridX"] = 1.5
	_expect_invalid(registry, baseline, invalid, "fractional coordinate", ["gridX", "integer"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][0]["enemies"][0]["count"] = 0
	_expect_invalid(registry, baseline, invalid, "zero encounter count", ["count", "integer"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][0]["enemies"][0]["count"] = null
	_expect_invalid(registry, baseline, invalid, "null optional count", ["count", "finite number"])
	invalid = baseline.duplicate(true)
	invalid["monsters"][0]["aiPattern"][0]["rate"] = 99
	invalid = baseline.duplicate(true)
	invalid["monsters"][1]["aiPattern"][1]["skillId"] = "S_99"
	_expect_invalid(registry, baseline, invalid, "AI unknown skill", ["MON_02", "skillId", "S_99"])
	invalid = baseline.duplicate(true)
	invalid["battle_effects"][2]["startOfTurn"]["percent"] = 0
	_expect_invalid(registry, baseline, invalid, "nonpositive poison", ["percent", "positive"])
	invalid = baseline.duplicate(true)
	invalid["battle_effects"][0]["statModifiers"]["atkPercent"] = INF
	_expect_invalid(registry, baseline, invalid, "nonfinite modifier", ["atkPercent", "invalid value"])
	invalid = baseline.duplicate(true)
	invalid["assets"]["battle_skill_panel"] = "res://assets/ui/battle_skill_panel.png"
	_expect_invalid(registry, baseline, invalid, "case mismatch", ["battle_skill_panel", "filename case"])
	invalid = baseline.duplicate(true)
	invalid["fields"][0]["tileLayers"][0]["tiles"][0]["tileAssetId"] = "field_tile_missing"
	_expect_invalid(registry, baseline, invalid, "missing field asset", ["tileAssetId", "unmapped asset"])
	invalid = baseline.duplicate(true)
	invalid["fields"][0]["panels"][0]["gridX"] = 10
	_expect_invalid(registry, baseline, invalid, "outside field bounds", ["gridX", "outside field"])
	invalid = baseline.duplicate(true)
	invalid["skills"][0]["target"] = "unsupported"
	_expect_invalid(registry, baseline, invalid, "invalid enum", ["target", "unsupported"])
	invalid = baseline.duplicate(true)
	invalid["players"][0]["stats"] = "not an object"
	_expect_invalid(registry, baseline, invalid, "malformed nested type", ["stats", "expected object"])
	invalid = baseline.duplicate(true)
	invalid["skills"][8]["appliedElement"] = "earth"
	_expect_invalid(registry, baseline, invalid, "unknown element", ["appliedElement", "unsupported_element"])
	invalid = baseline.duplicate(true)
	invalid["battle_effects"][3]["intervalDamage"]["seconds"] = 0
	_expect_invalid(registry, baseline, invalid, "zero tick interval", ["effect mechanics", "invalid_interval_damage"])
	invalid = baseline.duplicate(true)
	invalid["battle_effects"][6]["blocks"]["kinds"] = ["unknown"]
	_expect_invalid(registry, baseline, invalid, "unknown block kind", ["effect mechanics", "invalid_block_kinds"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][1]["partySkills"]["PLAYER_03"] = ["S_99"]
	_expect_invalid(registry, baseline, invalid, "unknown encounter skill grant", ["partySkills.skillId", "S_99"])
	invalid = baseline.duplicate(true)
	invalid["skills"][11]["followUp"]["event"] = "pending_damage"
	_expect_invalid(registry, baseline, invalid, "invalid follow-up event", ["followUp", "invalid_follow_up_event"])
	invalid = baseline.duplicate(true)
	invalid["skills"][12]["followUp"]["skillId"] = "S_99"
	_expect_invalid(registry, baseline, invalid, "unknown follow-up source skill", ["followUp.skillId", "S_99"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][1]["partyFollowUps"]["PLAYER_01"] = "S_00"
	_expect_invalid(registry, baseline, invalid, "invalid follow-up equipment", ["partyFollowUps.skillId", "expected a follow-up skill"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][1]["partyFormationPassives"]["PLAYER_01"]["stat"] = "maxHp"
	_expect_invalid(registry, baseline, invalid, "unsupported passive max HP", ["partyFormationPassives", "flat integer"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][1]["partyFormationPassives"]["PLAYER_01"]["sourceSlots"] = [7]
	_expect_invalid(registry, baseline, invalid, "unknown formation slot", ["partyFormationPassives", "invalid slot"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][1]["partyFormationPassives"]["PLAYER_01"]["recipientClass"] = "unknown"
	_expect_invalid(registry, baseline, invalid, "unknown passive class", ["partyFormationPassives", "invalid recipient class"])
	invalid = baseline.duplicate(true)
	invalid["skills"][4]["timelineShift"] = "-30"
	_expect_invalid(registry, baseline, invalid, "non-numeric timeline shift", ["timelineShift", "finite number"])
	for key: String in ["maxSp", "str", "vit", "dex", "int"]:
		invalid = baseline.duplicate(true)
		invalid["players"][0]["stats"][key] = 1
		_expect_invalid(registry, baseline, invalid, "retired actor stat " + key, ["PLAYER_01", "stats." + key])
	for key: String in ["currentSp", "isGuarding"]:
		invalid = baseline.duplicate(true)
		invalid["players"][0][key] = 1
		_expect_invalid(registry, baseline, invalid, "retired actor field " + key, ["PLAYER_01", key, "retired"])
	invalid = baseline.duplicate(true)
	invalid["monsters"][0]["stats"]["cri"] = 101
	_expect_invalid(registry, baseline, invalid, "critical percentage out of range", ["MON_01", "stats.cri"])
	invalid = baseline.duplicate(true)
	invalid["players"][0]["stats"]["cri"] = 1.5
	_expect_invalid(registry, baseline, invalid, "critical chance must be integral", ["PLAYER_01", "stats.cri"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][0]["sideSp"] = {"enemies": {"starting": 2, "max": -1}}
	_expect_invalid(registry, baseline, invalid, "negative enemy cap", ["ENC_001", "sideSp.enemies.max"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][0]["sideSp"] = {"allies": {"starting": 0.5, "max": 30}}
	_expect_invalid(registry, baseline, invalid, "fractional ally starting SP", ["ENC_001", "sideSp.allies.starting"])
	invalid = baseline.duplicate(true)
	invalid["encounters"][1]["partyFormationPassives"]["PLAYER_01"]["stat"] = "dex"
	_expect_invalid(registry, baseline, invalid, "retired formation stat", ["ENC_002", "partyFormationPassives.PLAYER_01", "ATK, DEF, or SPEED"])
	invalid = baseline.duplicate(true)
	invalid["battle_effects"][0]["statModifiers"]["dexPercent"] = 0.2
	_expect_invalid(registry, baseline, invalid, "retired modifier stat", ["attack_up", "dexPercent"])
	invalid = baseline.duplicate(true)
	invalid["monsters"][1]["aiPattern"][1]["skillId"] = "S_03"
	_expect_invalid(registry, baseline, invalid, "unowned AI skill", ["MON_02", "skillId", "does not own"])
	invalid = baseline.duplicate(true)
	invalid["monsters"][1]["skillIds"].append("S_11")
	invalid["monsters"][1]["aiPattern"][1]["skillId"] = "S_11"
	_expect_invalid(registry, baseline, invalid, "follow-up in AI pattern", ["MON_02", "skillId", "ordinary-turn"])
	invalid = baseline.duplicate(true)
	invalid["skills"][0]["spCost"] = 1
	_expect_invalid(registry, baseline, invalid, "normal skill requires zero cost", ["S_00", "spCost"])
	invalid = baseline.duplicate(true)
	invalid["skills"] = null
	_expect_invalid(registry, baseline, invalid, "wrong root type", ["skills.json", "expected array"])

	_expect_bad_file(registry, baseline, "malformed JSON", "skills", "{\n \"id\": [}", ["line", "property JSON"])
	_expect_bad_file(registry, baseline, "layout identity mismatch", "field_definition",
		JSON.stringify({"id": "FIELD_002", "name": "Fixture", "width": 10, "height": 7, "tileSize": 48,
			"startPanelId": "P_START", "tileLayers": baseline["fields"][0]["tileLayers"],
			"layoutPath": "res://data/field/fields/FIELD_001.layout.json"}), ["fieldId", "does not match"])

	_recovery_validation(registry, baseline)
	_check(registry.load_and_validate(), "real dataset restored after fixtures")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var expected_path: String = _argument(args, "--source-baseline")
	if not expected_path.is_empty():
		var expected: Variant = _read_json(expected_path)
		_compare(expected, registry.get_dataset_snapshot(), "source parity")
		print("Independent evaluated TypeScript baseline compared with all loaded JSON values and full field placements")
	var snapshot_path: String = _argument(args, "--snapshot")
	if not snapshot_path.is_empty():
		var output: FileAccess = FileAccess.open(snapshot_path, FileAccess.WRITE)
		_check(output != null, "runtime snapshot output opens")
		if output != null:
			output.store_string(JSON.stringify(registry.get_dataset_snapshot(), "  ", true, true))
			output.close()
	_finish()

func _recovery_validation(registry: DataRegistry, baseline: Dictionary) -> void:
	var valid: Dictionary = RecoveryFixture.dataset(baseline)
	_check(registry.load_from_dataset(valid), "regeneration and both cleanse definitions load in isolation")
	var regeneration: Dictionary = registry.get_battle_effect("regeneration")
	var group: Dictionary = registry.get_skill("S_902")
	var definitions: Dictionary = BattleEffects.from_registry(registry)
	_check(BattleEffects.definition_error(regeneration).is_empty()
		and BattleResolver.skill_capability(group, definitions)["ok"], "registry and runtime accept the same definitions")

	for rule: Variant in [null, [], {}, {"seconds": 1}, {"seconds": 1, "amount": 8, "extra": true},
			{"seconds": 0, "amount": 8}, {"seconds": INF, "amount": 8}, {"seconds": -1, "amount": 8},
			{"seconds": 1, "amount": 0}, {"seconds": 1, "amount": 1.5}, {"seconds": 1, "amount": NAN},
			{"seconds": 1, "amount": true}]:
		var invalid: Dictionary = valid.duplicate(true)
		var effect: Dictionary = invalid["battle_effects"][-1]
		effect["intervalHeal"] = rule
		var label: String = "invalid interval heal %s" % str(rule)
		_expect_invalid(registry, valid, invalid, label, ["regeneration", "invalid_interval_heal"])
		_check(BattleEffects.definition_error(effect) == "invalid_interval_heal", "runtime rejects " + label)

	var untimed: Dictionary = valid.duplicate(true)
	untimed["battle_effects"][-1].erase("durationSeconds")
	untimed["battle_effects"][-1]["defaultDurationTurns"] = 4
	_expect_invalid(registry, valid, untimed, "turn-based interval heal", ["durationSeconds", "intervalHeal"])
	var harmful: Dictionary = valid.duplicate(true)
	harmful["battle_effects"][-1]["category"] = "status"
	_expect_invalid(registry, valid, harmful, "regeneration on a status", ["interval_heal_requires_buff"])
	var combined: Dictionary = valid.duplicate(true)
	combined["battle_effects"][-1]["intervalDamage"] = {"seconds": 1, "base": 5, "type": "fire"}
	_expect_invalid(registry, valid, combined, "shared heal and damage cursor", ["without_interval_damage"])

	for power: Variant in [0, 3]:
		var invalid: Dictionary = valid.duplicate(true)
		var skill: Dictionary = invalid["skills"][-1]
		var label: String = "omitted cleanse power" if power == 0 else "numeric cleanse power"
		if power == 0:
			skill.erase("power")
		else:
			skill["power"] = power
		_expect_invalid(registry, valid, invalid, label, ["S_903", "power"])
		_check(BattleResolver.skill_capability(skill, definitions)["error"] == "invalid_power", "runtime rejects " + label)

func _expect_invalid(registry: DataRegistry, baseline: Dictionary, fixture: Dictionary, label: String, tokens: Array[String]) -> void:
	_check(registry.load_from_dataset(baseline), "seed valid dataset before " + label)
	_check(not registry.load_from_dataset(fixture), "reject " + label)
	_verify_failed(registry, label, tokens)

func _verify_failed(registry: DataRegistry, label: String, tokens: Array[String]) -> void:
	_negative_cases += 1
	_check(not registry.is_ready() and registry.get_dataset_snapshot().is_empty() and registry.get_player("PLAYER_01").is_empty(), "no stale or partial data after " + label)
	var diagnostics: String = "\n".join(registry.get_errors())
	_check(not diagnostics.is_empty(), "diagnostics for " + label)
	for token: String in tokens:
		_check(token in diagnostics, "diagnostic token " + token + " for " + label)
	print("EXPECTED_INVALID ", label, ": ", registry.get_errors()[0] if not registry.get_errors().is_empty() else "<missing diagnostic>")

func _expect_bad_file(registry: DataRegistry, baseline: Dictionary, label: String, category: String, text: String, tokens: Array[String]) -> void:
	var path: String = "user://t03-fixture-%s-%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "temporary fixture opens")
	if file == null:
		return
	file.store_string(text)
	file.close()
	_check(registry.load_from_dataset(baseline), "seed before file fixture")
	var overrides: Dictionary[String, String] = {category: path}
	_check(not registry.load_and_validate(overrides), "reject file fixture " + label)
	_verify_failed(registry, label, tokens)
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "temporary fixture removed")

func _argument(args: PackedStringArray, name: String) -> String:
	var index: int = args.find(name)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""

func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	_check(file != null, "external baseline opens")
	if file == null:
		return null
	var parser: JSON = JSON.new()
	_check(parser.parse(file.get_as_text()) == OK, "external baseline parses")
	return parser.data

func _compare(expected: Variant, actual: Variant, location: String) -> void:
	if typeof(expected) == TYPE_DICTIONARY:
		_check(typeof(actual) == TYPE_DICTIONARY, location + " object type")
		if typeof(actual) != TYPE_DICTIONARY:
			return
		_check(expected.size() == actual.size(), location + " key count")
		for key: String in expected:
			_check(actual.has(key), location + " key " + key)
			if actual.has(key):
				_compare(expected[key], actual[key], location + "." + key)
	elif typeof(expected) == TYPE_ARRAY:
		_check(typeof(actual) == TYPE_ARRAY, location + " array type")
		if typeof(actual) != TYPE_ARRAY:
			return
		_check(expected.size() == actual.size(), location + " array count/order")
		for index: int in range(mini(expected.size(), actual.size())):
			_compare(expected[index], actual[index], location + "[%d]" % index)
	else:
		_check(typeof(expected) == typeof(actual) and expected == actual, location + " value/null/type")

func _finish() -> void:
	print("Data validation smoke: %d passed, %d failed; %d expected invalid cases" % [_passed, _failed, _negative_cases])
	quit(0 if _failed == 0 else 1)
