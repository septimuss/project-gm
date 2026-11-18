extends "res://dev/gameplay_loop_smoke.gd"

const Timeline = preload("res://core/battle/battle_timeline.gd")


func _actor(id: String, speed: float, kind: String = "player") -> BattleActor:
	var actor: BattleActor = BattleActor.new()
	actor.id = id
	actor.kind = kind
	actor.current_hp = 1.0
	actor.speed = speed
	return actor


func _check_rules() -> void:
	var actors: Array[BattleActor] = [_actor("slow", 50), _actor("normal", 100), _actor("fast", 200), _actor("stopped", 0)]
	var timeline: Timeline = Timeline.new(actors)
	_check(timeline.advance(1.0, actors).is_empty(), "no crossing in one second from zero")
	_check(timeline.positions == {"slow": 5.0, "normal": 10.0, "fast": 20.0, "stopped": 0.0}, "speeds 50/100/200/0 cover 5/10/20/0")
	var small: Timeline = Timeline.new(actors)
	timeline.positions["normal"] = 91.0
	timeline.positions["fast"] = 80.0
	small.positions.assign(timeline.positions)
	_check(timeline.advance(2.0, actors) == "normal", "earlier crossing wins within the same frame despite lower speed")
	var winner: String = ""
	for index: int in range(20):
		winner = small.advance(0.05, actors)
		if not winner.is_empty():
			break
	_check(winner == "normal" and is_equal_approx(small.positions["fast"], timeline.positions["fast"]), "subdivided update stops at same crossing")
	timeline.positions["normal"] = 90.0
	timeline.positions["fast"] = 80.0
	small.positions.assign(timeline.positions)
	_check(timeline.advance(1.0, actors) == "fast", "exact tie gives faster actor priority")
	for index: int in range(20):
		winner = small.advance(0.05, actors)
	_check(winner == "fast", "exact crossing tie survives subdivided updates")
	timeline.apply_setback("fast", 50.0)
	_check(timeline.advance(0.0, actors) == "normal" and timeline.positions["fast"] == 50.0, "tied actor keeps 100 and acts without time advancing")
	actors[1].current_hp = 0
	_check(timeline.advance(0.0, actors).is_empty() and timeline.positions["normal"] == 100.0, "defeated ready actor is skipped")
	timeline.apply_setback("normal", 200.0)
	_check(timeline.positions["normal"] == 0.0, "setback clamps to zero")

	actors = [_actor("slot_3", 100), _actor("slot_4", 100), _actor("slot_5", 100), _actor("slot_6", 100),
		_actor("slot_1", 100), _actor("slot_2", 100), _actor("enemy_3", 100, "monster")]
	timeline = Timeline.new(actors)
	_check(timeline.advance(10.0, actors) == "slot_1", "row-major slot 1 wins before slot 2 and other slots")
	timeline.apply_setback("slot_1", 20.0)
	_check(timeline.advance(0.0, actors) == "slot_2" and timeline.positions["slot_1"] == 80.0, "slot 2 is still ready; Wait uses 20 nodes")
	timeline.apply_setback("slot_2", 20.0)
	_check(timeline.advance(0.0, actors) == "slot_3", "opposite-side equal slot keeps stable encounter order")
	timeline.apply_setback("slot_3", 50.0)
	_check(timeline.advance(0.0, actors) == "enemy_3", "opposite-side ready actor remains at 100")


func _capture_timeline(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or index < 0 or index + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.save_png(args[index + 1].path_join("t01-" + label + ".png")) == OK, "captured rendered " + label)


