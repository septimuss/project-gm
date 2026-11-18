extends Control
const Presenter = preload("res://scenes/battle/battle_presenter.gd")
const Layout = preload("res://scenes/battle/battle_layout.gd")
const Timeline = preload("res://core/battle/battle_timeline.gd")
const TimelineConfig = preload("res://data/battle_timeline_config.gd")
enum Phase { COMMAND, SKILL_SELECT, TARGET_SELECT, ENEMY_WAIT, ACTION_FEEDBACK, RESULT, ERROR, ADVANCING }
const COMMANDS = Layout.COMMANDS

var state: BattleState
var timeline: Timeline
var party_resources: BattlePartyResources
var turn_number: int = 0
var _pending_setback: float = -1.0
var rolls: BattleRolls
var ai_rolls: BattleAiRolls
var effect_definitions: Dictionary = {}
var ai_definitions: Dictionary = {}
var _no_plan_count: int = 0
var entry: BattleEntryContext
var registry: DataRegistry
var phase: Phase = Phase.ERROR
var command_index: int = 0
var skill_index: int = 0
var target_index: int = 0
var pending_skill: Dictionary = {}
var _pending_actor_id: String = ""
var target_origin: Phase = Phase.COMMAND
var diagnostic: String = ""
var feedbacks: Array[Dictionary] = []
var recent_messages: Array[String] = []
var executed_actions: int = 0
var executed_follow_ups: int = 0
var _follow_up_sequence: BattleFollowUpSequence
var route_ready: bool = false
var result_in_flight: bool = false
var _displayed_result: String = ""
var _leaving: bool = false
var _initialized: bool = false
var _target_choice: String = ""
var _operation: int = 0
var _enemy_callback: Callable
var _feedback_callback: Callable
var _view_event_id: int = 0
var _view_event: Dictionary = {}
var view: Control
@onready var router: Node = get_node("/root/SceneRouter")
@onready var session: Node = get_node("/root/GameSession")
@onready var enemy_timer: Timer = $EnemyTimer
@onready var feedback_timer: Timer = $FeedbackTimer

func _ready() -> void:
	view = Presenter.new()
	view.name = "Presentation"
	add_child(view)
	router.transition_finished.connect(_on_route_finished)
	get_tree().scene_changed.connect(_activate)
	entry = router.get_battle_entry()
	if entry != null:
		view.bind_context(entry.entry_token, entry.session_generation)
	registry = session.get_registry()
	if entry == null or not session.has_game():
		_error("No valid battle entry. Escape: Title")
	elif registry == null or not registry.is_ready():
		_error("Battle definitions are unavailable. Escape: Return")
	else:
		var initialized: Dictionary = _create_initial_state(entry, registry)
		if not initialized.get("ok", false):
			_error("Battle initialization failed: " + str(initialized.get("error", "invalid state")))
		else:
			state = initialized["state"]
			rolls = _create_roll_provider()
			ai_rolls = _create_ai_roll_provider()
			effect_definitions = BattleEffects.from_registry(registry)
			ai_definitions = BattleEnemyAi.from_registry(registry)
			var error: String = BattleEffects.state_error(state, effect_definitions) if state != null else "missing state"
			if not error.is_empty() or rolls == null or ai_rolls == null:
				_error("Battle initialization failed: " + error)
			else:
				timeline = Timeline.new(state.actors, state.formation)
				var encounter: Dictionary = registry.get_encounter(entry.encounter_id)
				party_resources = BattlePartyResources.new(encounter.get("partySp", {}))
				_initialized = true
				diagnostic = "Waiting for Battle route readiness."
	_refresh()
	if not router.is_busy() and get_tree().current_scene == self:
		_activate()

# Narrow overridable seams for isolated local-state/roll fixtures; no player debug input.
func _create_initial_state(context: BattleEntryContext, definitions: DataRegistry) -> Dictionary:
	return BattleActorFactory.create_from_entry(context, definitions)

func _create_roll_provider() -> BattleRolls:
	return BattleRolls.new()

func _create_ai_roll_provider() -> BattleAiRolls:
	return BattleAiRolls.new()

