class_name BattleResolver
extends RefCounted

const DamageConfig = preload("res://data/battle_damage_config.gd")
const ElementConfig = preload("res://data/battle_element_config.gd")

static func skill_capability(skill: Dictionary, definitions: Dictionary = {}) -> Dictionary:
	if skill.get("effectKind", "") not in ["damage", "heal", "special", "buff", "debuff", "application", "cleanse"]:
		return {"ok": false, "error": "unsupported_effect"}
	for key: String in ["id", "name", "target"]:
		if typeof(skill.get(key)) != TYPE_STRING or str(skill[key]).is_empty():
			return {"ok": false, "error": "invalid_skill"}
	if skill["target"] not in ["enemy_one", "enemy_all", "ally_one", "ally_all", "self"]:
		return {"ok": false, "error": "invalid_target_kind"}
	var activation: Variant = skill.get("skillType", "battle")
	if activation not in ["normal", "battle", "follow_up"]:
		return {"ok": false, "error": "invalid_skill_type"}
	if skill.has("partySpCost") or not BattleActor.integral(skill.get("spCost")) or int(skill["spCost"]) < 0 or (activation != "battle" and int(skill["spCost"]) != 0):
		return {"ok": false, "error": "invalid_cost"}
	if not skill.has("power") or (skill["power"] != null and (typeof(skill["power"]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(skill["power"])))):
		return {"ok": false, "error": "invalid_power"}
	if skill["effectKind"] == "cleanse" and skill["power"] != null:
		return {"ok": false, "error": "invalid_power"}
	if skill.has("targetRow") and skill["targetRow"] not in BattleTargeting.ROW_POLICIES:
		return {"ok": false, "error": "invalid_target_row"}
	if skill.has("timelineShift"):
		var shift: Variant = skill["timelineShift"]
		if typeof(shift) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(shift)):
			return {"ok": false, "error": "invalid_timeline_shift"}
	var damage_error: String = BattleFormula.damage_skill_error(skill)
	if not damage_error.is_empty():
		return {"ok": false, "error": damage_error}
	var follow_up_problem: String = follow_up_error(skill)
	if not follow_up_problem.is_empty():
		return {"ok": false, "error": follow_up_problem}
	var application_problem: String = application_error(skill)
	if not application_problem.is_empty():
		return {"ok": false, "error": application_problem}
	var id: Variant = skill.get("appliedEffectId", "")
	if id != null and (typeof(id) != TYPE_STRING):
		return {"ok": false, "error": "invalid_effect_id"}
	if skill["effectKind"] in ["special", "buff", "debuff"] and (id == null or id == ""):
		return {"ok": false, "error": "missing_effect_definition"}
	if id != null and id != "":
		if not definitions.has(id):
			return {"ok": false, "error": "unknown_effect:" + str(id)}
		if typeof(definitions[id]) != TYPE_DICTIONARY:
			return {"ok": false, "error": "invalid_effect_definition"}
		var error: String = BattleEffects.definition_error(definitions[id])
		if not error.is_empty() or definitions[id]["id"] != id:
			return {"ok": false, "error": error if not error.is_empty() else "effect_id_mismatch"}
	if skill.has("appliedElement"):
		var reaction: Dictionary = ElementConfig.REACTIONS[skill["appliedElement"]]
		var status: Dictionary = definitions.get(reaction["status"], {})
		if not BattleEffects.definition_error(status).is_empty() or not status.has("durationSeconds"):
			return {"ok": false, "error": "missing_reaction_status:" + str(reaction["status"])}
	return {"ok": true, "error": ""}

static func follow_up_error(skill: Dictionary) -> String:
	if skill.get("skillType") != "follow_up":
		return "follow_up_condition_requires_follow_up_skill" if skill.has("followUp") else ""
	var rule: Variant = skill.get("followUp")
	if typeof(rule) != TYPE_DICTIONARY or rule.get("event") not in ["hp_loss", "repulsion"]:
		return "invalid_follow_up_event"
	if rule.get("subject") not in ["source", "target"] or rule.get("relation") not in ["self", "ally", "enemy", "any"]:
		return "invalid_follow_up_condition"
	if rule.has("actionKind") and rule["actionKind"] not in ["turn", "follow_up"]:
		return "invalid_follow_up_action_kind"
	if rule.has("skillId") and (typeof(rule["skillId"]) != TYPE_STRING or rule["skillId"].is_empty()):
		return "invalid_follow_up_skill_id"
	var duration: Variant = skill.get("cooldownSeconds")
	if typeof(duration) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(duration)) or float(duration) < 0.0:
		return "invalid_follow_up_cooldown"
	return ""

