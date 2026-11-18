extends Control

const Navigation = preload("res://core/field/field_navigation.gd")
var _entry_normalization_pending: bool = true
var is_revealing: bool = false
var last_reveal_diagnostic: String = ""
var _operation_token: int = 0
var _arrival: Dictionary = {}

@onready var router: Node = get_node("/root/SceneRouter")
@onready var session: Node = get_node("/root/GameSession")
@onready var renderer: Node2D = $FieldRegion/World
@onready var reveal_player: AnimatedSprite2D = $FieldRegion/World/RevealOverlay/Player
@onready var field_info: Label = $SideUI/FieldInfo
@onready var party_info: Label = $SideUI/PartyInfo
@onready var status: Label = $SideUI/Status
@onready var selection_diagnostic: Label = $SideUI/SelectionDiagnostic

func _ready() -> void:
	$SideUI/NavigationHints.text = "Arrows: select\nEnter: move\n" + ("B: debug encounter\n" if OS.is_debug_build() else "") + "Escape: Title"
	router.transition_finished.connect(_on_transition_finished)
	reveal_player.completed.connect(_on_reveal_completed)
	refresh_from_session()
	if not router.is_busy():
		_normalize_on_entry()

func _exit_tree() -> void:
	cancel_reveal(false)
	if reveal_player.completed.is_connected(_on_reveal_completed):
		reveal_player.completed.disconnect(_on_reveal_completed)
	if router.transition_finished.is_connected(_on_transition_finished):
		router.transition_finished.disconnect(_on_transition_finished)

func _on_transition_finished(scene_key: String, success: bool) -> void:
	if scene_key == "battle" and not success and get_tree().current_scene == self:
		status.text = router.get_last_error()
	if scene_key == "field" and success and get_tree().current_scene == self and not router.is_busy():
		_normalize_on_entry()

func _normalize_on_entry() -> void:
	if not _entry_normalization_pending:
		return
	_entry_normalization_pending = false
	if session.definitions_ready() and session.has_game():
		normalize_selection()

func _navigation_allowed() -> bool:
	return _live_field_unlocked() and not is_revealing

func _live_field_unlocked() -> bool:
	return is_inside_tree() and get_tree().current_scene == self and session.definitions_ready() and session.has_game() and not router.is_busy() and not router.has_active_battle()

func normalize_selection() -> bool:
	if not _navigation_allowed():
		return false
	var field_id: String = session.get_current_field_id()
	var definition: Dictionary = session.get_field_definition(field_id)
	var snapshot: Dictionary = session.get_field_snapshot(field_id)
	if definition.is_empty() or snapshot.is_empty():
		status.text = "Selection unavailable: missing field."
		return false
	var target: String = Navigation.normalize_selected_target(definition, snapshot)
	if str(snapshot.get("selectedTargetPanelId", "")) != target:
		if not session.set_selected_target(field_id, target):
			status.text = session.get_last_error()
			return false
	return refresh_from_session()

func cycle_selection(step: int) -> bool:
	if not _navigation_allowed():
		return false
	var field_id: String = session.get_current_field_id()
	var definition: Dictionary = session.get_field_definition(field_id)
	var snapshot: Dictionary = session.get_field_snapshot(field_id)
	if definition.is_empty() or snapshot.is_empty():
		status.text = "Selection unavailable: missing field."
		return false
	var target: String = Navigation.cycle_target(definition, snapshot, step)
	if not session.set_selected_target(field_id, target):
		status.text = session.get_last_error()
		return false
	return refresh_from_session()

func move_to_selected_target() -> bool:
	if not _navigation_allowed():
		return false
	var field_id: String = session.get_current_field_id()
	var snapshot: Dictionary = session.get_field_snapshot(field_id)
	var decision: Dictionary = Navigation.movement_decision(session.get_field_definition(field_id), snapshot)
	if not decision["ok"]:
		status.text = decision["error"]
		return false
	# Both endpoints and the outgoing target are validated before either synchronous setter.
	if not session.set_current_panel(field_id, decision["destinationId"]):
		status.text = session.get_last_error()
		return false
	var destination_state: Dictionary = snapshot["panelStates"][decision["destinationId"]]
	var next_target: String = "" if destination_state["revealState"] == "hidden" else str(decision["nextTargetId"])
	if not session.set_selected_target(field_id, next_target):
		var error: String = session.get_last_error()
		# A defensive recovery for an unexpected setter rejection; no await can change the lock here.
		var restored: bool = session.set_current_panel(field_id, str(snapshot["currentPanelId"]))
		refresh_from_session()
		status.text = error if restored else "Move rollback failed: " + session.get_last_error()
		return false
	return _begin_panel_arrival()


