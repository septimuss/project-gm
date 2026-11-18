extends "res://dev/party_setup_smoke.gd"
# Portable release probe: reuses existing input/phase/commit helpers.
# No source-disk data or external baselines are required.
const Catalog = preload("res://dev/asset_catalog.gd")
const Pixel = preload("res://scenes/battle/battle_pixel_text.gd")
const EXPECTED_DATASET_SHA256: String = "58acf3e4cd6b970422c792af5fd4b6b9011f2e3a17269dcfabf41d0a84605813"
const JSON_SHA256: Dictionary[String, String] = {
	"res://data/asset_paths.json": "c60ff37e9b0bb4c56abdd6015edea2acc31f4dbe8d0f5b405c287f826710add1",
	"res://data/chapter1/battle_effects.json": "f99668b40304f022f9148084efd81b3b4baa4c8bed317cb83656c71c883cf2c9",
	"res://data/chapter1/encounters.json": "656ac73469f2b5751169d9933e94c596bf73b326ffcf0d44fd9e15e152ebfcca",
	"res://data/chapter1/monsters.json": "d5d1e1fcea55d68155811439b10023ba3c314dd48010e6b2949ac16fab2325dd",
	"res://data/chapter1/party.json": "7a6655b6cc3c4559c8b451d2ffd8cc12fa0ac1cdae128215b537535b91551c62",
	"res://data/chapter1/players.json": "900f89885a77c3c30dc2994bd37120fed027130e85927d8a610c393249385614",
	"res://data/chapter1/skills.json": "dd6fe44897682ed4b2f3d9f728fe9d0096c6190d22b96491e9710e97db641105",
	"res://data/field/FIELD_001.definition.json": "b21ea376f0eecb9add0f3da9b0dec71413988037b365bdc0707ccb5e23874e40",
	"res://data/field/fields/FIELD_001.layout.json": "0a58dda2fb583ac3d14baeee3d059a5e9a6df18957c1f833db1b4c42cd9a8634",
}
class WeightedFixture extends LocalFixture:
	func _create_ai_roll_provider() -> BattleAiRolls:
		var units: Array[float] = []
		for index: int in range(100):
			units.append(0.99)
		return BattleAiRolls.fixed(units)

var resources_completed: bool = false
var probe_completed: bool = false
var captures: Array[Dictionary] = []
var capture_dir: String = ""
var _observed: Dictionary = {}
var _last_observed_action: int = -1

func _fixture(snapshot: Dictionary = {}) -> Node:
	var instance: Node = load("res://scenes/battle/battle_scene.tscn").instantiate()
	instance.set_script(WeightedFixture)
	if not snapshot.is_empty():
		instance.set_meta("snapshot", snapshot)
	var packed: PackedScene = PackedScene.new()
	_check(packed.pack(instance) == OK, "pack existing roll-only fixture with weighted0.99")
	instance.free()
	_check(change_scene_to_packed(packed) == OK, "retain production entry with scoped deterministic providers")
	if not await _scene("BattleScene"):
		return null
	return current_scene

