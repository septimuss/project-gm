extends "res://dev/battle_formation_passive_smoke.gd"

const PartySlots = preload("res://core/session/party_slots.gd")
const PartySave = preload("res://core/session/party_save.gd")
const PartyRouter = preload("res://game/scene_router.gd")
const SPARSE: Array = ["PLAYER_01", null, null, null, null, "PLAYER_03"]
const SPARSE_MAP: Dictionary = {"PLAYER_01": 1, "PLAYER_03": 6}

class FailedFieldRoute extends PartyRouter:
	func _replace_scene(_packed: PackedScene) -> Error:
		return ERR_CANT_CREATE


func _party_setup(confirm: Key = KEY_ENTER) -> bool:
	PartyFixture.press(confirm)
	return await _scene("PartySetup")


func _write_party_fixture(path: String, content: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "open isolated party fixture")
	if file != null:
		file.store_string(content)
		file.close()


func _party_rows(setup: Node) -> Array[String]:
	var result: Array[String] = []
	for index: int in range(1, 4):
		var row: Label = setup.get_node("%%Skill%d" % index)
		if row.visible:
			result.append(row.text)
	return result


func _capture_party(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or index < 0 or index + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var file: String = args[index + 1].path_join("party-" + label + ".png")
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.get_size() == Vector2i(640, 360) and image.save_png(file) == OK, "rendered logical frame " + label)


func _stage_sparse() -> void:
	# Replace Cleric, move Hero from slot 4 to slot 1, then move Guard from 5 to 6.
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_ESCAPE)
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_LEFT)
	PartyFixture.press(KEY_UP)
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_ESCAPE)
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_ENTER)
	PartyFixture.press(KEY_UP)