static func application_error(skill: Dictionary) -> String:
	if skill.has("appliedElement") and (typeof(skill["appliedElement"]) != TYPE_STRING or not ElementConfig.REACTIONS.has(skill["appliedElement"])):
		return "unsupported_element"
	if skill.get("effectKind") == "application" and not skill.has("appliedElement") and skill.get("appliedEffectId", "") in ["", null]:
		return "missing_application"
	return ""

static func resolve(attacker_input: BattleActor, defender_input: BattleActor, skill: Dictionary, rolls: BattleRolls = null, definitions: Dictionary = {}, battle_seconds: float = 0.0, state: BattleState = null) -> Dictionary:
	var capability: Dictionary = skill_capability(skill, definitions)
	if not capability["ok"]:
		return capability
	for actor: BattleActor in [attacker_input, defender_input]:
		if actor == null:
			return {"ok": false, "error": "invalid_actor"}
		var error: String = BattleEffects.actor_error(actor, definitions)
		if not error.is_empty():
			return {"ok": false, "error": error}
	var attacker: BattleActor = attacker_input.copy()
	var defender_before: BattleActor = defender_input.copy()
	var defender_after: BattleActor = defender_before.copy()
	var attacker_derived: Dictionary = BattleEffects.derive(attacker, definitions, state.formation_stats(attacker) if state != null else {})
	var defender_formation: Dictionary = state.formation_stats(defender_before) if state != null else {}
	var defender_derived: Dictionary = BattleEffects.derive(defender_before, definitions, defender_formation)
	if not attacker_derived["ok"] or not defender_derived["ok"]:
		return {"ok": false, "error": "invalid_derived_stat"}
	var attacker_stats: Dictionary = attacker_derived["stats"]
	var defender_stats: Dictionary = defender_derived["stats"]
	var messages: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var gate: BattleEffectGate = BattleEffectGate.new(defender_after, definitions)
	var damage: float = 0.0
	var healed: float = 0.0
	var damage_type: String = ""
	var immunity_reason: String = ""
	var outcome: String = "hit"
	var kind: String = skill["effectKind"]
	messages.append("%s used %s." % [attacker.name, skill["name"]])
	if kind == "heal":
		var heal_amount: float = maxf(0.0, 0.0 if skill["power"] == null else float(skill["power"]))
		healed = minf(heal_amount, float(defender_before.stats["maxHp"]) - defender_before.current_hp)
		defender_after.current_hp += healed
		messages.append("%s recovered %s HP." % [defender_before.name, _number_text(healed)])
		feedbacks.append({"kind": "heal", "targetActorId": defender_before.id, "value": healed})
	elif kind in ["damage", "special"]:
		var hit: Dictionary = _damage(gate, skill, float(attacker_stats["atk"]), float(defender_stats["def"]), attacker, rolls)
		if not hit["ok"]:
			return hit
		damage = hit["loss"]
		damage_type = hit["damageType"]
		immunity_reason = hit["immunityReason"]
		messages.append_array(hit["messages"])
		feedbacks.append_array(hit["feedbacks"])
		_record_hp_loss(events, hit, defender_after)
	elif kind == "cleanse" and defender_after.current_hp > 0.0:
		_cleanse(defender_after, definitions, messages, feedbacks)
	var effect_id: Variant = skill.get("appliedEffectId", "")
	if defender_after.current_hp > 0.0 and effect_id not in [null, ""]:
		_apply_status(gate, skill, definitions[effect_id], attacker.id, battle_seconds, -1.0, messages, feedbacks)
	if defender_after.current_hp > 0.0 and skill.has("appliedElement"):
		var applied: Dictionary = _apply_element(gate, attacker, skill, definitions, battle_seconds, messages, feedbacks, defender_formation, rolls)
		if not applied["ok"]:
			return applied
		if applied.has("removedStacks"):
			events.append({"event": "repulsion", "element": applied["damageType"],
				"removedStacks": applied["removedStacks"], "targetAfter": defender_after.copy()})
			_record_hp_loss(events, applied, defender_after)
		damage += float(applied.get("loss", 0.0))
		if damage_type.is_empty():
			damage_type = applied.get("damageType", "")
			immunity_reason = applied.get("immunityReason", "")
	if not immunity_reason.is_empty():
		outcome = "immune"
	gate.finish()
	return {"ok": true, "error": "", "attacker": attacker, "defenderBefore": defender_before, "defenderAfter": defender_after, "skill": skill.duplicate(true),
		"outcome": outcome,
		"damage": damage, "healed": healed, "hpDelta": defender_after.current_hp - defender_before.current_hp,
		"damageType": damage_type, "immunityReason": immunity_reason, "messages": messages, "feedbacks": feedbacks, "events": events}

