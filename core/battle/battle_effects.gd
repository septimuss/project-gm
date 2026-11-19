class_name BattleEffects
extends RefCounted

const DamageConfig = preload("res://data/battle_damage_config.gd")

static func from_registry(registry: DataRegistry) -> Dictionary:
	var definitions: Dictionary = {}
	if registry != null and registry.is_ready():
		for definition: Dictionary in registry.get_dataset_snapshot()["battle_effects"]:
			definitions[definition["id"]] = definition.duplicate(true)
	return definitions

static func definition_error(definition: Dictionary) -> String:
	for key: String in ["id", "name"]:
		if typeof(definition.get(key)) != TYPE_STRING or str(definition[key]).is_empty():
			return "invalid_effect_definition:" + key
	if definition.get("category", "") not in ["buff", "debuff", "status"] or definition.get("stackPolicy", "") not in ["refresh", "extend_charges"]:
		return "unsupported_effect_definition"
	if definition.has("durationSeconds"):
		if definition.has("defaultDurationTurns") or not _number_in(definition["durationSeconds"], 0.0, INF) or float(definition["durationSeconds"]) <= 0.0 or definition.has("startOfTurn"):
			return "invalid_timed_duration"
	elif not BattleActor.integral(definition.get("defaultDurationTurns")) or int(definition["defaultDurationTurns"]) < 1:
		return "unsupported_effect_definition"
	var timed_error: String = _timed_definition_error(definition)
	if not timed_error.is_empty():
		return timed_error
	if definition.has("statModifiers"):
		if typeof(definition["statModifiers"]) != TYPE_DICTIONARY:
			return "invalid_effect_modifiers"
		for key: Variant in definition["statModifiers"]:
			var value: Variant = definition["statModifiers"][key]
			if key not in ["atkPercent", "defPercent"] or typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
				return "unsupported_effect_modifier:" + str(key)
	if definition.has("startOfTurn"):
		var periodic: Variant = definition["startOfTurn"]
		if typeof(periodic) != TYPE_DICTIONARY or periodic.get("kind") != "max_hp_percent_damage" or typeof(periodic.get("percent")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(periodic["percent"])) or float(periodic["percent"]) < 0:
			return "unsupported_periodic_effect"
		for key: Variant in periodic:
			if key not in ["kind", "percent"]:
				return "unsupported_periodic_effect"
	for key: Variant in definition:
		if key not in ["id", "name", "description", "category", "defaultDurationTurns", "stackPolicy", "iconTextureKey", "statModifiers", "startOfTurn", "durationSeconds", "intervalDamage", "intervalHeal", "speedPercent", "incomingBonus", "stun", "blocks", "charges", "resistanceShift"]:
			return "unsupported_effect_mechanic:" + str(key)
	return ""

static func _timed_definition_error(definition: Dictionary) -> String:
	for field: String in ["intervalDamage", "intervalHeal", "speedPercent", "incomingBonus", "stun", "blocks", "resistanceShift"]:
		if definition.has(field) and not definition.has("durationSeconds"):
			return "timed field requires durationSeconds: " + field
	if definition.has("speedPercent") and not _number_in(definition["speedPercent"], -1.0, INF):
		return "invalid_speed_modifier"
	if definition.has("stun") and typeof(definition["stun"]) != TYPE_BOOL:
		return "invalid_stun"
	if definition.has("incomingBonus") and not BattleFormula.profile_error({"incomingBonus": definition["incomingBonus"]}).is_empty():
		return "invalid_incoming_bonus"
	if definition.has("intervalDamage"):
		var tick: Variant = definition["intervalDamage"]
		if typeof(tick) != TYPE_DICTIONARY or not _number_in(tick.get("seconds"), 0.0, INF) or float(tick["seconds"]) <= 0.0 or not _number_in(tick.get("base"), 0.0, INF) or tick.get("type") not in DamageConfig.TYPED_DAMAGE:
			return "invalid_interval_damage"
	if definition.has("intervalHeal"):
		if definition["category"] != "buff" or definition.has("intervalDamage"):
			return "interval_heal_requires_buff_without_interval_damage"
		var tick: Variant = definition["intervalHeal"]
		if typeof(tick) != TYPE_DICTIONARY or tick.size() != 2 or not _number_in(tick.get("seconds"), 0.0, INF) or float(tick["seconds"]) <= 0.0 or not BattleActor.integral(tick.get("amount")) or float(tick["amount"]) <= 0.0:
			return "invalid_interval_heal"
	if definition.has("blocks"):
		var rule: Variant = definition["blocks"]
		if typeof(rule) != TYPE_DICTIONARY or rule.get("consume") not in ["never", "on_block"]:
			return "invalid_block_rule"
		if not _valid_list(rule.get("kinds"), ["damage", "element", "debuff", "secondary"]) or rule["kinds"].is_empty():
			return "invalid_block_kinds"
		if not _valid_list(rule.get("damageTypes", []), DamageConfig.DAMAGE_TYPES):
			return "invalid_block_damage_types"
		if not _valid_list(rule.get("skillKinds", []), ["damage", "heal", "special", "buff", "debuff", "application", "cleanse", "reaction", "periodic"]):
			return "invalid_block_skill_kinds"
		if rule["consume"] == "on_block" and not definition.has("charges"):
			return "block_requires_charges"
	if definition.has("resistanceShift"):
		var shift: Variant = definition["resistanceShift"]
		if typeof(shift) != TYPE_DICTIONARY or shift.get("type") not in DamageConfig.TYPED_DAMAGE or not BattleActor.integral(shift.get("steps")) or absi(int(shift["steps"])) != 1 or not definition.has("charges"):
			return "invalid_resistance_shift"
	if definition.has("charges") and (not definition.has("durationSeconds") or not BattleActor.integral(definition["charges"]) or int(definition["charges"]) < 1):
		return "invalid_effect_charges"
	if definition["stackPolicy"] == "extend_charges" and not definition.has("charges"):
		return "charge_stacking_requires_charges"
	return ""