func _stock_and_sparse() -> void:
	_check(PartyFixture.isolate(_router), "isolated party save file")
	var store: PartySave = _router._party_save
	var path: String = store._path
	var default: Array = [null, null, "PLAYER_01", "PLAYER_02", "PLAYER_03", null]
	_check(store.load_draft(_registry)["slots"] == default and not FileAccess.file_exists(path), "missing save supplies the bundled default with no write")
	for invalid: String in ["{", '{"slots":[null,null,null,null,null,null]}',
			'{"slots":[null,"PLAYER_01","PLAYER_01",null,null,null]}',
			'{"slots":[null,"PLAYER_99",null,null,null,null]}',
			'{"slots":[false,null,null,null,null,null]}', '{"slots":["PLAYER_01"]}']:
		_write_party_fixture(path, invalid)
		var fallback: Dictionary = store.load_draft(_registry)
		_check(fallback["slots"] == default and not fallback["message"].is_empty()
			and FileAccess.get_file_as_string(path) == invalid, "invalid save is reported and retained: " + invalid)
	var prior_disk: String = "{ \"slots\": [null,null,\"PLAYER_01\",\"PLAYER_02\",\"PLAYER_03\",null] }"
	_check(_session.start_new_game() and _session.update_party([{"playerId":"PLAYER_01","currentHp":12}]), "prior live session fixture")
	var prior: Dictionary = _session.get_session_snapshot()
	_check(_router.to_title() and await _scene("TitleScene"), "Title before Party Setup")
	if not await _party_setup(KEY_KP_ENTER):
		return
	var setup: Node = current_scene
	_check(setup.focus_index == 0 and setup.draft == default and "Saved party is invalid" in setup.get_node("%Status").text, "keypad opens stock roster with fallback message")
	for index: int in range(9):
		var panel: Panel = setup._roster_cells[index]
		_check((panel.get_node("Sprite").texture != null) == (index < 3), "occupied stock texture and blank cell %d" % index)
	_check(setup.get_node("%CharacterName").text == "Test Hero"
		and "PLAYER_01" not in setup.get_node("%DetailsText").text
		and "battleSpriteKey" in setup.get_node("%DetailsText").text
		and "CRI 5%" in setup.get_node("%DetailsText").text, "focused stock stats and asset key")
	var rows: Array[String] = _party_rows(setup)
	_check(rows.size() == 3 and rows[0].begins_with("Attack  /  normal  /  physical") and "SP 0" in rows[0]
		and rows[1].begins_with("Sweep") and rows[2].begins_with("Fire Mark") and "Power —" in rows[2], "stock Hero preview is ordered and distinguishes zero and null")
	await _capture_party("stock")
	PartyFixture.press(KEY_RIGHT)
	rows = _party_rows(setup)
	_check(setup.get_node("%CharacterName").text == "Test Cleric" and rows[1].begins_with("Heal")
		and rows[2].begins_with("Group Heal") and "battle  /  —" in rows[1], "stock Cleric updates immediately")
	PartyFixture.press(KEY_RIGHT)
	_check(setup.get_node("%CharacterName").text == "Test Guard" and _party_rows(setup)[2].begins_with("Water Mark"), "stock Guard updates immediately")
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_DOWN)
	PartyFixture.press(KEY_PAGEDOWN)
	_check(setup.focus_index == 2, "edge, empty cell and final page hold roster focus")
	PartyFixture.press(KEY_LEFT)
	PartyFixture.press(KEY_LEFT)
	PartyFixture.send_key(KEY_SPACE, true)
	PartyFixture.send_key(KEY_SPACE, true, true)
	PartyFixture.press(KEY_KP_ENTER)
	_check(setup.mode == setup.Mode.HOLDING and setup.slot_index == 2 and setup.draft == default, "held Space and preview Enter cannot place or confirm")
	PartyFixture.send_key(KEY_SPACE, false)
	PartyFixture.press(KEY_RIGHT)
	var held_sprite: TextureRect = setup._formation_cells[3].get_node("Sprite")
	_check(setup.slot_index == 3 and held_sprite.texture == setup._roster_cells[0].get_node("Sprite").texture
		and setup.draft == default, "same sprite previews at the next slot without changing draft")
	await _capture_party("holding")
	PartyFixture.press(KEY_ESCAPE)
	_check(setup.mode == setup.Mode.ROSTER and setup.focus_index == 0 and setup.draft == default, "Esc cancels placement preview")
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_SPACE)
	PartyFixture.send_key(KEY_KP_ENTER, true)
	PartyFixture.send_key(KEY_KP_ENTER, true, true)
	_check(setup.mode == setup.Mode.CONFIRM and setup.choice_index == 1
		and setup.draft == [null, null, null, "PLAYER_01", "PLAYER_03", null], "overwrite clears old slot and opens confirmation focused on Back")
	PartyFixture.send_key(KEY_KP_ENTER, false)
	await _capture_party("confirm")
	PartyFixture.press(KEY_KP_ENTER)
	_check(setup.mode == setup.Mode.ROSTER and setup.focus_index == 0 and setup.draft[3] == "PLAYER_01"
		and _session.get_session_snapshot() == prior and FileAccess.get_file_as_string(path) == '{"slots":["PLAYER_01"]}', "Back preserves placement, disk, and prior session")
	PartyFixture.press(KEY_ESCAPE)
	if not await _scene("TitleScene") or not await _party_setup():
		return
	setup = current_scene
	_check(setup.draft == default, "leaving roster discards the whole draft")
	_write_party_fixture(path, prior_disk)
	_stage_sparse()
	_check(setup.mode == setup.Mode.CONFIRM and setup.choice_index == 0 and setup.draft == SPARSE, "keyboard stage slots 1 and 6")
	_router._party_save = PartySave.new(path.get_base_dir().path_join("missing/party.json"))
	PartyFixture.press(KEY_ENTER)
	await _seconds(0.15)
	_check(current_scene == setup and setup.mode == setup.Mode.CONFIRM and not setup.get_node("%ConfirmationError").text.is_empty()
		and setup.draft == SPARSE and _session.get_session_snapshot() == prior and FileAccess.get_file_as_string(path) == prior_disk,
		"failed write leaves confirmation retryable with previous bytes and session")

	var failed: Node = FailedFieldRoute.new()
	root.add_child(failed)
	failed._party_save = store
	setup._router = failed
	failed.transition_finished.connect(setup._route_finished)
	PartyFixture.press(KEY_ENTER)
	await _seconds(0.15)
	_check(current_scene == setup and setup.mode == setup.Mode.CONFIRM and "Immediate" in setup.get_node("%ConfirmationError").text
		and setup.draft == SPARSE and _session.get_session_snapshot() == prior and FileAccess.get_file_as_string(path) == prior_disk,
		"failed engine replacement restores the exact previous save and the live session")
	setup._router = _router
	_router._party_save = store
	failed.queue_free()

	PartyFixture.press(KEY_ENTER)
	if not await _scene("FieldScene"):
		return
	_check(JSON.parse_string(FileAccess.get_file_as_string(path)) == {"slots": SPARSE}
		and _session.get_party_slots() == SPARSE_MAP and _session.get_party_snapshot() == [
			{"playerId":"PLAYER_03","currentHp":44}, {"playerId":"PLAYER_01","currentHp":36}], "save and fresh session commit the same sparse formation")
	if not await _move("P_BATTLE_01", true):
		return
	var battle: Node = current_scene
	_verify_sparse_battle(battle)
	await _capture_party("sparse-battle")
	var snapshot: Dictionary = battle.state.to_snapshot()
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 12})
	_set_actor(snapshot, "MON_02_1", {"currentHp": 1})
	battle = await _fixture(snapshot)
	if battle == null or not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "sparse formation victory")
	_check(_session.get_party_slots() == SPARSE_MAP and _session.get_party_snapshot()[1]["playerId"] == "PLAYER_01" and _session.get_party_snapshot()[1]["currentHp"] == 12, "victory preserves slots and transfers HP")
	if not await _move("P_BATTLE_02", true):
		return
	battle = current_scene
	_verify_sparse_battle(battle)
	_check(battle.state.get_actor("PLAYER_01").current_hp == 12, "next encounter receives HP from victory")
	PartyFixture.press(KEY_ESCAPE)
	if not await _scene("FieldScene"):
		return
	_check(_session.get_party_slots() == SPARSE_MAP and _session.get_party_snapshot()[1]["playerId"] == "PLAYER_01" and _session.get_party_snapshot()[1]["currentHp"] == 12, "escape preserves slots and HP")
	if OS.is_debug_build():
		_check(_router.debug_open_battle() and await _scene("BattleScene"), "debug route carries explicit party slots")
	else:
		if not await _move("P_BATTLE_01", false) or not await _move("P_BATTLE_02", true):
			return
	_verify_sparse_battle(current_scene)
	snapshot = current_scene.state.to_snapshot()
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 0})
	_set_actor(snapshot, "PLAYER_03", {"currentHp": 0})
	battle = await _fixture(snapshot)
	if battle == null or not await _phase(battle, Battle.Phase.RESULT):
		return
	PartyFixture.press(KEY_KP_ENTER)
	if not await _scene("TitleScene") or not await _party_setup():
		return
	_check(current_scene.draft == SPARSE and not _session.has_game(), "Title after defeat reloads the last confirmed formation")
	PartyFixture.press(KEY_ESCAPE)
	await _scene("TitleScene")


