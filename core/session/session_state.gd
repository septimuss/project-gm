class_name SessionState
extends RefCounted

const Entry = preload("res://core/battle/battle_entry_context.gd")
const Exit = preload("res://core/battle/battle_exit_result.gd")
const Slots = preload("res://core/session/party_slots.gd")

var _registry: DataRegistry
var _party: Array[Dictionary] = []
var _party_slots: Dictionary = {}
var _fields: Dictionary[String, Dictionary] = {}
var _active_field_id: String = ""
var _has_game: bool = false
var _generation: int = 0
var _last_consumed_token: int = 0
var _last_error: String = ""

func _init(registry: DataRegistry = null) -> void:
	_registry = registry

func definitions_ready() -> bool:
	return _registry != null and _registry.is_ready()

func has_game() -> bool:
	return definitions_ready() and _has_game

func get_last_error() -> String:
	return _last_error

func get_generation() -> int:
	return _generation

func _fail(message: String) -> bool:
	_last_error = message
	return false

func _require_game() -> bool:
	if not has_game():
		return _fail("Session has no live game or validated definitions")
	return true

func start_new_game(field_id: String = "FIELD_001", formation: Variant = null) -> bool:
	if not definitions_ready():
		return _fail("New game requires validated definitions")
	var definition: Dictionary = _registry.get_field(field_id)
	if definition.is_empty():
		return _fail("Unknown starting field: " + field_id)
	if not _initialize_party(formation):
		return false
	_fields.clear()
	_fields[field_id] = _fresh_field(definition)
	_active_field_id = field_id
	_has_game = true
	_generation += 1
	_last_consumed_token = 0
	_last_error = ""
	return true

# Defeat/reset restores party but deliberately creates no live field.
func reset_progress() -> bool:
	if not definitions_ready():
		return _fail("Reset requires validated definitions")
	if not _initialize_party(null):
		return false
	_fields.clear()
	_active_field_id = ""
	_has_game = false
	_generation += 1
	_last_consumed_token = 0
	_last_error = ""
	return true

func _initialize_party(formation: Variant) -> bool:
	var slots: Variant = Slots.default_slots(_registry) if formation == null else formation
	var error: String = Slots.validation_error(slots, _registry)
	if not error.is_empty():
		return _fail(error)
	var party: Array[Dictionary] = []
	for slot: int in Slots.ORDER:
		var id: Variant = slots[slot - 1]
		if id != null:
			party.append({"playerId": id, "currentHp": int(_registry.get_player(id)["stats"]["maxHp"])})
	_party = party
	_party_slots = Slots.player_slots(slots)
	return true

func _fresh_field(definition: Dictionary) -> Dictionary:
	var panels: Dictionary = {}
	for panel: Dictionary in definition["panels"]:
		panels[panel["id"]] = {"revealState": panel["initialRevealState"], "cleared": false}
	return {"fieldId": definition["id"], "currentPanelId": definition["startPanelId"], "panelStates": panels}

func enter_field(field_id: String) -> bool:
	if not _require_game():
		return false
	var definition: Dictionary = _registry.get_field(field_id)
	if definition.is_empty():
		return _fail("Unknown field: " + field_id)
	if not _fields.has(field_id):
		_fields[field_id] = _fresh_field(definition)
	_active_field_id = field_id
	return true

func get_current_field_id() -> String:
	return _active_field_id

func get_party_snapshot() -> Array[Dictionary]:
	return _party.duplicate(true)

func get_party_slots() -> Dictionary:
	return _party_slots.duplicate()

func get_field_snapshot(field_id: String = "") -> Dictionary:
	var id: String = _active_field_id if field_id.is_empty() else field_id
	return _fields[id].duplicate(true) if _fields.has(id) else {}

func get_snapshot() -> Dictionary:
	return {"hasGame": _has_game, "generation": _generation, "lastConsumedToken": _last_consumed_token,
		"activeFieldId": _active_field_id, "party": get_party_snapshot(), "partySlots": get_party_slots(), "fields": _fields.duplicate(true)}

func copy() -> SessionState:
	var result: SessionState = SessionState.new(_registry)
	result._party = _party.duplicate(true)
	result._party_slots = _party_slots.duplicate()
	result._fields = _fields.duplicate(true)
	result._active_field_id = _active_field_id
	result._has_game = _has_game
	result._generation = _generation
	result._last_consumed_token = _last_consumed_token
	return result

func _panel_definition(field_id: String, panel_id: String) -> Dictionary:
	var definition: Dictionary = _registry.get_field(field_id)
	if not definition.is_empty():
		for panel: Dictionary in definition["panels"]:
			if panel["id"] == panel_id:
				return panel
	return {}

func _validate_panel(field_id: String, panel_id: String) -> bool:
	if not _require_game():
		return false
	if not _fields.has(field_id):
		return _fail("Field runtime is not initialized: " + field_id)
	if _panel_definition(field_id, panel_id).is_empty():
		return _fail("Unknown panel %s in field %s" % [panel_id, field_id])
	return true

func set_current_panel(field_id: String, panel_id: String) -> bool:
	if not _validate_panel(field_id, panel_id):
		return false
	_fields[field_id]["currentPanelId"] = panel_id
	return true

func set_selected_target(field_id: String, panel_id: String = "") -> bool:
	if not _require_game():
		return false
	if not _fields.has(field_id):
		return _fail("Field runtime is not initialized: " + field_id)
	if not panel_id.is_empty() and not _validate_panel(field_id, panel_id):
		return false
	if panel_id.is_empty():
		_fields[field_id].erase("selectedTargetPanelId")
	else:
		_fields[field_id]["selectedTargetPanelId"] = panel_id
	return true

