extends SceneTree
const Battle = preload("res://scenes/battle/battle_scene.gd")

class Fixture extends Battle:
	func _create_initial_state(context: BattleEntryContext, definitions: DataRegistry) -> Dictionary:
		if has_meta("failure"):
			return {"ok": false, "error": "EXPECTED missing encounter definition"}
		return BattleState.from_snapshot(get_meta("snapshot")) if has_meta("snapshot") else super._create_initial_state(context, definitions)
	func _create_ai_roll_provider() -> BattleAiRolls:
		var units: Array[float] = []
		for index: int in range(100):
			units.append(0.0)
		return BattleAiRolls.fixed(units)
	func _create_roll_provider() -> BattleRolls:
		var critical_rolls: Array[int] = []
		critical_rolls.assign(get_meta("critical_rolls", []))
		return BattleRolls.fixed(critical_rolls)
	func _activate() -> void:
		if not route_ready and timeline != null:
			var owner: String = state.active_actor_id
			var actor: BattleActor = state.get_active_actor()
			if actor != null and actor.current_hp > 0:
				timeline.positions[owner] = 100.0
			for id: String in get_meta("ready_next", []):
				timeline.positions[id] = 99.0
			party_resources.allies.sp = int(get_meta("ally_sp", 30))
			party_resources.enemies.sp = int(get_meta("enemy_sp", 0))
		super._activate()
	func _lookup_skill(id: String) -> Dictionary:
		if id == str(get_meta("missing_skill", "")):
			return {}
		var skill: Dictionary = super._lookup_skill(id)
		if id == "S_02" and get_meta("self_heal", false):
			skill["target"] = "self"
		return skill
	func _ready() -> void:
		super._ready()
		if has_meta("missing_skill"):
			ai_definitions["skills"].erase(str(get_meta("missing_skill")))
		_activate.call_deferred()

class MissingTexture extends "res://scenes/battle/battle_presenter.gd":
	func _load_actor_texture(key: String, definitions: DataRegistry) -> Texture2D:
		if key == "battle_actor_player_01":
			resource_diagnostics.append("EXPECTED missing actor texture")
			return null
		return super._load_actor_texture(key, definitions)

var _passed: int = 0
var _failed: int = 0
var _time: float = 0.0
var _session: Node
var _router: Node
var _definitions: Dictionary
var _readiness_observations: int = 0
var _party: Array[Dictionary]

func _initialize() -> void:
	_run.call_deferred()

func _process(delta: float) -> bool:
	_time += delta
	if _time > 60.0:
		_check(false, "UI harness watchdog exceeded 60 game seconds")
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
	_check(false, "bounded scene readiness: " + name)
	return false

func _phase(battle: Node, expected: int, seconds: float = 2.0) -> bool:
	var end: float = _time + seconds
	for frame: int in range(12000):
		if is_instance_valid(battle) and battle.phase == expected and battle.route_ready:
			return true
		if _time >= end:
			break
		await process_frame
	_check(false, "bounded phase: " + str(expected))
	return false

func _seconds(seconds: float) -> void:
	var end: float = _time + seconds
	for frame: int in range(12000):
		if _time >= end:
			return
		await process_frame
	_check(false, "bounded elapsed game-time wait")

func _bundles(count: int = 20, critical: int = 100) -> Array[int]:
	var result: Array[int] = []
	result.resize(count)
	result.fill(critical)
	return result

func _snapshot() -> Dictionary:
	return BattleActorFactory.create_from_entry(_router.get_battle_entry(), _session.get_registry())["state"].to_snapshot()