func _verify_sparse_battle(battle: Node) -> void:
	_check(battle.entry.get_party_slots() == SPARSE_MAP
		and battle.state.formation.slot_id("PLAYER_01") == 1 and battle.state.formation.row("PLAYER_01") == "front"
		and battle.state.formation.slot_id("PLAYER_03") == 6 and battle.state.formation.row("PLAYER_03") == "rear",
		"entry and core use slots 1 and 6 across normal and debug routes")
	_check(battle.view.actors["PLAYER_01"].slot_origin == Vector2(400, 0)
		and battle.view.actors["PLAYER_03"].slot_origin == Vector2(520, 240), "sparse actor sprites occupy their actual battle slots")
	var snapshot: Dictionary = battle.state.to_snapshot()
	var copies: Dictionary = BattleState.from_snapshot(snapshot)
	_check(copies["ok"] and copies["state"].formation.slot_id("PLAYER_01") == 1
		and copies["state"].copy().formation.slot_id("PLAYER_03") == 6
		and battle.state.formation.acts_first("PLAYER_01", 100, "PLAYER_03", 100), "snapshots, copy and speed ties retain sparse slots")
	var context: BattleEntryContext = battle.entry
	context.get_party_slots()["PLAYER_01"] = 2
	var wrong: BattleEntryContext = BattleEntryContext.new(context.entry_token, context.session_generation, context.encounter_id,
		context.return_field_id, context.return_panel_id, context.get_party_snapshot(), {"PLAYER_01":2, "PLAYER_03":6})
	_check(context.get_party_slots() == SPARSE_MAP and not _session.validate_entry(wrong), "entry copy is defensive and wrong formation is rejected")
	snapshot["allySlots"]["PLAYER_01"] = 6
	_check(not BattleState.from_snapshot(snapshot)["ok"], "duplicate explicit battle slots are rejected")


