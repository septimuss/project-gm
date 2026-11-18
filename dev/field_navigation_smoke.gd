extends SceneTree
const PartyFixture = preload("res://dev/party_setup_fixture.gd")
const Navigation = preload("res://core/field/field_navigation.gd")
const Session = preload("res://game/game_session.gd")
const Battle = preload("res://scenes/battle/battle_scene.gd")
var _passed: int = 0
var _failed: int = 0
var _session: Node
var _router: Node
var _entry_observations: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", message)

func _ids(targets: Array[Dictionary]) -> Array[String]:
	var result: Array[String] = []
	for target: Dictionary in targets:
		result.append(str(target["panelId"]))
	return result

func _snapshot(current: String, selected: String = "") -> Dictionary:
	var result: Dictionary = {"fieldId": "FIXTURE", "currentPanelId": current,
		"panelStates": {"A": {"revealState": "revealed", "cleared": false},
		"B": {"revealState": "hidden", "cleared": true}, "C": {"revealState": "hidden", "cleared": false}}}
	if not selected.is_empty():
		result["selectedTargetPanelId"] = selected
	return result

func _pure_checks() -> void:
	# Independent source expectations, not values imported from the helper.
	var directions: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var opposites: Array[String] = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
	var field: Dictionary = {"id": "FIXTURE", "panels": [{"id": "A"}, {"id": "B"}, {"id": "C"}], "lines": []}
	for index: int in range(directions.size()):
		field["lines"] = [{"fromPanelId": "A", "toPanelId": "B", "direction": directions[index]}]
		var forward: Array[Dictionary] = Navigation.find_connected_targets(field, "A")
		var reverse: Array[Dictionary] = Navigation.find_connected_targets(field, "B")
		_check(_ids(forward) == ["B"] and forward[0]["direction"] == directions[index], "forward supplied direction " + directions[index])
		_check(_ids(reverse) == ["A"] and reverse[0]["direction"] == opposites[index], "reverse opposite pair " + directions[index])
	field["lines"] = []
	for direction: String in ["NW", "W", "SW", "S", "SE", "E", "NE", "N"]:
		field["lines"].append({"fromPanelId": "A", "toPanelId": direction, "direction": direction})
	_check(_ids(Navigation.find_connected_targets(field, "A")) == directions, "all eight source direction ranks")
	field["lines"] = [
		{"fromPanelId": "A", "toPanelId": "C", "direction": "E"},
		{"fromPanelId": "A", "toPanelId": "B", "direction": "E"},
		{"fromPanelId": "A", "toPanelId": "C", "direction": "E"},
		{"fromPanelId": "A", "toPanelId": "A", "direction": "NE"}]
	var before: Dictionary = field.duplicate(true)
	var targets: Array[Dictionary] = Navigation.find_connected_targets(field, "A")
	_check(_ids(targets) == ["A", "C", "B", "C"], "stable line-index ties and duplicates retained")
	_check(targets[0]["direction"] == "NE", "self-loop takes from branch before opposite")
	targets[1]["panelId"] = "MUTATED"
	_check(field == before, "candidate output/input isolation")
	field["lines"] = [{"fromPanelId": "A", "toPanelId": "B", "direction": "E"},
		{"fromPanelId": "A", "toPanelId": "C", "direction": "S"}]
	var snapshot: Dictionary = _snapshot("A")
	var original: Dictionary = snapshot.duplicate(true)
	_check(Navigation.normalize_selected_target(field, snapshot) == "B", "first candidate normalization")
	_check(Navigation.cycle_target(field, snapshot, 1) == "B" and Navigation.cycle_target(field, snapshot, -1) == "B", "missing selection early return, no extra cycle")
	snapshot["selectedTargetPanelId"] = "A"
	_check(Navigation.cycle_target(field, snapshot, 1) == "B", "invalid selection early return")
	_check(not Navigation.movement_decision(field, snapshot)["ok"], "self panel membership is not connectivity")
	snapshot["selectedTargetPanelId"] = "C"
	_check(Navigation.normalize_selected_target(field, snapshot) == "C", "preserve connected selection")
	_check(Navigation.cycle_target(field, snapshot, 1) == "B" and Navigation.cycle_target(field, snapshot, -1) == "B", "both wraparound directions")
	snapshot["selectedTargetPanelId"] = "B"
	_check(Navigation.cycle_target(field, snapshot, 1) == "C" and Navigation.cycle_target(field, snapshot, -1) == "C", "normal next/previous")
	var decision: Dictionary = Navigation.movement_decision(field, snapshot)
	_check(decision["ok"] and decision["destinationId"] == "B" and decision["nextTargetId"] == "A", "destination/outgoing decision for hidden cleared target")
	snapshot = _snapshot("B", "A")
	_check(Navigation.cycle_target(field, snapshot, 1) == "A" and Navigation.cycle_target(field, snapshot, -1) == "A", "one candidate stays selected")
	field["lines"] = []
	_check(Navigation.normalize_selected_target(field, snapshot).is_empty() and Navigation.cycle_target(field, snapshot, 1).is_empty(), "zero candidates clear optional target")
	_check(not Navigation.movement_decision(field, snapshot)["ok"] and not Navigation.movement_decision(field, original)["ok"], "zero/missing selected move rejected")
	_check(original == _snapshot("A"), "pure snapshot input unchanged")
	var real: Dictionary = _session.get_field_definition("FIELD_001")
	var real_before: Dictionary = real.duplicate(true)
	_check(_ids(Navigation.find_connected_targets(real, "P_START")) == ["P_BATTLE_01"], "source P_START target")
	var battle_targets: Array[Dictionary] = Navigation.find_connected_targets(real, "P_BATTLE_01")
	_check(_ids(battle_targets) == ["P_BATTLE_02", "P_BATTLE_03", "P_START"], "source NE/E/W candidates")
	_check(battle_targets[1]["direction"] == "E" and real["lines"][2]["id"] == "L_BATTLE_01_TO_BATTLLE_03", "supplied direction overrides geometry; typo preserved")
	_check(_ids(Navigation.find_connected_targets(real, "P_BATTLE_04")) == ["P_BATTLE_02", "P_BOSS_01", "P_BATTLE_03"], "real equal-E ties use original line order")
	battle_targets[0]["panelId"] = "MUTATED"
	_check(real == real_before and _session.get_field_definition("FIELD_001") == real_before, "real copied definition isolation")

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