func _fixture(snapshot: Dictionary, bundles: Array[int], extras: Dictionary = {}) -> Node:
	var packed: PackedScene = load("res://scenes/battle/battle_scene.tscn")
	var instance: Node = packed.instantiate()
	instance.set_script(Fixture)
	instance.set_meta("snapshot", snapshot)
	instance.set_meta("critical_rolls", bundles)
	for key: String in extras:
		instance.set_meta(key, extras[key])
	var fixture_scene: PackedScene = PackedScene.new()
	_check(fixture_scene.pack(instance) == OK, "pack isolated local Battle fixture")
	instance.free()
	_check(change_scene_to_packed(fixture_scene) == OK, "replace view while retaining actual router entry")
	if not await _scene("BattleScene"):
		return null
	for frame: int in range(120):
		if current_scene.route_ready:
			return current_scene
		await process_frame
	_check(false, "fixture route activation")
	return null

func _active_snapshot(actor_id: String = "PLAYER_01") -> Dictionary:
	var snapshot: Dictionary = _snapshot()
	snapshot["activeActorId"] = actor_id
	for id: String in ["S_01", "S_03", "S_06", "S_07"]:
		if id not in snapshot["actors"][0]["skillIds"]:
			snapshot["actors"][0]["skillIds"].append(id)
	return snapshot

func _set_actor(snapshot: Dictionary, actor_id: String, changes: Dictionary) -> void:
	for actor: Dictionary in snapshot["actors"]:
		if actor["id"] == actor_id:
			for key: String in changes:
				actor[key] = changes[key]

func _skill_select(battle: Node, id: String) -> void:
	# Real keyboard navigation only, preserving the actor's source skill order.
	if battle.phase == Battle.Phase.COMMAND:
		_key(KEY_DOWN)
		_key(KEY_ENTER)
	var options: Array[Dictionary] = battle.skill_options()
	var index: int = -1
	for option_index: int in range(options.size()):
		if options[option_index]["id"] == id:
			index = option_index
	_check(index >= 0, "real skill row exists " + id)
	if index < 0:
		return
	for step: int in range(options.size()):
		if battle.skill_index == index:
			break
		_key(KEY_DOWN)
	_key(KEY_ENTER)

func _observe_battle_added(node: Node) -> void:
	if node.name == "BattleScene" and _router.is_busy():
		node.ready.connect(_observe_battle_ready.bind(node), CONNECT_ONE_SHOT)

func _observe_battle_ready(battle: Node) -> void:
	if battle.state == null:
		return
	_readiness_observations += 1
	var before: Dictionary = battle.state.to_snapshot()
	_check(_router.is_busy() and not battle.route_ready and battle.enemy_timer.is_stopped(), "actual Battle ready waits for router completion")
	_key(KEY_ENTER)
	_key(KEY_ENTER, true)
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	_check(battle.state.to_snapshot() == before and battle.executed_actions == 0 and battle.rolls.consumed_rolls == 0, "synthetic readiness inputs cannot resolve, return or spend rolls")

func _geometry(battle: Node) -> void:
	var bounds: Rect2 = Rect2(0, 0, 640, 360)
	_check(battle.view.actors.size() == battle.state.actors.size(), "all original actor identities have native slot views")
	_check(not battle.view.hint_label.text.is_empty(), "phase key hint displayed")
	var before: Dictionary = battle.state.to_snapshot()
	var consumed: int = battle.rolls.consumed_rolls
	var nodes: Array[Node] = battle.view.get_children()
	for index: int in range(3):
		battle._refresh()
	_check(before == battle.state.to_snapshot() and consumed == battle.rolls.consumed_rolls and nodes == battle.view.get_children(), "repeated presentation is read-only and reuses controls")
	for id: String in battle.view.actors:
		var visual: Node2D = battle.view.actors[id]
		_check(visual.hp_text.text.contains("/") and not visual.hp_text.text.contains(".0"), "integral HP is drawn with actual atlas text " + id)
		_check(visual.hp_text.position == Vector2(60, 80) and visual.sprite.position == Vector2(60, 96), "actual HP/body anchors " + id)
		_check(visual.hp_text.text_width <= 120, "actual HP atlas fits slot width " + id)
	for panel: Control in [battle.view.command_panel, battle.view.skill_panel]:
		if panel.visible:
			_check(bounds.encloses(panel.get_rect()), "actual menu panel inside viewport")
	for index: int in range(battle.view.menu_rows.size() - 1):
		var row: Node2D = battle.view.menu_rows[index]
		var next: Node2D = battle.view.menu_rows[index + 1]
		_check(row.position.y + 13 <= next.position.y, "actual atlas menu rows do not overlap")
	var hint: Label = battle.view.hint_label
	_check(hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x <= hint.size.x, "entire phase hint fits native font width")

