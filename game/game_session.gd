extends Node

const Registry = preload("res://data/data_registry.gd")
const State = preload("res://core/session/session_state.gd")

var _registry: DataRegistry
var _state: SessionState
var _initialization_attempted: bool = false
var _route_locked: bool = false
var _last_error: String = ""

func _ready() -> void:
	initialize()

func initialize() -> bool:
	if _initialization_attempted:
		return definitions_ready()
	return retry_initialization()

func retry_initialization() -> bool:
	if _route_locked:
		return _fail("Cannot reinitialize during a route")
	_initialization_attempted = true
	_registry = Registry.new()
	_state = null
	_invalidate_battle()
	if not _registry.load_and_validate():
		return _fail("Definition initialization failed: " + "; ".join(_registry.get_errors()))
	_state = State.new(_registry)
	_last_error = ""
	return true

func definitions_ready() -> bool:
	return _registry != null and _registry.is_ready() and _state != null

func has_game() -> bool:
	return definitions_ready() and _state.has_game()

# Owner-only initialization/reload; consumers use this registry for copied definition lookups.
func get_registry() -> DataRegistry:
	return _registry

func get_last_error() -> String:
	return _last_error

func _fail(message: String) -> bool:
	_last_error = message
	return false

func _router() -> Node:
	return get_tree().root.get_node_or_null("SceneRouter") if is_inside_tree() else null

func _invalidate_battle() -> void:
	var router: Node = _router()
	if router != null:
		router.invalidate_battle_context()

func _can_write() -> bool:
	if not definitions_ready():
		return _fail("Validated session definitions are unavailable")
	var router: Node = _router()
	if _route_locked or (router != null and router.has_active_battle()):
		return _fail("Persistent updates are locked during routing/battle; use a battle result")
	return true

func start_new_game(field_id: String = "FIELD_001") -> bool:
	if _route_locked or not definitions_ready():
		return _fail("New game unavailable during routing or failed initialization")
	if not _state.start_new_game(field_id):
		return _fail(_state.get_last_error())
	_invalidate_battle()
	_last_error = ""
	return true

func reset_progress() -> bool:
	if _route_locked or not definitions_ready():
		return _fail("Reset unavailable during routing or failed initialization")
	if not _state.reset_progress():
		return _fail(_state.get_last_error())
	_invalidate_battle()
	_last_error = ""
	return true

func get_session_snapshot() -> Dictionary:
	return _state.get_snapshot() if definitions_ready() else {}

func get_generation() -> int:
	return _state.get_generation() if definitions_ready() else -1

func get_party_snapshot() -> Array[Dictionary]:
	return _state.get_party_snapshot() if definitions_ready() else []

func get_party_slots() -> Dictionary:
	return _state.get_party_slots() if definitions_ready() else {}

func get_current_field_id() -> String:
	return _state.get_current_field_id() if definitions_ready() else ""

func get_field_snapshot(field_id: String = "") -> Dictionary:
	return _state.get_field_snapshot(field_id) if definitions_ready() else {}

func get_field_definition(field_id: String) -> Dictionary:
	return _registry.get_field(field_id) if definitions_ready() else {}

func enter_field(field_id: String) -> bool:
	if not _can_write():
		return false
	return _state.enter_field(field_id) or _fail(_state.get_last_error())

func set_current_panel(field_id: String, panel_id: String) -> bool:
	if not _can_write():
		return false
	return _state.set_current_panel(field_id, panel_id) or _fail(_state.get_last_error())

func set_selected_target(field_id: String, panel_id: String = "") -> bool:
	if not _can_write():
		return false
	return _state.set_selected_target(field_id, panel_id) or _fail(_state.get_last_error())

func set_panel_reveal(field_id: String, panel_id: String, reveal_state: String) -> bool:
	if not _can_write():
		return false
	return _state.set_panel_reveal(field_id, panel_id, reveal_state) or _fail(_state.get_last_error())

func set_panel_cleared(field_id: String, panel_id: String, cleared: Variant) -> bool:
	if not _can_write():
		return false
	return _state.set_panel_cleared(field_id, panel_id, cleared) or _fail(_state.get_last_error())

func update_party(updates: Variant) -> bool:
	if not _can_write():
		return false
	return _state.update_party(updates) or _fail(_state.get_last_error())

func validate_entry(entry: BattleEntryContext, debug_prepare: bool = false) -> bool:
	if entry == null:
		return _fail("Battle entry context is missing")
	if not definitions_ready():
		return _fail("Definitions unavailable for battle entry")
	var candidate: SessionState = _state.copy()
	if debug_prepare and not candidate.prepare_debug_panel(entry.return_field_id, entry.return_panel_id):
		return _fail(candidate.get_last_error())
	return candidate.validate_battle_entry(entry) or _fail(candidate.get_last_error())

# A short-lived candidate prevents changes if the engine rejects scene replacement.
# It is not another persistent session owner or a general transaction system.
func _prepare_route_state(operation: String, entry: BattleEntryContext, result: BattleExitResult, formation: Variant = null) -> SessionState:
	if not definitions_ready():
		_fail("Definitions unavailable for gameplay route")
		return null
	var candidate: SessionState = _state.copy()
	var valid: bool = false
	match operation:
		"new_game":
			valid = candidate.start_new_game("FIELD_001", formation)
		"battle":
			valid = candidate.validate_battle_entry(entry)
		"debug_battle":
			valid = candidate.prepare_debug_panel(entry.return_field_id, entry.return_panel_id) and candidate.validate_battle_entry(entry)
		"result":
			valid = candidate.apply_battle_result(entry, result)
	if not valid:
		_fail(candidate.get_last_error())
		return null
	return candidate

func _set_route_lock(locked: bool) -> void:
	_route_locked = locked

func _accept_route_state(candidate: SessionState) -> void:
	_state = candidate
	_last_error = ""