func _on_route_finished(scene_key: String, success: bool) -> void:
	if scene_key == "battle" and success and not _leaving:
		_activate()
	elif not success and (_leaving or result_in_flight):
		_leaving = false
		result_in_flight = false
		if entry != null:
			view.bind_context(entry.entry_token, entry.session_generation)
		if phase != Phase.RESULT:
			phase = Phase.ERROR
		diagnostic = "Return failed: " + router.get_last_error() + ("; Enter: Retry" if phase == Phase.RESULT else "")
		_refresh()

func _activate() -> void:
	if route_ready or router.is_busy() or get_tree().current_scene != self:
		return
	route_ready = true
	if _initialized and _context_valid():
		diagnostic = ""
		_select_turn()
	else:
		_refresh()

func _context_valid() -> bool:
	if not is_inside_tree() or _leaving or get_tree().current_scene != self or router.is_busy() or entry == null:
		return false
	var active: BattleEntryContext = router.get_battle_entry()
	return active != null and session.has_game() and session.get_generation() == entry.session_generation and active.to_dictionary() == entry.to_dictionary()

func _select_turn() -> void:
	_cancel_timers()
	pending_skill = {}
	if not _context_valid():
		_error("Battle context is no longer active.")
		return
	if state.get_result() != "in_progress":
		state = BattleEffects.clear_state(state)
		phase = Phase.RESULT
		_displayed_result = state.get_result()
		_refresh()
		return
	phase = Phase.ADVANCING
	_advance_battle(0.0, true)

func _process(delta: float) -> void:
	if phase == Phase.ACTION_FEEDBACK and feedback_timer.is_stopped() and not view.is_presenting():
		if _feedback_callback.is_valid():
			_feedback_callback.call()
	elif phase == Phase.ADVANCING and route_ready and not _leaving:
		if not _context_valid():
			_error("Battle context is no longer active.")
			return
		_advance_battle(delta)

func _advance_battle(delta: float, force_refresh: bool = false) -> void:
	var step: Dictionary = timeline.advance_battle(delta, state, effect_definitions)
	if not step["ok"]:
		_error("Timed effect rejected: " + str(step["error"]))
		return
	state = step["state"]
	_append_messages(step["messages"])
	if not step["feedbacks"].is_empty():
		feedbacks.assign(step["feedbacks"])
		_present_action("", [], true)
	elif state.get_result() != "in_progress":
		_select_turn()
	elif not step["ready"].is_empty():
		_begin_turn(step["ready"])
	elif force_refresh or not step["messages"].is_empty():
		_refresh()
	else:
		view.update_timeline(timeline.positions)

func _begin_turn(actor_id: String) -> void:
	var start: Dictionary = state.start_turn(actor_id, effect_definitions)
	if not start["ok"]:
		_error("Turn start rejected: " + str(start["error"]))
		return
	state = start["state"]
	turn_number += 1
	feedbacks.assign(start["feedbacks"])
	_append_messages(start["messages"])
	if not feedbacks.is_empty():
		_present_action("", [])
	else:
		_open_turn()

func _open_turn() -> void:
	var actor: BattleActor = state.get_active_actor()
	if state.get_result() != "in_progress" or actor == null or actor.current_hp <= 0 or BattleEffects.is_stunned(actor, effect_definitions):
		_select_turn()
		return
	command_index = 0
	skill_index = 0
	target_index = 0
	if actor.is_ally():
		phase = Phase.COMMAND
	else:
		phase = Phase.ENEMY_WAIT
		_enemy_callback = _on_enemy_timeout.bind(_operation, entry.entry_token, entry.session_generation, actor.id)
		enemy_timer.timeout.connect(_enemy_callback, CONNECT_ONE_SHOT)
		enemy_timer.start()
	_refresh()

func _timer_valid(operation: int, token: int, generation: int, expected_phase: Phase, actor_id: String) -> bool:
	return route_ready and operation == _operation and entry != null and token == entry.entry_token and generation == entry.session_generation and phase == expected_phase and _context_valid() and state != null and state.get_active_actor() != null and state.get_active_actor().id == actor_id