func _pulse(code: Key, echo: bool = false) -> void:
	_key(code, echo)
	await process_frame

func _wait_scene(scene_name: String) -> bool:
	for frame: int in range(120):
		if not _router.is_busy() and current_scene != null and current_scene.name == scene_name and current_scene.is_node_ready():
			return true
		await process_frame
	_check(false, "bounded scene readiness: " + scene_name)
	return false

func _on_node_added(node: Node) -> void:
	if str(node.name) == "FieldScene":
		node.ready.connect(_on_field_ready.bind(node), CONNECT_ONE_SHOT)

func _on_field_ready(node: Node) -> void:
	var before: Dictionary = _session.get_session_snapshot()
	_entry_observations.append({"busy": _router.is_busy(), "snapshot": _session.get_field_snapshot()})
	if _router.is_busy():
		_check(not node.normalize_selection() and not node.cycle_selection(1) and not node.move_to_selected_target(), "Field ready honors route lock")
		_router.transition_finished.emit("assets", true)
		_router.transition_finished.emit("field", false)
		_check(_session.get_session_snapshot() == before, "unrelated/failed signals cannot normalize pending entry")

func _connections() -> int:
	var count: int = 0
	for connection: Dictionary in _router.transition_finished.get_connections():
		var callback: Callable = connection["callable"]
		if callback.get_object() is Node and is_instance_valid(callback.get_object()) and str(callback.get_object().name) == "FieldScene":
			count += 1
	return count

func _sprites() -> Array[int]:
	var result: Array[int] = []
	for sprite: Node in current_scene.get_node("FieldRegion/World").find_children("*", "Sprite2D", true, false):
		result.append(sprite.get_instance_id())
	return result

func _view(current_id: String, selected_id: String, pc: Vector2, cursor: Vector2) -> void:
	var runtime: Dictionary = _session.get_field_snapshot()
	_check(runtime["currentPanelId"] == current_id and runtime.get("selectedTargetPanelId", "") == selected_id, "persistent current/selected " + current_id + "/" + selected_id)
	var world: Node2D = current_scene.get_node("FieldRegion/World")
	_check(world.get_node("Marker").global_position == pc and world.get_node("Marker").is_visible_in_tree(), "actual PC follows persistent location")
	_check(world.get_node("Cursor").visible == not selected_id.is_empty() and (selected_id.is_empty() or world.get_node("Cursor").global_position == cursor), "actual cursor follows persistent selection")
	var info: String = current_scene.get_node("SideUI/FieldInfo").text
	_check("Current: " + current_id in info and "Target: " + ("None" if selected_id.is_empty() else selected_id) in info, "sidebar current/selected feedback")

