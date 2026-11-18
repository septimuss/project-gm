extends Node

signal transition_finished(scene_key: String, success: bool)

const Entry = preload("res://core/battle/battle_entry_context.gd")
const Exit = preload("res://core/battle/battle_exit_result.gd")
const PartySave = preload("res://core/session/party_save.gd")
const SCENE_PATHS: Dictionary[String, String] = {
	"title": "res://scenes/title/title_scene.tscn",
	"field": "res://scenes/field/field_scene.tscn",
	"party_setup": "res://scenes/party_setup/party_setup.tscn",
	"battle": "res://scenes/battle/battle_scene.tscn",
	"assets": "res://scenes/dev/asset_preview.tscn",
}

var _session: Node
var _party_save: PartySave = PartySave.new()
var _locked: bool = false
var _awaiting_ready: bool = false
var _target: String = ""
var _operation: String = ""
var _active_entry: BattleEntryContext
var _pending_result: BattleExitResult
var _next_token: int = 1
var _completed_transitions: int = 0
var _last_error: String = ""

func _ready() -> void:
	_session = get_tree().root.get_node("GameSession")
	get_tree().scene_changed.connect(_on_scene_changed)

func is_busy() -> bool:
	return _locked

func has_active_battle() -> bool:
	return _active_entry != null

func get_last_error() -> String:
	return _last_error

func get_transition_count() -> int:
	return _completed_transitions

func get_battle_entry() -> BattleEntryContext:
	return _active_entry.copy() if _active_entry != null else null

func get_pending_result() -> BattleExitResult:
	return _pending_result.copy() if _pending_result != null else null

func invalidate_battle_context() -> void:
	_active_entry = null
	_pending_result = null
	# Never reset the monotonically increasing token or unlock an in-flight scene.

func _fail(message: String) -> bool:
	_last_error = message
	return false

func to_title() -> bool:
	if has_active_battle():
		return _fail("Finish the active battle result before routing to Title")
	return _request("title")

func to_field() -> bool:
	if has_active_battle() or not _session.has_game() or _session.get_field_snapshot().is_empty():
		return _fail("Field route requires a live field and no active battle")
	return _request("field")

func open_assets() -> bool:
	if has_active_battle():
		return _fail("Asset preview is unavailable during an active battle")
	return _request("assets")

func open_party_setup() -> bool:
	if has_active_battle():
		return _fail("Finish the active battle before setting up a party.")
	return _request("party_setup")

func load_party_draft() -> Dictionary:
	return _party_save.load_draft(_session.get_registry())

func start_party_game(formation: Array) -> bool:
	var current: Node = get_tree().current_scene
	if current == null or current.scene_file_path != SCENE_PATHS["party_setup"] or has_active_battle():
		return _fail("Confirm a party from Party Setup.")
	return _request("field", "new_game", null, null, formation.duplicate())

func start_new_game() -> bool:
	if not _session.definitions_ready():
		return _fail(_session.get_last_error())
	return _request("field", "new_game")

func enter_battle(encounter_id: String, field_id: String, panel_id: String) -> bool:
	if _locked or has_active_battle():
		return _fail("Battle entry rejected while routing or another battle is active")
	var entry: BattleEntryContext = Entry.new(_next_token, _session.get_generation(), encounter_id, field_id, panel_id, _session.get_party_snapshot(), _session.get_party_slots())
	if not _session.validate_entry(entry):
		return _fail(_session.get_last_error())
	if not _request("battle", "battle", entry):
		return false
	_next_token += 1
	return true

func debug_open_battle() -> bool:
	if not OS.is_debug_build() or _locked or has_active_battle() or not _session.has_game():
		return _fail("Debug B requires a live Field and an unlocked debug build")
	var field_id: String = _session.get_current_field_id()
	var definition: Dictionary = _session.get_field_definition(field_id)
	var runtime: Dictionary = _session.get_field_snapshot(field_id)
	for panel: Dictionary in definition.get("panels", []):
		if panel["type"] in ["battle", "boss"] and not runtime["panelStates"][panel["id"]]["cleared"] and not _session.get_registry().get_encounter(str(panel.get("encounterId", ""))).is_empty():
			var entry: BattleEntryContext = Entry.new(_next_token, _session.get_generation(), panel["encounterId"], field_id, panel["id"], _session.get_party_snapshot(), _session.get_party_slots())
			if not _session.validate_entry(entry, true):
				return _fail(_session.get_last_error())
			if not _request("battle", "debug_battle", entry):
				return false
			_next_token += 1
			return true
	return _fail("No uncleared battle/boss panel with a valid encounter is available")