static func _number_in(value: Variant, low: float, high: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func _valid_list(list: Variant, values: Array) -> bool:
	if typeof(list) != TYPE_ARRAY:
		return false
	for value: Variant in list:
		if typeof(value) != TYPE_STRING or value not in values:
			return false
	return true

static func actor_error(actor: BattleActor, definitions: Dictionary) -> String:
	if actor == null:
		return "invalid_actor"
	var error: String = actor.validation_error()
	if not error.is_empty():
		return error
	for effect: Dictionary in actor.active_effects:
		var id: String = effect["effectId"]
		if not definitions.has(id) or typeof(definitions[id]) != TYPE_DICTIONARY:
			return "unknown_effect:" + id
		var definition: Dictionary = definitions[id]
		error = definition_error(definition)
		if not error.is_empty() or definition["id"] != id:
			return error if not error.is_empty() else "effect_id_mismatch:" + id
		if effect.has("expiresAt") != definition.has("durationSeconds") or effect.has("nextTickAt") != (definition.has("intervalDamage") or definition.has("intervalHeal")) or effect.has("charges") != definition.has("charges"):
			return "effect_instance_mismatch:" + id
	return ""

static func state_error(state: BattleState, definitions: Dictionary) -> String:
	var error: String = state.validation_error()
	if not error.is_empty():
		return error
	for actor: BattleActor in state.actors:
		error = actor_error(actor, definitions)
		if not error.is_empty():
			return error
	return ""

static func ordered(actor: BattleActor) -> Array[Dictionary]:
	var entries: Array[Dictionary] = actor.active_effects.duplicate(true)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["effectId"]) < str(b["effectId"]))
	return entries

static func apply(actor: BattleActor, definition: Dictionary, source_id: String, now: float = 0.0, duration: float = -1.0) -> Dictionary:
	var error: String = definition_error(definition)
	if not error.is_empty() or source_id.is_empty() or actor == null or not actor.validation_error().is_empty():
		return {"ok": false, "error": error if not error.is_empty() else "invalid_effect_actor_or_source"}
	var next: BattleActor = actor.copy()
	var replacement: Dictionary = {"effectId": definition["id"], "sourceActorId": source_id}
	if definition.has("durationSeconds"):
		replacement["expiresAt"] = now + (float(definition["durationSeconds"]) if duration < 0.0 else duration)
		var interval: Dictionary = definition.get("intervalHeal", definition.get("intervalDamage", {}))
		if not interval.is_empty():
			replacement["nextTickAt"] = now + float(interval["seconds"])
	else:
		replacement["remainingTurns"] = int(definition["defaultDurationTurns"])
	if definition.has("charges"):
		replacement["charges"] = int(definition["charges"])
	for index: int in range(next.active_effects.size()):
		if next.active_effects[index]["effectId"] == definition["id"]:
			if definition["stackPolicy"] == "extend_charges":
				replacement["charges"] += int(next.active_effects[index]["charges"])
			next.active_effects[index] = replacement
			return {"ok": true, "actor": next, "error": ""}
	next.active_effects.append(replacement)
	return {"ok": true, "actor": next, "error": ""}

static func remove(actor: BattleActor, id: String) -> BattleActor:
	var next: BattleActor = actor.copy()
	next.active_effects.clear()
	for effect: Dictionary in actor.active_effects:
		if effect["effectId"] != id:
			next.active_effects.append(effect.duplicate(true))
	return next