func _on_enemy_timeout(operation: int, token: int, generation: int, actor_id: String) -> void:
	if not _timer_valid(operation, token, generation, Phase.ENEMY_WAIT, actor_id):
		return
	var plan: Dictionary = BattleEnemyAi.choose(state, actor_id, ai_definitions["monsters"], ai_definitions["skills"], ai_rolls, effect_definitions)
	if not plan["ok"]:
		_error("Enemy planning rejected: " + str(plan["error"]))
		return
	if not plan["hasPlan"]:
		_no_plan_count += 1
		if _no_plan_count > state.actors.size():
			_error("No available action after repeated enemy turns.")
			return
		_execute_wait()
		return
	_no_plan_count = 0
	var ids: Array[String] = []
	ids.assign(plan["targetIds"])
	var output: Dictionary = BattleActionExecutor.execute_skill(
		state, plan["skill"], ids, rolls, effect_definitions, false, party_resources, timeline.elapsed_seconds)
	if not output["executed"]:
		_error("Enemy action rejected: " + str(output["reason"]))
		return
	_adopt_action(output, _skill_delay(plan["skill"]), str(plan["skill"].get("effectKind", "")), _visual_targets(ids, str(plan["skill"].get("target", ""))))

func _visual_targets(ids: Array[String], mode: String) -> Array[String]:
	var targets: Array[String] = []
	if mode in ["enemy_all", "ally_all"]:
		targets.assign(ids)
	return targets

func _adopt_action(output: Dictionary, setback: float, action_kind: String = "", cursor_targets: Array[String] = []) -> void:
	executed_actions += 1
	_pending_setback = setback
	diagnostic = ""
	pending_skill = {}
	_follow_up_sequence = BattleFollowUpSequence.new(ai_definitions["skills"], effect_definitions, timeline.elapsed_seconds)
	var moves: Array[Dictionary] = _publish_action(output)
	_present_action(action_kind, cursor_targets, false, output.get("action", {}), moves)

func _publish_action(output: Dictionary) -> Array[Dictionary]:
	state = output["state"]
	party_resources = output.get("partyResources", party_resources)
	feedbacks.assign(output["feedbacks"])
	_append_messages(output["messages"])
	_follow_up_sequence.observe(output.get("events", []), party_resources)
	var changes: Dictionary[String, Dictionary] = {}
	for request: Dictionary in output.get("timelineMoves", []):
		var id: String = request["actorId"]
		var actor: BattleActor = state.get_actor(id)
		if actor == null or actor.current_hp <= 0.0:
			continue
		var movement: Dictionary = timeline.move_actor(id, float(request["delta"]))
		if movement.is_empty():
			continue
		if changes.has(id):
			changes[id]["after"] = movement["after"]
		else:
			changes[id] = movement
	var moves: Array[Dictionary] = []
	for movement: Dictionary in changes.values():
		if movement["before"] != movement["after"]:
			moves.append(movement)
	return moves

func _continue_follow_ups() -> bool:
	if _follow_up_sequence == null:
		return false
	var output: Dictionary = _follow_up_sequence.resolve_next(state, party_resources, rolls)
	if output.is_empty():
		_follow_up_sequence = null
		return false
	if not output["executed"]:
		_follow_up_sequence = null
		_error("Follow-up rejected: " + str(output["reason"]))
		return true
	executed_follow_ups += 1
	var moves: Array[Dictionary] = _publish_action(output)
	var action: Dictionary = output["action"]
	feedbacks.push_front({"kind": "follow_up", "targetActorId": action["actorId"], "label": action["skillName"]})
	var targets: Array[String] = []
	targets.assign(action["targetIds"])
	_present_action(action["effectKind"], targets, false, action, moves)
	return true

func _append_messages(messages: Array) -> void:
	for message: String in messages:
		recent_messages.append(message)
	while recent_messages.size() > 5:
		recent_messages.pop_front()

func _present_action(action_kind: String, cursor_targets: Array[String], from_clock: bool = false, action: Dictionary = {}, moves: Array[Dictionary] = []) -> void:
	_cancel_timers()
	_record_visual_event(action_kind, cursor_targets, action, moves)
	phase = Phase.ACTION_FEEDBACK
	_feedback_callback = _on_feedback_timeout.bind(_operation, entry.entry_token, entry.session_generation, state.get_active_actor().id, from_clock)
	feedback_timer.timeout.connect(_feedback_callback, CONNECT_ONE_SHOT)
	feedback_timer.start()
	_refresh()

# Immutable presentation metadata; execution/turn/result ownership remains here.
func _record_visual_event(action_kind: String, cursor_targets: Array[String], action: Dictionary, moves: Array[Dictionary]) -> void:
	_view_event_id += 1
	_view_event = {"id": _view_event_id, "token": entry.entry_token, "generation": entry.session_generation,
		"actionKind": action_kind, "action": action.duplicate(true), "timelineMoves": moves.duplicate(true), "cursorTargets": cursor_targets.duplicate(), "feedbacks": feedbacks.duplicate(true)}