func _floating_text(battle: Node) -> String:
	var texts: Array[String] = []
	for item: Dictionary in battle.view.last_feedback:
		texts.append(item["text"])
	return " ".join(texts)

func _normal_entry() -> void:
	_check(_router.start_new_game(), "actual registered router new game")
	_key(KEY_ENTER)
	_key(KEY_ENTER, true)
	if not await _scene("FieldScene"):
		return
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12}]), "depleted persistent entry fixture before battle guard")
	_party = _session.get_party_snapshot()
	_key(KEY_ENTER)
	if not await _scene("BattleScene"):
		return
	var battle: Node = current_scene
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	_check(battle.route_ready and battle.phase == Battle.Phase.COMMAND, "timeline reaches the ordinary player command")
	_check(battle.entry.to_dictionary() == _router.get_battle_entry().to_dictionary(), "defensive actual router entry retained")
	var ids: Array[String] = []
	for actor: BattleActor in battle.state.actors:
		ids.append(actor.id)
	_check(ids == ["PLAYER_01", "PLAYER_02", "PLAYER_03", "MON_02_1"], "actual T07 party/enemy identity and original roster order")
	_check(battle.state.get_actor("PLAYER_01").current_hp == 12 and _session.get_party_snapshot() == _party, "depleted entry HP retained without writeback")
	_check(battle.enemy_timer.is_stopped() and battle.executed_actions == 0, "ready player has no premature enemy/action")
	_check(InputMap.action_get_events("battle_select_previous")[0].physical_keycode == KEY_UP and InputMap.action_get_events("battle_select_next")[0].physical_keycode == KEY_DOWN, "two semantic Battle direction bindings")
	_geometry(battle)

func _attack_and_menu() -> void:
	var snapshot: Dictionary = _active_snapshot()
	# Formation slots 4 and 6 face the party and are both legal default Attack targets.
	for index: int in range(2, 5):
		var enemy: Dictionary = snapshot["actors"][3].duplicate(true)
		enemy["id"] = "MON_02_" + str(index)
		enemy["name"] = "Goblin " + str(index)
		snapshot["actors"].append(enemy)
	var battle: Node = await _fixture(snapshot, _bundles(20, 1), {"ready_next":["MON_02_1"]})
	if battle == null:
		return
	var before: Dictionary = battle.state.to_snapshot()
	_key(KEY_UP)
	_check(battle.command_index == 2 and battle.COMMANDS == ["Attack", "Battle Skill", "Wait"], "command wraps to Wait and Guard is absent")
	_key(KEY_DOWN)
	_key(KEY_ENTER, true)
	_check(battle.phase == Battle.Phase.COMMAND and battle.state.to_snapshot() == before, "echo ignored at command")
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.selectable_ids() == ["MON_02_2", "MON_02_4"], "Attack uses core original enemy target order")
	_key(KEY_UP)
	_check(battle.target_index == 1 and battle.view.cursors["MON_02_4"].visible and battle.view.view_snapshot["selectedActorId"] == "MON_02_4", "target wraps and visible marker follows")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.COMMAND and battle.state.to_snapshot() == before and battle.rolls.consumed_rolls == 0, "target cancellation costs no SP/roll/turn")
	_key(KEY_ENTER)
	_key(KEY_DOWN)
	var expected: Dictionary = BattleActionExecutor.execute_skill(battle.state, _session.get_registry().get_skill("S_00"), ["MON_02_4"], BattleRolls.fixed([1]), battle.effect_definitions, battle.party_resources, battle.timeline.elapsed_seconds)
	var start: float = _time
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 1 and battle.state.to_snapshot() == expected["state"].to_snapshot(), "Attack adopts exact executor state and advances once")
	_check(battle.rolls.consumed_rolls == 1 and "CRIT -" in _floating_text(battle) and battle.view.last_feedback[0]["kind"] == "damage", "actual critical damage feedback and one critical roll")
	var resolved: Dictionary = battle.state.to_snapshot()
	for index: int in range(4):
		_key(KEY_ENTER)
		_key(KEY_ESCAPE)
		_key(KEY_DOWN)
	_check(battle.state.to_snapshot() == resolved and battle.executed_actions == 1 and not _router.is_busy(), "resolution repeated input cannot execute or escape")
	await _seconds(0.35)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK, "native 800 ms interval has not completed early")
	if await _phase(battle, Battle.Phase.ENEMY_WAIT):
		_check(_time - start >= 0.75 and battle.executed_actions == 1, "feedback completes before next enemy schedules")
		_check(battle.enemy_timer.time_left > 0 and battle.enemy_timer.timeout.get_connections().size() == 1, "one callback for next enemy")
	_geometry(battle)