static func clear_actor(actor: BattleActor) -> BattleActor:
	var next: BattleActor = actor.copy()
	next.active_effects.clear()
	next.element = ""
	next.element_stacks = 0
	return next

static func clear_state(state: BattleState) -> BattleState:
	var next: BattleState = state.copy()
	for index: int in range(next.actors.size()):
		next.actors[index] = clear_actor(next.actors[index])
	return next

static func derive(actor: BattleActor, definitions: Dictionary = {}, formation_stats: Dictionary = {}) -> Dictionary:
	var error: String = actor_error(actor, definitions)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var stats: Dictionary = actor.stats.duplicate(true)
	for effect: Dictionary in ordered(actor):
		var modifiers: Dictionary = definitions[effect["effectId"]].get("statModifiers", {})
		if modifiers.has("atkPercent"):
			var product: float = float(stats["atk"]) * (1.0 + float(modifiers["atkPercent"]))
			if not is_finite(product) or absf(product) >= 9223372036854775808.0:
				return {"ok": false, "error": "invalid_derived_stat"}
			stats["atk"] = product
		if modifiers.has("defPercent"):
			var product: float = float(stats["def"]) * (1.0 + float(modifiers["defPercent"]))
			if not is_finite(product) or absf(product) >= 9223372036854775808.0:
				return {"ok": false, "error": "invalid_derived_stat"}
			stats["def"] = product
	for key: String in ["atk", "def"]:
		var adjusted: float = float(stats[key]) + float(formation_stats.get(key, 0.0))
		if not is_finite(adjusted) or absf(adjusted) >= 9223372036854775808.0:
			return {"ok": false, "error": "invalid_derived_stat"}
		stats[key] = maxf(0.0, adjusted)
	return {"ok": true, "stats": stats, "error": ""}

static func complete_actor(actor: BattleActor) -> Dictionary:
	var next: BattleActor = actor.copy()
	var expired: Array[String] = []
	next.active_effects.clear()
	for effect: Dictionary in actor.active_effects:
		var entry: Dictionary = effect.duplicate(true)
		if entry.has("expiresAt"):
			next.active_effects.append(entry)
			continue
		entry["remainingTurns"] = int(entry["remainingTurns"]) - 1
		if entry["remainingTurns"] <= 0:
			expired.append(entry["effectId"])
		else:
			next.active_effects.append(entry)
	return {"actor": next, "expiredEffectIds": expired}

static func start_actor(actor: BattleActor, definitions: Dictionary) -> Dictionary:
	var error: String = actor_error(actor, definitions)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var next: BattleActor = actor.copy()
	var messages: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	for effect: Dictionary in ordered(actor):
		if next.current_hp <= 0:
			break
		var definition: Dictionary = definitions[effect["effectId"]]
		if not definition.has("startOfTurn"):
			continue
		var damage: int = maxi(1, floori(float(actor.stats["maxHp"]) * float(definition["startOfTurn"]["percent"])))
		var actual: float = minf(next.current_hp, damage)
		next.current_hp = maxf(0, next.current_hp - damage)
		messages.append("%s took %s damage from %s." % [actor.name, str(int(actual)) if BattleActor.integral(actual) else str(actual), definition["name"]])
		feedbacks.append({"kind": "damage", "targetActorId": actor.id, "value": int(actual) if BattleActor.integral(actual) else actual})
	return {"ok": true, "actor": next, "messages": messages, "feedbacks": feedbacks, "error": ""}

static func is_stunned(actor: BattleActor, definitions: Dictionary) -> bool:
	for effect: Dictionary in actor.active_effects:
		var definition: Dictionary = definitions.get(effect["effectId"], {})
		if definition.get("stun", false):
			return true
	return false

static func effective_speed(actor: BattleActor, definitions: Dictionary, formation_speed: float = 0.0) -> float:
	var speed: float = actor.speed
	for effect: Dictionary in actor.active_effects:
		var definition: Dictionary = definitions.get(effect["effectId"], {})
		speed *= 1.0 + float(definition.get("speedPercent", 0.0))
	return clampf(speed + formation_speed, 0.0, BattleActor.TimelineConfig.MAX_SPEED)

# Display category order is intentionally different from evaluation's effect-ID order.
static func indicators(actor: BattleActor, definitions: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for effect: Dictionary in actor.active_effects:
		if definitions.has(effect["effectId"]):
			entries.append(definitions[effect["effectId"]].duplicate(true))
	var ranks: Dictionary = {"buff": 0, "debuff": 1, "status": 2}
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["id"]) < str(b["id"]) if a["category"] == b["category"] else int(ranks[a["category"]]) < int(ranks[b["category"]]))
	return entries