func _on_feedback_timeout(operation: int, token: int, generation: int, actor_id: String, from_clock: bool = false) -> void:
	if not _timer_valid(operation, token, generation, Phase.ACTION_FEEDBACK, actor_id) or view.is_presenting():
		return
	_cancel_timers()
	if _continue_follow_ups():
		return
	if _pending_setback >= 0.0:
		timeline.apply_setback(actor_id, _pending_setback)
		_pending_setback = -1.0
		_select_turn()
	elif from_clock:
		_select_turn()
	else:
		_open_turn()

func _cancel_timers() -> void:
	_operation += 1
	enemy_timer.stop()
	feedback_timer.stop()
	if _enemy_callback.is_valid() and enemy_timer.timeout.is_connected(_enemy_callback):
		enemy_timer.timeout.disconnect(_enemy_callback)
	if _feedback_callback.is_valid() and feedback_timer.timeout.is_connected(_feedback_callback):
		feedback_timer.timeout.disconnect(_feedback_callback)

func _exit_tree() -> void:
	party_resources = null
	_follow_up_sequence = null
	if is_instance_valid(view):
		view.cancel_visuals()
	if state != null:
		state = BattleEffects.clear_state(state)
	if get_tree().scene_changed.is_connected(_activate):
		get_tree().scene_changed.disconnect(_activate)
	_leaving = true
	_cancel_timers()
	if is_instance_valid(router) and router.transition_finished.is_connected(_on_route_finished):
		router.transition_finished.disconnect(_on_route_finished)

func _lookup_skill(id: String) -> Dictionary:
	return registry.get_skill(id) if registry != null and registry.is_ready() else {}

func _skill_reason(skill: Dictionary) -> String:
	if skill.is_empty():
		return "Missing definition"
	var capability: Dictionary = BattleResolver.skill_capability(skill, effect_definitions)
	if not capability["ok"]:
		return "Unavailable: " + str(capability["error"])
	return party_resources.unavailable_reason(state.get_active_actor(), skill, timeline.elapsed_seconds)

func skill_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var actor: BattleActor = state.get_active_actor() if state != null else null
	if actor == null or party_resources == null:
		return options
	for id: String in actor.skill_ids:
		var skill: Dictionary = _lookup_skill(id)
		if BattlePartyResources.is_normal(skill) or skill.get("skillType") == "follow_up":
			continue
		var cost: String = str(BattlePartyResources.skill_cost(skill)) if not skill.is_empty() else "?"
		options.append({"id": id, "skill": skill, "text": skill.get("name", id), "cost": cost,
			"cooldown": party_resources.remaining(actor.id, id, timeline.elapsed_seconds), "reason": _skill_reason(skill)})
	options.append({"id": "", "skill": {}, "text": "Back", "reason": ""})
	return options

func selectable_ids() -> Array[String]:
	var ids: Array[String] = []
	if state != null and state.get_active_actor() != null and not pending_skill.is_empty():
		var targets: Dictionary = BattleTargeting.for_skill(state, state.get_active_actor().id, pending_skill)
		if targets["ok"]:
			ids.assign(targets["ids"])
	return ids

func _begin_skill(skill: Dictionary, origin: Phase) -> void:
	var reason: String = _skill_reason(skill)
	if not reason.is_empty():
		diagnostic = reason
		_refresh()
		return
	pending_skill = skill.duplicate(true)
	_pending_actor_id = state.get_active_actor().id
	target_origin = origin
	target_index = 0
	_target_choice = ""
	var ids: Array[String] = selectable_ids()
	if ids.is_empty():
		diagnostic = "No living targets."
		pending_skill = {}
	elif skill["target"] in ["enemy_all", "ally_all", "self"]:
		_execute_skill(ids)
	else:
		phase = Phase.TARGET_SELECT
		_target_choice = ids[0]
	_refresh()

