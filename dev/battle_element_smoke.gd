extends "res://dev/battle_formation_damage_smoke.gd"

var _element_defs: Dictionary


func _element_skill(element: String) -> Dictionary:
	var index: int = ["fire", "water", "electric"].find(element)
	return _registry.get_skill("S_%02d" % (index + 8))


func _apply_effect(actor: BattleActor, id: String, source: String, now: float = 0.0, duration: float = -1.0) -> BattleActor:
	return BattleEffects.apply(actor, _element_defs[id], source, now, duration)["actor"]


func _resolve_element(source: BattleActor, target: BattleActor, skill: Dictionary, now: float = 0.0) -> Dictionary:
	return BattleResolver.resolve(source, target, skill, BattleRolls.fixed([100, 100]), _element_defs, now)


func _effect(actor: BattleActor, id: String) -> Dictionary:
	for entry: Dictionary in actor.active_effects:
		if entry["effectId"] == id:
			return entry
	return {}


func _critical_reaction_rules() -> void:
	var state: BattleState = BattleActorFactory.assemble(_fresh_party, _registry.get_encounter("ENC_001"), _registry)["state"]
	var source: BattleActor = state.get_actor("PLAYER_03")
	source.stats["atk"] = 23
	source.stats["cri"] = 20
	var target: BattleActor = state.get_actor("MON_02_1")
	target.stats["maxHp"] = 100
	target.stats["def"] = 0
	target.stats["cri"] = 100
	target.current_hp = 100
	target.element = "water"
	target.element_stacks = 1
	state = state.update_actor(source).update_actor(target)
	var skill: Dictionary = _registry.get_skill("S_00")
	skill["power"] = 50
	skill["appliedElement"] = "fire"
	for direct_critical: bool in [true, false]:
		var samples: Array[int] = [20, 21]
		if not direct_critical:
			samples.reverse()
		var rolls: BattleRolls = BattleRolls.fixed(samples)
		var result: Dictionary = BattleResolver.resolve(source, target, skill, rolls, _element_defs)
		var damage: Array[Dictionary] = []
		for feedback: Dictionary in result["feedbacks"]:
			if feedback["kind"] == "damage":
				damage.append(feedback)
		_check(damage.size() == 2 and damage[0]["damageType"] == "physical" and damage[1]["damageType"] == "fire"
			and damage[0]["value"] == (17 if direct_critical else 11) and damage[1]["value"] == (10 if direct_critical else 15)
			and damage[0]["isCritical"] == direct_critical and damage[1]["isCritical"] != direct_critical
			and result["damage"] == float(damage[0]["value"] + damage[1]["value"]) and rolls.consumed_rolls == 2,
			"mixed direct and repulsion have separate critical outcomes from the applying actor")
		var after: BattleState = state.update_actor(result["defenderAfter"])
		var tick: Dictionary = BattleEffectClock.resolve_due(after, 1.0, _element_defs)
		_check(tick["ok"] and tick["feedbacks"].size() == 1 and tick["feedbacks"][0]["value"] == 5.0
			and not tick["feedbacks"][0]["isCritical"] and rolls.consumed_rolls == 2, "resulting Ignite tick stays ordinary and draws no critical roll")
	var fixed: Dictionary = skill.duplicate(true)
	fixed.merge({"damageType":"fixed", "fixedDamage":11}, true)
	var rolls: BattleRolls = BattleRolls.fixed([20])
	var result: Dictionary = BattleResolver.resolve(source, target, fixed, rolls, _element_defs)
	var events: Array[Dictionary] = result["events"]
	_check(events[0]["amount"] == 11.0 and not events[0]["isCritical"]
		and events[2]["amount"] == 15.0 and events[2]["isCritical"] and rolls.consumed_rolls == 1,
		"mixed fixed damage skips the roll and its immediate repulsion rolls")