func _large_roster() -> void:
	var baseline: Dictionary = _registry.get_dataset_snapshot()
	var invalid: Dictionary = baseline.duplicate(true)
	invalid["party"] = ["PLAYER_01", "PLAYER_01"]
	_check(_registry.load_from_dataset(invalid), "legacy array fixture can reach the setup boundary")
	if not await _party_setup():
		return
	_check(current_scene.draft.is_empty() and "definitions are unavailable" in current_scene.get_node("%Status").text,
		"invalid bundled default prevents setup and shows a return path")
	PartyFixture.press(KEY_ESCAPE)
	if not await _scene("TitleScene"):
		return
	var candidate: Dictionary = baseline.duplicate(true)
	for number: int in range(4, 11):
		var player: Dictionary = baseline["players"][0].duplicate(true)
		player["id"] = "PLAYER_%02d" % number
		player["name"] = "Reserve %d" % number
		if number == 10:
			player.erase("battleSpriteKey")
			player["skillIds"] = []
			player["speed"] = 120
			player["damageProfile"] = {"resistances":{"fire":"weak","water":"resist"}}
			for index: int in range(8):
				player["note%d" % index] = "Roster information row %d" % index
		candidate["players"].append(player)
	_check(_registry.load_from_dataset(candidate), "expanded fixture loads ten valid players")
	if not await _party_setup():
		return
	var setup: Node = current_scene
	_check(setup.get_node("%Page").text == "Page 1 / 2" and setup._roster_cells.all(
		func(cell: Panel) -> bool: return cell.get_node("Sprite").texture != null), "page one has nine occupied sprites")
	PartyFixture.press(KEY_PAGEUP)
	PartyFixture.press(KEY_DOWN)
	_check(setup.focus_index == 3, "page boundary and one-row movement")
	PartyFixture.press(KEY_PAGEDOWN)
	await process_frame
	_check(setup.get_node("%Page").text == "Page 2 / 2" and setup.focus_index == 9
		and setup._roster_cells[0].get_node("Placeholder").visible and not setup._roster_cells[1].get_node("Placeholder").visible
		and _party_rows(setup) == ["No skills"], "tenth member on page two uses placeholder and zero skill rows")
	PartyFixture.press(KEY_DOWN)
	PartyFixture.press(KEY_PAGEDOWN)
	PartyFixture.press(KEY_DOWN, true)
	_check(setup.focus_index == 9 and setup.get_node("%DetailsScroll").scroll_vertical > 0
		and "damageProfile" in setup.get_node("%DetailsText").text, "Ctrl+Down scrolls structured details while arrows and paging retain valid focus")
	await _capture_party("page-two")
	PartyFixture.press(KEY_PAGEUP)
	_check(setup.focus_index == 0 and setup.get_node("%DetailsScroll").scroll_vertical == 0, "page return resets detail scroll")
	var saved_skill: Dictionary = _registry._skills["S_04"]
	_registry._skills.erase("S_04")
	PartyFixture.press(KEY_RIGHT)
	PartyFixture.press(KEY_LEFT)
	_check(_party_rows(setup)[1] == "Skill unavailable" and _party_rows(setup)[2].begins_with("Fire Mark"), "missing lookup retains its row without revealing a fourth entry")
	_registry._skills["S_04"] = saved_skill
	PartyFixture.press(KEY_ESCAPE)
	if not await _scene("TitleScene"):
		return

	var six: Array = ["PLAYER_01","PLAYER_02","PLAYER_03","PLAYER_04","PLAYER_05","PLAYER_06"]
	var store: PartySave = _router._party_save
	_write_party_fixture(store._path, JSON.stringify({"slots":six}))
	if not await _party_setup():
		return
	setup = current_scene
	PartyFixture.press(KEY_SPACE)
	PartyFixture.press(KEY_SPACE)
	_check(setup._formation_cells.all(func(cell: Panel) -> bool: return cell.get_node("Sprite").texture != null),
		"all six formation cells render together")
	await _capture_party("six-slots")
	if DisplayServer.get_name() != "headless":
		for size: Vector2i in [Vector2i(640, 360), Vector2i(1280, 720)]:
			root.size = size
			await _seconds(0.1)
			var ratio: int = 1 if size.x == 640 else 2
			_check(root.get_visible_rect().size == Vector2(640, 360) and root.get_screen_transform().x == Vector2(ratio, 0),
				"window uses native integer scale at %s" % str(size))
			await _capture_party("resize-%d" % size.x)
	PartyFixture.press(KEY_ENTER)
	PartyFixture.press(KEY_UP)
	PartyFixture.press(KEY_ENTER)
	if not await _scene("FieldScene"):
		return
	var party_label: Label = current_scene.party_info
	var hints: Label = current_scene.get_node("SideUI/NavigationHints")
	_check(_session.get_party_snapshot().size() == 6 and _session.get_party_snapshot()[0]["playerId"] == "PLAYER_03"
		and _session.get_party_snapshot()[4]["playerId"] == "PLAYER_01" and party_label.text.split("\n").size() == 7
		and party_label.get_rect().end.y <= hints.position.y, "six HP rows fit Field and preserve battle traversal order")
	await _capture_party("six-field")
	_check(_registry.load_from_dataset(baseline), "restore production definitions after fixture")