func _integration_checks() -> void:
	_check(_router.to_title(), "initial Title route")
	if not await _wait_scene("TitleScene"):
		return
	_key(KEY_ENTER)
	_key(KEY_ENTER, true)
	if not await _wait_scene("PartySetup"):
		return
	PartyFixture.confirm_default()
	if not await _wait_scene("FieldScene"):
		return
	_check(_entry_observations[0]["busy"] and not _entry_observations[0]["snapshot"].has("selectedTargetPanelId"), "new Field ready observes absent selection while locked")
	_view("P_START", "P_BATTLE_01", Vector2(48, 156), Vector2(144, 156))
	_check(_connections() == 1, "one live Field completion connection")
	var identities: Array[int] = _sprites()
	var original: Dictionary = _session.get_session_snapshot()
	for code: Key in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
		await _pulse(code)
		_check(_session.get_session_snapshot() == original, "single candidate arrows preserve location/progress")
	await _pulse(KEY_ENTER, true)
	_check(_session.get_session_snapshot() == original, "Enter echo does not move")
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12}]), "persistent party fixture")
	_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_03", "revealed") and _session.set_panel_cleared("FIELD_001", "P_BATTLE_03", true), "earlier progress fixture")
	# This harness isolates movement on already revealed/cleared encounters.
	# T07's new reveal harness owns ordinary hidden/uncleared arrival checks.
	for panel: Dictionary in _session.get_field_definition("FIELD_001")["panels"]:
		if panel["type"] in ["battle", "boss"]:
			_check(_session.set_panel_reveal("FIELD_001", panel["id"], "revealed") and _session.set_panel_cleared("FIELD_001", panel["id"], true), "cleared movement-only fixture")
	_check(current_scene.refresh_from_session(), "movement-only fixture presentation")
	var progress: Dictionary = _session.get_field_snapshot()["panelStates"]
	var party: Array[Dictionary] = _session.get_party_snapshot()
	var transitions: int = _router.get_transition_count()
	await _pulse(KEY_ENTER)
	_view("P_BATTLE_01", "P_BATTLE_02", Vector2(144, 156), Vector2(240, 60))
	_check(current_scene.name == "FieldScene" and _router.get_transition_count() == transitions and not _router.has_active_battle(), "cleared fixture movement stays in Field")
	_check(_session.get_field_snapshot()["panelStates"] == progress and _session.get_party_snapshot() == party, "movement updates only location/selection")
	var texture: Texture2D = current_scene.get_node("FieldRegion/World/Panels/P_BATTLE_01").texture
	_check(texture.resource_path == _session.get_registry().get_asset_path("field_panel_battle_cleared"), "cleared movement fixture retains its texture")
	var state_before: Dictionary = _session.get_session_snapshot()
	var expected_targets: Array[String] = ["P_START", "P_BATTLE_03", "P_START", "P_BATTLE_02"]
	var codes: Array[Key] = [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]
	var positions: Array[Vector2] = [Vector2(48, 156), Vector2(192, 252), Vector2(48, 156), Vector2(240, 60)]
	for index: int in range(codes.size()):
		await _pulse(codes[index])
		_view("P_BATTLE_01", expected_targets[index], Vector2(144, 156), positions[index])
		_check(_session.get_field_snapshot()["panelStates"] == progress and _session.get_party_snapshot() == party, "cycling leaves party/panel progress unchanged")
	await _pulse(KEY_RIGHT, true)
	_check(_session.get_session_snapshot() == state_before, "navigation echo does not cycle")
	_check(_session.set_selected_target("FIELD_001", "P_BOSS_01"), "membership-only injection of nonconnected target")
	var before: Dictionary = _session.get_session_snapshot()
	await _pulse(KEY_ENTER)
	_check(_session.get_session_snapshot() == before and "not connected" in current_scene.get_node("SideUI/Status").text, "nonconnected Enter rejection leaves all state unchanged")
	await _pulse(KEY_RIGHT)
	_view("P_BATTLE_01", "P_BATTLE_02", Vector2(144, 156), Vector2(240, 60))
	_check(_session.set_selected_target("FIELD_001"), "explicit absent selection fixture")
	before = _session.get_session_snapshot()
	await _pulse(KEY_KP_ENTER)
	_check(_session.get_session_snapshot() == before, "absent keypad Enter does not normalize-and-move")
	await _pulse(KEY_DOWN)
	_view("P_BATTLE_01", "P_BATTLE_02", Vector2(144, 156), Vector2(240, 60))
	_check(_session.set_selected_target("FIELD_001", "P_START"), "reverse edge fixture")
	await _pulse(KEY_KP_ENTER)
	_view("P_START", "P_BATTLE_01", Vector2(48, 156), Vector2(144, 156))
	_check(_session.get_field_snapshot()["panelStates"] == progress, "reverse movement preserves progress")
	await _pulse(KEY_ENTER)
	await _pulse(KEY_ENTER)
	_view("P_BATTLE_02", "P_BATTLE_01", Vector2(240, 60), Vector2(144, 156))
	await _pulse(KEY_RIGHT)
	_view("P_BATTLE_02", "P_BATTLE_04", Vector2(240, 60), Vector2(240, 204))
	await _pulse(KEY_ENTER)
	_view("P_BATTLE_04", "P_BATTLE_02", Vector2(240, 204), Vector2(240, 60))
	await _pulse(KEY_RIGHT)
	_view("P_BATTLE_04", "P_BOSS_01", Vector2(240, 204), Vector2(384, 156))
	_check(_session.set_panel_reveal("FIELD_001", "P_BOSS_01", "revealed"), "revealed boss fixture")
	await _pulse(KEY_ENTER)
	_view("P_BOSS_01", "P_BATTLE_04", Vector2(384, 156), Vector2(240, 204))
	_check(not _router.has_active_battle() and _router.get_transition_count() == transitions, "cleared revealed boss stays in Field")
	_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_04", "revealed"), "revealed battle fixture")
	await _pulse(KEY_ENTER)
	_view("P_BATTLE_04", "P_BATTLE_02", Vector2(240, 204), Vector2(240, 60))
	_check(not _router.has_active_battle() and _router.get_transition_count() == transitions, "cleared revealed battle stays in Field")
	_check(_sprites() == identities and identities.size() == 90, "movement retains 90 existing sprite identities")
	before = _session.get_session_snapshot()
	for repeat: int in range(5):
		_check(current_scene.refresh_from_session(), "explicit presentation refresh")
	_check(_session.get_session_snapshot() == before, "refresh never normalizes or mutates state")
	# An uninitialized, unattached session exercises the definition-readiness guard only.
	var unavailable: Node = Session.new()
	var live_session: Node = current_scene.session
	current_scene.session = unavailable
	_check(not current_scene.normalize_selection() and not current_scene.cycle_selection(1) and not current_scene.move_to_selected_target(), "unavailable definitions guard")
	current_scene.session = live_session
	unavailable.free()
	_check(_session.get_session_snapshot() == before, "definition guard leaves actual Autoload untouched")
	await _route_checks()