func _skills() -> void:
	var snapshot: Dictionary = _active_snapshot()
	var battle: Node = await _fixture(snapshot, _bundles(), {"ally_sp": 0})
	var before: Dictionary = battle.state.to_snapshot()
	_skill_select(battle, "S_01")
	_check("Not enough party SP" in battle.diagnostic and battle.phase == Battle.Phase.SKILL_SELECT, "unaffordable battle skill is disabled")
	_check(battle.state.to_snapshot() == before and battle.rolls.consumed_rolls == 0 and battle.party_resources.allies.sp == 0,
		"unavailable selection does not mutate state, rolls, or SP")
	_skill_select(battle, "")
	_check(battle.phase == Battle.Phase.COMMAND, "Back returns to command")
	_key(KEY_UP)
	_key(KEY_ENTER)
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.COMMAND and battle.state.to_snapshot() == before, "Attack cancel returns to original command")
	battle.party_resources.allies.sp = 10
	_skill_select(battle, "S_01")
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.selectable_ids() == ["MON_02_1"], "funded Guard Break targets the enemy")
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 1 and battle.rolls.consumed_rolls == 1
		and battle.party_resources.allies.sp == 1 and battle.party_resources.remaining("PLAYER_01", "S_01", battle.timeline.elapsed_seconds) == 4.0,
		"one Guard Break spends ten, then earns the Supporter point")

	snapshot = _active_snapshot("PLAYER_02")
	_set_actor(snapshot, "PLAYER_02", {"currentHp": 20})
	battle = await _fixture(snapshot, _bundles())
	_skill_select(battle, "S_02")
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.selectable_ids() == ["PLAYER_01", "PLAYER_02", "PLAYER_03"], "Heal targets living allies in party order")
	for index: int in range(3):
		_key(KEY_DOWN)
	_check(battle.target_index == 0, "ally target wraparound")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.SKILL_SELECT, "Heal target cancellation restores skill menu")
	_skill_select(battle, "S_02")
	_key(KEY_ENTER)
	_check(battle.state.get_actor("PLAYER_01").current_hp == 36 and battle.party_resources.allies.sp == 28
		and battle.feedbacks[0]["value"] == 24 and _floating_text(battle).begins_with("+"), "heal caps at missing HP and gives one Healer reward")
	battle = await _fixture(snapshot, _bundles(), {"self_heal": true})
	_skill_select(battle, "S_02")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.rolls.consumed_rolls == 0
		and battle.state.get_actor("PLAYER_02").current_hp == 30, "self-target Heal resolves immediately without a roll")
	_set_actor(snapshot, "PLAYER_03", {"currentHp": 0})
	battle = await _fixture(snapshot, _bundles())
	_skill_select(battle, "S_05")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.rolls.consumed_rolls == 0 and battle.executed_actions == 1
		and battle.feedbacks.size() == 2 and battle.view.actors["PLAYER_03"].defeated, "group Heal resolves in roster order and skips defeated actors")

	snapshot = _active_snapshot()
	var enemy: Dictionary = snapshot["actors"][3].duplicate(true)
	enemy["id"] = "MON_02_2"
	snapshot["actors"].append(enemy)
	battle = await _fixture(snapshot, _bundles())
	_skill_select(battle, "S_04")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle._view_event["action"]["targetIds"] == ["MON_02_1", "MON_02_2"]
		and battle.executed_actions == 1, "Sweep resolves both targets in order as one action")

	battle = await _fixture(_active_snapshot(), _bundles())
	_key(KEY_ENTER)
	var actor: BattleActor = battle.state.get_actor("MON_02_1")
	actor.current_hp = 0
	battle.state = battle.state.update_actor(actor)
	before = battle.state.to_snapshot()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.COMMAND and "no longer valid" in battle.diagnostic
		and battle.state.to_snapshot() == before and battle.rolls.consumed_rolls == 0, "selected target is revalidated on confirm")
	battle = await _fixture(_active_snapshot(), [])
	_key(KEY_ENTER)
	before = battle.state.to_snapshot()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.COMMAND and "insufficient_critical_rolls" in battle.diagnostic
		and battle.state.to_snapshot() == before and battle.executed_actions == 0, "rejected critical roll restores command without a commit")