func _normal_timeline() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var battle: Node = current_scene
	_check(battle.phase == Battle.Phase.ADVANCING and battle.timeline.positions.values().max() < 2.0, "normal encounter begins with fresh positions")
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	var actor_id: String = battle.state.get_active_actor().id
	var ready_positions: Dictionary = battle.timeline.positions.duplicate()
	_check(actor_id == "PLAYER_01" and ready_positions[actor_id] == 100.0
		and battle.view.view_snapshot["activeActorId"] == actor_id and battle.view.actors[actor_id].active, "local progress and active highlight agree")
	_check(battle.view.menu_rows[0].text == "  ATTACK" and battle.view.menu_rows[1].text == "  BATTLE SKILL"
		and battle.view.menu_rows[2].text == "  WAIT", "native menu shows Attack, Battle Skill, and Wait")
	await _capture_timeline("command")
	await _seconds(0.16)
	_check(battle.timeline.positions == ready_positions, "command selection pauses timeline")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.SKILL_SELECT and battle.skill_options().size() > 1, "Battle Skill opens existing skill list")
	_key(KEY_ESCAPE)
	_key(KEY_UP)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.view.view_snapshot["cursorIds"] == ["MON_02_1"], "Attack opens original targeting cursor")
	await _seconds(0.16)
	_check(battle.timeline.positions == ready_positions, "target selection pauses timeline")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.COMMAND and battle.timeline.positions == ready_positions and battle.executed_actions == 0,
		"target cancellation returns to menu without resolving")
	var party: Array[Dictionary] = battle.state.party_runtime()
	_key(KEY_UP)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 1 and battle.state.party_runtime() == party
		and battle.state.get_actor("MON_02_1").current_hp == 26 and battle.rolls.consumed_bundles == 0,
		"Wait uses no target, damage, SP, or combat rolls and repeated confirm is ignored")
	await _seconds(0.2)
	_check(battle.timeline.positions == ready_positions, "Wait presentation pauses timeline")
	if not await _phase(battle, Battle.Phase.ENEMY_WAIT):
		return
	_check(battle.timeline.positions[actor_id] == 80.0 and battle.timeline.positions["MON_02_1"] == 100.0,
		"Wait applies exactly 20 nodes and tied enemy starts immediately without catch-up")
	if not await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		return
	var enemy_positions: Dictionary = battle.timeline.positions.duplicate()
	_check(battle.executed_actions == 2 and battle.view.view_snapshot["activeActorId"] == "MON_02_1" and battle.view.is_presenting(),
		"existing enemy AI resolves once and plays feedback")
	await _capture_timeline("enemy-action")
	await _seconds(0.83)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.timeline.positions == enemy_positions and battle.view.is_presenting(),
		"timeline stays paused through the full enemy feedback tween")
	if not await _phase(battle, Battle.Phase.COMMAND):
		return
	_check(battle.timeline.positions[actor_id] == 80.0 and battle.timeline.positions["MON_02_1"] == 50.0,
		"enemy applies its delay once while tied allies remain ready without catch-up")
	actor_id = battle.state.get_active_actor().id
	var runtime: BattleActor = battle.state.get_actor(actor_id)
	var before_positions: Dictionary = battle.timeline.positions.duplicate()
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 3 and battle.rolls.consumed_bundles == 0
		and battle.state.get_actor(actor_id).current_sp == runtime.current_sp, "Attack resolves once without rolls or SP cost")
	_check(battle.timeline.positions == before_positions, "Attack presentation leaves positions at the crossing")
	await _capture_timeline("attack")
	var end: float = _time + 2.0
	while battle.phase == Battle.Phase.ACTION_FEEDBACK and _time < end:
		await process_frame
	_check(battle.timeline.positions[actor_id] == 50.0, "Attack applies exactly 50 nodes when feedback finishes")
	if not await _play_victory(battle, false):
		return
	await _capture_timeline("victory")
	await _confirm_victory(battle, "T01 real timeline encounter")
	if not await _move("P_BATTLE_02", true):
		return
	battle = current_scene
	_check(battle.phase == Battle.Phase.ADVANCING and battle.turn_number == 0 and battle.executed_actions == 0
		and battle.timeline.positions.values().max() < 2.0 and battle.view.view_snapshot["activeActorId"].is_empty(),
		"next normal encounter initializes a fresh timeline")
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	battle.state = _with_fixture_skills(battle.state, "PLAYER_01", ["S_06"])
	_skill(battle, "S_06")
	var hero: BattleActor = battle.state.get_actor("PLAYER_01")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == 1
		and hero.active_effects.size() == 1 and hero.active_effects[0]["effectId"] == "attack_up"
		and hero.active_effects[0]["remainingTurns"] == 2, "Battle Skill executes Focus and ages its status once")
	var snapshot: Dictionary = battle.state.to_snapshot()
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] == "player":
			actor["currentHp"] = 1 if actor["id"] == "PLAYER_01" else 0
		else:
			actor["speed"] = 200.0
	battle = await _fixture(snapshot)
	if not await _phase(battle, Battle.Phase.RESULT, 7.0):
		return
	_check(battle.state.get_result() == "defeat" and battle.executed_actions == 1, "scoped fast enemy fixture reaches defeat through real AI and damage")
	_key(KEY_ENTER)
	if await _scene("TitleScene"):
		_check(not _session.has_game() and not _router.has_active_battle(), "confirmed defeat returns to Title and clears the entry")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"]), "currentSp": int(definition["stats"]["maxSp"])})
	_check_rules()
	await _normal_timeline()
	print("T01 timeline smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)