func finish_battle(result: BattleExitResult) -> bool:
	if _locked:
		return _fail("Battle result rejected while routing")
	if _active_entry == null or result == null or not result.matches(_active_entry):
		return _fail("Missing, stale, duplicate or mismatched active battle result")
	var candidate: SessionState = _session._prepare_route_state("result", _active_entry, result)
	if candidate == null:
		return _fail(_session.get_last_error())
	var destination: String = "title" if result.outcome == "defeat" else "field"
	return _request(destination, "result", _active_entry, result)

func escape_battle() -> bool:
	if _active_entry == null:
		return _fail("No battle entry to escape")
	return finish_battle(Exit.new("escape", _active_entry))

func retry_pending_result() -> bool:
	if _pending_result == null:
		return _fail("No pending result to retry")
	return finish_battle(_pending_result.copy())

func _request(scene_key: String, operation: String = "", entry: BattleEntryContext = null, result: BattleExitResult = null, formation: Variant = null) -> bool:
	if _locked:
		return _fail("A scene transition is already pending")
	var path: String = SCENE_PATHS.get(scene_key, "")
	if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
		return _fail("Unknown or missing scene resource: " + scene_key)
	var packed: PackedScene = ResourceLoader.load(path, "PackedScene") as PackedScene
	if packed == null or not packed.can_instantiate():
		return _fail("Scene cannot be instantiated: " + path)
	_last_error = ""
	_locked = true
	_target = scene_key
	_operation = operation
	_session._set_route_lock(true)
	_pending_result = result.copy() if result != null else _pending_result
	_execute_route.call_deferred(packed, entry.copy() if entry != null else null, result.copy() if result != null else null, formation)
	return true

func _execute_route(packed: PackedScene, entry: BattleEntryContext, result: BattleExitResult, formation: Variant) -> void:
	var candidate: SessionState
	if not _operation.is_empty():
		candidate = _session._prepare_route_state(_operation, entry, result, formation)
		if candidate == null:
			_finish_failed(_session.get_last_error())
			return
	var save: Dictionary = {}
	if formation != null:
		save = _party_save.replace(formation)
		if not save["ok"]:
			_finish_failed(save["error"])
			return
	var prior_entry: BattleEntryContext = _active_entry
	if _operation in ["battle", "debug_battle"]:
		_active_entry = entry.copy()
	elif _operation == "new_game":
		_active_entry = null
	# Entry is published before _ready; progress is accepted only after the engine accepts replacement.
	var error: Error = _replace_scene(packed)
	if error != OK:
		_active_entry = prior_entry
		var message: String = "Immediate scene replacement failure: error %s" % error
		if not save.is_empty():
			var restore_error: String = _party_save.rollback(save["previous"])
			if not restore_error.is_empty():
				message += " " + restore_error
		_finish_failed(message)
		return
	if not save.is_empty():
		_party_save.discard_backup(save["previous"])
	if candidate != null:
		_session._accept_route_state(candidate)
	if _operation == "new_game":
		_pending_result = null
	_awaiting_ready = true

func _replace_scene(packed: PackedScene) -> Error:
	return get_tree().change_scene_to_packed(packed)

func _finish_failed(message: String) -> void:
	_last_error = message
	var target: String = _target
	_locked = false
	_awaiting_ready = false
	_target = ""
	_operation = ""
	_session._set_route_lock(false)
	# Active entry and pending result survive so the same result may be retried.
	transition_finished.emit(target, false)

func _on_scene_changed() -> void:
	if not _awaiting_ready:
		return
	var scene: Node = get_tree().current_scene
	if scene == null or not scene.is_node_ready():
		_finish_failed("Destination scene was not ready")
		return
	var target: String = _target
	if _operation in ["new_game", "result"]:
		invalidate_battle_context()
	_locked = false
	_awaiting_ready = false
	_target = ""
	_operation = ""
	_session._set_route_lock(false)
	_completed_transitions += 1
	transition_finished.emit(target, true)
