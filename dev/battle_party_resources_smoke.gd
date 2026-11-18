extends "res://dev/gameplay_loop_smoke.gd"

const Timeline = preload("res://core/battle/battle_timeline.gd")


func _execute(state: BattleState, actor_id: String, skill: Dictionary, ids: Array[String],
		pool: BattlePartyResources, seconds: float = 0.0, critical_rolls: Array[int] = [100, 100]) -> Dictionary:
	var definitions: Dictionary = BattleEffects.from_registry(_registry)
	var ready: Dictionary = state.start_turn(actor_id, definitions)
	return BattleActionExecutor.execute_skill(ready["state"], skill, ids, BattleRolls.fixed(critical_rolls), definitions, pool, seconds)


func _set_state_actor(state: BattleState, id: String, role: String, hp: float = -1.0) -> BattleState:
	var actor: BattleActor = state.get_actor(id)
	actor.sp_role = role
	if hp >= 0.0:
		actor.current_hp = hp
	return state.update_actor(actor)


func _rules() -> void:
	var attack: Dictionary = _registry.get_skill("S_00")
	var guard_break: Dictionary = _registry.get_skill("S_01")
	var state: BattleState = BattleActorFactory.assemble(_fresh_party, _registry.get_encounter("ENC_002"), _registry)["state"]
	state = _with_fixture_skills(state, "PLAYER_01", ["S_01", "S_06", "S_07"])
	state = _with_fixture_skills(state, "PLAYER_03", ["S_01"])
	for actor: BattleActor in state.living("allies"):
		state = _set_state_actor(state, actor.id, "")
	var first: String = "MON_01_1"
	var second: String = "MON_03_1"
	var pool: BattlePartyResources = BattlePartyResources.new()
	var out: Dictionary = _execute(state, "PLAYER_01", attack, [second], pool)
	_check(out["executed"] and pool.allies.sp == 0 and out["partyResources"].allies.sp == 5, "one hit awards five SP on the committed copy")
	out = _execute(out["state"], "PLAYER_02", attack, [second], out["partyResources"])
	_check(out["executed"] and out["partyResources"].allies.sp == 10, "two allies share one ten-SP pool")
	var funded: BattlePartyResources = out["partyResources"]
	var prior: BattleState = out["state"]
	var guard: BattleActor = prior.get_actor("PLAYER_03")
	var rejected: Dictionary = _execute(prior, guard.id, guard_break, ["MISSING"], funded, 10.0)
	_check(not rejected["executed"] and funded.allies.sp == 10 and funded.remaining(guard.id, "S_01", 10.0) == 0.0, "invalid target cannot debit or start cooldown")
	rejected = _execute(prior, "PLAYER_01", guard_break, [first], funded, 10.0, [])
	_check(not rejected["executed"] and rejected["reason"] == "insufficient_critical_rolls"
		and funded.allies.sp == 10 and funded.remaining("PLAYER_01", "S_01", 10.0) == 0.0, "failed resolution discards staged cost and cooldown")

	var immune_target: BattleActor = prior.get_actor(first)
	immune_target.damage_profile = {"resistances": {"fire": "null", "physical": "null"}}
	var immune_state: BattleState = prior.update_actor(immune_target)
	out = _execute(immune_state, guard.id, guard_break, [first], funded, 10.0)
	var committed: BattlePartyResources = out["partyResources"]
	_check(out["executed"] and committed.allies.sp == 0 and committed.remaining(guard.id, "S_01", 10.0) == 4.0
		and out["state"].get_actor(first).current_hp == prior.get_actor(first).current_hp, "committed immune hit spends ten and starts cooldown without damage")
	_check(committed.remaining("PLAYER_01", "S_01", 10.0) == 0.0, "another ally who owns the same skill has a separate cooldown")
	_check(committed.remaining(guard.id, "S_01", 13.9) > 0.0 and committed.remaining(guard.id, "S_01", 14.0) == 0.0, "cooldown expires after four battle seconds")
	rejected = _execute(prior, guard.id, guard_break, [first], committed, 11.0)
	_check(not rejected["executed"] and rejected["reason"] == "On cooldown"
		and committed.remaining(guard.id, "S_01", 11.0) == 3.0, "execution shares the cooldown eligibility check")
	rejected = _execute(prior, guard.id, guard_break, [first], pool)
	_check(not rejected["executed"] and rejected["reason"] == "Not enough party SP" and pool.allies.sp == 0, "execution shares the SP eligibility check")

	var sweep: Dictionary = attack.duplicate(true)
	sweep["target"] = "enemy_all"
	out = _execute(state, "PLAYER_01", sweep, [first, second], pool)
	_check(out["appliedTargetCount"] == 2 and out["partyResources"].allies.sp == 5, "multi-target normal skill awards basic SP once")
	out = _execute(state, "PLAYER_01", sweep, [first, first], pool)
	_check(out["appliedTargetCount"] == 2 and out["partyResources"].allies.sp == 5, "multiple hits on one target award basic SP once")
	var null_attack: Dictionary = attack.duplicate(true)
	null_attack["targetRow"] = "rear_preferred"
	out = _execute(immune_state, "PLAYER_01", null_attack, [first], pool)
	_check(out["executed"] and out["partyResources"].allies.sp == 0, "a normal immune hit awards no basic SP")
	out = _execute(state, guard.id, guard_break, [first], funded)
	_check(out["partyResources"].allies.sp == 0 and out["state"].get_actor(first).current_hp < state.get_actor(first).current_hp, "damaging Battle Skill gives no basic SP")
	var cap: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 99, "max": 30}})
	out = _execute(state, "PLAYER_01", attack, [second], cap)
	_check(cap.allies.sp == 30 and out["partyResources"].allies.sp == 30, "starting pool and gains obey the cap")

	var heal: Dictionary = _registry.get_skill("S_05")
	state = _set_state_actor(state, "PLAYER_02", "healer")
	out = _execute(state, "PLAYER_02", heal, ["PLAYER_01", "PLAYER_02"], funded)
	_check(out["partyResources"].allies.sp == 5, "full-HP group heal pays cost and gives no Healer SP")
	state = _set_state_actor(state, "PLAYER_01", "", 10.0)
	state = _set_state_actor(state, "PLAYER_02", "healer", 10.0)
	heal["spReward"] = {"trigger": "on_heal", "amount": 2}
	out = _execute(state, "PLAYER_02", heal, ["PLAYER_01", "PLAYER_02"], funded)
	_check(out["partyResources"].allies.sp == 8, "positive group heals give one class bonus plus the explicit reward")

	state = _set_state_actor(state, "PLAYER_01", "supporter")
	var focus: Dictionary = _registry.get_skill("S_06")
	focus["spCost"] = 10
	out = _execute(state, "PLAYER_01", focus, ["PLAYER_01"], cap)
	_check(out["partyResources"].allies.sp == 22, "debit occurs before capped Supporter and on-use gains")
	rejected = _execute(state, "PLAYER_01", focus, ["PLAYER_01"], pool)
	_check(not rejected["executed"] and pool.allies.sp == 0, "future rewards cannot fund a skill at confirmation")

	state = _set_state_actor(state, guard.id, "defender")
	out = _execute(state, second, sweep, [guard.id, guard.id], pool)
	_check(out["appliedTargetCount"] == 2 and out["partyResources"].allies.sp == 1
		and out["partyResources"].enemies.sp == 5, "both sides gain: enemy basic reward once and allied Defender once per distinct target")
	var sting: Dictionary = _registry.get_skill("S_03")
	rejected = _execute(state, second, sting, [guard.id], cap)
	_check(not rejected["executed"] and rejected["reason"] == "Not enough party SP"
		and cap.allies.sp == 30 and cap.enemies.sp == 0, "full allied pool cannot fund an enemy skill")
	var matched: BattlePartyResources = BattlePartyResources.new({
		"allies": {"starting": 10}, "enemies": {"starting": 12, "max": 10},
	})
	state = _with_fixture_skills(state, second, ["S_01"])
	var enemy_target: BattleActor = state.get_actor(first)
	enemy_target.sp_role = "defender"
	enemy_target.current_hp = 1
	state = state.update_actor(enemy_target)
	out = _execute(state, guard.id, guard_break, [first], matched, 10.0)
	var ally_paid: BattlePartyResources = out["partyResources"]
	_check(ally_paid.allies.sp == 0 and ally_paid.enemies.sp == 10 and out["state"].get_actor(first).current_hp == 0,
		"ally spends ten and the defeated Defender gain is capped on the target side")
	var rear_ally: String = "PLAYER_02"
	state = _set_state_actor(state, rear_ally, "defender")
	out = _execute(state, second, guard_break, [rear_ally], matched, 10.0)
	var enemy_paid: BattlePartyResources = out["partyResources"]
	_check(enemy_paid.enemies.sp == 0 and enemy_paid.allies.sp == 11 and matched.enemies.sp == 10 and matched.allies.sp == 10,
		"enemy spends the same ten, only allied Defender reward touches the other pool")
	_check(ally_paid.remaining(guard.id, "S_01", 10.0) == 4.0 and enemy_paid.remaining(second, "S_01", 10.0) == 4.0
		and enemy_paid.remaining(guard.id, "S_01", 10.0) == 0.0, "both sides start the same independent cooldown")
	var shielded: BattleActor = BattleEffects.apply(state.get_actor(rear_ally), BattleEffects.from_registry(_registry)["invulnerability"], rear_ally)["actor"]
	out = _execute(state.update_actor(shielded), second, guard_break, [rear_ally], matched, 10.0, [])
	_check(out["executed"] and out["hpChanges"][0]["damage"] == 0.0 and out["partyResources"].enemies.sp == 0
		and out["partyResources"].allies.sp == 10 and out["partyResources"].remaining(second, "S_01", 10.0) == 4.0,
		"blocked enemy skill pays, starts cooldown, and awards no Defender SP")

	var timeline: Timeline = Timeline.new(state.actors)
	timeline.positions[guard.id] = 98.0
	_check(timeline.advance(4.0, state.actors) == guard.id and is_equal_approx(timeline.elapsed_seconds, 0.2), "battle clock excludes unused part of crossing frame")
	timeline.apply_setback(guard.id, 50.0)
	_check(is_equal_approx(timeline.elapsed_seconds, 0.2), "setback advances no battle time")


