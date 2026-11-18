extends "res://dev/battle_party_resources_smoke.gd"


func _with_profile(state: BattleState, id: String, profile: Dictionary) -> BattleState:
	var actor: BattleActor = state.get_actor(id)
	actor.damage_profile = profile
	return state.update_actor(actor)


func _t03_rules() -> void:
	var state: BattleState = BattleActorFactory.assemble(_fresh_party, _registry.get_encounter("ENC_002"), _registry)["state"]
	var hero: String = "PLAYER_01"
	var cleric: String = "PLAYER_02"
	var rear: String = "MON_01_1"
	var front: String = "MON_03_1"
	var attack: Dictionary = _registry.get_skill("S_00")
	var fire: Dictionary = _registry.get_skill("S_01")
	var aim: Dictionary = fire.duplicate(true)
	_check(state.formation.slot_id(hero) == 3 and state.formation.row(hero) == "front" and state.formation.row(cleric) == "rear"
		and state.formation.slot_id(rear) == 3 and state.formation.row(rear) == "rear" and state.formation.row(front) == "front",
		"formation shares original slot IDs and faces each side inwards")
	_check(BattleTargeting.for_skill(state, hero, attack)["ids"] == [front], "normal Attack prefers a living enemy front")
	_check(BattleTargeting.for_skill(state, hero, fire)["ids"] == [rear], "Guard Break prefers a living enemy rear")
	var no_front: BattleState = _set_state_actor(state, front, "", 0.0)
	var no_rear: BattleState = _set_state_actor(state, rear, "", 0.0)
	_check(BattleTargeting.for_skill(no_front, hero, attack)["ids"] == [rear], "front preference falls back to rear")
	_check(BattleTargeting.for_skill(no_rear, hero, fire)["ids"] == [front], "rear preference falls back to front")
	aim["targetRow"] = "rear_only"
	_check(BattleTargeting.for_skill(no_rear, hero, aim)["ids"].is_empty(), "strict rear does not fall back")
	aim["target"] = "enemy_all"
	_check(BattleTargeting.for_skill(state, hero, aim)["ids"] == [rear], "strict row group keeps its configured scope")
	aim["targetRow"] = "front_preferred"
	_check(BattleTargeting.for_skill(state, hero, aim)["ids"] == [rear, front], "whole-side group keeps both living rows")

	state = state.start_turn(rear)["state"]
	var ai: Dictionary = BattleEnemyAi.from_registry(_registry)
	var plan: Dictionary = BattleEnemyAi.choose(state, rear, ai["monsters"], ai["skills"], BattleAiRolls.fixed([0.0]))
	_check(plan["targetIds"] == [hero], "AI normal Attack uses front eligibility and stable order")
	ai["skills"]["S_00"]["targetRow"] = "rear_preferred"
	plan = BattleEnemyAi.choose(state, rear, ai["monsters"], ai["skills"], BattleAiRolls.fixed([0.0]))
	_check(plan["targetIds"] == [cleric], "AI follows explicit rear policy")
	var out_of_row: BattleState = _set_state_actor(state, cleric, "", 0.0)
	plan = BattleEnemyAi.choose(out_of_row, rear, ai["monsters"], ai["skills"], BattleAiRolls.fixed([0.0]))
	_check(plan["targetIds"] == [hero], "AI also falls back when nobody eligible is in the preferred row")

	var typed: Dictionary = fire.duplicate(true)
	typed["power"] = 120
	var outgoing: Dictionary = {"outgoingBonus": {"all": 0.10, "fire": 0.15}}
	var incoming: Dictionary = {"incomingBonus": {"all": 0.05, "fire": 0.15}, "resistances": {}}
	for entry: Array in [["weak", 180], ["normal", 120], ["resist", 60], ["null", 0]]:
		incoming["resistances"]["fire"] = entry[0]
		var calculated: Dictionary = BattleFormula.damage(100.0, 50.0, typed, outgoing, incoming)
		_check(floorf(calculated["amount"]) == entry[1], "K=100 damage for %s is %s" % [entry[0], entry[1]])
		_check((calculated["immunityReason"] == "null_resistance") == (entry[0] == "null"), "Null has a distinct immunity outcome")
	typed["damageType"] = "water"
	incoming["resistances"] = {"water": "resist", "electric": "weak"}
	_check(BattleFormula.damage(100.0, 0.0, typed, {}, incoming)["amount"] == 63, "water uses its own resistance and the applicable all-type bonus")
	typed["damageType"] = "electric"
	_check(BattleFormula.damage(100.0, 0.0, typed, {}, incoming)["amount"] == 189, "electric uses its own resistance")
	var fixed: Dictionary = typed.duplicate(true)
	fixed["damageType"] = "fixed"
	fixed["fixedDamage"] = 40
	incoming = {"resistances": {"physical": "null"}, "damageReduction": {"all": 0.25, "fixed": 0.25},
		"incomingBonus": {"all": 0.9}, "blocks": ["fire"]}
	_check(BattleFormula.damage(900.0, 500.0, fixed, outgoing, incoming)["amount"] == 40, "fixed damage ignores unmatched block, typed resistance, stats, bonuses, and partial reduction")
	incoming["blocks"] = ["fixed"]
	var result: Dictionary = BattleFormula.damage(900.0, 500.0, fixed, outgoing, incoming)
	_check(result["amount"] == 0 and result["immunityReason"] == "block", "matching hard block stops fixed damage")
	incoming["blocks"] = []
	incoming["damageReduction"]["fixed"] = 0.75
	result = BattleFormula.damage(900.0, 500.0, fixed, outgoing, incoming)
	_check(result["amount"] == 0 and result["immunityReason"] == "damage_reduction", "fixed damage is stopped by 100 percent applicable reduction")
	var zero_power: Dictionary = attack.duplicate(true)
	zero_power["power"] = 0
	_check(BattleFormula.damage(100.0, 100.0, zero_power, {}, {})["amount"] == 0, "typed damage has no minimum floor")
	_check(BattleFormula.damage(100.0, 100.0, attack, {}, {"blocks": ["physical"]})["immunityReason"] == "block",
		"matching hard block stops ordinary physical damage")

	var empty_pool: BattlePartyResources = BattlePartyResources.new()
	var funded: BattlePartyResources = BattlePartyResources.new({"allies": {"starting": 10}})
	state = _set_state_actor(state, hero, "")
	state = _with_fixture_skills(state, hero, ["S_01"])
	var ignored: Dictionary = _execute(state, hero, fire, [front], funded, 5.0)
	_check(not ignored["executed"] and ignored["reason"] == "invalid_target" and funded.allies.sp == 10
		and funded.remaining(hero, "S_01", 5.0) == 0.0, "executor rejects a currently ineligible row before SP and cooldown")
	var immune_state: BattleState = _with_profile(state, front, {"resistances": {"physical": "null"}})
	result = _execute(immune_state, hero, attack, [front], empty_pool)
	_check(result["executed"] and result["hpChanges"][0]["delta"] == 0.0
		and result["feedbacks"][0]["kind"] == "immune" and result["partyResources"].allies.sp == 0, "Null attack is immune rather than MISS and gives zero basic SP")
	immune_state = _with_profile(state, rear, {"resistances": {"fire": "null"}})
	result = _execute(immune_state, hero, fire, [rear], funded, 5.0)
	_check(result["executed"] and result["hpChanges"][0]["immunityReason"] == "null_resistance"
		and result["partyResources"].allies.sp == 0 and result["partyResources"].remaining(hero, "S_01", 5.0) == 4.0,
		"committed immune Battle Skill still spends and starts its cooldown")
	var low_hp: BattleState = _set_state_actor(state, front, "", 2.5)
	result = _execute(low_hp, hero, attack, [front], empty_pool, 0.0, [100])
	_check(result["executed"] and result["hpChanges"][0]["delta"] == -2.5 and result["feedbacks"][0]["value"] == 2.5
		and result["partyResources"].allies.sp == 5, "lethal loss and feedback cap at remaining HP after the critical check")
	var sweep: Dictionary = attack.duplicate(true)
	sweep["target"] = "enemy_all"
	result = _execute(state, hero, sweep, [rear, front], empty_pool)
	_check(result["appliedTargetCount"] == 2 and result["partyResources"].allies.sp == 5, "multi-target normal damage gives one award")
	var cloned: BattleActor = state.get_actor(rear)
	var profile: Dictionary = cloned.to_snapshot()["damageProfile"]
	profile["resistances"]["fire"] = "null"
	_check(state.get_actor(rear).damage_profile["resistances"]["fire"] == "weak", "damage profile survives actor copies without aliasing")


