extends SceneTree
const Battle = preload("res://scenes/battle/battle_scene.gd")
const Router = preload("res://game/scene_router.gd")

class LocalFixture extends Battle:
	func _create_initial_state(context: BattleEntryContext, definitions: DataRegistry) -> Dictionary:
		return BattleState.from_snapshot(get_meta("snapshot")) if has_meta("snapshot") else super._create_initial_state(context, definitions)
	func _create_ai_roll_provider() -> BattleAiRolls:
		var units: Array[float] = []
		for index: int in range(100):
			units.append(0.0)
		return BattleAiRolls.fixed(units)
	func _create_roll_provider() -> BattleRolls:
		var sequence: Array[Dictionary] = []
		for index: int in range(100):
			sequence.append({"hitRoll": 1, "criticalRoll": 100, "damageRoll": 100})
		return BattleRolls.fixed(sequence)

# Extra isolated router; the registered Autoload instance is never replaced.
class FailedReplacement extends Router:
	var retries: int = 0
	func _replace_scene(_packed: PackedScene) -> Error:
		return ERR_CANT_CREATE
	func retry_pending_result() -> bool:
		retries += 1
		return super.retry_pending_result()

var _passed: int = 0
var _failed: int = 0
var _time: float = 0.0
var _session: Node
var _router: Node
var _registry: DataRegistry
var _definitions: Dictionary
var _fresh_party: Array[Dictionary]
var _evidence: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _process(delta: float) -> bool:
	_time += delta
	if _time > 180:
		_check(false, "loop harness watchdog")
		quit(1)
	return false

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", message)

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

func _scene(name: String) -> bool:
	var end: float = _time + 3
	for frame: int in range(12000):
		if not _router.is_busy() and current_scene != null and current_scene.name == name and current_scene.is_node_ready():
			return true
		if _time >= end:
			break
		await process_frame
	_check(false, "bounded scene readiness " + name)
	return false

func _phase(battle: Node, expected: int, seconds: float = 2.0) -> bool:
	var end: float = _time + seconds
	for frame: int in range(12000):
		if is_instance_valid(battle) and battle.route_ready and battle.phase == expected:
			return true
		if _time >= end:
			break
		await process_frame
	_check(false, "bounded phase " + str(expected))
	return false

func _seconds(seconds: float) -> void:
	var end: float = _time + seconds
	for frame: int in range(12000):
		if _time >= end:
			return
		await process_frame
	_check(false, "bounded game-time interval")

func _new_game() -> bool:
	if current_scene == null or current_scene.name != "TitleScene":
		_check(_router.to_title(), "production Title navigation")
		if not await _scene("TitleScene"):
			return false
	_key(KEY_ENTER)
	_check(_router.is_busy(), "Title Enter accepts one production new-game request")
	if not await _scene("FieldScene"):
		return false
	_check(_session.has_game() and _session.get_field_snapshot()["currentPanelId"] == "P_START" and _session.get_party_snapshot() == _fresh_party, "fresh game explicitly enters original field/party")
	return true

func _move(panel_id: String, expect_battle: bool) -> bool:
	var field: Node = current_scene
	var before: Dictionary = _session.get_field_snapshot()
	var targets: Array[Dictionary] = FieldNavigation.find_connected_targets(_session.get_field_definition("FIELD_001"), before["currentPanelId"])
	var found: bool = false
	for candidate: Dictionary in targets:
		found = found or candidate["panelId"] == panel_id
	_check(found, "normal connected target " + panel_id)
	if not found:
		return false
	for step: int in range(targets.size() + 1):
		if _session.get_field_snapshot().get("selectedTargetPanelId", "") == panel_id:
			break
		_key(KEY_DOWN)
	_check(_session.get_field_snapshot().get("selectedTargetPanelId", "") == panel_id, "selection through semantic input " + panel_id)
	var transitions: int = _router.get_transition_count()
	_key(KEY_ENTER)
	if before["panelStates"][panel_id]["revealState"] == "hidden" and field._panel_definition("FIELD_001", panel_id)["type"] == "battle":
		_check(field.is_revealing and not _router.is_busy(), "normal entry uses native T07 reveal before Battle " + panel_id)
		_key(KEY_ENTER, true)
	if expect_battle:
		if not await _scene("BattleScene"):
			return false
		_check(_router.get_battle_entry().return_panel_id == panel_id and _router.get_transition_count() == transitions + 1, "normal movement enters matching Battle once " + panel_id)
	else:
		await _seconds(0.06)
		_check(current_scene == field and not field.is_revealing and _session.get_field_snapshot()["currentPanelId"] == panel_id and _router.get_transition_count() == transitions and not _router.has_active_battle(), "cleared panel traversable without reveal/Battle " + panel_id)
	return true

