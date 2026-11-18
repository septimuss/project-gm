class_name BattleActionExecutor
extends RefCounted

static func execute_skill(state: BattleState, skill: Dictionary, target_ids: Array[String], rolls: BattleRolls, definitions: Dictionary = {}, advance_initiative: bool = true, party: BattlePartyResources = null, battle_seconds: float = 0.0, follow_up_actor_id: String = "") -> Dictionary:
	if state == null:
		return _failure(null, "invalid_state")
	var capability: Dictionary = BattleResolver.skill_capability(skill, definitions)
	if not capability["ok"]:
		return _failure(state, str(capability["error"]))
	var error: String = BattleEffects.state_error(state, definitions)
	if not error.is_empty():
		return _failure(state, error)
	var is_follow_up: bool = not follow_up_actor_id.is_empty()
	if is_follow_up != (skill.get("skillType") == "follow_up"):
		return _failure(state, "invalid_activation_kind")
	var attacker: BattleActor = state.get_actor(follow_up_actor_id) if is_follow_up else state.get_active_actor()
	if attacker == null:
		return _failure(state, "missing_attacker")
	if attacker.current_hp <= 0:
		return _failure(state, "defeated_attacker")
	if BattleEffects.is_stunned(attacker, definitions):
		return _failure(state, "stunned_attacker")
	if not is_follow_up and state.get_result() != "in_progress":
		return _failure(state, "battle_ended")
	if is_follow_up:
		if party == null or attacker.follow_up_skill_id != skill["id"]:
			return _failure(state, "follow_up_not_equipped")
		if party.remaining(attacker.id, skill["id"], battle_seconds) > 0.0:
			return _failure(state, "follow_up_on_cooldown")
	if target_ids.is_empty():
		return _failure(state, "missing_targets")
	if skill["target"] in ["enemy_one", "ally_one", "self"] and target_ids.size() != 1:
		return _failure(state, "invalid_target_count")
	var selectable: Dictionary = BattleTargeting.for_skill(state, attacker.id, skill)
	if not selectable["ok"]:
		return _failure(state, str(selectable["error"]))
	var potential_targets: int = 0
	for id: String in target_ids:
		var target: BattleActor = state.get_actor(id)
		# Multi-target commands skip missing/defeated entries as the source executor does.
		if target == null or target.current_hp <= 0:
			continue
		if not id in selectable["ids"]:
			return _failure(state, "invalid_target")
		potential_targets += 1
	if potential_targets == 0:
		return _failure(state, "missing_targets")
	var uses_party_sp: bool = not is_follow_up and party != null and attacker.is_ally()
	if uses_party_sp:
		var reason: String = party.unavailable_reason(attacker, skill, battle_seconds)
		if not reason.is_empty():
			return _failure(state, reason)
	elif not is_follow_up and attacker.current_sp < int(skill["spCost"]):
		return _failure(state, "insufficient_sp")
	var uses_rolls: bool = skill["effectKind"] == "debuff"
	if uses_rolls and rolls == null:
		return _failure(state, "missing_roll_provider")
	# Stage costs and cooldowns with the action; rejected resolutions discard them.
	var staged: BattlePartyResources = party.copy() if party != null else null
	if is_follow_up:
		staged.start_cooldown(attacker.id, skill, battle_seconds)
	elif uses_party_sp:
		staged.commit(attacker.id, skill, battle_seconds)
	var saved: Dictionary = rolls.checkpoint() if uses_rolls else {}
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
	for id: String in target_ids:
		var current_attacker: BattleActor = next.get_actor(attacker.id)
		var defender: BattleActor = next.get_actor(id)
		if current_attacker == null or defender == null or defender.current_hp <= 0:
			continue
		var values: Dictionary = {}
		if uses_rolls:
			var bundle: Dictionary = rolls.next_bundle()
			if not bundle["ok"]:
				rolls.restore(saved)
				return _failure(state, str(bundle["error"]))
			values = bundle["rolls"]
		var cost: int = int(skill["spCost"]) if not is_follow_up and not uses_party_sp and applied == 0 else 0
		var resolved: Dictionary = BattleResolver.resolve(current_attacker, defender, skill, values, cost, definitions, battle_seconds, next)
		if not resolved["ok"]:
			if uses_rolls:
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
				event["state"] = next.apply_action({"attackerAfter": resolved["attackerAfter"],
					"defenderAfter": observed, "messages": no_messages})
			combat_events.append(event)
		next = next.apply_action(resolved)
		resolved_ids.append(id)
		feedbacks.append_array(resolved["feedbacks"])
		action_messages.append_array(resolved["messages"])
		applied += 1
	if applied == 0:
		if uses_rolls:
			rolls.restore(saved)
		return _failure(state, "missing_targets")
	if not is_follow_up:
		var transition: Dictionary = next.complete_turn(definitions, advance_initiative)
		if not transition["ok"]:
			if uses_rolls:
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
	if staged != null:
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
	var transition: Dictionary = next.complete_turn(definitions, false)
	if not transition["ok"]:
		return _failure(state, str(transition["error"]))
	messages.append_array(transition["messages"])
	return {"state": transition["state"], "executed": true, "reason": "", "messages": messages,
		"feedbacks": transition["feedbacks"], "appliedTargetCount": 0}

static func execute_guard(state: BattleState, definitions: Dictionary = {}) -> Dictionary:
	if state == null:
		return _failure(null, "invalid_state")
	var error: String = BattleEffects.state_error(state, definitions)
	if not error.is_empty():
		return _failure(state, error)
	var actor: BattleActor = state.get_active_actor()
	if actor == null:
		return _failure(state, "missing_actor")
	if actor.current_hp <= 0:
		return _failure(state, "defeated_actor")
	if BattleEffects.is_stunned(actor, definitions):
		return _failure(state, "stunned_actor")
	if state.get_result() != "in_progress":
		return _failure(state, "battle_ended")
	actor.is_guarding = true
	var messages: Array[String] = ["%s is guarding." % actor.name]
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