func _package_resources() -> void:
	var paths: Array[String] = []
	paths.assign(DataRegistry.DATA_FILES.values())
	var metadata_file: FileAccess = FileAccess.open(DataRegistry.DATA_FILES["field_definition"], FileAccess.READ)
	_check(metadata_file != null, "actual registry field metadata in res package")
	if metadata_file == null:
		return
	var metadata: Dictionary = JSON.parse_string(metadata_file.get_as_text())
	paths.append(metadata["layoutPath"])
	_check(paths.size() == 9 and JSON_SHA256.size() == 9, "actual registry eight paths plus authoritative layout")
	for path: String in paths:
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		_check(file != null, "packaged raw JSON readable " + path)
		if file == null:
			continue
		# Git checkout line endings do not change the authored JSON.
		var text: String = file.get_as_text().replace("\r\n", "\n")
		_check(JSON.parse_string(text) != null and text.sha256_text() == JSON_SHA256.get(path, ""), "packaged JSON parse/hash " + path)
	var digest: String = JSON.stringify(_definitions, "", true).sha256_text()
	print("PACKAGED_DATASET_SHA256 ", digest)
	_check(OS.get_cmdline_user_args().has("--manifest-only") or digest == EXPECTED_DATASET_SHA256, "canonical assembled registry fingerprint matches candidate")
	var expected: Dictionary = {"players": 3, "monsters": 4, "skills": 13, "battle_effects": 11, "encounters": 3, "fields": 1}
	for category: String in expected:
		_check(_registry.get_definitions(category).size() == expected[category], "owned packaged dataset count " + category)
	_check(_registry.get_party_ids() == ["PLAYER_01", "PLAYER_02", "PLAYER_03"], "production ordered party IDs")
	_check(_registry.get_field("FIELD_001")["panels"].size() == 6 and _registry.get_field("FIELD_001")["lines"].size() == 6, "authoritative layout panels/lines")
	_check(_registry.get_monster("BOSS_01")["stats"]["maxHp"] == 80 and _registry.get_battle_effect("poison")["defaultDurationTurns"] == 3, "current boss/effect definitions")
	var resources: Dictionary = Catalog.load_all()
	_check(resources.size() == 46, "all46 imported catalog textures/font")
	for key: String in _definitions["assets"]:
		_check(ResourceLoader.load(_registry.get_asset_path(key)) != null, "registry presentation resource " + key)
	var glyphs: Array[AtlasTexture] = Pixel.slice_atlas(resources["res://assets/fonts/battle_font_6x13.png"])
	_check(glyphs.size() == Pixel.CHARS.length() and glyphs[0].region == Rect2(0, 0, 6, 13), "packaged atlas has exact frame/leading space mapping")
	_check(_registry.get_asset_path("battle_skill_panel").ends_with("battle_skill_panel.PNG"), "packaged exact extension case")
	for path: String in ["res://core/battle/battle_effects.gd", "res://core/battle/battle_enemy_ai.gd", "res://scenes/battle/battle_actor_view.gd", "res://scenes/battle/battle_pixel_text.gd", "res://scenes/battle/battle_presenter.gd"]:
		_check(ResourceLoader.load(path) is Script, "T11/T12 packaged script remap " + path)
	print("PACKAGED_ENV ", JSON.stringify({"executable": OS.get_executable_path(), "cwd": OS.get_environment("PWD"), "resRoot": ProjectSettings.globalize_path("res://"), "editorFeature": OS.has_feature("editor"), "debugBuild": OS.is_debug_build(), "mainScene": ProjectSettings.get_setting("application/run/main_scene")}))

	resources_completed = true

func _capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		_check(false, "display required for capture")
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.get_size() == Vector2i(640, 360), "actual packaged logical frame " + label)
	if image != null:
		var path: String = capture_dir.path_join(label + ".png")
		_check(image.save_png(path) == OK, "capture " + label)
		captures.append({"label": label, "path": path, "time": _time, "window": str(root.size), "screenTransform": str(root.get_screen_transform())})

func _window_matrix() -> void:
	if capture_dir.is_empty():
		return
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1000, 700), Vector2i(640, 360)]:
		root.size = size
		await _seconds(0.1)
		var transform: Transform2D = root.get_screen_transform()
		var expected_scale: float = 2 if size == Vector2i(1280, 720) else 1
		var expected_origin: Vector2 = Vector2(180, 170) if size == Vector2i(1000, 700) else Vector2.ZERO
		_check(transform.x == Vector2(expected_scale, 0) and transform.y == Vector2(0, expected_scale) and transform.origin == expected_origin, "packaged native client resize integer/letterbox transform " + str(size))
		_check(root.get_visible_rect().size == Vector2(640, 360), "packaged logical viewport stays fixed")
		await _capture("resize_" + str(size.x) + "x" + str(size.y))
	root.size = Vector2i(1280, 720)