func _fixture(snapshot: Dictionary = {}) -> Node:
	var packed: PackedScene = load("res://scenes/battle/battle_scene.tscn")
	var instance: Node = packed.instantiate()
	instance.set_script(LocalFixture)
	if not snapshot.is_empty():
		instance.set_meta("snapshot", snapshot)
	var fixture: PackedScene = PackedScene.new()
	_check(fixture.pack(instance) == OK, "pack scoped controller fixture")
	instance.free()
	_check(change_scene_to_packed(fixture) == OK, "replace view with scoped rolls/state, retaining production entry")
	if not await _scene("BattleScene"):
		return null
	for frame: int in range(120):
		if current_scene.route_ready:
			return current_scene
		await process_frame
	_check(false, "fixture actual scene readiness")
	return null

func _set_actor(snapshot: Dictionary, id: String, changes: Dictionary) -> void:
	for actor: Dictionary in snapshot["actors"]:
		if actor["id"] == id:
			for key: String in changes:
				actor[key] = changes[key]

func _skill(battle: Node, id: String, target_id: String = "") -> void:
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	var options: Array[Dictionary] = battle.skill_options()
	var index: int = -1
	for option_index: int in range(options.size()):
		if options[option_index]["id"] == id:
			index = option_index
	_check(index >= 0, "owned supported skill row " + id)
	if index < 0:
		return
	for step: int in range(options.size()):
		if battle.skill_index == index:
			break
		_key(KEY_DOWN)
	_key(KEY_ENTER)
	if battle.phase == Battle.Phase.TARGET_SELECT:
		if not target_id.is_empty():
			var ids: Array[String] = battle.selectable_ids()
			var index_in_targets: int = ids.find(target_id)
			if index_in_targets < 0:
				_check(false, "requested skill target is eligible " + target_id)
				_key(KEY_ESCAPE)
				return
			for step: int in range(index_in_targets):
				_key(KEY_DOWN)
		_key(KEY_ENTER)

func _with_fixture_skills(state: BattleState, id: String, skills: Array[String]) -> BattleState:
	var actor: BattleActor = state.get_actor(id)
	for skill_id: String in skills:
		if skill_id not in actor.skill_ids:
			actor.skill_ids.append(skill_id)
	return state.update_actor(actor)

func _use_attack() -> void:
	_key(KEY_ENTER)
	_key(KEY_ENTER)

func _skill_available(battle: Node, id: String) -> bool:
	return battle._skill_reason(_registry.get_skill(id)).is_empty()

func _play_victory(battle: Node, use_skill: bool = true) -> bool:
	var end: float = _time + 25
	var opened_with_skill: bool = false
	for frame: int in range(12000):
		if battle.phase == Battle.Phase.RESULT:
			_check(battle.state.get_result() == "victory", "actual supported actions produced core victory")
			return battle.state.get_result() == "victory"
		if battle.phase == Battle.Phase.COMMAND:
			if use_skill and not opened_with_skill and battle.state.get_active_actor().id == "PLAYER_01" and _skill_available(battle, "S_01"):
				_skill(battle, "S_01")
				opened_with_skill = true
			else:
				_key(KEY_ENTER)
				if battle.phase == Battle.Phase.TARGET_SELECT:
					_key(KEY_ENTER)
		if _time >= end:
			break
		await process_frame
	_check(false, "finite real-action victory")
	return false

