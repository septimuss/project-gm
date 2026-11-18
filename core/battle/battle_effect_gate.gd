class_name BattleEffectGate
extends RefCounted
# One gate per incoming skill (or periodic tick). Charges are committed once after its components.

const DamageConfig = preload("res://data/battle_damage_config.gd")

var target: BattleActor
var _definitions: Dictionary
var _spent: Dictionary[String, bool] = {}

func _init(actor: BattleActor, definitions: Dictionary) -> void:
	target = actor
	_definitions = definitions

func blocked(context: Dictionary, kind: String) -> bool:
	var category: String = context.get("effectKind", "")
	var damage_type: String = context.get("damageType", "physical" if category in ["damage", "special"] else "")
	for effect: Dictionary in target.active_effects:
		var definition: Dictionary = _definitions[effect["effectId"]]
		var rule: Dictionary = definition.get("blocks", {})
		var damage_types: Array = rule.get("damageTypes", [])
		var skill_kinds: Array = rule.get("skillKinds", [])
		if kind not in rule.get("kinds", []) or (not damage_types.is_empty() and damage_type not in damage_types) or (not skill_kinds.is_empty() and category not in skill_kinds):
			continue
		if rule["consume"] == "on_block":
			_spent[effect["effectId"]] = true
		return true
	return false

func incoming_profile(damage_type: String) -> Dictionary:
	var profile: Dictionary = target.damage_profile.duplicate(true)
	var bonus: Dictionary = profile.get("incomingBonus", {})
	var up: String = ""
	var down: String = ""
	for effect: Dictionary in target.active_effects:
		var definition: Dictionary = _definitions[effect["effectId"]]
		var additions: Dictionary = definition.get("incomingBonus", {})
		for key: String in additions:
			bonus[key] = float(bonus.get(key, 0.0)) + float(additions[key])
		var shift: Dictionary = definition.get("resistanceShift", {})
		if shift.get("type", "") == damage_type:
			if shift["steps"] > 0 and up.is_empty():
				up = effect["effectId"]
			elif shift["steps"] < 0 and down.is_empty():
				down = effect["effectId"]
	if not bonus.is_empty():
		profile["incomingBonus"] = bonus
	# At most one tier either way. Opposing active shifts cancel on this hit.
	if up.is_empty() != down.is_empty():
		var tiers: Array = DamageConfig.RESISTANCE_FACTORS.keys()
		var ratings: Dictionary = profile.get("resistances", {})
		var index: int = tiers.find(ratings.get(damage_type, "normal"))
		var shifted: int = clampi(index + (1 if down.is_empty() else -1), 0, tiers.size() - 1)
		if shifted != index:
			ratings[damage_type] = tiers[shifted]
			profile["resistances"] = ratings
		_spent[up if down.is_empty() else down] = true
	return profile

func finish() -> void:
	for index: int in range(target.active_effects.size() - 1, -1, -1):
		var entry: Dictionary = target.active_effects[index]
		if _spent.has(entry["effectId"]):
			entry["charges"] -= 1
			if entry["charges"] <= 0:
				target.active_effects.remove_at(index)
	_spent.clear()
