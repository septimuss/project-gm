extends SceneTree
const PartyFixture = preload("res://dev/party_setup_fixture.gd")

const Registry = preload("res://data/data_registry.gd")
const State = preload("res://core/session/session_state.gd")
const Entry = preload("res://core/battle/battle_entry_context.gd")
const Exit = preload("res://core/battle/battle_exit_result.gd")

class FailingRouter:
	extends "res://game/scene_router.gd"
	func _replace_scene(_packed: PackedScene) -> Error:
		return ERR_CANT_CREATE

var _passed: int = 0
var _failed: int = 0
var _rejected: int = 0
var _session: Node
var _router: Node
var _notifications: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error("Session/routing assertion failed: " + message)

func _rejection(accepted: bool, before: Dictionary, after: Dictionary, label: String) -> void:
	_rejected += 1
	_check(not accepted and before == after, "reject without partial mutation: " + label)
	print("EXPECTED_REJECT ", label)

func _pure_checks() -> void:
	var registry: DataRegistry = Registry.new()
	_check(registry.load_and_validate(), "real registry initialization")
	var definitions: Dictionary = registry.get_dataset_snapshot()
	var hashes: Dictionary = {}
	for path: String in registry.DATA_FILES.values():
		hashes[path] = FileAccess.get_sha256(path)
	hashes[registry.LAYOUT_PATH] = FileAccess.get_sha256(registry.LAYOUT_PATH)
	var state: SessionState = State.new(registry)
	_check(not state.has_game(), "definitions alone do not create gameplay")
	_check(state.start_new_game(), "explicit new game")
	var full_party: Array[Dictionary] = [
		{"playerId": "PLAYER_01", "currentHp": 36},
		{"playerId": "PLAYER_02", "currentHp": 30},
		{"playerId": "PLAYER_03", "currentHp": 44},
	]
	_check(state.get_party_snapshot() == full_party, "ordered full HP as integers")
	for member: Dictionary in state.get_party_snapshot():
		_check(typeof(member["currentHp"]) == TYPE_INT, "runtime values are integers")
		_check(member.size() == 2, "party contains no Actors or status effects")
	var initial_field: Dictionary = state.get_field_snapshot()
	_check(initial_field["currentPanelId"] == "P_START" and not initial_field.has("selectedTargetPanelId"), "initial field location/selection")
	for panel: Dictionary in registry.require_field("FIELD_001")["panels"]:
		_check(initial_field["panelStates"][panel["id"]] == {"revealState": panel["initialRevealState"], "cleared": false}, "initial panel " + panel["id"])
	var copy_party: Array[Dictionary] = state.get_party_snapshot()
	copy_party[0]["currentHp"] = -99
	var copy_field: Dictionary = state.get_field_snapshot()
	copy_field["panelStates"]["P_START"]["cleared"] = true
	var copy_state: Dictionary = state.get_snapshot()
	copy_state["party"].clear()
	_check(state.get_party_snapshot() == full_party and state.get_field_snapshot() == initial_field, "nested state snapshots are isolated")
	var player_definition: Dictionary = registry.require_player("PLAYER_01")
	player_definition["stats"]["maxHp"] = 999
	_check(state.update_party([{"playerId": "PLAYER_01", "currentHp": 999}]), "valid runtime values clamp")
	_check(state.get_party_snapshot()[0] == {"playerId": "PLAYER_01", "currentHp": 36}, "clamping uses unchanged maximum definitions")

	var before: Dictionary = state.get_snapshot()
	_rejection(state.update_party([{"playerId": "PLAYER_01", "currentHp": 4}, {"playerId": "PLAYER_99", "currentHp": 1}]), before, state.get_snapshot(), "unknown batch player")
	_rejection(state.update_party([{"playerId": "PLAYER_01", "currentHp": 4}, {"playerId": "PLAYER_01", "currentHp": 1}]), before, state.get_snapshot(), "duplicate batch player")
	for invalid_value: Variant in [1.5, INF, NAN, "3", true, null]:
		_rejection(state.update_party([{"playerId": "PLAYER_01", "currentHp": invalid_value}]), before, state.get_snapshot(), "invalid HP type/value " + str(invalid_value))
	_rejection(state.update_party([{"playerId": "PLAYER_01"}]), before, state.get_snapshot(), "missing HP")
	_rejection(state.update_party("not an array"), before, state.get_snapshot(), "wrong batch root")
	_rejection(state.enter_field("FIELD_999"), before, state.get_snapshot(), "unknown field")
	_rejection(state.set_current_panel("FIELD_001", "P_MISSING"), before, state.get_snapshot(), "unknown panel")
	_rejection(state.set_selected_target("FIELD_001", "P_MISSING"), before, state.get_snapshot(), "unknown selection")
	_rejection(state.set_panel_reveal("FIELD_001", "P_START", "invalid"), before, state.get_snapshot(), "unknown reveal enum")
	_rejection(state.set_panel_cleared("FIELD_001", "P_START", "true"), before, state.get_snapshot(), "invalid cleared type")

	_check(state.set_panel_cleared("FIELD_001", "P_BATTLE_01", true), "earlier panel progress")
	_check(state.set_panel_reveal("FIELD_001", "P_BATTLE_01", "revealed"), "earlier panel reveal")
	_check(state.set_selected_target("FIELD_001", "P_BATTLE_04"), "selection membership without adjacency")
	_check(state.prepare_debug_panel("FIELD_001", "P_BATTLE_02"), "fixture entry preparation")
	var entry: BattleEntryContext = Entry.new(1, state.get_generation(), "ENC_002", "FIELD_001", "P_BATTLE_02", state.get_party_snapshot())
	_check(state.validate_battle_entry(entry), "valid encounter/panel/party entry")
	var damaged_party: Array[Dictionary] = state.get_party_snapshot()
	for member: Dictionary in damaged_party:
		member["currentHp"] -= 4
	var result: BattleExitResult = Exit.new("victory", entry, damaged_party)
	var returned_party: Array[Dictionary] = result.get_party_snapshot()
	returned_party[0]["currentHp"] = 999
	_check(result.get_party_snapshot() == damaged_party, "result snapshot is defensive")
	before = state.get_snapshot()
	var wrong_entry: BattleEntryContext = entry.copy()
	wrong_entry.encounter_id = "ENC_001"
	_rejection(state.apply_battle_result(wrong_entry, result), before, state.get_snapshot(), "mismatched entry/result")
	var unknown_entry: BattleEntryContext = entry.copy()
	unknown_entry.return_panel_id = "P_MISSING"
	_rejection(state.validate_battle_entry(unknown_entry), before, state.get_snapshot(), "invalid entry panel")
	unknown_entry = entry.copy()
	unknown_entry.encounter_id = "ENC_001"
	_rejection(state.validate_battle_entry(unknown_entry), before, state.get_snapshot(), "encounter/panel mismatch")
	_rejection(state.apply_battle_result(entry, null), before, state.get_snapshot(), "missing result")
	var wrong_result: BattleExitResult = Exit.new("unsupported", entry)
	_rejection(state.apply_battle_result(entry, wrong_result), before, state.get_snapshot(), "unknown outcome")
	var incomplete: Array[Dictionary] = [damaged_party[0]]
	_rejection(state.apply_battle_result(entry, Exit.new("victory", entry, incomplete)), before, state.get_snapshot(), "incomplete victory party")
	var reordered: Array[Dictionary] = damaged_party.duplicate(true)
	reordered.reverse()
	_rejection(state.apply_battle_result(entry, Exit.new("victory", entry, reordered)), before, state.get_snapshot(), "victory party order")
	_check(state.apply_battle_result(entry, result), "victory result accepted")
	_check(state.get_party_snapshot() == damaged_party, "victory HP/SP writeback")
	var after_victory: Dictionary = state.get_field_snapshot()
	_check(after_victory["panelStates"]["P_BATTLE_02"] == {"revealState": "revealed", "cleared": true}, "matching encounter cleared")
	_check(after_victory["panelStates"]["P_BATTLE_01"] == before["fields"]["FIELD_001"]["panelStates"]["P_BATTLE_01"], "earlier panel progress preserved")
	_check(after_victory["panelStates"]["P_BATTLE_03"] == initial_field["panelStates"]["P_BATTLE_03"], "unrelated panel unchanged")
	before = state.get_snapshot()
	_rejection(state.apply_battle_result(entry, result), before, state.get_snapshot(), "duplicate consumed victory")

	_check(state.prepare_debug_panel("FIELD_001", "P_BOSS_01"), "boss fixture entry")
	var boss_entry: BattleEntryContext = Entry.new(2, state.get_generation(), "ENC_BOSS_001", "FIELD_001", "P_BOSS_01", state.get_party_snapshot())
	_check(state.apply_battle_result(boss_entry, Exit.new("victory", boss_entry, state.get_party_snapshot())), "boss victory policy")
	_check(state.get_field_snapshot()["panelStates"]["P_BOSS_01"]["cleared"], "boss is cleared without new artwork")
	_check(state.prepare_debug_panel("FIELD_001", "P_BATTLE_03"), "escape fixture entry")
	var escape_entry: BattleEntryContext = Entry.new(3, state.get_generation(), "ENC_001", "FIELD_001", "P_BATTLE_03", state.get_party_snapshot())
	var losing_party: Array[Dictionary] = state.get_party_snapshot()
	for member: Dictionary in losing_party:
		member["currentHp"] = 0
	before = state.get_snapshot()
	_check(state.apply_battle_result(escape_entry, Exit.new("escape", escape_entry, losing_party)), "escape policy")
	_check(state.get_party_snapshot() == before["party"] and state.get_field_snapshot() == before["fields"]["FIELD_001"], "escape ignores changed HP/SP and preserves complete field")
	_check(not state.get_field_snapshot()["panelStates"]["P_BATTLE_03"]["cleared"], "escape does not clear encounter")
	_check(state.prepare_debug_panel("FIELD_001", "P_BATTLE_04"), "defeat fixture entry")
	var defeat_entry: BattleEntryContext = Entry.new(4, state.get_generation(), "ENC_002", "FIELD_001", "P_BATTLE_04", state.get_party_snapshot())
	_check(state.apply_battle_result(defeat_entry, Exit.new("defeat", defeat_entry, losing_party)), "defeat policy")
	_check(not state.has_game() and state.get_party_snapshot() == full_party and state.get_snapshot()["fields"].is_empty() and state.get_current_field_id().is_empty(), "defeat fresh party without live field")
	_check(state.start_new_game() and state.get_field_snapshot() == initial_field and state.get_party_snapshot() == full_party, "new game after defeat")
	before = state.get_snapshot()
	_rejection(state.apply_battle_result(entry, result), before, state.get_snapshot(), "old result after new game")

	var fixture_data: Dictionary = definitions.duplicate(true)
	var second_field: Dictionary = fixture_data["fields"][0].duplicate(true)
	second_field["id"] = "FIELD_002"
	fixture_data["fields"].append(second_field)
	var fixture_registry: DataRegistry = Registry.new()
	_check(fixture_registry.load_from_dataset(fixture_data), "isolated second-field fixture validates")
	var multiple: SessionState = State.new(fixture_registry)
	_check(multiple.start_new_game() and multiple.enter_field("FIELD_002"), "lazy per-field initialization")
	_check(multiple.set_current_panel("FIELD_002", "P_BATTLE_04"), "second-field location")
	_check(multiple.set_panel_cleared("FIELD_002", "P_BATTLE_04", true), "second-field progress")
	var second_snapshot: Dictionary = multiple.get_field_snapshot()
	_check(multiple.enter_field("FIELD_001") and multiple.get_field_snapshot() == initial_field, "first-field progress remains independent")
	_check(multiple.enter_field("FIELD_002") and multiple.get_field_snapshot() == second_snapshot, "revisit reuses second-field state")
	var unavailable: SessionState = State.new(Registry.new())
	_check(not unavailable.start_new_game() and not unavailable.has_game(), "unvalidated definitions do not create session")
	_check(registry.get_dataset_snapshot() == definitions, "all registry definitions stay unchanged")
	for path: String in hashes:
		_check(FileAccess.get_sha256(path) == hashes[path], "source JSON unchanged: " + path)

