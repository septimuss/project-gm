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
		var bundles: Array[Dictionary] = []
		for bundle: Dictionary in get_meta("bundles", []):
			bundles.append(bundle)
		return BattleRolls.fixed(bundles)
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

func _bundle(hit: float = 1, critical: float = 100) -> Dictionary:
	return {"hitRoll": hit, "criticalRoll": critical, "damageRoll": 100}

func _bundles(count: int = 20, hit: float = 1, critical: float = 100) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index: int in range(count):
		result.append(_bundle(hit, critical))
	return result

func _snapshot() -> Dictionary:
	return BattleActorFactory.create_from_entry(_router.get_battle_entry(), _session.get_registry())["state"].to_snapshot()

func _fixture(snapshot: Dictionary, bundles: Array[Dictionary], extras: Dictionary = {}) -> Node:
	var packed: PackedScene = load("res://scenes/battle/battle_scene.tscn")
	var instance: Node = packed.instantiate()
	instance.set_script(Fixture)
	instance.set_meta("snapshot", snapshot)
	instance.set_meta("bundles", bundles)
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
	snapshot["turnIndex"] = snapshot["turnOrderActorIds"].find(actor_id)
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
	_check(battle.state.to_snapshot() == before and battle.executed_actions == 0 and battle.rolls.consumed_bundles == 0, "synthetic readiness inputs cannot resolve, return or spend rolls")

func _geometry(battle: Node) -> void:
	var bounds: Rect2 = Rect2(0, 0, 640, 360)
	_check(battle.view.actors.size() == battle.state.actors.size(), "all original actor identities have native slot views")
	_check(not battle.view.hint_label.text.is_empty(), "phase key hint displayed")
	var before: Dictionary = battle.state.to_snapshot()
	var consumed: int = battle.rolls.consumed_bundles
	var nodes: Array[Node] = battle.view.get_children()
	for index: int in range(3):
		battle._refresh()
	_check(before == battle.state.to_snapshot() and consumed == battle.rolls.consumed_bundles and nodes == battle.view.get_children(), "repeated presentation is read-only and reuses controls")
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
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12, "currentSp": 3}]), "depleted persistent entry fixture before battle guard")
	_party = _session.get_party_snapshot()
	_key(KEY_ENTER)
	if not await _scene("BattleScene"):
		return
	var battle: Node = current_scene
	_check(battle.route_ready and battle.phase == Battle.Phase.COMMAND, "normal T07 route unlocks player command")
	_check(battle.entry.to_dictionary() == _router.get_battle_entry().to_dictionary(), "defensive actual router entry retained")
	var ids: Array[String] = []
	for actor: BattleActor in battle.state.actors:
		ids.append(actor.id)
	_check(ids == ["PLAYER_01", "PLAYER_02", "PLAYER_03", "MON_02_1"], "actual T07 party/enemy identity and original roster order")
	_check(battle.state.get_actor("PLAYER_01").current_hp == 12 and battle.state.get_actor("PLAYER_01").current_sp == 3 and _session.get_party_snapshot() == _party, "depleted entry HP/SP retained without writeback")
	_check(battle.enemy_timer.is_stopped() and battle.executed_actions == 0, "ready player has no premature enemy/action")
	_check(InputMap.action_get_events("battle_select_previous")[0].physical_keycode == KEY_UP and InputMap.action_get_events("battle_select_next")[0].physical_keycode == KEY_DOWN, "two semantic Battle direction bindings")
	_geometry(battle)

