extends "res://dev/battle_element_smoke.gd"


func _hp(state: BattleState, id: String, value: float) -> BattleState:
	var actor: BattleActor = state.get_actor(id)
	actor.stats["maxHp"] = maxi(int(actor.stats["maxHp"]), ceili(value))
	actor.current_hp = value
	return state.update_actor(actor)


func _follow_up_state() -> BattleState:
	var state: BattleState = BattleActorFactory.assemble(_fresh_party, _registry.get_encounter("ENC_002"), _registry)["state"]
	state = _hp(state, "MON_01_1", 100)
	state = _hp(state, "MON_03_1", 100)
	return _marked(state, "MON_03_1")


func _marked(state: BattleState, id: String) -> BattleState:
	var actor: BattleActor = state.get_actor(id)
	actor.element = "fire"
	actor.element_stacks = 2
	return state.update_actor(actor)


func _follow_up_rules() -> void:
	_element_defs = BattleEffects.from_registry(_registry)
	var hero: String = "PLAYER_01"
	var cleric: String = "PLAYER_02"
	var guard: String = "PLAYER_03"
	var front: String = "MON_03_1"
	var skills: Dictionary = BattleEnemyAi.from_registry(_registry)["skills"]
	var pool: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 7}})
	var state: BattleState = _follow_up_state()
	var added: BattleActor = state.get_actor(hero)
	added = _apply_effect(added, "attack_up", hero)
	state = state.update_actor(added)
	var mark: Dictionary = skills["S_09"].duplicate(true)
	mark["spCost"] = 2
	var start: Dictionary = _execute(state, guard, mark, [front], pool, 7.0)
	var events: Array[Dictionary] = start["events"]
	var balance: BattlePartyResources = start["partyResources"]
	_check(start["action"]["actorId"] == guard and start["action"]["skillId"] == "S_09"
		and start["action"]["actionKind"] == "turn", "initiating action preserves actor, skill and kind")
	_check(events.size() == 2 and events[0]["event"] == "repulsion" and events[0]["removedStacks"] == 2
		and events[1]["event"] == "hp_loss" and events[1]["amount"] == 19.0, "resolved repulsion and actual HP loss are emitted in order")
	_check(balance.allies.sp == 5 and balance.remaining(guard, "S_09", 7.0) == 4.0 and pool.allies.sp == 7,
		"initiating cost and cooldown commit once")
	var sequence: BattleFollowUpSequence = BattleFollowUpSequence.new(skills, _element_defs, 7.0)
	sequence.observe(events, balance)
	var first: Dictionary = sequence.resolve_next(start["state"], balance, BattleRolls.fixed([100, 100]))
	_check(first["action"]["actorId"] == hero and first["action"]["actionKind"] == "follow_up"
		and first["action"]["skillId"] == "S_11" and first["state"].get_active_actor().id == guard
		and _effect(first["state"].get_actor(hero), "attack_up")["remainingTurns"] == 3,
		"first follow-up uses its own actor and does not complete a turn or age the actor's buff")
	balance = first["partyResources"]
	_check(balance.allies.sp == 6 and balance.remaining(hero, "S_11", 7.0) == 10.0, "follow-up costs zero SP and grants the existing Supporter bonus")
	sequence.observe(first["events"], balance)
	var second: Dictionary = sequence.resolve_next(first["state"], balance, BattleRolls.fixed([100, 100]))
	_check(second["action"]["actorId"] == cleric and second["events"][0]["event"] == "hp_loss"
		and second["events"][0]["actionKind"] == "follow_up" and second["events"][0]["skillId"] == "S_12"
		and second["partyResources"].allies.sp == 6 and second["partyResources"].remaining(cleric, "S_12", 7.0) == 10.0,
		"positive loss from A triggers B with a separate cooldown and no basic SP")

	var immune_state: BattleState = _with_profile(first["state"], front, {"resistances": {"electric": "null"}})
	var blocked: Dictionary = BattleActionExecutor.execute_skill(immune_state, skills["S_11"], [front], null, _element_defs, pool, 7.0, hero)
	_check(blocked["executed"] and blocked["events"].is_empty() and blocked["hpChanges"][0]["immunityReason"] == "null_resistance",
		"committed zero-damage hit emits no positive loss event")
	sequence = BattleFollowUpSequence.new(skills, _element_defs, 7.0)
	sequence.observe(blocked["events"], blocked["partyResources"])
	_check(sequence.resolve_next(blocked["state"], blocked["partyResources"], BattleRolls.fixed([100, 100])).is_empty(), "zero loss cannot trigger Echo Strike")
	sequence.observe(events, blocked["partyResources"])
	_check(sequence.resolve_next(start["state"], pool, BattleRolls.fixed([100, 100])).is_empty(), "matching event during cooldown is discarded at observation")
	sequence = BattleFollowUpSequence.new(skills, _element_defs, 17.0)
	_check(blocked["partyResources"].remaining(hero, "S_11", 17.0) == 0.0
		and sequence.resolve_next(start["state"], blocked["partyResources"], BattleRolls.fixed([100, 100])).is_empty(), "cooldown expiry does not replay an old event")
	for variant: String in ["defeated", "stunned", "no_target"]:
		var live: BattleState = start["state"]
		if variant == "defeated":
			live = _hp(live, hero, 0)
		elif variant == "stunned":
			live = live.update_actor(_apply_effect(live.get_actor(hero), "shock", front, 7.0))
		else:
			live = _hp(_hp(live, front, 0), "MON_01_1", 0)
		sequence = BattleFollowUpSequence.new(skills, _element_defs, 7.0)
		sequence.observe(events, pool)
		_check(sequence.resolve_next(live, pool, BattleRolls.fixed([100, 100])).is_empty() and pool.remaining(hero, "S_11", 7.0) == 0.0,
			"queued " + variant + " candidate skips with no cooldown")
	_follow_up_priority(skills, pool)
	_zero_cooldown_cycle(skills, pool)