func _route_checks() -> void:
	# Preserve an existing connected neighbor across repeated entry.
	_check(_session.set_selected_target("FIELD_001", "P_BOSS_01"), "valid retained selection fixture")
	var before: Dictionary = _session.get_session_snapshot()
	var old_field: Node = current_scene
	_check(_router.to_title(), "pending Title route")
	_check(not old_field.cycle_selection(-1) and not old_field.move_to_selected_target() and not old_field.normalize_selection(), "busy router blocks controller writes")
	_key(KEY_ENTER)
	_key(KEY_RIGHT)
	_check(_session.get_session_snapshot() == before, "input during pending route cannot move")
	if not await _wait_scene("TitleScene"):
		return
	_check(_connections() == 0, "old Field signal disconnected")
	_key(KEY_F2)
	if not await _wait_scene("AssetPreview"):
		return
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(_session.get_session_snapshot() == before, "Title/F2/Preview preserves progress")
	for cycle: int in range(3):
		_check(_router.to_field(), "resume actual Field")
		if not await _wait_scene("FieldScene"):
			return
		_view("P_BATTLE_04", "P_BOSS_01", Vector2(240, 204), Vector2(384, 156))
		_check(_session.get_session_snapshot() == before and _connections() == 1, "entry preserves connected target without duplicate connections")
		for repeat: int in range(4):
			_key(KEY_RIGHT)
			_key(KEY_LEFT)
		_check(_session.get_session_snapshot() == before and _sprites().size() == 90, "repeated presses cycle and reverse coherently")
		if cycle < 2:
			_key(KEY_ESCAPE)
			if not await _wait_scene("TitleScene"):
				return
	_check(_session.set_panel_cleared("FIELD_001", "P_BATTLE_01", false), "uncleared debug-entry fixture")
	_key(KEY_B)
	_key(KEY_B, true)
	if not await _wait_scene("BattleScene"):
		return
	var battle_before: Dictionary = _session.get_session_snapshot()
	_check(_router.get_battle_entry().return_panel_id == "P_BATTLE_01", "B still chooses first uncleared encounter")
	var ready_deadline: int = Time.get_ticks_msec() + 12000
	while current_scene.phase == Battle.Phase.ADVANCING and Time.get_ticks_msec() < ready_deadline:
		await process_frame
	if current_scene.phase != Battle.Phase.COMMAND:
		_check(false, "battle timeline reaches player command")
		return
	_key(KEY_ENTER)
	_key(KEY_RIGHT)
	await process_frame
	_check(not _session.set_selected_target("FIELD_001", "P_START"), "actual active battle blocks persistent setters")
	var packed: PackedScene = load("res://scenes/field/field_scene.tscn")
	var guarded: Control = packed.instantiate()
	root.add_child(guarded)
	_check(not guarded.cycle_selection(1) and not guarded.move_to_selected_target() and not guarded.normalize_selection(), "live Field controller cannot navigate during active battle")
	guarded.free()
	_check(_session.get_session_snapshot() == battle_before and _router.has_active_battle(), "active battle guards preserve context/session")
	# T08+ Enter selects an attack target; first Escape cancels that menu.
	var local_before: Dictionary = current_scene.state.to_snapshot()
	_check(current_scene.phase == Battle.Phase.TARGET_SELECT, "Battle Enter selected target without executing")
	_key(KEY_ESCAPE)
	_check(current_scene.phase == Battle.Phase.COMMAND and current_scene.state.to_snapshot() == local_before and current_scene.executed_actions == 0, "target Escape cancels to command without action/session mutation")
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return
	var expected: Dictionary = battle_before.duplicate(true)
	expected["fields"]["FIELD_001"]["selectedTargetPanelId"] = "P_BATTLE_02"
	_check(_session.get_session_snapshot()["fields"] == expected["fields"] and _session.get_party_snapshot() == battle_before["party"], "escape preserves party/panel progress; disconnected selection normalized separately")
	_view("P_BATTLE_01", "P_BATTLE_02", Vector2(144, 156), Vector2(240, 60))
	_check("HP 12/36" in current_scene.get_node("SideUI/PartyInfo").text, "damaged HP/SP survives Battle return")
	_check(_connections() == 1, "Battle return has one completion listener")
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(_session.reset_progress(), "explicit standalone safety fixture reset")
	before = _session.get_session_snapshot()
	_check(change_scene_to_file("res://scenes/field/field_scene.tscn") == OK, "direct no-session Field")
	if not await _wait_scene("FieldScene"):
		return
	for code: Key in [KEY_UP, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER]:
		await _pulse(code)
	_check(_session.get_session_snapshot() == before and not _session.has_game(), "standalone navigation creates no game")
	_check("No live field" in current_scene.get_node("SideUI/FieldInfo").text, "standalone diagnosis retained")
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	# Already-ready live standalone entry must normalize without a router notification.
	_check(_session.start_new_game(), "explicit live standalone fixture")
	_check(change_scene_to_file("res://scenes/field/field_scene.tscn") == OK, "direct live Field")
	if not await _wait_scene("FieldScene"):
		return
	_view("P_START", "P_BATTLE_01", Vector2(48, 156), Vector2(144, 156))
	_check(_connections() == 1, "standalone listener count remains bounded")

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_check(PartyFixture.isolate(_router), "isolated Party Setup save")
	_check(_session.definitions_ready() and not _session.has_game(), "real Autoload readiness")
	var definitions: Dictionary = _session.get_registry().get_dataset_snapshot()
	node_added.connect(_on_node_added)
	_pure_checks()
	await _integration_checks()
	_check(_session.get_registry().get_dataset_snapshot() == definitions, "all navigation leaves registry definitions unchanged")
	print("Field navigation smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