func set_panel_reveal(field_id: String, panel_id: String, reveal_state: String) -> bool:
	if not _validate_panel(field_id, panel_id):
		return false
	if reveal_state not in ["hidden", "revealed"]:
		return _fail("Invalid reveal state: " + reveal_state)
	_fields[field_id]["panelStates"][panel_id]["revealState"] = reveal_state
	return true

func set_panel_cleared(field_id: String, panel_id: String, cleared: Variant) -> bool:
	if not _validate_panel(field_id, panel_id):
		return false
	if typeof(cleared) != TYPE_BOOL:
		return _fail("Cleared state must be boolean")
	_fields[field_id]["panelStates"][panel_id]["cleared"] = cleared
	return true

func _integral(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floor(float(value))

func _validated_party(updates: Variant, complete: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if typeof(updates) != TYPE_ARRAY or updates.is_empty():
		_fail("Party updates must be a nonempty array")
		return result
	if complete and updates.size() != _party.size():
		_fail("Victory requires a complete ordered party snapshot")
		return result
	var ids: Array[String] = []
	for member: Dictionary in _party:
		ids.append(member["playerId"])
	var seen: Dictionary = {}
	for index: int in range(updates.size()):
		var entry: Variant = updates[index]
		if typeof(entry) != TYPE_DICTIONARY or typeof(entry.get("playerId")) != TYPE_STRING:
			_fail("Party update %d requires playerId and integer currentHp" % index)
			return []
		var player_id: String = entry["playerId"]
		if player_id not in ids or seen.has(player_id):
			_fail("Unknown/nonparty or duplicate playerId: " + player_id)
			return []
		if complete and ids[index] != player_id:
			_fail("Victory party order mismatch at index %d: %s" % [index, player_id])
			return []
		if not _integral(entry.get("currentHp")):
			_fail("Party update %s requires finite integral currentHp" % player_id)
			return []
		var definition: Dictionary = _registry.get_player(player_id)
		if definition.is_empty():
			_fail("Unknown player definition: " + player_id)
			return []
		seen[player_id] = true
		result.append({"playerId": player_id,
			"currentHp": int(clampf(float(entry["currentHp"]), 0.0, float(definition["stats"]["maxHp"])))})
	return result

func update_party(updates: Variant) -> bool:
	if not _require_game():
		return false
	var validated: Array[Dictionary] = _validated_party(updates, false)
	if validated.is_empty():
		return false
	for update: Dictionary in validated:
		for index: int in range(_party.size()):
			if _party[index]["playerId"] == update["playerId"]:
				_party[index] = update
	return true

# This preparation is only for the placeholder B hook; it is not field movement/reveal logic.
func prepare_debug_panel(field_id: String, panel_id: String) -> bool:
	if not _validate_panel(field_id, panel_id) or field_id != _active_field_id:
		return _fail("Debug entry requires a panel in the active field")
	var panel: Dictionary = _panel_definition(field_id, panel_id)
	if panel["type"] not in ["battle", "boss"] or str(panel.get("encounterId", "")).is_empty():
		return _fail("Debug panel has no battle/boss encounter: " + panel_id)
	if _fields[field_id]["panelStates"][panel_id]["cleared"]:
		return _fail("Debug encounter panel is already cleared: " + panel_id)
	_fields[field_id]["currentPanelId"] = panel_id
	_fields[field_id]["panelStates"][panel_id]["revealState"] = "revealed"
	return true

func validate_battle_entry(entry: BattleEntryContext, require_current_panel: bool = true) -> bool:
	if entry == null or not _require_game():
		return _fail("Battle entry requires a context and live session")
	if entry.entry_token <= _last_consumed_token or entry.session_generation != _generation:
		return _fail("Stale or consumed battle entry token/generation")
	if not _validate_panel(entry.return_field_id, entry.return_panel_id):
		return false
	if entry.return_field_id != _active_field_id:
		return _fail("Battle return field is not active")
	if require_current_panel and _fields[entry.return_field_id]["currentPanelId"] != entry.return_panel_id:
		return _fail("Battle return panel is not current")
	var panel: Dictionary = _panel_definition(entry.return_field_id, entry.return_panel_id)
	if panel["type"] not in ["battle", "boss"] or panel.get("encounterId", "") != entry.encounter_id or _registry.get_encounter(entry.encounter_id).is_empty():
		return _fail("Encounter does not match configured battle/boss return panel")
	if entry.get_party_snapshot() != _party:
		return _fail("Battle entry party snapshot does not match session")
	if entry.get_party_slots() != _party_slots:
		return _fail("Battle entry formation does not match session")
	return true

func apply_battle_result(entry: BattleEntryContext, result: BattleExitResult) -> bool:
	if result == null or not result.matches(entry):
		return _fail("Battle result does not match entry token/generation/return context")
	if not validate_battle_entry(entry):
		return false
	if result.outcome not in ["victory", "defeat", "escape"]:
		return _fail("Unsupported battle outcome: " + result.outcome)
	if result.outcome == "defeat":
		return reset_progress()
	var updates: Array[Dictionary] = []
	if result.outcome == "victory":
		updates = _validated_party(result.get_party_snapshot(), true)
		if updates.is_empty():
			return false
	# All validation is complete before any progress changes.
	if result.outcome == "victory":
		_party = updates
		_active_field_id = entry.return_field_id
		_fields[entry.return_field_id]["currentPanelId"] = entry.return_panel_id
		_fields[entry.return_field_id]["panelStates"][entry.return_panel_id]["revealState"] = "revealed"
		_fields[entry.return_field_id]["panelStates"][entry.return_panel_id]["cleared"] = true
	# Escape retains the current party, formation, and field progress.
	_last_consumed_token = entry.entry_token
	return true