func _wait_and_enemy() -> void:
	var battle: Node = await _fixture(_active_snapshot(), _bundles(), {"ready_next": ["MON_02_1"]})
	var before: float = battle.timeline.elapsed_seconds
	_key(KEY_UP)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 1
		and "waits." in "\n".join(battle.recent_messages) and battle.rolls.consumed_rolls == 0
		and battle.timeline.elapsed_seconds == before, "Wait commits the current turn without a critical draw or clock advance")
	if not await _phase(battle, Battle.Phase.ENEMY_WAIT, 4.0):
		return
	_check(battle.state.get_active_actor().id == "MON_02_1" and battle.enemy_timer.timeout.get_connections().size() == 1, "enemy gets exactly one timer after the timeline crossing")
	if await _phase(battle, Battle.Phase.ACTION_FEEDBACK, 4.0):
		_check(battle.executed_actions == 2 and battle.party_resources.enemies.sp == 5 and battle.rolls.consumed_rolls == 1,
			"enemy Attack uses the common critical provider and awards its own SP")


func _bounded_log() -> void:
	var battle: Node = await _fixture(_active_snapshot(), _bundles())
	for action: int in range(6):
		if not await _phase(battle, Battle.Phase.COMMAND, 12.0):
			return
		_key(KEY_DOWN)
		_key(KEY_DOWN)
		_key(KEY_ENTER)
	var expected: Array[String] = []
	var first: int = maxi(0, battle.state.messages.size() - 5)
	for index: int in range(first, battle.state.messages.size()):
		expected.append(battle.state.messages[index])
	_check(battle.state.messages.size() >= 6 and battle.recent_messages == expected and battle.recent_messages.size() == 5 and battle.view.view_snapshot["messages"] == expected, "native battle sequence retains ordered last five log messages")