static func _cleanse(target: BattleActor, definitions: Dictionary, messages: Array[String], feedbacks: Array[Dictionary]) -> void:
	var retained: Array[Dictionary] = []
	var removed: PackedStringArray = []
	for effect: Dictionary in target.active_effects:
		var definition: Dictionary = definitions[effect["effectId"]]
		if definition["category"] in ["debuff", "status"]:
			removed.append(definition["name"])
		else:
			retained.append(effect)
	target.active_effects = retained
	if removed.is_empty():
		messages.append("%s has no effects to cleanse." % target.name)
	else:
		messages.append("%s was cleansed of %s." % [target.name, ", ".join(removed)])
		feedbacks.append({"kind": "cleanse", "targetActorId": target.id})

static func _record_hp_loss(events: Array[Dictionary], hit: Dictionary, defender: BattleActor) -> void:
	if float(hit["loss"]) > 0.0:
		events.append({"event": "hp_loss", "damageType": hit["damageType"], "amount": hit["loss"], "isCritical": hit["isCritical"], "targetAfter": defender.copy()})

static func _apply_element(gate: BattleEffectGate, source: BattleActor, skill: Dictionary, definitions: Dictionary,
		now: float, messages: Array[String], feedbacks: Array[Dictionary], formation_stats: Dictionary, rolls: BattleRolls) -> Dictionary:
	var target: BattleActor = gate.target
	var incoming: String = skill["appliedElement"]
	if gate.blocked(skill, "element"):
		_notify_block(target, "element", messages, feedbacks)
		return {"ok": true}
	if target.element.is_empty() or target.element == incoming:
		target.element = incoming
		target.element_stacks = mini(ElementConfig.MAX_STACKS, target.element_stacks + 1)
		messages.append("%s has %s x%d." % [target.name, incoming.capitalize(), target.element_stacks])
		feedbacks.append({"kind": "element", "targetActorId": target.id, "element": incoming, "value": target.element_stacks})
		return {"ok": true}
	var removed: int = target.element_stacks
	target.element = ""
	target.element_stacks = 0
	var reaction: Dictionary = ElementConfig.REACTIONS[incoming]
	var context: Dictionary = _flat_context("reaction", incoming, float(reaction["damage"]) * removed)
	messages.append("%s repulsion consumed %d stacks on %s." % [incoming.capitalize(), removed, target.name])
	feedbacks.append({"kind": "reaction", "targetActorId": target.id, "element": incoming, "value": removed})
	# Repulsion has its own damage event and can use the next charge.
	gate.finish()
	var hit: Dictionary = _flat_damage(gate, source, context, definitions, formation_stats, rolls)
	if not hit["ok"]:
		return hit
	messages.append_array(hit["messages"])
	feedbacks.append_array(hit["feedbacks"])
	if target.current_hp > 0.0:
		_apply_status(gate, context, definitions[reaction["status"]], source.id, now,
			float(reaction["seconds"]) * removed, messages, feedbacks)
	hit["removedStacks"] = removed
	return hit

