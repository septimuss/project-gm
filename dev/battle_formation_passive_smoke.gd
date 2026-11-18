extends "res://dev/battle_follow_up_smoke.gd"

class MovementFixture extends LocalFixture:
	func _publish_action(output: Dictionary) -> Array[Dictionary]:
		if output.get("action", {}).get("skillId", "") == "S_09":
			output["timelineMoves"] = [{"actorId": "PLAYER_02", "delta": -30.0}]
		return super._publish_action(output)


func _passive_rules() -> void:
	var state: BattleState = BattleActorFactory.assemble(_fresh_party, _registry.get_encounter("ENC_002"), _registry)["state"]
	var hero: String = "PLAYER_01"
	var cleric: String = "PLAYER_02"
	var guard: String = "PLAYER_03"
	var slime: String = "MON_01_1"
	var hornet: String = "MON_03_1"
	var recipient: BattleActor = state.get_actor(guard)
	var original: Dictionary = recipient.to_snapshot()
	_check(state.formation.slot_id(hero) == 3 and state.formation.slot_id(guard) == 5
		and state.formation_stats(recipient) == {"def": 10.0}, "authored slots and Defender qualify for exactly ten DEF")
	for index: int in range(5):
		_check(state.formation_stats(state.get_actor(guard)) == {"def": 10.0}, "formation recalculation is idempotent")
	_check(state.get_actor(guard).to_snapshot() == original, "base stats, maximum HP, and current HP remain isolated")
	var source: BattleActor = state.get_actor(hero)
	source.formation_passive["recipientSlots"].append(4)
	var wrong_class: BattleState = state.update_actor(source)
	_check(state.formation_stats(state.get_actor(cleric)).is_empty()
		and wrong_class.formation_stats(wrong_class.get_actor(cleric)).is_empty()
		and state.formation_stats(state.get_actor(hornet)).is_empty(), "slot, class and side filters exclude ineligible recipients")
	source.formation_passive["sourceSlots"] = [1]
	var wrong_slot: BattleState = state.update_actor(source)
	_check(wrong_slot.formation_stats(wrong_slot.get_actor(guard)).is_empty(), "source must occupy its configured slot")
	var extra: BattleActor = state.get_actor(cleric)
	extra.formation_passive = {"sourceSlots":[4], "recipientSlots":[5], "stat":"def", "amount":5}
	var two: BattleState = state.update_actor(extra)
	var remaining: BattleState = _hp(two, hero, 0)
	_check(two.formation_stats(two.get_actor(guard)) == {"def": 15.0}
		and remaining.formation_stats(remaining.get_actor(guard)) == {"def": 5.0}
		and remaining.get_actor(guard).to_snapshot() == original, "defeat removes only the downed source's contribution and leaves HP intact")

	state = _hp(state, guard, 200.0)
	recipient = state.get_actor(guard)
	recipient.stats["def"] = 0
	state = state.update_actor(recipient)
	var enemy: BattleActor = state.get_actor(slime)
	enemy.stats["atk"] = 100
	state = state.update_actor(enemy)
	var attack: Dictionary = _registry.get_skill("S_00")
	var pool: BattlePartyResources = BattlePartyResources.new()
	var with_source: Dictionary = _execute(state, slime, attack, [guard], pool)
	var without_source: Dictionary = _execute(_hp(state, hero, 0), slime, attack, [guard], pool)
	_check(with_source["hpChanges"][0]["damage"] == 90.0 and without_source["hpChanges"][0]["damage"] == 100.0,
		"same real T03 hit changes from 90 to 100 after source defeat")
	var sweep: Dictionary = attack.duplicate(true)
	sweep["target"] = "enemy_all"
	var multi: Dictionary = _execute(state, slime, sweep, [hero, guard], pool)
	_check(multi["state"].get_actor(hero).current_hp == 0 and multi["hpChanges"][1]["damage"] == 100.0,
		"later target in the same skill reads the loss of the source before calculating damage")

	var skills: Dictionary = BattleEnemyAi.from_registry(_registry)["skills"]
	var counter: Dictionary = skills["S_11"].duplicate(true)
	counter["followUp"] = {"event":"hp_loss", "subject":"source", "relation":"ally", "skillId":"S_00"}
	counter["targetRow"] = "front_only"
	counter["power"] = 100
	skills["S_11"] = counter
	var reactor: BattleActor = state.get_actor(hornet)
	reactor.stats["atk"] = 100
	reactor.follow_up_skill_id = "S_11"
	var first: Dictionary = _execute(state.update_actor(reactor), slime, attack, [hero], pool)
	var sequence: BattleFollowUpSequence = BattleFollowUpSequence.new(skills, BattleEffects.from_registry(_registry), 0.0)
	sequence.observe(first["events"], first["partyResources"])
	var follow: Dictionary = sequence.resolve_next(first["state"], first["partyResources"], null)
	_check(follow["action"]["actorId"] == hornet and follow["action"]["targetIds"] == [guard]
		and follow["hpChanges"][0]["damage"] == 100.0, "a queued T05 hit also reads the updated DEF after source defeat")