# Only committed ordinary movement calls this pipeline; entry/refresh never does.
func _begin_panel_arrival() -> bool:
	_operation_token += 1
	var field_id: String = session.get_current_field_id()
	var runtime: Dictionary = session.get_field_snapshot(field_id)
	var panel_id: String = str(runtime["currentPanelId"])
	var panel: Dictionary = _panel_definition(field_id, panel_id)
	_arrival = {"token": _operation_token, "generation": session.get_generation(),
		"fieldId": field_id, "panelId": panel_id, "completed": false, "entryEvaluated": false}
	last_reveal_diagnostic = ""
	if runtime["panelStates"][panel_id]["revealState"] != "hidden":
		return _complete_panel_arrival(_operation_token)
	is_revealing = true
	if not session.set_selected_target(field_id):
		cancel_reveal()
		status.text = session.get_last_error()
		return false
	if not refresh_from_session():
		cancel_reveal(false)
		return false
	if panel.get("type", "") != "battle":
		return _complete_panel_arrival(_operation_token)
	if not renderer.begin_reveal(panel_id):
		var error: String = renderer.last_error
		cancel_reveal()
		status.text = error
		return false
	if not reveal_player.start(_operation_token, renderer.get_panel_position(panel_id), session.get_registry()):
		last_reveal_diagnostic = "Field %s / panel %s: %s Instant reveal fallback." % [field_id, panel_id, reveal_player.last_error]
		print("Reveal fallback: ", last_reveal_diagnostic)
		return _complete_panel_arrival(_operation_token)
	return true

# Copied panel lookup is separate from connectivity and rendering.
func _panel_definition(field_id: String, panel_id: String) -> Dictionary:
	for panel: Dictionary in session.get_field_definition(field_id).get("panels", []):
		if panel["id"] == panel_id:
			return panel
	return {}

func _arrival_is_current(operation_token: int) -> bool:
	if _arrival.is_empty() or _arrival["token"] != operation_token or operation_token != _operation_token or not _live_field_unlocked():
		return false
	if session.get_generation() != _arrival["generation"] or session.get_current_field_id() != _arrival["fieldId"]:
		return false
	var runtime: Dictionary = session.get_field_snapshot(str(_arrival["fieldId"]))
	return runtime.get("currentPanelId", "") == _arrival["panelId"]

func _on_reveal_completed(operation_token: int) -> void:
	if reveal_player.is_active():
		return
	if _arrival.is_empty() or operation_token != _arrival["token"] or _arrival["completed"]:
		return
	if not _arrival_is_current(operation_token):
		cancel_reveal()
		return
	_complete_panel_arrival(operation_token)

func _complete_panel_arrival(operation_token: int) -> bool:
	if not _arrival_is_current(operation_token) or _arrival["completed"]:
		return false
	# Consume completion before any setter or route; stale/duplicate callbacks cannot replay it.
	_arrival["completed"] = true
	var field_id: String = str(_arrival["fieldId"])
	var panel_id: String = str(_arrival["panelId"])
	var runtime: Dictionary = session.get_field_snapshot(field_id)
	if runtime["panelStates"][panel_id]["revealState"] == "hidden":
		if not session.set_panel_reveal(field_id, panel_id, "revealed"):
			_end_reveal_view()
			status.text = session.get_last_error()
			return false
	_end_reveal_view()
	var targets: Array[Dictionary] = Navigation.find_connected_targets(session.get_field_definition(field_id), panel_id)
	var next_target: String = "" if targets.is_empty() else str(targets[0]["panelId"])
	if not session.set_selected_target(field_id, next_target):
		refresh_from_session()
		status.text = session.get_last_error()
		return false
	if not refresh_from_session():
		return false
	status.text = "Reveal fallback: instant." if not last_reveal_diagnostic.is_empty() else "Arrived at " + panel_id
	# Synchronous handover: there is no frame between release of the local guard and router lock.
	_try_enter_arrival_encounter(operation_token)
	return true

func _try_enter_arrival_encounter(operation_token: int) -> bool:
	if not _arrival_is_current(operation_token) or not _arrival["completed"] or _arrival["entryEvaluated"]:
		return false
	_arrival["entryEvaluated"] = true
	var field_id: String = str(_arrival["fieldId"])
	var panel_id: String = str(_arrival["panelId"])
	var panel: Dictionary = _panel_definition(field_id, panel_id)
	var state: Dictionary = session.get_field_snapshot(field_id)["panelStates"][panel_id]
	if panel.get("type", "") not in ["battle", "boss"] or state["revealState"] != "revealed" or state["cleared"]:
		return false
	var encounter_id: String = str(panel.get("encounterId", ""))
	if encounter_id.is_empty() or session.get_registry().get_encounter(encounter_id).is_empty():
		status.text = "Encounter unavailable: " + ("None" if encounter_id.is_empty() else encounter_id)
		return false
	if not router.enter_battle(encounter_id, field_id, panel_id):
		status.text = router.get_last_error()
		return false
	return true