func _attack_and_menu() -> void:
	var snapshot: Dictionary = _active_snapshot()
	# Add a second legal enemy only to this local state fixture.
	var enemy: Dictionary = snapshot["actors"][3].duplicate(true)
	enemy["id"] = "MON_02_2"
	enemy["name"] = "Goblin B"
	snapshot["actors"].append(enemy)
	snapshot["turnOrderActorIds"].append(enemy["id"])
	var battle: Node = await _fixture(snapshot, _bundles(20, 1, 1))
	if battle == null:
		return
	var before: Dictionary = battle.state.to_snapshot()
	_key(KEY_UP)
	_check(battle.command_index == 3, "command wrap to Escape")
	_key(KEY_DOWN)
	_key(KEY_ENTER, true)
	_check(battle.phase == Battle.Phase.COMMAND and battle.state.to_snapshot() == before, "echo ignored at command")
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.selectable_ids() == ["MON_02_1", "MON_02_2"], "Attack uses core original enemy target order")
	_key(KEY_UP)
	_check(battle.target_index == 1 and battle.view.cursors["MON_02_2"].visible and battle.view.view_snapshot["selectedActorId"] == "MON_02_2", "target wraps and visible marker follows")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.COMMAND and battle.state.to_snapshot() == before and battle.rolls.consumed_bundles == 0, "target cancellation costs no SP/roll/turn")
	_key(KEY_ENTER)
	_key(KEY_DOWN)
	var expected: Dictionary = BattleActionExecutor.execute_skill(battle.state, _session.get_registry().get_skill("S_00"), ["MON_02_2"], BattleRolls.fixed([_bundle(1, 1)]))
	var start: float = _time
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 1 and battle.state.to_snapshot() == expected["state"].to_snapshot(), "Attack adopts exact executor state and advances once")
	_check(battle.rolls.consumed_bundles == 1 and "CRIT -" in _floating_text(battle) and battle.view.last_feedback[0]["kind"] == "damage", "actual critical damage feedback and one bundle")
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
	var battle: Node = await _fixture(snapshot, _bundles())
	var before: Dictionary = battle.state.to_snapshot()
	_skill_select(battle, "S_03")
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.diagnostic.is_empty(), "Poison Sting now enabled through ordinary menu/target path")
	_key(KEY_ESCAPE)
	for option: Dictionary in battle.skill_options():
		if option["id"] in ["S_03", "S_06", "S_07"]:
			_check(option["reason"].is_empty(), "effect skill capability enabled " + option["id"])
	_check(battle.skill_options()[0]["id"] == "S_00" and battle.skill_options()[1]["id"] == "S_01" and battle.skill_options()[-1]["text"] == "Back", "source S_00 treatment, original order, Back row")
	_skill_select(battle, "S_04")
	_check("Not enough SP" in battle.diagnostic and battle.phase == Battle.Phase.SKILL_SELECT, "insufficient SP disabled")
	_check(battle.state.to_snapshot() == before and battle.rolls.consumed_bundles == 0, "unavailable selections leave state and rolls unchanged")
	_skill_select(battle, "")
	_check(battle.phase == Battle.Phase.COMMAND, "Back row returns to command")
	_key(KEY_UP)
	_key(KEY_ENTER)
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.COMMAND, "command Attack target cancellation origin")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.COMMAND and battle.state.to_snapshot() == before, "skill cancel returns without leaving Battle")

	snapshot = _active_snapshot()
	battle = await _fixture(snapshot, _bundles())
	var guard_break: Dictionary = BattleActionExecutor.execute_skill(battle.state, _session.get_registry().get_skill("S_01"), ["MON_02_1"], BattleRolls.fixed([_bundle()]))
	_skill_select(battle, "S_01")
	_key(KEY_ENTER)
	_check(battle.state.to_snapshot() == guard_break["state"].to_snapshot() and battle.state.get_actor("PLAYER_01").current_sp == 1, "supported Guard Break single-target exact result/SP/turn")
	snapshot = _active_snapshot("PLAYER_02")
	battle = await _fixture(snapshot, _bundles())
	_skill_select(battle, "S_02")
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.selectable_ids() == ["PLAYER_01", "PLAYER_02", "PLAYER_03"], "Heal targets living allies in party order")
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_check(battle.target_index == 0, "ally target wraparound")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.SKILL_SELECT, "Heal target cancellation restores Skill menu")
	_skill_select(battle, "S_02")
	_key(KEY_ENTER)
	_check(battle.state.get_actor("PLAYER_01").current_hp == 36 and battle.state.get_actor("PLAYER_02").current_sp == 11 and battle.feedbacks[0]["value"] == 24 and battle.view.last_feedback[0]["kind"] == "heal" and _floating_text(battle).begins_with("+"), "capped ally heal, actual recovery, one SP charge")
	snapshot = _active_snapshot("PLAYER_02")
	_set_actor(snapshot, "PLAYER_02", {"currentHp": 20})
	battle = await _fixture(snapshot, _bundles())
	_skill_select(battle, "S_02")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_check(battle.state.get_actor("PLAYER_02").current_hp == 30 and battle.state.get_actor("PLAYER_02").current_sp == 11, "self chosen through ordinary ally-one Heal preserves cost")

	battle = await _fixture(snapshot, _bundles(), {"self_heal": true})
	_skill_select(battle, "S_02")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.rolls.consumed_bundles == 1 and battle.state.get_actor("PLAYER_02").current_hp == 30, "supported isolated self-target uses core immediate target")

	snapshot = _active_snapshot("PLAYER_02")
	_set_actor(snapshot, "PLAYER_02", {"currentHp": 20})
	_set_actor(snapshot, "PLAYER_03", {"currentHp": 0})
	battle = await _fixture(snapshot, _bundles())
	var expected: Dictionary = BattleActionExecutor.execute_skill(battle.state, _session.get_registry().get_skill("S_05"), ["PLAYER_01", "PLAYER_02"], BattleRolls.fixed(_bundles()))
	_skill_select(battle, "S_05")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.state.to_snapshot() == expected["state"].to_snapshot() and battle.rolls.consumed_bundles == 2 and battle.executed_actions == 1, "Group Heal immediate complete living list; dead skipped; one turn/cost")
	_check(battle.feedbacks.size() == 2 and battle.recent_messages == expected["messages"] and battle.view.actors["PLAYER_03"].defeated and is_equal_approx(battle.view.actors["PLAYER_03"].modulate.a, 0.45), "multiple heal messages ordered and defeated roster retained")

	snapshot = _active_snapshot()
	_set_actor(snapshot, "PLAYER_01", {"currentSp": 8})
	var enemy: Dictionary = snapshot["actors"][3].duplicate(true)
	enemy["id"] = "MON_02_2"
	snapshot["actors"].append(enemy)
	snapshot["turnOrderActorIds"].append(enemy["id"])
	battle = await _fixture(snapshot, _bundles())
	expected = BattleActionExecutor.execute_skill(battle.state, _session.get_registry().get_skill("S_04"), ["MON_02_1", "MON_02_2"], BattleRolls.fixed(_bundles()))
	_skill_select(battle, "S_04")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.state.to_snapshot() == expected["state"].to_snapshot() and battle.rolls.consumed_bundles == 2 and battle.state.get_actor("PLAYER_01").current_sp == 4, "Sweep immediate ordered full group, one cost and executor turn")

	battle = await _fixture(_active_snapshot(), _bundles())
	_key(KEY_ENTER)
	var actor: BattleActor = battle.state.get_actor("MON_02_1")
	actor.current_hp = 0
	battle.state = battle.state.update_actor(actor)
	before = battle.state.to_snapshot()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.COMMAND and "no longer valid" in battle.diagnostic and battle.state.to_snapshot() == before and battle.rolls.consumed_bundles == 0, "dead selected target revalidated without manufactured success")

	battle = await _fixture(_active_snapshot(), [])
	_key(KEY_ENTER)
	before = battle.state.to_snapshot()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.COMMAND and "insufficient_rolls" in battle.diagnostic and battle.state.to_snapshot() == before and battle.executed_actions == 0, "executor failure recovers command without mutation")