func _movement_battle(snapshot: Dictionary) -> Node:
	var packed: PackedScene = load("res://scenes/battle/battle_scene.tscn")
	var instance: Node = packed.instantiate()
	instance.set_script(MovementFixture)
	instance.set_meta("snapshot", snapshot)
	var fixture: PackedScene = PackedScene.new()
	_check(fixture.pack(instance) == OK, "pack isolated movement fixture")
	instance.free()
	_check(change_scene_to_packed(fixture) == OK, "open movement fixture using the current route context")
	if not await _scene("BattleScene"):
		return null
	return current_scene


func _play_sweep(normal: BattleState, survivor: String, defeated: String) -> void:
	var staged: BattleState = _hp(_hp(normal, survivor, 200), defeated, 1)
	var victim: BattleActor = staged.get_actor(defeated)
	victim.stats["def"] = 0
	var snapshot: Dictionary = staged.update_actor(victim).to_snapshot()
	var battle: Node = await _fixture(snapshot)
	if battle == null or not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	var sweep: Dictionary = _registry.get_skill("S_04")
	var hero: String = "PLAYER_01"
	_check(battle.state.get_active_actor().id == hero and float(sweep.get("timelineShift", 0.0)) < 0.0,
		"Hero can use Sweep with its authored timeline shift")
	battle.party_resources.sp = BattlePartyResources.skill_cost(sweep)
	battle.timeline.positions[survivor] = 85.0
	battle.timeline.positions[defeated] = 80.0
	battle._refresh()
	_skill(battle, "S_04")
	var after: float = clampf(85.0 + float(sweep["timelineShift"]), 0.0, 100.0)
	var expected: Array[Dictionary] = [{"actorId": survivor, "before": 85.0, "after": after}]
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle._view_event.get("timelineMoves", []) == expected
		and battle.timeline.positions[survivor] == after and battle.timeline.positions[defeated] == 80.0
		and battle.state.get_actor(defeated).current_hp == 0.0,
		"Sweep moves the surviving enemy from the real skill data and skips the defeated enemy")
	var marker: Node2D = battle.view.actors[survivor]
	_check(marker.timeline_position == 85.0, "Sweep marker starts at its original position")
	await _seconds(0.50)
	_check(marker.timeline_position < 85.0 and marker.timeline_position > after and battle.view.is_presenting(),
		"Sweep animates the target marker between the committed endpoints")
	await _passive_capture("sweep")


func _passive_capture(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or index < 0 or index + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.save_png(args[index + 1].path_join("t06-" + label + ".png")) == OK, "captured " + label)