func _render_return(panel_id: String) -> void:
	var field: Node = current_scene
	var snapshot: Dictionary = _session.get_field_snapshot()
	var world: Node2D = field.renderer
	var selected: String = FieldNavigation.normalize_selected_target(_session.get_field_definition("FIELD_001"), snapshot)
	_check(snapshot["currentPanelId"] == panel_id and snapshot["selectedTargetPanelId"] == selected, "return location and completion-time outgoing selection")
	_check(world.marker.position == world.get_panel_position(panel_id) and world.cursor.position == world.get_panel_position(selected), "PC marker and outgoing cursor read committed snapshots")
	var panel: Sprite2D = world.get_node("Panels/" + panel_id)
	var key: String = "field_panel_boss" if panel_id == "P_BOSS_01" else "field_panel_battle_cleared"
	_check(panel.visible and panel.texture.resource_path == _registry.get_asset_path(key), "committed cleared panel texture " + panel_id)
	for member: Dictionary in _session.get_party_snapshot():
		_check(str(member["currentHp"]) in field.party_info.text and str(member["currentSp"]) in field.party_info.text, "Field party text reflects committed values " + member["playerId"])
	var before: Dictionary = _session.get_session_snapshot()
	field.refresh_from_session()
	field.refresh_from_session()
	_check(_session.get_session_snapshot() == before and not _router.has_active_battle(), "Field refresh never applies results or reenters Battle")

func _confirm_victory(battle: Node, label: String) -> BattleExitResult:
	var runtime: Array[Dictionary] = battle.state.party_runtime()
	var entry: BattleEntryContext = battle.entry.copy()
	var result: BattleExitResult = BattleExitResult.new("victory", entry, runtime)
	var before: Dictionary = _session.get_session_snapshot()
	_check(battle.phase == Battle.Phase.RESULT and not before["fields"]["FIELD_001"]["panelStates"][entry.return_panel_id]["cleared"], "RESULT display leaves panel uncleared")
	_check(before["party"] == entry.get_party_snapshot(), "RESULT display never writes local party")
	_check(battle.enemy_timer.is_stopped() and battle.feedback_timer.is_stopped() and "Return to Field" in battle.view.hint_label.text, "terminal scheduling stopped; truthful victory hint")
	battle._refresh()
	_key(KEY_ESCAPE)
	_key(KEY_ENTER, true)
	_check(_session.get_session_snapshot() == before and battle.phase == Battle.Phase.RESULT and not _router.is_busy(), "render/Escape/echo cannot submit result")
	var transitions: int = _router.get_transition_count()
	var action_count: int = battle.executed_actions
	_key(KEY_ENTER)
	_check(_router.is_busy() and battle.result_in_flight and battle._leaving and battle.view.hint_label.text == "Applying result..." and _session.get_session_snapshot() == before, "acceptance marks in flight but does not prematurely commit")
	var pending: BattleExitResult = _router.get_pending_result()
	_check(pending != null and pending.matches(entry) and pending.outcome == "victory" and pending.get_party_snapshot() == runtime, "transport copies exact core ordered party/context")
	for repeat: int in range(3):
		_key(KEY_ENTER)
		_key(KEY_ENTER, true)
		battle._confirm_result()
	_check(not _router.finish_battle(result), "duplicate result rejected during routing")
	if not await _scene("FieldScene"):
		return result
	_check(_router.get_transition_count() == transitions + 1 and _session.get_party_snapshot() == runtime and not _router.has_active_battle() and _router.get_pending_result() == null, "exactly one committed victory and router cleanup")
	for id: String in before["fields"]["FIELD_001"]["panelStates"]:
		if id != entry.return_panel_id:
			_check(_session.get_field_snapshot()["panelStates"][id] == before["fields"]["FIELD_001"]["panelStates"][id], "only matching return panel changed " + id)
	_render_return(entry.return_panel_id)
	var after: Dictionary = _session.get_session_snapshot()
	_check(not _router.finish_battle(result) and _session.get_session_snapshot() == after, "consumed result replay rejected")
	_evidence.append({"label": label, "fixture": false, "entry": entry.to_dictionary(), "localParty": runtime, "persistentParty": _session.get_party_snapshot(), "actions": action_count})
	print("LOOP_PARTY ", label, " entry=", JSON.stringify(entry.get_party_snapshot()), " result=", JSON.stringify(runtime))
	return result