func _follow_up_priority(base: Dictionary, pool: BattlePartyResources) -> void:
	var hero: String = "PLAYER_01"
	var cleric: String = "PLAYER_02"
	var guard: String = "PLAYER_03"
	var front: String = "MON_03_1"
	var skills: Dictionary = base.duplicate(true)
	skills["S_12"]["followUp"] = skills["S_11"]["followUp"].duplicate(true)
	skills["S_13"] = {"id": "S_13", "name": "Chain Heal", "skillType": "follow_up", "effectKind": "heal", "target": "self",
		"power": 3, "spCost": 0, "cooldownSeconds": 0,
		"followUp": {"event": "hp_loss", "subject": "source", "relation": "ally", "skillId": "S_12"}}
	var state: BattleState = _follow_up_state()
	var healer: BattleActor = state.get_actor(guard)
	healer.follow_up_skill_id = "S_13"
	healer.current_hp = 30.0
	healer.speed = 200.0
	state = state.update_actor(healer)
	var effects: Dictionary = _element_defs
	for slowed: bool in [false, true]:
		var caster: BattleActor = state.get_actor(cleric)
		caster.speed = 120.0
		if slowed:
			caster = _apply_effect(caster, "freeze", hero)
		var staged: BattleState = state.update_actor(caster)
		var start: Dictionary = _execute(staged, guard, skills["S_09"], [front], pool)
		var sequence: BattleFollowUpSequence = BattleFollowUpSequence.new(skills, effects, 0)
		sequence.observe(start["events"], start["partyResources"])
		var first: Dictionary = sequence.resolve_next(start["state"], start["partyResources"], BattleRolls.fixed([100, 100]))
		var expected: String = hero if slowed else cleric
		_check(first["action"]["actorId"] == expected, "effective speed orders same-event actors")
		sequence.observe(first["events"], first["partyResources"])
		var second: Dictionary = sequence.resolve_next(first["state"], first["partyResources"], BattleRolls.fixed([100, 100]))
		_check(second["action"]["actorId"] == (cleric if slowed else hero),
			"older event candidates finish before a faster actor queued by the first follow-up")
		sequence.observe(second["events"], second["partyResources"])
		var third: Dictionary = sequence.resolve_next(second["state"], second["partyResources"], BattleRolls.fixed([100, 100]))
		_check(third["action"]["actorId"] == guard and third["state"].get_actor(guard).current_hp == 33.0,
			"initiating actor can follow up through a later event")
	var tie: Dictionary = _execute(state, guard, skills["S_09"], [front], pool)
	var tied: BattleFollowUpSequence = BattleFollowUpSequence.new(skills, effects, 0)
	tied.observe(tie["events"], tie["partyResources"])
	_check(tied.resolve_next(tie["state"], tie["partyResources"], BattleRolls.fixed([100, 100]))["action"]["actorId"] == hero, "equal speed uses lower formation slot")
	var slime: String = "MON_01_1"
	var enemy: BattleActor = state.get_actor(slime)
	enemy.follow_up_skill_id = "S_14"
	var mirror: Dictionary = skills["S_11"].duplicate(true)
	mirror["id"] = "S_14"
	mirror["followUp"]["relation"] = "any"
	skills["S_14"] = mirror
	var cross_side: Dictionary = _execute(state.update_actor(enemy), guard, skills["S_09"], [front], pool)
	tied = BattleFollowUpSequence.new(skills, effects, 0)
	tied.observe(cross_side["events"], cross_side["partyResources"])
	var earlier: Dictionary = tied.resolve_next(cross_side["state"], cross_side["partyResources"], BattleRolls.fixed([100, 100]))
	var later: Dictionary = tied.resolve_next(earlier["state"], earlier["partyResources"], BattleRolls.fixed([100, 100]))
	_check(earlier["action"]["actorId"] == hero and later["action"]["actorId"] == slime,
		"equal speed and equal opposite-side slot use stable encounter order")

	skills["S_12"] = base["S_12"]
	var lethal_state: BattleState = _hp(_hp(state, front, 20), slime, 2)
	var lethal: Dictionary = _execute(lethal_state, guard, skills["S_09"], [front], pool)
	var terminal_sequence: BattleFollowUpSequence = BattleFollowUpSequence.new(skills, effects, 0)
	terminal_sequence.observe(lethal["events"], lethal["partyResources"])
	for index: int in range(2):
		lethal = terminal_sequence.resolve_next(lethal["state"], lethal["partyResources"], BattleRolls.fixed([100, 100]))
		terminal_sequence.observe(lethal["events"], lethal["partyResources"])
	_check(lethal["state"].get_result() == "victory", "second follow-up defeats the last enemy")
	var heal_after_lethal: Dictionary = terminal_sequence.resolve_next(lethal["state"], lethal["partyResources"], BattleRolls.fixed([100, 100]))
	_check(heal_after_lethal["executed"] and heal_after_lethal["action"]["actorId"] == guard
		and heal_after_lethal["state"].get_actor(guard).current_hp == 33.0,
		"a queued follow-up with a legal self target still commits before terminal settlement")

	var immune_state: BattleState = _with_profile(state, front, {"resistances": {"water": "null"}})
	var no_loss: Dictionary = _execute(immune_state, guard, skills["S_09"], [front], pool)
	_check(no_loss["events"].size() == 1 and no_loss["events"][0]["event"] == "repulsion", "immune reaction still emits repulsion after consuming stacks")