func _play_passives() -> void:
	_element_defs = BattleEffects.from_registry(_registry)
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var battle: Node = await _fixture()
	if not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "T06 ordinary encounter route")
	if not await _move("P_BATTLE_02", true):
		return
	var normal: BattleState = current_scene.state
	var hero: String = "PLAYER_01"
	var cleric: String = "PLAYER_02"
	var guard: String = "PLAYER_03"
	var slime: String = "MON_01_1"
	var hornet: String = "MON_03_1"
	await _play_sweep(normal, hornet, slime)
	battle = await _fixture(_hp(normal, hero, 1).to_snapshot())
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	_check(battle.view.actors[guard].formation_text.visible and battle.view.actors[guard].formation_text.text == "FORM DEF +10"
		and battle.view.view_snapshot["activeActorId"] == hero and battle.view.party_sp_text.text == "PARTY SP 0/30", "formation badge is separate from active cursor and party SP")
	await _passive_capture("formation_active")
	_key(KEY_UP)
	_key(KEY_ENTER)
	if not await _phase(battle, Battle.Phase.COMMAND, 4.0):
		return
	_check(battle.state.get_actor(hero).current_hp == 0.0 and not battle.view.actors[guard].formation_text.visible
		and battle.view.actors[guard].effect_ids.is_empty(), "real enemy defeat removes the formation badge and does not create a timed effect")
	await _passive_capture("formation_lost")

	battle = await _movement_battle(_hp(_marked(normal, hornet), slime, 2).to_snapshot())
	if battle == null or not await _wait_for_guard(battle):
		return
	var now: float = battle.timeline.elapsed_seconds
	var victim: BattleActor = _apply_effect(battle.state.get_actor(slime), "ignite", guard, now - 1.0)
	battle.state = battle.state.update_actor(victim)
	var marked: BattleActor = _apply_effect(battle.state.get_actor(hornet), "freeze", guard, now)
	battle.state = battle.state.update_actor(marked)
	battle.timeline.positions[cleric] = 85.0
	battle.timeline.positions[hero] = 100.0
	battle.party_resources.start_cooldown(guard, _registry.get_skill("S_08"), now)
	battle._refresh()
	_check("+10 DEF from Test Hero" in battle.view.hint_label.text and battle.view.actors[hornet].element_text.text == "FIRE X2"
		and "freeze" in battle.view.actors[hornet].effect_ids, "focused details name the source alongside separate FIRE and Freeze indicators")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	var options: Array[Dictionary] = battle.skill_options()
	var fire: Dictionary = {}
	for option: Dictionary in options:
		if option["id"] == "S_08":
			fire = option
	_check(not fire.is_empty() and fire["reason"] == "On cooldown" and is_equal_approx(fire["cooldown"], 4.0)
		and battle.view.skill_rows.any(func(row: Node2D) -> bool: return row.visible and "4.0S" in row.text), "skill panel shows disabled Fire Mark and its remaining cooldown")
	await _passive_capture("formation_details")
	_key(KEY_ESCAPE)
	_key(KEY_UP)
	var actions: int = battle.executed_actions
	_skill(battle, "S_09", hornet)
	var moves: Array = battle._view_event["timelineMoves"]
	_check(moves.size() == 1 and moves[0] == {"actorId":cleric, "before":85.0, "after":55.0}
		and battle.timeline.positions[cleric] == 55.0 and battle.view.actors[cleric].timeline_position == 85.0,
		"model commits the forced move and sends authoritative endpoints to the marker")
	var marker: Node2D = battle.view.actors[cleric]
	await _seconds(0.50)
	var mid: float = marker.timeline_position
	_key(KEY_ENTER)
	_check(mid < 85.0 and mid > 55.0 and battle.phase == Battle.Phase.ACTION_FEEDBACK
		and battle.executed_follow_ups == 0 and battle.executed_actions == actions + 1,
		"marker interpolates while commands and queued follow-ups are held")
	await _passive_capture("movement")
	await _seconds(0.65)
	_check(battle.executed_follow_ups == 0 and battle.view.is_presenting() and battle.timeline.elapsed_seconds == now
		and is_equal_approx(battle.party_resources.remaining(guard, "S_08", now), 4.0)
		and _effect(battle.state.get_actor(slime), "ignite")["nextTickAt"] == now,
		"movement outlasts ordinary attack feedback with cooldowns and due ticks paused")
	var end: float = _time + 3.0
	while battle.executed_follow_ups < 1 and _time < end:
		await process_frame
	_check(battle.executed_follow_ups == 1 and marker.timeline_position == 55.0
		and battle._view_event["action"]["skillId"] == "S_11", "marker finishes exactly at the model position before Chain Spark")
	if not await _phase(battle, Battle.Phase.RESULT, 4.0):
		return
	_check(battle.executed_follow_ups == 2 and battle.executed_actions == actions + 1
		and battle.timeline.positions[guard] == 80.0 and battle.timeline.elapsed_seconds == now,
		"Echo Strike and both presentations finish before result or a new turn")
	await _confirm_victory(battle, "T06 movement and follow-up return")
	await _passive_capture("field")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"]), "currentSp": int(definition["stats"]["maxSp"])})
	_passive_rules()
	await _play_passives()
	print("T06 formation passive smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)