func _normal_progression() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var first: Node = await _fixture()
	var initial: Array[Dictionary] = first.entry.get_party_snapshot()
	_check(first.state.party_runtime() == initial, "roll-only fixture still uses actual entry/factory/definitions")
	if not await _play_victory(first):
		return
	var first_runtime: Array[Dictionary] = first.state.party_runtime()
	_check(first_runtime != initial and first_runtime[0]["currentSp"] == initial[0]["currentSp"] and first_runtime[0]["currentHp"] < initial[0]["currentHp"], "first real battle has observable enemy damage and preserves legacy party SP")
	await _confirm_victory(first, "normal P_BATTLE_01")
	if not await _move("P_BATTLE_03", true):
		return
	var second: Node = await _fixture()
	_check(second.entry.encounter_id == "ENC_001" and second.entry.return_panel_id == "P_BATTLE_03" and second.entry.get_party_snapshot() == first_runtime and second.state.party_runtime() == first_runtime, "different panel sharing encounter receives exact first result without maxima reset")
	_check(not _session.get_field_snapshot()["panelStates"]["P_BATTLE_03"]["cleared"] and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"], "shared encounter does not clear other panel")
	if not await _play_victory(second):
		return
	var second_runtime: Array[Dictionary] = second.state.party_runtime()
	_check(second_runtime[0]["currentSp"] == first_runtime[0]["currentSp"] and second_runtime[0]["currentHp"] < first_runtime[0]["currentHp"], "second real battle accumulates HP damage")
	await _confirm_victory(second, "normal P_BATTLE_03")
	_check(_session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"] and _session.get_field_snapshot()["panelStates"]["P_BATTLE_03"]["cleared"] and not _session.get_field_snapshot()["panelStates"]["P_BATTLE_02"]["cleared"], "earlier clear survives; unrelated encounter untouched")
	if not await _move("P_BATTLE_01", false):
		return
	_check(_session.get_party_snapshot() == second_runtime, "cleared regular revisit does not heal/reset party")
	await _move("P_BATTLE_03", false)

	# Isolated current-HP/dead-member edge, still using real actions and normal entry.
	if not await _move("P_BATTLE_04", true):
		return
	var snapshot: Dictionary = current_scene.state.to_snapshot()
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 0, "isGuarding": true})
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] in ["monster", "boss"]:
			actor["currentHp"] = 1
	snapshot["turnIndex"] = snapshot["turnOrderActorIds"].find("PLAYER_01")
	var dead_party: Node = await _fixture(snapshot)
	if not await _phase(dead_party, Battle.Phase.COMMAND, 13.0):
		return
	_check(dead_party.state.get_actor("PLAYER_01").current_hp == 0 and dead_party.state.get_active_actor().id == "PLAYER_02"
		and dead_party.timeline.positions["PLAYER_01"] == 0.0, "scoped defeated first actor retained and skipped")
	if not await _play_victory(dead_party, false):
		return
	_check(dead_party.state.get_result() == "victory" and dead_party.state.party_runtime()[0]["currentHp"] == 0 and dead_party.state.get_actor("PLAYER_01").is_guarding, "individual defeat is not game over or revival")
	await _confirm_victory(dead_party, "isolated dead-member current-HP fixture P_BATTLE_04")
	_evidence[-1]["fixture"] = true
	if not await _move("P_BOSS_01", true):
		return
	var boss: Node = current_scene
	_check(boss.entry.get_party_snapshot()[0]["currentHp"] == 0 and boss.state.get_actor("PLAYER_01").current_hp == 0 and boss.view.view_snapshot["activeActorId"].is_empty(), "next normal boss entry keeps defeated member with no active actor during initial fill")
	_check(not boss.state.get_actor("PLAYER_01").is_guarding and boss.state.get_actor("PLAYER_01").active_effects.is_empty(), "next battle recreates transient guard/effects rather than persisting them")
	_check(boss.state.get_result() == "in_progress", "surviving party continues despite one defeated member")
	# Explicit isolated transport fixture, not claimed as a played boss victory.
	var boss_result: BattleExitResult = BattleExitResult.new("victory", boss.entry, boss.state.party_runtime())
	_check(_router.finish_battle(boss_result), "isolated boss victory transport fixture")
	if not await _scene("FieldScene"):
		return
	_render_return("P_BOSS_01")
	_check(_session.has_game() and _session.get_field_snapshot()["panelStates"]["P_BOSS_01"]["cleared"], "boss clear does not invent chapter ending")
	_evidence.append({"label": "boss transport fixture", "fixture": true, "party": _session.get_party_snapshot()})
	if not await _move("P_BATTLE_04", false):
		return
	await _move("P_BOSS_01", false)