func _play_party_setup() -> void:
	await _stock_and_sparse()
	if current_scene != null and current_scene.name == "TitleScene":
		await _large_roster()


# Two isolated exported processes share the engine's actual user:// path.
func _party_restart_probe() -> void:
	var probe_root: String = OS.get_environment("GM_PARTY_FIXTURE_ROOT").replace("\\", "/").trim_suffix("/")
	var save: PartySave = _router._party_save
	var expect_existing: bool = OS.get_cmdline_user_args().has("--expect-saved-party")
	if probe_root.is_empty() or not save._path.replace("\\", "/").begins_with(probe_root + "/"):
		_check(false, "restart probe requires an isolated user-data root")
		return
	_check(FileAccess.file_exists(save._path) == expect_existing, "expected first or second process save state")
	if (not expect_existing and FileAccess.file_exists(save._path)) or not await _party_setup(KEY_KP_ENTER):
		return
	if expect_existing:
		_check(current_scene.draft == SPARSE and not _session.has_game(), "fresh executable prefilled exact slots from user://party.json")
	else:
		_stage_sparse()
		PartyFixture.press(KEY_KP_ENTER)
		if not await _scene("FieldScene"):
			return
		_check(_session.get_party_slots() == SPARSE_MAP and JSON.parse_string(FileAccess.get_file_as_string(save._path)) == {"slots": SPARSE},
			"fresh executable saved a sparse formation to user://party.json")
	print("PARTY_RESTART ", save._path)


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	await _play_party_setup()
	print("Party Setup smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)