func _end_reveal_view() -> void:
	reveal_player.cancel()
	renderer.end_reveal()
	is_revealing = false

func cancel_reveal(refresh_view: bool = true) -> void:
	_operation_token += 1
	_arrival.clear()
	_end_reveal_view()
	if refresh_view and is_inside_tree() and session.definitions_ready() and session.has_game():
		refresh_from_session()

# Explicit read-only presentation refresh; never triggers arrival or encounter entry.
func refresh_from_session() -> bool:
	status.text = ""
	if not session.definitions_ready() or not session.has_game():
		return _diagnose("No live field session.\nPress Escape for Title.")
	var field_id: String = session.get_current_field_id()
	var definition: Dictionary = session.get_field_definition(field_id)
	var snapshot: Dictionary = session.get_field_snapshot(field_id)
	if definition.is_empty() or snapshot.is_empty():
		return _diagnose("Field %s: missing definition or runtime snapshot." % field_id)
	var registry: DataRegistry = session.get_registry()
	var rows: PackedStringArray = ["Party"]
	var party: Array[Dictionary] = session.get_party_snapshot()
	for member: Dictionary in party:
		var player: Dictionary = registry.require_player(str(member["playerId"]))
		if player.is_empty():
			return _diagnose("Field %s: missing player %s." % [field_id, member["playerId"]])
		var name_text: String = str(player["name"]).trim_prefix("Test ")
		var hp: String = "HP %d/%d" % [member["currentHp"], player["stats"]["maxHp"]]
		if party.size() > 3:
			rows.append(_compact_member(name_text, hp))
		else:
			rows.append(name_text)
			rows.append(hp)
	if not renderer.configure(definition, registry) or not renderer.refresh_snapshot(snapshot):
		return _diagnose(renderer.last_error)
	var current_id: String = str(snapshot["currentPanelId"])
	var panel_state: Dictionary = snapshot["panelStates"][current_id]
	field_info.text = "%s\nCurrent: %s\nTarget: %s\nState: %s\nCleared: %s" % [
		field_id, current_id, snapshot.get("selectedTargetPanelId", "None"),
		("revealing" if is_revealing else panel_state["revealState"]), "Yes" if panel_state["cleared"] else "No"]
	party_info.text = "\n".join(rows)
	status.text = renderer.last_error
	return true

func _compact_member(name_text: String, hp: String) -> String:
	var font: Font = party_info.get_theme_font("font")
	var font_size: int = party_info.get_theme_font_size("font_size")
	var separator: String = "  "
	var tail: String = separator + hp
	if font.get_string_size(name_text + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= party_info.size.x:
		return name_text + tail
	tail = "…" + tail
	while not name_text.is_empty() and font.get_string_size(name_text + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > party_info.size.x:
		name_text = name_text.left(-1)
	return name_text + tail

func _diagnose(message: String) -> bool:
	renderer.hide()
	field_info.text = message
	party_info.text = ""
	return false

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or router.is_busy():
		return
	if event.is_action_pressed(&"cancel"):
		get_viewport().set_input_as_handled()
		if router.to_title():
			cancel_reveal()
		else:
			status.text = router.get_last_error()
	elif is_revealing:
		# Escape is deliberately handled above the local reveal input guard.
		if event.is_action_pressed(&"confirm") or event.is_action_pressed(&"debug_open_battle") or event.is_action_pressed(&"field_select_previous") or event.is_action_pressed(&"field_select_next"):
			get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed(&"debug_open_battle"):
		get_viewport().set_input_as_handled()
		if not router.debug_open_battle():
			status.text = router.get_last_error()
	elif event.is_action_pressed(&"confirm"):
		get_viewport().set_input_as_handled()
		move_to_selected_target()
	elif event.is_action_pressed(&"field_select_previous"):
		get_viewport().set_input_as_handled()
		cycle_selection(-1)
		selection_diagnostic.text = "Last action:\nfield_select_previous"
	elif event.is_action_pressed(&"field_select_next"):
		get_viewport().set_input_as_handled()
		cycle_selection(1)
		selection_diagnostic.text = "Last action:\nfield_select_next"
