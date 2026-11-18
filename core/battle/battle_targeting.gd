class_name BattleTargeting
extends RefCounted

const ROW_POLICIES: Array[String] = ["front_preferred", "rear_preferred", "front_only", "rear_only"]


static func for_skill(state: BattleState, attacker_id: String, skill: Dictionary) -> Dictionary:
	var target: String = skill.get("target", "")
	var policy: String = skill.get("targetRow", "")
	if policy.is_empty() and target == "enemy_one" and (skill.get("skillType") == "normal" or skill.get("id") == "S_00"):
		policy = "front_preferred"
	return target_ids(state, attacker_id, target, policy)


static func target_ids(state: BattleState, attacker_id: String, target_kind: String, policy: String = "") -> Dictionary:
	var error: String = state.validation_error()
	if not error.is_empty():
		return {"ok": false, "error": error, "ids": []}
	var attacker: BattleActor = state.get_actor(attacker_id)
	if attacker == null:
		return {"ok": false, "error": "missing_attacker", "ids": []}
	var ids: Array[String] = []
	var row_ids: Array[String] = []
	if target_kind == "self":
		if attacker.current_hp > 0:
			ids.append(attacker.id)
	elif target_kind in ["enemy_one", "enemy_all", "ally_one", "ally_all"]:
		var same_side: bool = target_kind.begins_with("ally")
		var strict: bool = policy.ends_with("_only")
		var row: String = policy.get_slice("_", 0)
		for actor: BattleActor in state.actors:
			if actor.current_hp > 0 and (actor.is_ally() == attacker.is_ally()) == same_side:
				ids.append(actor.id)
				if state.formation.row(actor.id) == row:
					row_ids.append(actor.id)
		if strict or (target_kind.ends_with("_one") and not row_ids.is_empty()):
			ids = row_ids
	else:
		return {"ok": false, "error": "invalid_target_kind", "ids": []}
	return {"ok": true, "error": "", "ids": ids}