func _escape_and_defeat() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var battle: Node = await _fixture()
	var entry: BattleEntryContext = battle.entry.copy()
	var party: Array[Dictionary] = entry.get_party_snapshot()
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	_use_attack()
	_check(battle.party_resources.sp > 0 and battle.executed_actions == 1, "escape setup observable battle-local SP gain")
	if not await _phase(battle, Battle.Phase.ENEMY_WAIT):
		return
	var late: Callable = battle._enemy_callback
	_key(KEY_ESCAPE)
	_check(battle.enemy_timer.is_stopped() and battle.enemy_timer.timeout.get_connections().is_empty(), "accepted nonterminal escape stops enemy callback")
	late.call()
	_check(battle.executed_actions == 1, "late leaving callback cannot execute")
	if not await _scene("FieldScene"):
		return
	_check(_session.get_party_snapshot() == party and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"] == {"cleared": false, "revealState": "revealed"}, "ordinary Escape discards local SP and leaves encounter uncleared/revealed")
	await _seconds(0.35)
	_check(current_scene.name == "FieldScene" and not _router.has_active_battle(), "escape/refresh do not automatically reopen Battle")
	if not await _move("P_START", false) or not await _move("P_BATTLE_01", true):
		return
	battle = current_scene
	_check(battle.entry.entry_token > entry.entry_token and battle.entry.get_party_snapshot() == party and battle.state.party_runtime() == party and battle.state.get_actor("MON_02_1").current_hp == 26
		and battle.party_resources.sp == 0, "revealed uncleared reentry creates fresh encounter and shared SP from persistent party")
	var snapshot: Dictionary = battle.state.to_snapshot()
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] == "player":
			actor["currentHp"] = 1 if actor["id"] == "PLAYER_01" else 0
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] == "monster":
			actor["speed"] = 200.0
	battle = await _fixture(snapshot)
	if not await _phase(battle, Battle.Phase.RESULT, 7.0):
		return
	var defeat: BattleExitResult = BattleExitResult.new("defeat", battle.entry, battle.state.party_runtime())
	_check(battle.executed_actions == 1 and battle.state.get_result() == "defeat" and "Return to Title" in battle.view.hint_label.text and _session.has_game(), "scoped enemy action creates actual core defeat; no pre-confirm reset")
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	if not await _scene("TitleScene"):
		return
	var reset: Dictionary = _session.get_session_snapshot()
	_check(not _session.has_game() and reset["fields"].is_empty() and reset["activeFieldId"].is_empty() and _session.get_party_snapshot() == _fresh_party and not _router.has_active_battle() and _router.get_pending_result() == null, "committed defeat returns fresh inactive Title with no field/transient entry")
	_key(KEY_ENTER, true)
	_check(_session.get_session_snapshot() == reset and current_scene.name == "TitleScene", "held result Enter cannot implicitly start a new game")
	_key(KEY_ENTER)
	if not await _scene("FieldScene"):
		return
	_check(_session.has_game() and _session.get_party_snapshot() == _fresh_party and _session.get_field_snapshot()["currentPanelId"] == "P_START", "explicit Title Enter starts original fresh field")
	var fresh: Dictionary = _session.get_session_snapshot()
	_check(not _router.finish_battle(defeat) and _session.get_session_snapshot() == fresh, "old defeat result cannot mutate new generation")
	await _move("P_BATTLE_01", true)
	battle = current_scene
	var unchanged: Dictionary = battle.state.to_snapshot()
	battle._on_enemy_timeout(1, entry.entry_token, entry.session_generation, "MON_02_1")
	battle._confirm_result()
	_check(battle.state.to_snapshot() == unchanged and _session.get_party_snapshot() == _fresh_party and battle.executed_actions == 0 and not _router.is_busy(), "old timer/new generation and nonterminal confirmation cannot commit")