static func _apply_status(gate: BattleEffectGate, context: Dictionary, definition: Dictionary, source_id: String,
		now: float, duration: float, messages: Array[String], feedbacks: Array[Dictionary]) -> void:
	var target: BattleActor = gate.target
	var harmful: bool = definition["category"] in ["debuff", "status"]
	var blocked: bool = (harmful and gate.blocked(context, "debuff")) or gate.blocked(context, "secondary")
	if blocked:
		_notify_block(target, "debuff" if harmful else "effect", messages, feedbacks)
		return
	var applied: Dictionary = BattleEffects.apply(target, definition, source_id, now, duration)
	target.active_effects = applied["actor"].active_effects
	messages.append("%s gained %s." % [target.name, definition["name"]])
	if definition.has("durationSeconds"):
		feedbacks.append({"kind": "status", "targetActorId": target.id, "label": definition["name"]})

static func _notify_block(target: BattleActor, kind: String, messages: Array[String], feedbacks: Array[Dictionary]) -> void:
	messages.append("%s blocked %s application." % [target.name, kind])
	feedbacks.append({"kind": "application_blocked", "targetActorId": target.id, "label": kind})

static func _flat_context(category: String, damage_type: String, base: float) -> Dictionary:
	return {"effectKind": category, "damageType": damage_type, "power": 0.0, "flatBonus": base}

static func _flat_damage(gate: BattleEffectGate, source: BattleActor, context: Dictionary, definitions: Dictionary, formation_stats: Dictionary, rolls: BattleRolls = null) -> Dictionary:
	var derived: Dictionary = BattleEffects.derive(gate.target, definitions, formation_stats)
	if not derived["ok"]:
		return {"ok": false, "error": derived["error"]}
	return _damage(gate, context, 0.0, float(derived["stats"]["def"]), source, rolls)

static func periodic_damage(source: BattleActor, target: BattleActor, definition: Dictionary, definitions: Dictionary, formation_stats: Dictionary = {}) -> Dictionary:
	var gate: BattleEffectGate = BattleEffectGate.new(target, definitions)
	var tick: Dictionary = definition["intervalDamage"]
	var result: Dictionary = _flat_damage(gate, source, _flat_context("periodic", tick["type"], tick["base"]), definitions, formation_stats)
	if result["ok"]:
		gate.finish()
	return result

# Shared T03 formula and actual HP-loss feedback for attacks, reactions, and periodic ticks.
static func _damage(gate: BattleEffectGate, context: Dictionary, attack: float, defense: float, source: BattleActor, rolls: BattleRolls) -> Dictionary:
	var target: BattleActor = gate.target
	var damage_type: String = context.get("damageType", "physical")
	var result: Dictionary
	if gate.blocked(context, "damage"):
		result = {"amount": 0.0, "immunityReason": "effect_block"}
	else:
		var outgoing: Dictionary = source.damage_profile if source != null else {}
		result = BattleFormula.damage(attack, defense, context, outgoing, gate.incoming_profile(damage_type))
	if not is_finite(result["amount"]):
		return {"ok": false, "error": "invalid_damage"}
	var immunity_reason: String = result["immunityReason"]
	var amount: float = result["amount"]
	var critical: bool = false
	if amount > 0.0 and target.current_hp > 0.0 and damage_type != "fixed" and context["effectKind"] != "periodic":
		if rolls == null:
			return {"ok": false, "error": "missing_critical_roll_provider"}
		var roll: Dictionary = rolls.next_critical()
		if not roll["ok"]:
			return roll
		critical = int(roll["value"]) <= int(source.stats["cri"])
		if critical:
			amount *= DamageConfig.CRITICAL_MULTIPLIER
	if not is_finite(amount):
		return {"ok": false, "error": "invalid_damage"}
	var loss: float = minf(target.current_hp, floorf(amount))
	target.current_hp -= loss
	var messages: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	if not immunity_reason.is_empty():
		messages.append("%s was immune to %s damage." % [target.name, damage_type])
		feedbacks.append({"kind": "immune", "targetActorId": target.id, "value": 0,
			"damageType": damage_type, "immunityReason": immunity_reason})
	else:
		messages.append("%s took %s damage." % [target.name, _number_text(loss)])
		feedbacks.append({"kind": "damage", "targetActorId": target.id, "value": loss,
			"isCritical": critical, "damageType": damage_type, "resistance": result["resistance"]})
	return {"ok": true, "loss": loss, "isCritical": critical, "damageType": damage_type, "immunityReason": immunity_reason,
		"messages": messages, "feedbacks": feedbacks}

static func _number_text(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)