func _results_and_lifecycle() -> void:
	var snapshot: Dictionary = _active_snapshot("MON_02_1")
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 0})
	var battle: Node = await _fixture(snapshot, _bundles())
	_check(battle.state.get_active_actor().id == "MON_02_1" and battle.phase == Battle.Phase.ENEMY_WAIT and battle.state.actors[0].current_hp == 0, "initial defeated current actor explicitly skipped without reordering/reset")
	var late: Callable = battle._enemy_callback
	var operation: int = battle._operation
	var entry: BattleEntryContext = battle.entry.copy()
	var before: Dictionary = _session.get_session_snapshot()
	_key(KEY_ESCAPE)
	_key(KEY_ENTER)
	_check(_router.is_busy() and battle.enemy_timer.is_stopped() and battle.enemy_timer.timeout.get_connections().is_empty(), "accepted escape cancels timer and ignores repeated input while routing")
	late.call()
	_check(battle.executed_actions == 0 and _session.get_party_snapshot() == _party, "late callback on leaving live scene rejected")
	if not await _scene("FieldScene"):
		return
	await _seconds(0.4)
	_check(not _router.has_active_battle() and current_scene.name == "FieldScene" and _session.get_party_snapshot() == _party, "ordinary escape preserves party and no immediate T07 reentry")
	_check(_router.start_new_game(), "new generation after escaped enemy")
	if not await _scene("FieldScene"):
		return
	_check(_session.update_party(_party), "restore depleted entry fixture outside protected battle")
	_key(KEY_ENTER)
	if not await _scene("BattleScene"):
		return
	battle = current_scene
	var fresh: Dictionary = battle.state.to_snapshot()
	battle._on_enemy_timeout(operation, entry.entry_token, entry.session_generation, "MON_02_1")
	_check(battle.state.to_snapshot() == fresh and battle.executed_actions == 0 and battle.entry.session_generation != entry.session_generation, "old token/generation callback cannot corrupt new battle")

	snapshot = _active_snapshot()
	_set_actor(snapshot, "MON_02_1", {"currentHp": 1})
	battle = await _fixture(snapshot, _bundles())
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(battle.state.get_result() == "victory" and battle.phase == Battle.Phase.ACTION_FEEDBACK, "actual executor victory first shows action feedback")
	if await _phase(battle, Battle.Phase.RESULT):
		_check(battle.executed_actions == 1 and battle.enemy_timer.is_stopped() and battle.feedback_timer.is_stopped() and "VICTORY" in battle.view.result_title.text and "Return to Field" in battle.view.hint_label.text, "actual victory result stops timers and labels committed Field return")
		before = battle.state.to_snapshot()
		_key(KEY_ESCAPE)
		_key(KEY_DOWN)
		_check(battle.phase == Battle.Phase.RESULT and battle.state.to_snapshot() == before and not _router.is_busy(), "result ignores Escape and ordinary command movement")
		# Exercise an actual rejected route without replacing Autoload or persistent state.
		_router._locked = true
		var retained: Dictionary = battle.state.to_snapshot()
		battle._confirm_result()
		_router._locked = false
		_check(battle.phase == Battle.Phase.RESULT and battle.state.to_snapshot() == retained and _router.has_active_battle() and not battle.result_in_flight, "busy confirmation preserves result/local entry without submission")
		var victory_party: Array[Dictionary] = battle.state.party_runtime()
		_key(KEY_KP_ENTER)
		if await _scene("FieldScene"):
			_check(_session.get_party_snapshot() == victory_party and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["cleared"] and not _router.has_active_battle(), "victory Enter commits local party and clears matching panel")
			await _seconds(0.35)
			_check(current_scene.name == "FieldScene", "committed victory return does not reopen battle")
	_check(_router.debug_open_battle(), "actual router reentry for defeat fixture")
	if not await _scene("BattleScene"):
		return
	var defeat_enemy_id: String = current_scene.state.living("enemies")[0].id
	snapshot = _active_snapshot(defeat_enemy_id)
	for id: String in ["PLAYER_01", "PLAYER_02", "PLAYER_03"]:
		_set_actor(snapshot, id, {"currentHp": 1 if id == "PLAYER_01" else 0})
	battle = await _fixture(snapshot, _bundles())
	if await _phase(battle, Battle.Phase.RESULT):
		_check(battle.state.get_result() == "defeat" and battle.executed_actions == 1 and "DEFEAT" in battle.view.result_title.text, "actual enemy execution reaches core defeat and stops scheduling")
		_key(KEY_ENTER)
		if await _scene("TitleScene"):
			_check(not _session.has_game() and _session.get_session_snapshot()["fields"].is_empty() and _session.get_party_snapshot()[0]["currentHp"] == 36 and not _router.has_active_battle(), "defeat resets progress and returns to inactive Title")
	_check(_router.start_new_game(), "explicit new game after committed defeat")
	if not await _scene("FieldScene"):
		return
	_check(_session.update_party(_party), "restore UI depleted entry fixture outside Battle")
	_check(_router.debug_open_battle(), "reentry for initial terminal/error fixtures")
	if not await _scene("BattleScene"):
		return
	snapshot = _active_snapshot()
	_set_actor(snapshot, "MON_02_1", {"currentHp": 0})
	battle = await _fixture(snapshot, _bundles())
	_check(battle.phase == Battle.Phase.RESULT and battle.executed_actions == 0, "terminal initial victory without execution")
	snapshot = _active_snapshot()
	for id: String in ["PLAYER_01", "PLAYER_02", "PLAYER_03"]:
		_set_actor(snapshot, id, {"currentHp": 0})
	battle = await _fixture(snapshot, _bundles())
	_check(battle.phase == Battle.Phase.RESULT and battle.state.get_result() == "defeat" and battle.executed_actions == 0, "terminal initial defeat without enemy timer")
	battle = await _fixture(_active_snapshot(), _bundles(), {"failure": true})
	_check(battle.phase == Battle.Phase.ERROR and "missing encounter definition" in battle.view.diagnostic_label.text and battle.state == null and battle.enemy_timer.is_stopped(), "factory failure useful safe ERROR, no fabricated battle")
	battle = await _fixture(_active_snapshot(), _bundles(), {"missing_skill": "S_00"})
	before = battle.state.to_snapshot()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.COMMAND and "Missing definition" in battle.diagnostic and battle.state.to_snapshot() == before, "missing player skill definition safe recoverable diagnostic")
	battle = await _fixture(_active_snapshot("MON_02_1"), _bundles(), {"missing_skill": "S_00", "ready_next": ["PLAYER_01"]})
	if await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		_check(battle.executed_actions == 1 and battle.enemy_timer.is_stopped() and "waits." in "\n".join(battle.recent_messages), "legitimate missing fallback completes one bounded no-plan turn")
		if await _phase(battle, Battle.Phase.COMMAND):
			_key(KEY_ESCAPE)
			await _scene("FieldScene")
	_check(change_scene_to_file("res://scenes/battle/battle_scene.tscn") == OK, "standalone Battle resource")
	await _scene("BattleScene")
	battle = current_scene
	_check(battle.phase == Battle.Phase.ERROR and "No valid battle entry" in battle.get_node("EntryDiagnostic").text and battle.state == null, "standalone missing context safe, no default encounter")
	_key(KEY_ESCAPE)
	await _scene("TitleScene")