func _terminal_snapshot() -> Dictionary:
	var snapshot: Dictionary = current_scene.state.to_snapshot()
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] in ["monster", "boss"]:
			actor["currentHp"] = 0
	return snapshot

func _invalid_results() -> void:
	var battle: Node = await _fixture(_terminal_snapshot())
	var before: Dictionary = _session.get_session_snapshot()
	var good: Array[Dictionary] = battle.state.party_runtime()
	var variants: Array[Dictionary] = []
	var swapped: Array[Dictionary] = good.duplicate(true)
	swapped.reverse()
	var duplicate: Array[Dictionary] = good.duplicate(true)
	duplicate[1] = duplicate[0].duplicate(true)
	var missing: Array[Dictionary] = good.duplicate(true)
	missing.pop_back()
	var fractional: Array[Dictionary] = good.duplicate(true)
	fractional[0]["currentHp"] = 12.5
	var fractional_sp: Array[Dictionary] = good.duplicate(true)
	fractional_sp[0]["currentSp"] = 1.5
	variants.append({"label": "order", "party": swapped})
	variants.append({"label": "duplicate", "party": duplicate})
	variants.append({"label": "missing", "party": missing})
	variants.append({"label": "fractional HP", "party": fractional})
	variants.append({"label": "fractional SP", "party": fractional_sp})
	for fixture: Dictionary in variants:
		var candidate: BattleExitResult = BattleExitResult.new("victory", battle.entry, fixture["party"])
		_check(not _router.finish_battle(candidate) and _session.get_session_snapshot() == before and _router.has_active_battle() and _router.get_pending_result() == null, "invalid transport rejected without partial application " + fixture["label"])
	var mismatched: BattleExitResult = BattleExitResult.new("victory", battle.entry, good)
	mismatched.return_panel_id = "P_BATTLE_03"
	_check(not _router.finish_battle(mismatched) and _session.get_session_snapshot() == before, "mismatched panel result cannot clear another shared encounter")
	var stale: BattleExitResult = BattleExitResult.new("victory", battle.entry, good)
	stale.session_generation -= 1
	_check(not _router.finish_battle(stale) and _session.get_session_snapshot() == before, "stale generation rejected")
	var unknown: BattleExitResult = BattleExitResult.new("unknown", battle.entry, good)
	_check(not _router.finish_battle(unknown) and _session.get_session_snapshot() == before, "malformed outcome rejected")
	# Actual controller submits a valid core fractional state unchanged; no rounding.
	var snapshot: Dictionary = battle.state.to_snapshot()
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 12.5})
	battle = await _fixture(snapshot)
	var local: Dictionary = battle.state.to_snapshot()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.RESULT and not battle.result_in_flight and not battle._leaving and "integral" in battle.diagnostic and "(retry)" in battle.view.hint_label.text and battle.state.to_snapshot() == local and _session.get_session_snapshot() == before and _router.get_pending_result() == null, "fractional core party confirmation rejected recoverably without truncation/escape")
	# A fixture repairs only its local current HP; production definitions remain unchanged.
	var actor: BattleActor = battle.state.get_actor("PLAYER_01")
	actor.current_hp = 12
	battle.state = battle.state.update_actor(actor)
	_check(battle.state.get_result() == "victory", "local corrected terminal state remains victory")
	# Out-of-order state and missing party failures were tested as isolated transports above.
	var pending: BattleExitResult = BattleExitResult.new("victory", battle.entry, battle.state.party_runtime())
	pending.outcome = "escape"
	_router._pending_result = pending
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.RESULT and "pending result does not match" in battle.diagnostic and _session.get_session_snapshot() == before and not _router.is_busy(), "controller never retries incompatible retained outcome")
	_router._pending_result = null

func _bind_router(battle: Node, target: Node) -> void:
	if battle.router.transition_finished.is_connected(battle._on_route_finished):
		battle.router.transition_finished.disconnect(battle._on_route_finished)
	battle.router = target
	target.transition_finished.connect(battle._on_route_finished)