func _t04_rules() -> void:
	_element_defs = BattleEffects.from_registry(_registry)
	_critical_reaction_rules()
	var state: BattleState = BattleActorFactory.assemble(_fresh_party, _registry.get_encounter("ENC_001"), _registry)["state"]
	var caster: BattleActor = state.get_actor("PLAYER_03")
	var target: BattleActor = state.get_actor("MON_02_1")
	target.stats["maxHp"] = 100
	target.stats["def"] = 0
	target.current_hp = 100
	var matrix: Dictionary = {"fire": "ignite", "water": "freeze", "electric": "shock"}
	for incoming: String in matrix:
		var skill: Dictionary = _element_skill(incoming)
		var applied: Dictionary = _resolve_element(caster, target, skill)
		var marked: BattleActor = applied["defenderAfter"]
		_check(applied["damage"] == 0 and marked.element == incoming and marked.element_stacks == 1, "first application: " + incoming)
		for count: int in range(2, 6):
			marked = _resolve_element(caster, marked, skill)["defenderAfter"]
			_check(marked.element == incoming and marked.element_stacks == mini(4, count), "fusion cap: %s %d" % [incoming, count])
		for previous: String in matrix:
			if previous == incoming:
				continue
			var before: BattleActor = target.copy()
			before.element = previous
			before.element_stacks = 3
			applied = _resolve_element(caster, before, skill, 7.0)
			var after: BattleActor = applied["defenderAfter"]
			var duration: float = 6.0 if incoming == "fire" else 3.0
			_check(applied["damage"] == 30.0 and applied["hpDelta"] == -30.0 and applied["damageType"] == incoming
				and after.element.is_empty() and after.element_stacks == 0
				and _effect(after, matrix[incoming]).get("expiresAt") == 7.0 + duration,
				"incoming type, damage, clear and status duration: %s to %s" % [previous, incoming])
			before.damage_profile = {"resistances": {incoming: "resist"}}
			_check(_resolve_element(caster, before, skill)["damage"] == 15.0, "three-stack Resist scaling: " + incoming)

	var before: BattleActor = _resolve_element(caster, target, _element_skill("fire"))["defenderAfter"]
	var typed: Dictionary = _registry.get_skill("S_01")
	var outcome: Dictionary = _resolve_element(caster, before, typed)
	_check(outcome["damage"] > 0 and outcome["defenderAfter"].element_stacks == 1
		and outcome["defenderAfter"].element == "fire", "typed damage preserves applied stacks")
	var hostile: Dictionary = _registry.get_skill("S_00")
	hostile["appliedElement"] = "water"
	hostile["appliedEffectId"] = "poison"
	before = _apply_effect(before, "evasion", before.id)
	outcome = _resolve_element(caster, before, typed)
	_check(outcome["damage"] > 0 and not _effect(outcome["defenderAfter"], "evasion").is_empty(), "unrelated fire hit keeps Evasion charge")
	outcome = _resolve_element(caster, before, hostile)
	var after: BattleActor = outcome["defenderAfter"]
	_check(outcome["immunityReason"] == "effect_block" and after.element == "fire" and after.element_stacks == 1
		and _effect(after, "poison").is_empty() and _effect(after, "evasion").is_empty(), "one Evasion charge covers damage and physical secondaries")
	before = _apply_effect(target, "invulnerability", target.id)
	var physical_mark: Dictionary = hostile.duplicate(true)
	outcome = _resolve_element(caster, before, physical_mark)
	after = outcome["defenderAfter"]
	_check(outcome["damage"] == 0 and after.element == "water" and not _effect(after, "poison").is_empty()
		and _effect(after, "invulnerability").is_empty(), "damage-only shield leaves application and debuff eligible")
	var fixed: Dictionary = typed.duplicate(true)
	fixed["damageType"] = "fixed"
	fixed["fixedDamage"] = 40
	_check(_resolve_element(caster, before, fixed)["immunityReason"] == "effect_block", "configured invulnerability covers fixed damage")
	var seal: Dictionary = _element_defs["protection"].duplicate(true)
	seal["id"] = "element_seal"
	seal.erase("charges")
	seal["blocks"] = {"kinds": ["element"], "skillKinds": ["application"], "consume": "never"}
	_element_defs[seal["id"]] = seal
	before = _resolve_element(caster, target, _element_skill("fire"))["defenderAfter"]
	before = _apply_effect(before, "element_seal", target.id)
	outcome = _resolve_element(caster, before, _element_skill("water"))
	after = outcome["defenderAfter"]
	_check(after.element == "fire" and after.element_stacks == 1 and outcome["damage"] == 0.0
		and not _effect(after, "element_seal").is_empty(), "element-only block keeps stacks and persists without charges")
	outcome = _resolve_element(caster, before, physical_mark)
	_check(outcome["defenderAfter"].element.is_empty() and not _effect(outcome["defenderAfter"], "freeze").is_empty(),
		"category-specific element block leaves other skill categories eligible")
	before = _resolve_element(caster, target, _element_skill("fire"))["defenderAfter"]
	before = _apply_effect(before, "protection", target.id)
	outcome = _resolve_element(caster, before, _element_skill("water"))
	after = outcome["defenderAfter"]
	_check(outcome["damage"] == 10 and after.element.is_empty() and _effect(after, "freeze").is_empty()
		and _effect(after, "protection").is_empty(), "Protection consumes one charge without blocking reaction damage")
	before = _resolve_element(caster, target, _element_skill("fire"))["defenderAfter"]
	before.damage_profile = {"resistances": {"water": "null"}}
	outcome = _resolve_element(caster, before, _element_skill("water"))
	_check(outcome["damage"] == 0 and not _effect(outcome["defenderAfter"], "freeze").is_empty(), "Null reaction damage permits its status")

	var flat: Dictionary = typed.duplicate(true)
	flat["power"] = 0
	flat["flatBonus"] = 20
	before = _apply_effect(_apply_effect(target, "fire_ward", caster.id), "fire_ward", caster.id, 1.0)
	_check(_effect(before, "fire_ward")["charges"] == 2, "resistance reapplication extends uses")
	for expected: float in [10.0, 10.0, 20.0]:
		outcome = _resolve_element(caster, before, flat, 2.0)
		_check(outcome["damage"] == expected, "ward spends one charge and shifts exactly one tier")
		before = outcome["defenderAfter"]
	before = _apply_effect(target, "fire_exposure", caster.id)
	_check(_resolve_element(caster, before, flat)["damage"] == 30, "exposure lowers resistance a single tier")

	after = _resolve_element(caster, target, _element_skill("water"))["defenderAfter"]
	for id: String in ["ignite", "freeze", "shock", "ignite"]:
		var direct: Dictionary = {"id":"TEST", "name":"Direct Effect", "target":"enemy_one",
			"effectKind":"application", "spCost":0, "power":null, "appliedEffectId":id}
		after = _resolve_element(caster, after, direct, 0.5)["defenderAfter"]
	_check(after.active_effects.size() == 3 and _effect(after, "ignite")["nextTickAt"] == 1.5
		and _effect(after, "ignite")["expiresAt"] == 2.5, "three statuses coexist; Ignite refresh is one tick stream")
	var physical: Dictionary = flat.duplicate(true)
	physical["damageType"] = "physical"
	_check(_resolve_element(caster, after, physical)["damage"] == 29
		and _resolve_element(caster, after, flat)["damage"] == 24, "Freeze and Shock combine only applicable incoming bonuses")
	var cleared: BattleActor = _resolve_element(caster, after, _element_skill("electric"), 1.0)["defenderAfter"]
	_check(cleared.element_stacks == 0 and cleared.active_effects.size() == 3,
		"repulsion stack removal preserves existing status instances, refreshing only its own")
	_t04_clock(state, caster, target)