func _execute_skill(ids: Array[String]) -> void:
	var actor: BattleActor = state.get_active_actor()
	var output: Dictionary = {"executed": false, "reason": "Acting ally has changed"}
	if actor != null and actor.id == _pending_actor_id:
		output = BattleActionExecutor.execute_skill(
			state, pending_skill, ids, rolls, effect_definitions, false, party_resources, timeline.elapsed_seconds)
	if output["executed"]:
		_adopt_action(output, _skill_delay(pending_skill), str(pending_skill.get("effectKind", "")), _visual_targets(ids, str(pending_skill.get("target", ""))))
	else:
		diagnostic = "Action rejected: " + str(output["reason"])
		phase = target_origin
		pending_skill = {}
		_refresh()

func _skill_delay(skill: Dictionary) -> float:
	return float(skill.get("timelineDelay", TimelineConfig.DEFAULT_SKILL_DELAY))

func _execute_wait() -> void:
	var output: Dictionary = BattleActionExecutor.execute_wait(state, effect_definitions)
	if output["executed"]:
		_adopt_action(output, TimelineConfig.WAIT_DELAY)
	elif phase == Phase.ENEMY_WAIT:
		_error("Enemy wait rejected: " + str(output["reason"]))
	else:
		diagnostic = "Wait rejected: " + str(output["reason"])

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if not event.is_action_pressed("confirm") and not event.is_action_pressed("cancel") and not event.is_action_pressed("battle_select_previous") and not event.is_action_pressed("battle_select_next"):
		return
	get_viewport().set_input_as_handled()
	if not route_ready or _leaving or router.is_busy():
		return
	if phase == Phase.ERROR:
		if event.is_action_pressed("cancel"):
			_request_return()
		return
	if not _context_valid():
		_error("Battle context is no longer active.")
		return
	if event.is_action_pressed("cancel"):
		match phase:
			Phase.TARGET_SELECT:
				phase = target_origin
				pending_skill = {}
				diagnostic = ""
			Phase.SKILL_SELECT:
				phase = Phase.COMMAND
				diagnostic = ""
			Phase.COMMAND, Phase.ENEMY_WAIT, Phase.ADVANCING:
				_request_return()
		_refresh()
		return
	if phase in [Phase.ENEMY_WAIT, Phase.ACTION_FEEDBACK, Phase.ADVANCING]:
		return
	if phase == Phase.RESULT:
		if event.is_action_pressed("confirm"):
			_confirm_result()
		return
	var direction: int = -1 if event.is_action_pressed("battle_select_previous") else 1
	if not event.is_action_pressed("confirm"):
		match phase:
			Phase.COMMAND: command_index = posmod(command_index + direction, COMMANDS.size())
			Phase.SKILL_SELECT: skill_index = posmod(skill_index + direction, skill_options().size())
			Phase.TARGET_SELECT:
				var ids: Array[String] = selectable_ids()
				if not ids.is_empty():
					target_index = posmod(target_index + direction, ids.size())
					_target_choice = ids[target_index]
		_refresh()
		return
	match phase:
		Phase.COMMAND:
			match command_index:
				0: _begin_skill(_lookup_skill("S_00"), Phase.COMMAND)
				1:
					phase = Phase.SKILL_SELECT
					skill_index = 0
				2: _execute_wait()
		Phase.SKILL_SELECT:
			var options: Array[Dictionary] = skill_options()
			var option: Dictionary = options[clampi(skill_index, 0, options.size() - 1)]
			if option["id"] == "":
				phase = Phase.COMMAND
			else:
				_begin_skill(option["skill"], Phase.SKILL_SELECT)
		Phase.TARGET_SELECT:
			var ids: Array[String] = selectable_ids()
			if not _target_choice in ids:
				diagnostic = "Selected target is no longer valid."
				phase = target_origin
				pending_skill = {}
			else:
				var single: Array[String] = [_target_choice]
				_execute_skill(single)
	_refresh()

# Only confirmed core terminal outcomes enter the existing committed result route.
func _confirm_result() -> void:
	if result_in_flight or _leaving or router.is_busy():
		return
	if not route_ready or phase != Phase.RESULT or state == null or not _context_valid():
		_result_rejected("Result confirmation requires the current active RESULT context.")
		return
	var outcome: String = state.get_result()
	if outcome not in ["victory", "defeat"] or outcome != _displayed_result or not state.validation_error().is_empty():
		_result_rejected("Core outcome does not match the displayed terminal result.")
		return
	var party: Array[Dictionary] = state.party_runtime()
	var pending: BattleExitResult = router.get_pending_result()
	var accepted: bool
	if pending != null:
		if not pending.matches(entry) or pending.outcome != outcome or pending.get_party_snapshot() != party:
			_result_rejected("Retained pending result does not match this terminal battle.")
			return
		accepted = router.retry_pending_result()
	else:
		accepted = router.finish_battle(BattleExitResult.new(outcome, entry, party))
	if accepted:
		result_in_flight = true
		_leaving = true
		view.cancel_visuals()
		_cancel_timers()
		_refresh()
	else:
		_result_rejected(router.get_last_error())