func _on_transition(scene_key: String, success: bool) -> void:
	_notifications.append({"target": scene_key, "success": success, "busy": _router.is_busy(),
		"ready": current_scene != null and current_scene.is_node_ready()})

func _wait_scene(scene_name: String) -> bool:
	for frame: int in range(120):
		if not _router.is_busy() and current_scene != null and current_scene.name == scene_name and current_scene.is_node_ready():
			_check(true, "scene ready and route unlocked: " + scene_name)
			return true
		await process_frame
	_check(false, "bounded wait expired for " + scene_name)
	return false

func _key(code: Key, pressed: bool = true, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _pulse(code: Key) -> void:
	_key(code)
	_key(code, false)
	await process_frame

func _routing_checks() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_check(PartyFixture.isolate(_router), "isolated Party Setup save")
	_router.transition_finished.connect(_on_transition)
	var session_identity: int = _session.get_instance_id()
	var router_identity: int = _router.get_instance_id()
	_check(_session.definitions_ready() and not _session.has_game(), "autoload order/readiness without auto-new-game")
	_check(_router.to_title(), "initial Title route")
	if not await _wait_scene("TitleScene"):
		return
	for cycle: int in range(3):
		var transitions: int = _router.get_transition_count()
		_key(KEY_ENTER if cycle != 1 else KEY_KP_ENTER)
		_check(_router.is_busy(), "new-game route immediately locks")
		_check(not _router.open_assets(), "concurrent route rejected")
		_key(KEY_ENTER if cycle != 1 else KEY_KP_ENTER)
		_check(not _session.update_party([{"playerId": "PLAYER_01", "currentHp": 1}]), "pending route blocks persistent updates")
		_key(KEY_ENTER, false)
		_key(KEY_KP_ENTER, false)
		if not await _wait_scene("PartySetup"):
			return
		_check(_router.get_transition_count() == transitions + 1, "exactly one Party Setup replacement before confirmation")
		PartyFixture.confirm_default(KEY_KP_ENTER if cycle == 1 else KEY_ENTER)
		if not await _wait_scene("FieldScene"):
			return
		_check(_router.get_transition_count() == transitions + 2, "exactly one confirmed field replacement")
		_check(_session.get_field_snapshot()["currentPanelId"] == "P_START" and _session.get_party_snapshot()[0]["currentHp"] == 36, "Title explicit reset")
		for arrow: Key in [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]:
			await _pulse(arrow)
			var expected: String = "field_select_previous" if arrow in [KEY_UP, KEY_LEFT] else "field_select_next"
			_check(current_scene.get_node("SideUI/SelectionDiagnostic").text == "Last action:\n" + expected, "field action diagnostic " + str(arrow))
		_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12}]), "persistent HP fixture")
		_check(_session.set_selected_target("FIELD_001", "P_BATTLE_04"), "persistent selection")
		_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_02", "revealed") and _session.set_panel_cleared("FIELD_001", "P_BATTLE_02", true), "earlier progress fixture")
		_key(KEY_B)
		_check(_router.is_busy(), "debug battle locks")
		_key(KEY_B, true, true)
		_key(KEY_B, false)
		if not await _wait_scene("BattleScene"):
			return
		var entry: BattleEntryContext = _router.get_battle_entry()
		_check(entry != null and entry.return_panel_id == "P_BATTLE_01" and entry.encounter_id == "ENC_001", "debug chooses first uncleared source panel")
		_check("ENC_001" in current_scene.get_node("EntryDiagnostic").text and current_scene.state.get_actor("PLAYER_01").current_hp == 12, "published context consumed by Battle ready")
		var context_copy: BattleEntryContext = _router.get_battle_entry()
		context_copy.encounter_id = "MUTATED"
		var context_party: Array[Dictionary] = context_copy.get_party_snapshot()
		context_party[0]["currentHp"] = 999
		_check(_router.get_battle_entry().encounter_id == "ENC_001" and _router.get_battle_entry().get_party_snapshot()[0]["currentHp"] == 12, "router context reads are defensive")
		var before_escape: Dictionary = _session.get_session_snapshot()
		_key(KEY_ESCAPE)
		_key(KEY_ESCAPE, true, true)
		if not await _wait_scene("FieldScene"):
			return
		var normalized_field: Dictionary = before_escape["fields"]["FIELD_001"].duplicate(true)
		normalized_field["selectedTargetPanelId"] = "P_BATTLE_02"
		_check(_session.get_party_snapshot() == before_escape["party"] and _session.get_field_snapshot() == normalized_field, "Field/Battle/Field progress survives; entry normalizes disconnected target")
		_check(not _router.has_active_battle() and _router.get_pending_result() == null, "escape consumes context/result once")
		var field_transition_count: int = _router.get_transition_count()
		for repeat: int in range(4):
			_key(KEY_ESCAPE, true, true)
			await process_frame
		_check(current_scene.name == "FieldScene" and _router.get_transition_count() == field_transition_count, "held Escape does not cross a second scene")
		_key(KEY_ESCAPE, false)
		var before_title: Dictionary = _session.get_session_snapshot()
		await _pulse(KEY_ESCAPE)
		if not await _wait_scene("TitleScene"):
			return
		_check(_session.get_session_snapshot() == before_title, "Title navigation preserves existing session")
		await _pulse(KEY_F2)
		if not await _wait_scene("AssetPreview"):
			return
		_check(current_scene.resources.size() == 46 and current_scene.page_index == 0, "asset preview remains intact")
		await _pulse(KEY_RIGHT)
		_key(KEY_RIGHT, true, true)
		await process_frame
		_check(current_scene.page_index == 1, "preview paging ignores echo")
		_key(KEY_RIGHT, false)
		await _pulse(KEY_ESCAPE)
		if not await _wait_scene("TitleScene"):
			return
		_check(_session.get_session_snapshot() == before_title, "Preview and return do not reset progress")
		print("Synthetic session/navigation cycle ", cycle + 1, " passed")

	_check(_router.to_field(), "resume Field without new game")
	if not await _wait_scene("FieldScene"):
		return
	_check(_router.debug_open_battle(), "result fixture enters actual Battle")
	if not await _wait_scene("BattleScene"):
		return
	var entry: BattleEntryContext = _router.get_battle_entry()
	var before: Dictionary = _session.get_session_snapshot()
	var bad_result: BattleExitResult = Exit.new("victory", entry, [])
	_check(not _router.finish_battle(bad_result) and _session.get_session_snapshot() == before and _router.has_active_battle(), "malformed result keeps live context and progress")
	var victory_party: Array[Dictionary] = entry.get_party_snapshot()
	victory_party[0]["currentHp"] = 9
	var victory: BattleExitResult = Exit.new("victory", entry, victory_party)
	# Isolated subclass fixture exercises immediate engine failure without replacing either Autoload.
	var failure_fixture: Node = FailingRouter.new()
	root.add_child(failure_fixture)
	failure_fixture._active_entry = entry.copy()
	_check(failure_fixture.finish_battle(victory), "failure fixture queues valid result")
	for frame: int in range(120):
		if not failure_fixture.is_busy():
			break
		await process_frame
	_check(not failure_fixture.is_busy() and failure_fixture.get_transition_count() == 0, "immediate failure releases lock without success")
	_check("Immediate" in failure_fixture.get_last_error() and failure_fixture.get_pending_result() != null, "failed route preserves retryable pending result")
	_check(_session.get_session_snapshot() == before and _router.get_battle_entry().to_dictionary() == entry.to_dictionary(), "failed scene replacement cannot commit state or discard live context")
	var retryable: BattleExitResult = failure_fixture.get_pending_result()
	failure_fixture.queue_free()
	await process_frame
	_check(_router.finish_battle(retryable), "retained result can be retried on actual router")
	_check(not _router.finish_battle(retryable), "concurrent duplicate result rejected")
	if not await _wait_scene("FieldScene"):
		return
	_check(_session.get_party_snapshot() == victory_party and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"], "actual routed victory applies once")
	before = _session.get_session_snapshot()
	_check(not _router.finish_battle(victory) and _session.get_session_snapshot() == before, "consumed routed result rejected")
	_check(_router.debug_open_battle(), "next uncleared encounter")
	if not await _wait_scene("BattleScene"):
		return
	var defeat_entry: BattleEntryContext = _router.get_battle_entry()
	_check(defeat_entry.return_panel_id == "P_BATTLE_03", "debug skips previously cleared panels")
	_check(_router.finish_battle(Exit.new("defeat", defeat_entry)), "routed defeat")
	if not await _wait_scene("TitleScene"):
		return
	_check(not _session.has_game() and _session.get_field_snapshot().is_empty() and _session.get_party_snapshot()[0]["currentHp"] == 36 and not _router.has_active_battle(), "defeat returns fresh inactive session")
	await _pulse(KEY_ENTER)
	if not await _wait_scene("PartySetup"):
		return
	PartyFixture.confirm_default()
	if not await _wait_scene("FieldScene"):
		return
	before = _session.get_session_snapshot()
	_check(not _router.finish_battle(victory) and _session.get_session_snapshot() == before, "new game rejects old battle result")
	_check(not _router.enter_battle("ENC_001", "FIELD_001", "P_MISSING") and not _router.is_busy(), "invalid entry rejects without lock")
	_check(not _router._request("missing_scene") and not _router.is_busy() and _session.get_session_snapshot() == before, "invalid target recovers without mutation")
	_check(_router.open_assets(), "valid route after target failure")
	if not await _wait_scene("AssetPreview"):
		return
	_check(_router.to_title(), "return from preview after failure recovery")
	if not await _wait_scene("TitleScene"):
		return

	_check(_session.reset_progress(), "standalone fixture resets owned data")
	_check(change_scene_to_file("res://scenes/field/field_scene.tscn") == OK, "direct standalone Field start")
	if not await _wait_scene("FieldScene"):
		return
	_check("No live field" in current_scene.get_node("SideUI/FieldInfo").text and not _session.has_game(), "standalone Field does not fabricate state")
	await _pulse(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(change_scene_to_file("res://scenes/battle/battle_scene.tscn") == OK, "direct standalone Battle start")
	if not await _wait_scene("BattleScene"):
		return
	_check("No valid battle entry" in current_scene.get_node("EntryDiagnostic").text and not _router.has_active_battle(), "standalone Battle diagnoses missing context")
	await _pulse(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(_session.start_new_game(), "existing session for standalone Battle")
	before = _session.get_session_snapshot()
	_check(change_scene_to_file("res://scenes/battle/battle_scene.tscn") == OK, "standalone Battle with existing progress")
	if not await _wait_scene("BattleScene"):
		return
	_check(_session.get_session_snapshot() == before, "Battle ready does not reset existing session")
	await _pulse(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(_session.get_session_snapshot() == before, "standalone safe return preserves progress")
	_check(_session.get_instance_id() == session_identity and _router.get_instance_id() == router_identity, "Autoload Nodes survive all resets/replacements")
	for notice: Dictionary in _notifications:
		_check(notice["success"] and not notice["busy"] and notice["ready"], "successful notification is emitted after readiness and unlock")

func _run() -> void:
	_pure_checks()
	if not root.has_node("GameSession") or not root.has_node("SceneRouter"):
		_check(false, "registered Autoloads must exist in actual scene-tree harness")
	else:
		await _routing_checks()
	print("Session/routing smoke: %d passed, %d failed; %d expected rejected state fixtures" % [_passed, _failed, _rejected])
	quit(0 if _failed == 0 else 1)