func _resources() -> void:
	_check(_router.start_new_game(), "new game for resource fixture")
	await _scene("FieldScene")
	_check(_router.debug_open_battle(), "real entry for presenter resource fallback")
	await _scene("BattleScene")
	var battle: Node = current_scene
	var presenter: Control = MissingTexture.new()
	battle.add_child(presenter)
	var state: BattleState = battle.state.copy()
	var messages: Array[String] = []
	var rows: Array[Dictionary] = []
	var feedbacks: Array[Dictionary] = []
	presenter.render(state, "COMMAND", rows, 0, "", feedbacks, messages, "", "Enter")
	_check(presenter.actors["PLAYER_01"].sprite.texture == null and "EXPECTED missing actor texture" in presenter.diagnostic_label.text and "Test Hero" in presenter.view_snapshot["actors"]["PLAYER_01"]["name"], "missing optional texture uses source fallback body, inspectable name and resource diagnostic")
	presenter.free()
	_key(KEY_ESCAPE)
	await _scene("FieldScene")

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_definitions = _session.get_registry().get_dataset_snapshot()
	node_added.connect(_observe_battle_added)
	await _normal_entry()
	await _attack_and_menu()
	await _skills()
	await _wait_and_enemy()
	await _bounded_log()
	await _results_and_lifecycle()
	await _resources()
	_check(_readiness_observations >= 3, "multiple actual Battle routes observed before unlock")
	_check(_session.get_registry().get_dataset_snapshot() == _definitions, "UI and isolated fixtures preserve actual registry definitions")
	print("Battle UI smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