func _result_rejected(message: String) -> void:
	diagnostic = "Result rejected: " + message + "; Enter: Retry"
	_refresh()

func _request_return() -> void:
	var accepted: bool = router.escape_battle() if router.has_active_battle() else router.to_title()
	if accepted:
		if state != null:
			state = BattleEffects.clear_state(state)
		_leaving = true
		view.cancel_visuals()
		_cancel_timers()
	else:
		diagnostic = "Return rejected: " + router.get_last_error()
		_refresh()

func _error(message: String) -> void:
	_cancel_timers()
	phase = Phase.ERROR
	diagnostic = message
	_refresh()

func _refresh() -> void:
	if view == null:
		return
	$EntryDiagnostic.text = "Encounter: %s / entry %d" % [entry.encounter_id, entry.entry_token] if entry != null else "No valid battle entry."
	var rows: Array[Dictionary] = []
	var selected: int = 0
	if state != null:
		match phase:
			Phase.COMMAND:
				for command: String in COMMANDS:
					rows.append({"text": command, "reason": ""})
				selected = command_index
			Phase.SKILL_SELECT:
				rows = skill_options()
				selected = skill_index
			Phase.TARGET_SELECT:
				for id: String in selectable_ids():
					rows.append({"text": state.get_actor(id).name, "reason": ""})
				selected = target_index
	var target_ids: Array[String] = []
	if phase == Phase.TARGET_SELECT:
		target_ids = selectable_ids()
	var selected_id: String = _target_choice if _target_choice in target_ids else ""
	var phase_name: String = Phase.keys()[phase]
	var hint: String = ""
	match phase:
		Phase.COMMAND: hint = "Up/Down: Command   Enter: Select   Escape: Return"
		Phase.SKILL_SELECT: hint = "Up/Down: Skill   Enter: Select   Escape: Command"
		Phase.TARGET_SELECT:
			hint = "Up/Down: Target   Enter: Use   Escape: Back"
			if not selected_id.is_empty():
				hint += " / %s: %s" % [state.get_actor(selected_id).name, state.formation.row(selected_id).capitalize()]
			if pending_skill.has("damageType"):
				hint += " / " + str(pending_skill["damageType"]).capitalize()
		Phase.ADVANCING: hint = "Timeline advancing   Escape: Return"
		Phase.ENEMY_WAIT: hint = "Enemy preparing action   Escape: Return"
		Phase.ACTION_FEEDBACK:
			var action: Dictionary = _view_event.get("action", {})
			hint = "Follow-up: " + str(action["skillName"]) if action.get("actionKind") == "follow_up" else "Resolving action..."
		Phase.RESULT:
			hint = "Enter: Return to Field" if _displayed_result == "victory" else "Enter: Return to Title"
			if result_in_flight:
				hint = "Applying result..."
			elif not diagnostic.is_empty():
				hint += " (retry)"
		Phase.ERROR: hint = "Escape: Safe return"
	if not route_ready:
		hint = "Waiting for route readiness"
	var preview_ids: Array[String] = []
	if state != null and phase == Phase.SKILL_SELECT and selected < rows.size():
		var skill: Dictionary = rows[selected].get("skill", {})
		if str(skill.get("target", "")) in ["enemy_all", "ally_all"]:
			var targets: Dictionary = BattleTargeting.for_skill(state, state.get_active_actor().id, skill)
			if targets["ok"]:
				preview_ids.assign(targets["ids"])
	var party_sp_text: String = ""
	if party_resources != null and phase not in [Phase.RESULT, Phase.ERROR]:
		party_sp_text = "PARTY SP %d/%d" % [party_resources.sp, party_resources.cap]
	view.render(state, phase_name, rows, selected, selected_id, feedbacks, recent_messages,
		diagnostic, hint, effect_definitions, _view_event, preview_ids, command_index,
		timeline.positions if timeline != null else {}, turn_number, party_sp_text)