func _failure_retry() -> void:
	var battle: Node = current_scene
	var before: Dictionary = _session.get_session_snapshot()
	var local: Dictionary = battle.state.to_snapshot()
	var root_router_id: int = _router.get_instance_id()
	var root_session_id: int = _session.get_instance_id()
	var failure: Node = FailedReplacement.new()
	root.add_child(failure)
	failure._active_entry = battle.entry.copy()
	_bind_router(battle, failure)
	_key(KEY_ENTER)
	_check(failure.is_busy() and battle.result_in_flight and battle._leaving and _session.get_session_snapshot() == before, "isolated engine-failure fixture accepts without early mutation")
	for frame: int in range(120):
		if not failure.is_busy():
			break
		await process_frame
	_check(not failure.is_busy() and battle.phase == Battle.Phase.RESULT and not battle.result_in_flight and not battle._leaving and "Return failed" in battle.diagnostic and "Retry" in battle.diagnostic and battle.state.to_snapshot() == local and _session.get_session_snapshot() == before, "immediate replacement failure unlocks recoverable RESULT without write/clear")
	var retained: BattleExitResult = failure.get_pending_result()
	_check(retained != null and retained.matches(battle.entry) and retained.get_party_snapshot() == battle.state.party_runtime() and _router.has_active_battle(), "failed route retains exact original result and active entry")
	_key(KEY_ENTER)
	for frame: int in range(120):
		if not failure.is_busy():
			break
		await process_frame
	_check(failure.retries == 1 and failure.get_pending_result().get_party_snapshot() == retained.get_party_snapshot() and _session.get_session_snapshot() == before and not battle.result_in_flight, "controller retries actual pending contract with same snapshot/token; repeated failure safe")
	# Transfer this exact retained transport into the original router's test pending slot.
	# No new transport, token, Autoload or persistent write is manufactured.
	_bind_router(battle, _router)
	_router._pending_result = retained.copy()
	failure.queue_free()
	var transitions: int = _router.get_transition_count()
	var runtime: Array[Dictionary] = battle.state.party_runtime()
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_key(KEY_ENTER, true)
	_check(_router.is_busy() and battle.result_in_flight and _router.get_pending_result().matches(retained_entry(retained)), "real Autoload retry is in flight with retained metadata")
	if not await _scene("FieldScene"):
		return
	_check(_session.get_party_snapshot() == runtime and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"] and _router.get_transition_count() == transitions + 1 and _router.get_pending_result() == null and not _router.has_active_battle(), "single successful retry commits exact retained result once")
	_check(root.get_node("SceneRouter").get_instance_id() == root_router_id and root.get_node("GameSession").get_instance_id() == root_session_id, "original Autoload identities preserved across failure/retry")
	var after: Dictionary = _session.get_session_snapshot()
	_check(not _router.finish_battle(retained) and _session.get_session_snapshot() == after, "retained duplicate cannot reapply after successful retry")
	_render_return("P_BATTLE_01")
	# Non-reset navigation remains separate from committed defeat.
	_key(KEY_ESCAPE)
	await _scene("TitleScene")
	_check(_session.get_session_snapshot() == after, "ordinary Field to Title preserves progress")
	_key(KEY_F2)
	await _scene("AssetPreview")
	_key(KEY_ESCAPE)
	await _scene("TitleScene")
	_check(_session.get_session_snapshot() == after, "Preview return preserves committed session")

func retained_entry(result: BattleExitResult) -> BattleEntryContext:
	return BattleEntryContext.new(result.entry_token, result.session_generation, result.encounter_id, result.return_field_id, result.return_panel_id)

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	_definitions = _registry.get_dataset_snapshot()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"]), "currentSp": int(definition["stats"]["maxSp"])})
	await _normal_progression()
	await _escape_and_defeat()
	await _invalid_results()
	await _failure_retry()
	_check(_registry.get_dataset_snapshot() == _definitions, "all loop fixtures preserve owned definitions and real JSON")
	print("LOOP_EVIDENCE ", JSON.stringify(_evidence))
	print("Gameplay loop smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

