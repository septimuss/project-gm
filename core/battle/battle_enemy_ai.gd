class_name BattleEnemyAi
extends RefCounted

static func from_registry(registry: DataRegistry) -> Dictionary:
	var result: Dictionary = {"monsters": {}, "skills": {}}
	if registry != null and registry.is_ready():
		var snapshot: Dictionary = registry.get_dataset_snapshot()
		for category: String in ["monsters", "skills"]:
			for definition: Dictionary in snapshot[category]:
				result[category][definition["id"]] = definition.duplicate(true)
	return result

static func select_weighted(pattern: Array, provider: BattleAiRolls) -> Dictionary:
	var entries: Array[Dictionary] = []
	var total: float = 0
	for entry: Variant in pattern:
		if typeof(entry) != TYPE_DICTIONARY or typeof(entry.get("rate")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(entry["rate"])) or entry.get("action", "") not in ["attack", "skill"]:
			return {"ok": false, "error": "invalid_ai_pattern"}
		if float(entry["rate"]) > 0:
			entries.append(entry.duplicate(true))
			total += float(entry["rate"])
	if total <= 0:
		return {"ok": true, "entry": {}, "error": ""}
	if not is_finite(total) or provider == null:
		return {"ok": false, "error": "invalid_ai_weight_or_provider"}
	var unit: Dictionary = provider.next_unit()
	if not unit["ok"]:
		return unit
	var roll: float = float(unit["value"]) * total
	for entry: Dictionary in entries:
		if roll < float(entry["rate"]):
			return {"ok": true, "entry": entry, "error": ""}
		roll -= float(entry["rate"])
	return {"ok": false, "error": "ai_weight_boundary"}

static func choose(state: BattleState, actor_id: String, monsters: Dictionary, skills: Dictionary, provider: BattleAiRolls, effects: Dictionary = {}) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "invalid_ai_dependencies"}
	var error: String = BattleEffects.state_error(state, effects)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var actor: BattleActor = state.get_actor(actor_id)
	if actor == null or actor.current_hp <= 0 or BattleEffects.is_stunned(actor, effects) or state.get_result() != "in_progress":
		return {"ok": false, "error": "invalid_ai_actor_or_result"}
	var skill: Dictionary = {}
	if actor.kind in ["monster", "boss"] and actor.has_data_id and not actor.data_id.is_empty():
		var definition: Dictionary = monsters.get(actor.data_id, {})
		if definition.is_empty() or typeof(definition.get("aiPattern")) != TYPE_ARRAY:
			return {"ok": false, "error": "unknown_ai_monster:" + actor.data_id}
		var selected: Dictionary = select_weighted(definition["aiPattern"], provider)
		if not selected["ok"]:
			return selected
		var entry: Dictionary = selected["entry"]
		if not entry.is_empty():
			skill = _skill(skills, "S_00" if entry["action"] == "attack" else str(entry.get("skillId", "")))
		var plan: Dictionary = _plan(state, actor, skill, effects)
		if plan["hasPlan"]:
			return plan
		return _plan(state, actor, _skill(skills, "S_00"), effects)
	for id: String in actor.skill_ids:
		var candidate: Dictionary = _skill(skills, id)
		if candidate.is_empty():
			return {"ok": false, "error": "unknown_ai_actor_skill:" + id}
		if candidate.get("effectKind") == "damage" and actor.current_sp >= int(candidate["spCost"]):
			skill = candidate
			break
	if skill.is_empty():
		skill = _skill(skills, "S_00")
	return _plan(state, actor, skill, effects)

static func _plan(state: BattleState, actor: BattleActor, skill: Dictionary, effects: Dictionary) -> Dictionary:
	var empty: Dictionary = {"ok": true, "hasPlan": false, "error": "", "skill": {}, "targetId": "", "targetIds": []}
	if skill.is_empty() or skill.get("skillType") == "follow_up" or not BattleResolver.skill_capability(skill, effects)["ok"] or actor.current_sp < int(skill["spCost"]):
		return empty
	var targets: Dictionary = BattleTargeting.for_skill(state, actor.id, skill)
	if not targets["ok"] or targets["ids"].is_empty():
		return empty
	var ids: Array[String] = []
	if skill["target"] in ["enemy_all", "ally_all"]:
		ids.assign(targets["ids"])
	else:
		ids.append(targets["ids"][0])
	return {"ok": true, "hasPlan": true, "error": "", "skill": skill.duplicate(true), "targetId": targets["ids"][0], "targetIds": ids}

static func _skill(skills: Dictionary, id: String) -> Dictionary:
	var value: Variant = skills.get(id)
	return value if typeof(value) == TYPE_DICTIONARY else {}