func _t04_clock(state: BattleState, caster: BattleActor, target: BattleActor) -> void:
	var timed: BattleActor = _apply_effect(target, "ignite", caster.id)
	var next: BattleState = state.update_actor(timed)
	var clock: Timeline = Timeline.new(next.actors, next.formation)
	var step: Dictionary = clock.advance_battle(4.0, next, _element_defs)
	_check(clock.elapsed_seconds == 1.0 and step["feedbacks"].size() == 1 and step["feedbacks"][0]["value"] == 5
		and step["state"].get_actor(target.id).current_hp == 95, "first Ignite tick uses its interval and drops unused presentation time")
	step = clock.advance_battle(4.0, step["state"], _element_defs)
	_check(clock.elapsed_seconds == 2.0 and step["feedbacks"].size() == 1
		and step["state"].get_actor(target.id).current_hp == 90
		and _effect(step["state"].get_actor(target.id), "ignite").is_empty(), "final Ignite tick happens once at expiry")
	step = clock.advance_battle(0.0, step["state"], _element_defs)
	_check(step["feedbacks"].is_empty(), "same timestamp cannot emit final tick twice")

	next = state.update_actor(_apply_effect(target, "shock", caster.id, 0.0, 2.0))
	next = next.update_actor(_apply_effect(caster, "freeze", target.id, 0.0, 2.0))
	clock = Timeline.new(next.actors, next.formation)
	clock.positions[target.id] = 90.0
	step = clock.advance_battle(1.0, next, _element_defs)
	_check(step["ready"].is_empty() and clock.positions[target.id] == 90.0
		and clock.positions[caster.id] == 5.0 and clock.positions["PLAYER_01"] == 10.0, "stun holds only the victim; freeze halves speed")
	step = clock.advance_battle(1.0, step["state"], _element_defs)
	_check(clock.elapsed_seconds == 2.0 and clock.positions[target.id] == 90.0
		and _effect(step["state"].get_actor(target.id), "shock").is_empty(), "shock expires on advancing clock without resetting position")
	step = clock.advance_battle(1.0, step["state"], _element_defs)
	_check(step["ready"] == target.id and clock.positions[caster.id] == 20.0, "normal scheduling resumes from the held position")

	timed.current_hp = 5.0
	next = state.update_actor(timed)
	clock = Timeline.new(next.actors, next.formation)
	clock.positions[target.id] = 90.0
	step = clock.advance_battle(2.0, next, _element_defs)
	_check(clock.elapsed_seconds == 1.0 and step["ready"].is_empty() and step["state"].get_result() == "victory"
		and step["feedbacks"][0]["value"] == 5.0, "lethal tick wins an exact readiness tie")


