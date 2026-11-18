class_name BattleActionExecutor
extends RefCounted

# One availability check for command selection, AI planning, and execution.
static func availability(state: BattleState, actor: BattleActor, skill: Dictionary,
		party: BattlePartyResources, battle_seconds: float, definitions: Dictionary, is_follow_up: bool = false) -> Dictionary:
	if actor == null or actor.current_hp <= 0.0 or BattleEffects.is_stunned(actor, definitions):
		return {"ok": false, "reason": "Actor cannot act"}
	if not is_follow_up:
		if state.get_result() != "in_progress":
			return {"ok": false, "reason": "Battle ended"}
		if actor.id != state.active_actor_id:
			return {"ok": false, "reason": "Actor does not own the turn"}
	var capability: Dictionary = BattleResolver.skill_capability(skill, definitions)
	if not capability["ok"]:
		return {"ok": false, "reason": str(capability["error"])}
	var reason: String = party.unavailable_reason(actor, skill, battle_seconds, is_follow_up)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	var targets: Dictionary = BattleTargeting.for_skill(state, actor.id, skill)
	if not targets["ok"]:
		return {"ok": false, "reason": str(targets["error"])}
	if targets["ids"].is_empty():
		return {"ok": false, "reason": "No living targets"}
	return {"ok": true, "reason": "", "ids": targets["ids"]}


static func execute_skill(state: BattleState, skill: Dictionary, target_ids: Array[String], rolls: BattleRolls,
		definitions: Dictionary = {}, party: BattlePartyResources = null, battle_seconds: float = 0.0,
		follow_up_actor_id: String = "") -> Dictionary:
	if state == null:
		return _failure(null, "invalid_state")
	var error: String = BattleEffects.state_error(state, definitions)
	if not error.is_empty():
		return _failure(state, error)
	var is_follow_up: bool = not follow_up_actor_id.is_empty()
	var attacker: BattleActor = state.get_actor(follow_up_actor_id) if is_follow_up else state.get_active_actor()
	var resources: BattlePartyResources = party if party != null else BattlePartyResources.new()
	var available: Dictionary = availability(state, attacker, skill, resources, battle_seconds, definitions, is_follow_up)
	if not available["ok"]:
		return _failure(state, available["reason"])
	if target_ids.is_empty():
		return _failure(state, "missing_targets")
	if skill["target"] in ["enemy_one", "ally_one", "self"] and target_ids.size() != 1:
		return _failure(state, "invalid_target_count")
	var targets: Array[String] = []
	for id: String in target_ids:
		var target: BattleActor = state.get_actor(id)
		# A multi-target command may contain targets defeated by an earlier event.
		if target == null or target.current_hp <= 0.0:
			continue
		if id not in available["ids"]:
			return _failure(state, "invalid_target")
		targets.append(id)
	if targets.is_empty():
		return _failure(state, "missing_targets")

	# Costs, cooldowns, and HP changes commit together.
	var staged: BattlePartyResources = resources.copy()
	staged.commit(attacker, skill, battle_seconds)
	var saved: Dictionary = rolls.checkpoint() if rolls != null else {}
	var next: BattleState = state.copy()
	var applied: int = 0
	var feedbacks: Array[Dictionary] = []
	var action_messages: Array[String] = []
	var hp_changes: Array[Dictionary] = []
	var combat_events: Array[Dictionary] = []
	var timeline_moves: Array[Dictionary] = []
	var timeline_shift: float = float(skill.get("timelineShift", 0.0))
	var resolved_ids: Array[String] = []
	var no_messages: Array[String] = []
	var action: Dictionary = {"actorId": attacker.id, "skillId": skill["id"],
		"actionKind": "follow_up" if is_follow_up else "turn", "effectKind": skill["effectKind"],
		"skillName": skill["name"], "targetIds": resolved_ids}
	var has_follow_ups: bool = state.actors.any(func(actor: BattleActor) -> bool: return not actor.follow_up_skill_id.is_empty())
	for id: String in targets:
		var current_attacker: BattleActor = next.get_actor(attacker.id)
		var defender: BattleActor = next.get_actor(id)
		if defender.current_hp <= 0.0:
			continue
		var resolved: Dictionary = BattleResolver.resolve(current_attacker, defender, skill, rolls, definitions, battle_seconds, next)
		if not resolved["ok"]:
			if rolls != null:
				rolls.restore(saved)
			return _failure(state, str(resolved["error"]))
		hp_changes.append({"targetId": defender.id, "delta": resolved["hpDelta"], "outcome": resolved["outcome"],
			"damageType": resolved["damageType"], "immunityReason": resolved["immunityReason"],
			"damage": resolved["damage"], "healed": resolved["healed"]})
		var defender_after: BattleActor = resolved["defenderAfter"]
		if timeline_shift != 0.0 and resolved["outcome"] == "hit" and defender_after.current_hp > 0.0:
			timeline_moves.append({"actorId": id, "delta": timeline_shift})
		for event: Dictionary in resolved["events"]:
			var observed: BattleActor = event["targetAfter"]
			event.erase("targetAfter")
			event["actorId"] = attacker.id
			event["targetId"] = defender.id
			event["skillId"] = skill["id"]
			event["actionKind"] = action["actionKind"]
			if has_follow_ups:
				event["state"] = next.apply_action({"defenderAfter": observed, "messages": no_messages})
			combat_events.append(event)
		next = next.apply_action(resolved)
		resolved_ids.append(id)
		feedbacks.append_array(resolved["feedbacks"])
		action_messages.append_array(resolved["messages"])
		applied += 1
	if applied == 0:
		if rolls != null:
			rolls.restore(saved)
		return _failure(state, "missing_targets")
	if not is_follow_up:
		var transition: Dictionary = next.complete_turn(definitions)
		if not transition["ok"]:
			if rolls != null:
				rolls.restore(saved)
			return _failure(state, str(transition["error"]))
		next = transition["state"]
		action_messages.append_array(transition["messages"])
		feedbacks.append_array(transition["feedbacks"])
	var output: Dictionary = {"state": next, "executed": true, "reason": "", "messages": action_messages,
		"feedbacks": feedbacks, "appliedTargetCount": applied, "hpChanges": hp_changes,
		"action": action, "events": combat_events}
	if not timeline_moves.is_empty():
		output["timelineMoves"] = timeline_moves
	staged.award(state, attacker, skill, hp_changes)
	output["partyResources"] = staged
	return output

static func execute_wait(state: BattleState, definitions: Dictionary = {}) -> Dictionary:
	if state == null:
		return _failure(null, "invalid_state")
	var actor: BattleActor = state.get_active_actor()
	if actor == null or actor.current_hp <= 0 or BattleEffects.is_stunned(actor, definitions) or state.get_result() != "in_progress":
		return _failure(state, "ineligible_actor")
	var messages: Array[String] = ["%s waits." % actor.name]
	var next: BattleState = state.update_actor(actor, messages)
	var transition: Dictionary = next.complete_turn(definitions)
	if not transition["ok"]:
		return _failure(state, str(transition["error"]))
	messages.append_array(transition["messages"])
	return {"state": transition["state"], "executed": true, "reason": "", "messages": messages,
		"feedbacks": transition["feedbacks"], "appliedTargetCount": 0}

static func _failure(state: BattleState, reason: String) -> Dictionary:
	return {"state": state.copy() if state != null else null, "executed": false, "reason": reason,
		"messages": [], "feedbacks": [], "appliedTargetCount": 0}