func _zero_cooldown_cycle(base: Dictionary, pool: BattlePartyResources) -> void:
	var hero: String = "PLAYER_01"
	var cleric: String = "PLAYER_02"
	var guard: String = "PLAYER_03"
	var front: String = "MON_03_1"
	var skills: Dictionary = base.duplicate(true)
	skills["S_11"]["cooldownSeconds"] = 0
	skills["S_12"]["cooldownSeconds"] = 0
	skills["S_11"]["appliedElement"] = "fire"
	skills["S_12"]["appliedElement"] = "electric"
	var state: BattleState = _follow_up_state()
	var balance: BattlePartyResources = pool
	for cycle: int in range(2):
		var start: Dictionary = _execute(_marked(state, front), guard, skills["S_09"], [front], balance, 5.0 * cycle)
		var sequence: BattleFollowUpSequence = BattleFollowUpSequence.new(skills, _element_defs, 5.0 * cycle)
		sequence.observe(start["events"], start["partyResources"])
		var first: Dictionary = sequence.resolve_next(start["state"], start["partyResources"], BattleRolls.fixed([100, 100]))
		_check(first["action"]["actorId"] == hero, "hero can commit in an independent zero-cooldown sequence")
		sequence.observe(first["events"], first["partyResources"])
		var second: Dictionary = sequence.resolve_next(first["state"], first["partyResources"], BattleRolls.fixed([100, 100]))
		_check(second["action"]["actorId"] == cleric and second["events"].any(func(event: Dictionary) -> bool: return event["event"] == "repulsion"),
			"B creates a new repulsion that would otherwise match A")
		state = second["state"]
		balance = second["partyResources"]
		sequence.observe(second["events"], balance)
		_check(sequence.resolve_next(state, balance, BattleRolls.fixed([100, 100])).is_empty(), "zero-cooldown cycle cannot activate A twice")


