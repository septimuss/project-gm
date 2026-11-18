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

static func choose(state: BattleState, actor_id: String, monsters: Dictionary, skills: Dictionary, provider: BattleAiRolls,
		effects: Dictionary = {}, party: BattlePartyResources = null, battle_seconds: float = 0.0) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "invalid_ai_dependencies"}
	var error: String = BattleEffects.state_error(state, effects)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var actor: BattleActor = state.get_actor(actor_id)
	if actor == null or actor.current_hp <= 0 or BattleEffects.is_stunned(actor, effects) or state.get_result() != "in_progress":
		return {"ok": false, "error": "invalid_ai_actor_or_result"}
	var resources: BattlePartyResources = party if party != null else BattlePartyResources.new()
	var basic: Dictionary = _plan(state, actor, _skill(skills, "S_00"), effects, resources, battle_seconds)
	if actor.kind in ["monster", "boss"] and actor.has_data_id and not actor.data_id.is_empty():
		var definition: Dictionary = monsters.get(actor.data_id, {})
		if definition.is_empty() or typeof(definition.get("aiPattern")) != TYPE_ARRAY:
			return {"ok": false, "error": "unknown_ai_monster:" + actor.data_id}
		var eligible: Array[Dictionary] = []
		for entry: Dictionary in definition["aiPattern"]:
			var plan: Dictionary = basic
			if entry["action"] == "skill":
				var skill: Dictionary = _skill(skills, entry.get("skillId", ""))
				plan = _plan(state, actor, skill, effects, resources, battle_seconds)
			if plan["hasPlan"]:
				eligible.append({"action": entry["action"], "rate": entry["rate"], "plan": plan})
		var selected: Dictionary = select_weighted(eligible, provider)
		if not selected["ok"]:
			return selected
		return selected["entry"].get("plan", basic)
	return basic

static func _plan(state: BattleState, actor: BattleActor, skill: Dictionary,
		effects: Dictionary, party: BattlePartyResources, battle_seconds: float) -> Dictionary:
	var available: Dictionary = BattleActionExecutor.availability(state, actor, skill, party, battle_seconds, effects)
	if not available["ok"]:
		return {"ok": true, "hasPlan": false, "error": "", "skill": {}, "targetId": "", "targetIds": []}
	var ids: Array[String] = available["ids"]
	if skill["target"] not in ["enemy_all", "ally_all"]:
		ids = [ids[0]]
	return {"ok": true, "hasPlan": true, "error": "", "skill": skill.duplicate(true), "targetId": ids[0], "targetIds": ids}

static func _skill(skills: Dictionary, id: String) -> Dictionary:
	var value: Variant = skills.get(id)
	return value if typeof(value) == TYPE_DICTIONARY else {}