func _observe_action(battle: Node) -> void:
	if battle.executed_actions == _last_observed_action:
		return
	_last_observed_action = battle.executed_actions
	for message: String in battle.recent_messages:
		for phrase: String in ["expired", "damage from Poison", "used Guard Break", "used Poison Sting"]:
			if phrase in message:
				_observed[phrase] = true
	for actor: BattleActor in battle.state.actors:
		if actor.id == "MON_03_1" and battle.party_resources.remaining(actor.id, "S_03", battle.timeline.elapsed_seconds) > 0.0:
			_observed["hornetSpentSP"] = true
	for item: Dictionary in battle.view.last_feedback:
		_observed["feedback_" + str(item["kind"])] = true

func _play_supported(battle: Node, boss: bool) -> bool:
	var end: float = _time + 90
	var hero_stage: int = 0
	_last_observed_action = -1
	for frame: int in range(12000):
		_observe_action(battle)
		if battle.phase == Battle.Phase.RESULT:
			_check(battle.state.get_result() == "victory", "unchanged production stats supported actions victory")
			return battle.state.get_result() == "victory"
		if battle.phase == Battle.Phase.ERROR:
			_check(false, "production action ERROR: " + battle.diagnostic)
			return false
		if battle.phase == Battle.Phase.COMMAND:
			var actor: BattleActor = battle.state.get_active_actor()
			var heal_target: BattleActor
			if actor.id == "PLAYER_02":
				for ally: BattleActor in battle.state.living("allies"):
					if float(ally.stats["maxHp"]) - ally.current_hp >= 10.0 and (heal_target == null or ally.current_hp < heal_target.current_hp):
						heal_target = ally
			if boss and actor.id == "PLAYER_01" and battle.turn_number > 1 and hero_stage < 3:
				var id: String = ["S_06", "S_07", "S_03"][hero_stage]
				hero_stage += 1
				if _skill_available(battle, id):
					_skill(battle, id)
				else:
					_key(KEY_ENTER)
					_key(KEY_ENTER)
			elif heal_target != null and _skill_available(battle, "S_02"):
				_skill(battle, "S_02", heal_target.id)
			elif _waiting_for_poison_expiry(battle, actor):
				_key(KEY_UP)
				_key(KEY_ENTER)
			else:
				_key(KEY_ENTER)
				if battle.phase == Battle.Phase.TARGET_SELECT:
					_key(KEY_ENTER)
			# Engine echo events exercise lifecycle guards, not physical key holds.
			var actions: int = battle.executed_actions
			var before: Dictionary = battle.state.to_snapshot()
			_key(KEY_ENTER, true)
			_key(KEY_ESCAPE, true)
			_check(battle.executed_actions == actions and battle.state.to_snapshot() == before, "echo after action cannot double execute/route")
		if _time >= end:
			break
		await process_frame
	_check(false, "bounded production-stat combat")
	return false

func _waiting_for_poison_expiry(battle: Node, actor: BattleActor) -> bool:
	if _observed.has("expired"):
		return false
	var hornet: BattleActor = battle.state.get_actor("MON_03_1")
	if hornet == null or hornet.current_hp > 0:
		return false
	for effect: Dictionary in actor.active_effects:
		if effect["effectId"] == "poison":
			return true
	return false