func _guard_and_enemies() -> void:
	var snapshot: Dictionary = _active_snapshot()
	var battle: Node = await _fixture(snapshot, _bundles())
	var expected: Dictionary = BattleActionExecutor.execute_guard(battle.state)
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_check(battle.state.to_snapshot() == expected["state"].to_snapshot() and battle.state.get_actor("PLAYER_01").is_guarding and battle.rolls.consumed_bundles == 0 and "guarding" in "\n".join(battle.view.view_snapshot["messages"]), "Guard uses core once, read-only feedback, no rolls")
	if not await _phase(battle, Battle.Phase.ENEMY_WAIT):
		return
	var before: Dictionary = battle.state.to_snapshot()
	var waiting_start: float = _time
	for index: int in range(3):
		_key(KEY_ENTER)
	_check(battle.state.to_snapshot() == before and battle.executed_actions == 1, "enemy wait ignores repeated confirm")
	await _seconds(0.12)
	_check(battle.phase == Battle.Phase.ENEMY_WAIT, "native 300 ms enemy interval not early")
	expected = BattleActionExecutor.execute_skill(battle.state, _session.get_registry().get_skill("S_00"), ["PLAYER_01"], BattleRolls.fixed([_bundle()]))
	if await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		_check(_time - waiting_start >= 0.25 and battle.executed_actions == 2 and battle.state.to_snapshot() == expected["state"].to_snapshot(), "one native enemy S_00 to first living opponent, exact executor state")
		_check("GUARD" in _floating_text(battle) and not battle.state.get_actor("PLAYER_01").is_guarding, "guard hit feedback and guard consumed by core")
		await _seconds(0.2)
		_check(battle.executed_actions == 2, "one enemy callback cannot duplicate during feedback")
	if await _phase(battle, Battle.Phase.COMMAND):
		_check(battle.state.get_active_actor().id == "PLAYER_02", "enemy completes turn exactly once")

	battle = await _fixture(_active_snapshot(), _bundles(20, 100))
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check("MISS" in _floating_text(battle) and battle.state.get_actor("MON_02_1").current_hp == 26, "miss feedback without damage")

	snapshot = _active_snapshot("MON_02_1")
	var enemy: Dictionary = snapshot["actors"][3].duplicate(true)
	enemy["id"] = "MON_02_2"
	snapshot["actors"].append(enemy)
	snapshot["turnOrderActorIds"].insert(snapshot["turnIndex"] + 1, enemy["id"])
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 0})
	battle = await _fixture(snapshot, _bundles())
	_check(battle.phase == Battle.Phase.ENEMY_WAIT, "enemy initial active starts one wait")
	if await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		_check(battle.state.get_actor("PLAYER_02").current_hp < 30 and battle.state.get_actor("PLAYER_01").current_hp == 0 and battle.executed_actions == 1, "enemy first living party target skips defeated original first actor")
	if await _phase(battle, Battle.Phase.ENEMY_WAIT):
		_check(battle.state.get_active_actor().id == "MON_02_2" and battle.enemy_timer.timeout.get_connections().size() == 1, "consecutive enemy individually schedules next 300 ms")
	if await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		_check(battle.executed_actions == 2 and battle.rolls.consumed_bundles == 2, "bounded two consecutive enemy actions")

func _bounded_log() -> void:
	var battle: Node = await _fixture(_active_snapshot(), _bundles())
	for action: int in range(6):
		if not await _phase(battle, Battle.Phase.COMMAND, 2.5):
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
	var snapshot: Dictionary = _active_snapshot()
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
	battle = await _fixture(_active_snapshot("MON_02_1"), _bundles(), {"missing_skill": "S_00"})
	if await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		_check(battle.executed_actions == 1 and battle.enemy_timer.is_stopped() and "no available action" in battle.diagnostic, "legitimate missing fallback completes one bounded no-plan turn")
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
	await _guard_and_enemies()
	await _bounded_log()
	await _results_and_lifecycle()
	await _resources()
	_check(_readiness_observations >= 3, "multiple actual Battle routes observed before unlock")
	_check(_session.get_registry().get_dataset_snapshot() == _definitions, "UI and isolated fixtures preserve actual registry definitions")
	print("Battle UI smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