func _capture_t03(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or index < 0 or index + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.save_png(args[index + 1].path_join("t03-" + label + ".png")) == OK, "captured " + label)


func _play_t03() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var battle: Node = await _fixture()
	if not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "T03 ordinary route to ENC_002")
	if not await _move("P_BATTLE_02", true):
		return
	battle = await _fixture(_with_fixture_skills(current_scene.state, "PLAYER_03", ["S_01"]).to_snapshot())
	if not await _phase(battle, Battle.Phase.COMMAND, 11.0):
		return
	var front: String = "MON_03_1"
	var rear: String = "MON_01_1"
	_key(KEY_ENTER)
	_check(battle.selectable_ids() == [front] and battle.view.cursors[front].visible and not battle.view.cursors[rear].visible
		and "Front" in battle.view.hint_label.text, "real Attack cursor offers Hornet in the front")
	await _capture_t03("front")
	_key(KEY_ENTER)
	if not await _phase(battle, Battle.Phase.ENEMY_WAIT):
		return
	if not await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		return
	_check(battle.executed_actions == 2 and battle.feedbacks[0]["targetActorId"] == "PLAYER_01", "actual enemy takes a turn targeting the allied front")
	if not await _phase(battle, Battle.Phase.COMMAND, 4.0):
		return
	_use_attack()
	if not await _phase(battle, Battle.Phase.COMMAND, 4.0):
		return
	var actor_id: String = battle.state.get_active_actor().id
	var pool_before: int = battle.party_resources.allies.sp
	var actions_before: int = battle.executed_actions
	_open_guard_break(battle)
	_check(battle.selectable_ids() == [rear] and battle.view.cursors[rear].visible and not battle.view.cursors[front].visible
		and "Rear" in battle.view.hint_label.text and "Fire" in battle.view.hint_label.text, "real Guard Break cursor offers weak rear Slime")
	await _capture_t03("rear")
	var before: BattleState = battle.state
	battle.state = _set_state_actor(before, rear, "", 0.0)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.SKILL_SELECT and battle.party_resources.allies.sp == pool_before and battle.executed_actions == actions_before
		and battle.party_resources.remaining(actor_id, "S_01", battle.timeline.elapsed_seconds) == 0.0
		and battle.timeline.positions[actor_id] == 100.0, "stale row target cancels without SP, cooldown, or setback")
	battle.state = before
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.party_resources.allies.sp == pool_before - 10
		and battle.feedbacks[0]["damageType"] == "fire" and battle.feedbacks[0]["value"] == 15.0
		and battle.view.last_feedback[0]["text"] == "WEAK -15"
		and battle.state.get_actor(rear).active_effects.is_empty(), "live fire damage shows weakness and adds no element or status")
	await _capture_t03("weak_damage")
	if not await _phase(battle, Battle.Phase.COMMAND, 8.0):
		return
	_use_attack()
	if not await _phase(battle, Battle.Phase.COMMAND, 6.0):
		return
	_key(KEY_ENTER)
	_check(battle.selectable_ids() == [rear] and battle.view.cursors[rear].visible, "live normal cursor falls back after Hornet is defeated")
	await _capture_t03("fallback")
	_key(KEY_ENTER)
	if not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "T03 fire and formation encounter")
	await _capture_t03("field")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"])})
	_t03_rules()
	await _play_t03()
	print("T03 formation and damage smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)