func _normal_boss_path() -> bool:
	if not await _new_game():
		return false
	_check(current_scene.party_info.get_rect().end.y <= current_scene.get_node("SideUI/NavigationHints").position.y, "native Field party/HP rectangle does not overlap navigation hints")
	_check(current_scene.get_node("SideUI/NavigationHints").get_rect().end.y <= current_scene.get_node("SideUI/SelectionDiagnostic").position.y, "native Field navigation hints avoid diagnostic overlap")
	_check(current_scene.get_node("SideUI/NavigationHints").text.contains("B:") == OS.is_debug_build(), "Field B hint matches actual debug-only routing capability")
	await _capture("field_fresh")
	for panel_id: String in ["P_BATTLE_01", "P_BATTLE_03", "P_BATTLE_04", "P_BOSS_01"]:
		var party: Array[Dictionary] = _session.get_party_snapshot()
		if not await _move(panel_id, true):
			return false
		var battle: Node = await _fixture()
		_check(battle.state.party_runtime() == party and battle.entry.get_party_snapshot() == party, "consecutive entry keeps exact persistent party " + panel_id)
		for actor: BattleActor in battle.state.actors:
			_check(actor.active_effects.is_empty(), "fresh transient state from production factory " + actor.id)
		_check(battle.view.resource_diagnostics.is_empty(), "ordinary packaged encounter needs no resource fallback")
		var boss: bool = panel_id == "P_BOSS_01"
		if boss:
			var enemy: BattleActor = battle.state.get_actor("BOSS_01_1")
			_check(enemy != null and enemy.current_hp == 80 and battle.party_resources.enemies.sp == 0, "boss starts with 80 HP and default enemy SP after normal connected progression")
			for stat: String in BattleActor.STAT_KEYS:
				_check(enemy.stats[stat] == int(_registry.get_monster("BOSS_01")["stats"][stat]), "unchanged boss raw stat " + stat)
			_check(battle.view.actors[enemy.id].sprite.texture.get_size() == Vector2(120, 120), "native boss asset in real combat")
		await _capture(panel_id + "_entry")
		if not await _play_supported(battle, boss):
			return false
		await _capture(panel_id + "_victory")
		await _confirm_victory(battle, "deterministic production-stat " + panel_id)
		_evidence[-1]["providerFixture"] = "critical roll 100 + weighted0.99; no actor/stat/HP/SP modification"
		await _capture(panel_id + "_field")
	_check(_observed.has("damage from Poison") and _observed.has("used Poison Sting") and _observed.has("hornetSpentSP") and _observed.has("used Guard Break"), "actual poison ticks and both enemy battle skills observed after earning enemy SP")
	_check(_session.has_game() and _session.get_field_snapshot()["panelStates"]["P_BOSS_01"]["cleared"], "boss victory stays live Field with matching clear")
	if not await _move("P_BATTLE_04", false) or not await _move("P_BOSS_01", false):
		return false
	_check(not _router.has_active_battle() and current_scene.name == "FieldScene", "cleared boss ordinary revisit cannot reenter")
	return true