func _open_guard_break(battle: Node) -> void:
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	var rows: Array[Dictionary] = battle.skill_options()
	var row_index: int = -1
	for index: int in range(rows.size()):
		if rows[index]["id"] == "S_01":
			row_index = index
	_check(row_index >= 0 and not rows.any(func(row: Dictionary) -> bool: return row["id"] == "S_00"),
		"equipped Guard Break is available in the menu; Attack has its own command")
	if row_index < 0:
		return
	for index: int in range(row_index):
		_key(KEY_DOWN)
	_key(KEY_ENTER)


func _capture_t02(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or index < 0 or index + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.save_png(args[index + 1].path_join("t02-" + label + ".png")) == OK, "captured " + label)


func _play_t02() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var state: BattleState = _with_fixture_skills(current_scene.state, "PLAYER_01", ["S_01"])
	state = _with_fixture_skills(state, "PLAYER_03", ["S_01"])
	var battle: Node = await _fixture(state.to_snapshot())
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	_check(battle.view.party_sp_text.text == "PARTY SP 0/30", "visible fresh shared pool")
	_open_guard_break(battle)
	_check(battle.phase == Battle.Phase.SKILL_SELECT and battle.diagnostic == "Not enough party SP"
		and battle.executed_actions == 0 and "10SP 0.0S" in battle.view.skill_rows[battle.skill_index + 1].text, "menu disables unaffordable skill and shows cost and cooldown")
	_key(KEY_ESCAPE)
	_key(KEY_UP)
	_use_attack()
	_check(battle.party_resources.allies.sp == 6 and battle.view.party_sp_text.text == "PARTY SP 6/30", "Hero attack earns basic and Supporter SP")
	if not await _phase(battle, Battle.Phase.COMMAND, 3.0):
		return
	_check(battle.state.get_active_actor().id == "PLAYER_02" and battle.party_resources.allies.sp == 6, "enemy action keeps unrelated shared SP unchanged")
	_use_attack()
	_check(battle.party_resources.allies.sp == 11, "Cleric attack funds the same pool")
	if not await _phase(battle, Battle.Phase.COMMAND):
		return
	var guard_id: String = battle.state.get_active_actor().id
	_check(guard_id == "PLAYER_03", "Guard is a different ally from both earners")
	_open_guard_break(battle)
	_check(battle.phase == Battle.Phase.TARGET_SELECT, "funded Guard Break opens existing targeting")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.SKILL_SELECT and battle.party_resources.allies.sp == 11
		and battle.party_resources.remaining(guard_id, "S_01", battle.timeline.elapsed_seconds) == 0.0, "cancel changes neither shared SP nor cooldown")
	_key(KEY_ENTER)
	var saved_pool: BattlePartyResources = battle.party_resources
	battle.party_resources = BattlePartyResources.new()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.SKILL_SELECT and "Not enough party SP" in battle.diagnostic
		and battle.party_resources.allies.sp == 0 and battle.executed_actions == 3, "target confirmation revalidates current shared SP")
	battle.party_resources = saved_pool
	_key(KEY_ENTER)
	var commit_time: float = battle.timeline.elapsed_seconds
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.party_resources.allies.sp == 1 and battle.executed_actions == 4
		and battle.party_resources.remaining(guard_id, "S_01", commit_time) == 4.0, "one targeted commit debits ten and starts a single cooldown")
	battle.feedback_timer.start(4.5)
	await _seconds(4.1)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.timeline.elapsed_seconds == commit_time
		and battle.party_resources.remaining(guard_id, "S_01", commit_time) == 4.0, "four seconds in paused presentation do not reduce cooldown")
	if not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "T02 shared SP encounter")
	if not await _move("P_BATTLE_02", true):
		return
	battle = current_scene
	_check(battle.party_resources.allies.sp == 0 and battle.party_resources.enemies.sp == 0 and battle.party_resources.remaining(guard_id, "S_01", 0.0) == 0.0
		and battle.state.party_runtime() == _session.get_party_snapshot(), "normal reentry resets party SP and cooldowns while keeping committed HP")

	# A scoped speed fixture reaches the Guard's next menu before the four-second cooldown.
	var snapshot: Dictionary = _with_fixture_skills(battle.state, guard_id, ["S_01"]).to_snapshot()
	_set_actor(snapshot, guard_id, {"speed": 200.0})
	battle = await _fixture(snapshot)
	battle.party_resources = BattlePartyResources.new({"allies": {"starting": 20}})
	if not await _phase(battle, Battle.Phase.COMMAND, 6.0):
		return
	_open_guard_break(battle)
	_key(KEY_ENTER)
	commit_time = battle.timeline.elapsed_seconds
	if not await _phase(battle, Battle.Phase.COMMAND, 5.0):
		return
	_open_guard_break(battle)
	var remaining: float = battle.party_resources.remaining(guard_id, "S_01", battle.timeline.elapsed_seconds)
	_check(battle.phase == Battle.Phase.SKILL_SELECT and is_equal_approx(remaining, 1.5)
		and "10SP 1.5S" in battle.view.skill_rows[battle.skill_index + 1].text and "On cooldown" in battle.view.hint_label.text, "cooldown disables the row and displays remaining battle seconds")
	await _capture_t02("cooldown")
	await _seconds(4.05)
	_check(battle.party_resources.remaining(guard_id, "S_01", battle.timeline.elapsed_seconds) == remaining
		and battle.party_resources.allies.sp == 10 and battle.executed_actions == 1, "four seconds in the command menu consume no cooldown time")
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_check(battle.party_resources.allies.sp == 10 and battle.executed_actions == 2, "Wait spends and earns nothing")
	if not await _phase(battle, Battle.Phase.COMMAND, 5.0):
		return
	_check(battle.party_resources.remaining(guard_id, "S_01", battle.timeline.elapsed_seconds) > 0.0,
		"one second of advancing time leaves the cooldown active")
	_key(KEY_UP)
	_key(KEY_ENTER)
	if not await _phase(battle, Battle.Phase.COMMAND, 5.0):
		return
	_check(battle.timeline.elapsed_seconds - commit_time >= 4.0 and battle.party_resources.remaining(guard_id, "S_01", battle.timeline.elapsed_seconds) == 0.0,
		"progressing battle time clears the cooldown")
	_open_guard_break(battle)
	_check(battle.phase == Battle.Phase.TARGET_SELECT, "same Guard Break can be selected again after cooldown")
	await _capture_t02("ready")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	await _scene("FieldScene")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"])})
	_rules()
	await _play_t02()
	print("T02 party resources smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)