func _follow_up_capture(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or index < 0 or index + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.save_png(args[index + 1].path_join("t05-" + label + ".png")) == OK, "captured " + label)


func _play_follow_ups() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var battle: Node = await _fixture()
	if not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "T05 ordinary encounter route")
	if not await _move("P_BATTLE_02", true):
		return
	battle = await _fixture()
	if not await _wait_for_guard(battle):
		return
	_skill(battle, "S_08", "MON_03_1")
	if not await _wait_for_guard(battle):
		return
	_key(KEY_UP)
	_key(KEY_ENTER)
	if not await _wait_for_guard(battle):
		return
	_skill(battle, "S_08", "MON_03_1")
	if not await _wait_for_guard(battle):
		return
	var before_count: int = battle.executed_actions
	var now: float = battle.timeline.elapsed_seconds
	var guard: String = "PLAYER_03"
	var slime: String = "MON_01_1"
	var hornet: String = "MON_03_1"
	# Isolate a lethal second follow-up and a periodic tick due at the current time.
	var target: BattleActor = _hp(battle.state, slime, 2).get_actor(slime)
	target = _apply_effect(target, "ignite", guard, now - 1.0)
	battle.state = battle.state.update_actor(target)
	battle.timeline.positions["PLAYER_01"] = 100.0
	var positions: Dictionary = battle.timeline.positions.duplicate()
	var sp: int = battle.party_resources.allies.sp
	_skill(battle, "S_09", hornet)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.executed_actions == before_count + 1
		and battle.executed_follow_ups == 0 and battle.state.get_actor(hornet).current_hp == 1
		and is_equal_approx(battle.party_resources.remaining(guard, "S_09", now), 4.0), "normal T04 repulsion commits before follow-up presentation")
	for expected: int in [1, 2]:
		var end: float = _time + 3.0
		_key(KEY_ENTER)
		while battle.executed_follow_ups < expected and _time < end:
			_key(KEY_ENTER, true)
			await process_frame
		var action: Dictionary = battle._view_event.get("action", {})
		var id: String = "S_11" if expected == 1 else "S_12"
		_check(battle.executed_follow_ups == expected and action.get("skillId") == id and battle.phase == Battle.Phase.ACTION_FEEDBACK
			and battle.timeline.elapsed_seconds == now and battle.timeline.positions == positions
			and battle.executed_actions == before_count + 1 and battle.party_resources.allies.sp == sp + 1
			and is_equal_approx(battle.party_resources.remaining(action.get("actorId", ""), id, now), 10.0),
			"real presentation holds time, cooldowns, timelines and command turns during " + id)
		_check(battle.view.last_feedback[0]["kind"] == "follow_up", "follow-up skill is visible")
		await _follow_up_capture(id)
	_check(battle.state.get_result() == "victory" and battle.phase == Battle.Phase.ACTION_FEEDBACK
		and battle.state.get_actor(slime).current_hp == 0 and battle.state.get_actor(hornet).current_hp == 0
		and battle.feedbacks[1]["value"] == 2 and not _effect(battle.state.get_actor(slime), "ignite").is_empty(),
		"lethal follow-up reports actual loss, early result stays hidden, ready actor and due Ignite did not interrupt")
	if not await _phase(battle, Battle.Phase.RESULT):
		return
	_check(battle.timeline.positions[guard] == 80.0 and battle.timeline.positions["PLAYER_01"] == 100.0
		and battle.executed_follow_ups == 2 and battle.timeline.elapsed_seconds == now, "only the initiating actor receives one normal setback before result")
	await _confirm_victory(battle, "T05 two follow-ups and result")
	await _follow_up_capture("field")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"])})
	_follow_up_rules()
	await _play_follow_ups()
	print("T05 follow-up smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)