func _escape_defeat_preview() -> bool:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return false
	var battle: Node = await _fixture()
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return false
	var party: Array[Dictionary] = _session.get_party_snapshot()
	_use_attack()
	_check(battle.party_resources.allies.sp > 0, "escape fixture earns real battle-local SP")
	if not await _phase(battle, Battle.Phase.COMMAND, 4.0):
		return false
	_key(KEY_ESCAPE)
	await _scene("FieldScene")
	_check(_session.get_party_snapshot() == party and not _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"], "escape discards local HP/SP/keeps panel uncleared")
	_key(KEY_ENTER, true)
	_check(current_scene.name == "FieldScene" and not _router.has_active_battle(), "same-panel echo cannot reenter")
	if not await _move("P_START", false) or not await _move("P_BATTLE_01", true):
		return false
	battle = await _fixture()
	_check(battle.state.party_runtime() == party and battle.party_resources.allies.sp == 0 and battle.party_resources.enemies.sp == 0, "uncleared reentry has fresh battle SP after ordinary movement")
	var snapshot: Dictionary = battle.state.to_snapshot()
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] == "player":
			actor["currentHp"] = 0
	battle = await _fixture(snapshot)
	_check(battle.phase == Battle.Phase.RESULT and battle.state.get_result() == "defeat", "explicit local zeroHP defeat/reset fixture")
	await _capture("defeat_fixture")
	_key(KEY_KP_ENTER)
	await _scene("TitleScene")
	_check(not _session.has_game() and _session.get_party_snapshot() == _fresh_party and _session.get_field_snapshot().is_empty(), "keypad result commits existing fresh Title reset")
	_key(KEY_F2)
	await _scene("AssetPreview")
	_check(current_scene.resources.size() == 46 and current_scene.page_index == 0, "release retains full resource preview")
	_key(KEY_RIGHT)
	_check(current_scene.page_index == 1, "preview direction page")
	_key(KEY_LEFT)
	_check(current_scene.page_index == 0, "preview opposite direction")
	await _capture("preview")
	_key(KEY_ESCAPE)
	await _scene("TitleScene")
	if not await _new_game(KEY_KP_ENTER):
		return false
	_check(_session.get_party_snapshot() == _fresh_party, "keypad Party Setup starts the default party")
	return true

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	_check(_session.definitions_ready() and _registry.is_ready(), "normal production Autoload registry initialization")
	_definitions = _registry.get_dataset_snapshot()
	_package_resources()
	_check(resources_completed, "entire package resource/manifest section completed")
	if OS.get_cmdline_user_args().has("--manifest-only"):
		print("Package manifest probe: %d passed, %d failed" % [_passed, _failed])
		quit(0 if _failed == 0 else 1)
		return
	if OS.get_cmdline_user_args().has("--require-package"):
		_check(not OS.has_feature("editor") and not OS.is_debug_build(), "copied executable is actual release template")
		_check(not "--path" in OS.get_cmdline_args(), "portable run has no source project path override")
	for index: int in range(OS.get_cmdline_user_args().size()):
		if OS.get_cmdline_user_args()[index] == "--capture-dir" and index + 1 < OS.get_cmdline_user_args().size():
			capture_dir = OS.get_cmdline_user_args()[index + 1]
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"])})
	_check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/title/title_scene.tscn", "packaged actual main scene setting")
	_check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "probe opens actual normal main Title")
	await _scene("TitleScene")
	if OS.get_cmdline_user_args().has("--party-setup-only") or OS.get_cmdline_user_args().has("--party-restart-probe"):
		if OS.get_cmdline_user_args().has("--party-restart-probe"):
			await _party_restart_probe()
		else:
			await _play_party_setup()
		print("Packaged Party Setup smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
		quit(0 if _failed == 0 else 1)
		return
	if OS.get_cmdline_user_args().has("--t06-only"):
		_passive_rules()
		await _play_passives()
		print("Packaged T06 smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
		quit(0 if _failed == 0 else 1)
		return
	if OS.get_cmdline_user_args().has("--t05-only"):
		_follow_up_rules()
		await _play_follow_ups()
		print("Packaged T05 smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
		quit(0 if _failed == 0 else 1)
		return
	if OS.get_cmdline_user_args().has("--t04-only"):
		_t04_rules()
		await _play_t04()
		print("Packaged T04 smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
		quit(0 if _failed == 0 else 1)
		return
	if OS.get_cmdline_user_args().has("--t03-only"):
		_t03_rules()
		await _play_t03()
		print("Packaged T03 smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
		quit(0 if _failed == 0 else 1)
		return
	if OS.get_cmdline_user_args().has("--t02-only"):
		_rules()
		await _play_t02()
		print("Packaged T02 smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
		quit(0 if _failed == 0 else 1)
		return
	await _capture("title")
	await _window_matrix()
	if OS.get_cmdline_user_args().has("--field-layout-only"):
		await _new_game()
		var hints: Label = current_scene.get_node("SideUI/NavigationHints")
		print("FIELD_LAYOUT ", JSON.stringify({"partyRect": str(current_scene.party_info.get_rect()), "partyMinimum": str(current_scene.party_info.get_minimum_size()), "hintsRect": str(hints.get_rect()), "hintText": hints.text}))
		_check(current_scene.party_info.get_rect().end.y <= hints.position.y, "native PartyInfo avoids overlapping navigation hints")
		quit(0 if _failed == 0 else 1)
		return
	var path_complete: bool = await _normal_boss_path()
	_check(path_complete, "normal production-stat boss path completed")
	var other_complete: bool = await _escape_defeat_preview()
	_check(other_complete, "escape/defeat/keypad/preview path completed")
	_check(_registry.get_dataset_snapshot() == _definitions, "package probes preserve all production definitions")
	probe_completed = path_complete and other_complete
	print("PACKAGED_LOOP_EVIDENCE ", JSON.stringify(_evidence))
	print("PACKAGED_OBSERVED ", JSON.stringify(_observed))
	if not capture_dir.is_empty():
		var file: FileAccess = FileAccess.open(capture_dir.path_join("manifest.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(captures, "\t"))
	print("Packaged acceptance smoke: %d passed, %d failed; complete=%s" % [_passed, _failed, probe_completed])
	quit(0 if _failed == 0 and probe_completed else 1)