func _wait_for_guard(battle: Node) -> bool:
	var end: float = _time + 15.0
	while _time < end and battle.phase != Battle.Phase.RESULT:
		if battle.phase == Battle.Phase.COMMAND:
			if battle.state.get_active_actor().id == "PLAYER_03":
				return true
			_key(KEY_UP)
			_key(KEY_ENTER)
		await process_frame
	_check(false, "Guard could act in normal timeline")
	return false


func _t04_capture(label: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var position: int = args.find("--capture-dir")
	if DisplayServer.get_name() == "headless" or position < 0 or position + 1 >= args.size():
		return
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	_check(picture != null and picture.save_png(args[position + 1].path_join("t04-" + label + ".png")) == OK, "captured " + label)


func _play_t04() -> void:
	if not await _new_game() or not await _move("P_BATTLE_01", true):
		return
	var battle: Node = await _fixture()
	var victim: BattleActor = battle.state.get_actor("MON_02_1")
	victim.current_hp = 4
	battle.state = battle.state.update_actor(_apply_effect(victim, "ignite", "PLAYER_01"))
	battle.timeline.positions[victim.id] = 90.0
	if not await _phase(battle, Battle.Phase.ACTION_FEEDBACK, 2.0):
		return
	_check(battle.state.get_result() == "victory" and battle.executed_actions == 0 and battle.turn_number == 0
		and battle.party_resources.allies.sp == 0 and is_equal_approx(battle.timeline.elapsed_seconds, 1.0)
		and battle.view.last_feedback[0]["text"] == "IGNITE -4", "lethal boundary tick gives no action or basic SP and uses normal feedback")
	await _t04_capture("lethal_ignite")
	if not await _phase(battle, Battle.Phase.RESULT):
		return
	await _confirm_victory(battle, "T04 lethal tick")
	if not await _move("P_BATTLE_02", true):
		return
	battle = await _fixture()
	if not await _wait_for_guard(battle):
		return
	var id: String = "MON_03_1"
	var start: float = battle.timeline.elapsed_seconds
	var observed: BattleActor = battle.state.get_actor("MON_01_1")
	battle.state = battle.state.update_actor(_apply_effect(observed, "freeze", "PLAYER_03", start))
	await _seconds(1.1)
	_check(battle.timeline.elapsed_seconds == start and not _effect(battle.state.get_actor(observed.id), "freeze").is_empty(),
		"waiting in player input spends no battle-time status duration")
	_skill(battle, "S_08", id)
	_check(battle.state.get_actor(id).element_stacks == 1 and battle.view.actors[id].element_text.text == "FIRE X1",
		"first Fire Mark shows one stack in normal encounter")
	if not await _wait_for_guard(battle):
		return
	_key(KEY_UP)
	_key(KEY_ENTER)
	if not await _wait_for_guard(battle):
		return
	_skill(battle, "S_08", id)
	_check(battle.state.get_actor(id).element_stacks == 2 and battle.view.actors[id].element_text.text == "FIRE X2",
		"second Fire Mark shows fusion in normal encounter")
	await _t04_capture("fusion")
	if not await _wait_for_guard(battle):
		return
	_skill(battle, "S_09", id)
	var after: BattleActor = battle.state.get_actor(id)
	var feedback: Array = battle.view.last_feedback
	_check(after.element_stacks == 0 and after.current_hp == 1 and not _effect(after, "freeze").is_empty()
		and feedback[0]["text"] == "WATER REPULSION" and feedback[2]["text"] == "FREEZE",
		"Water reaction consumes two stacks, damages, and shows Freeze")
	await _t04_capture("repulsion")
	start = battle.timeline.elapsed_seconds
	battle.feedback_timer.start(2.6)
	await _seconds(2.2)
	_check(battle.timeline.elapsed_seconds == start and not _effect(battle.state.get_actor(id), "freeze").is_empty(),
		"presentation can outlast a two-battle-second Freeze without expiring it")
	if not await _wait_for_guard(battle):
		return
	_skill(battle, "S_10", "MON_01_1")
	_check(battle.state.get_actor("MON_01_1").element == "electric"
		and battle.view.actors["MON_01_1"].element_text.text == "ELECTRIC X1",
		"Electric Mark is available and shows stacks through the real menu")
	if not await _play_victory(battle, false):
		return
	await _confirm_victory(battle, "T04 normal fusion and repulsion")
	await _t04_capture("field")


func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_registry = _session.get_registry()
	for id: String in _registry.get_party_ids():
		var definition: Dictionary = _registry.get_player(id)
		_fresh_party.append({"playerId": id, "currentHp": int(definition["stats"]["maxHp"])})
	_t04_rules()
	await _play_t04()
	print("T04 element smoke: %d passed, %d failed; display=%s" % [_passed, _failed, DisplayServer.get_name()])
	quit(0 if _failed == 0 else 1)

