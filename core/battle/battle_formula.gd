class_name BattleFormula
extends RefCounted

const DamageConfig = preload("res://data/battle_damage_config.gd")
# Deterministic scalar formulas for effect-free stats; no RNG or effect hooks.
static func hit_chance(attacker_dex: int, defender_dex: int) -> int:
	return clampi(90 - (maxi(0, defender_dex) - maxi(0, attacker_dex)), 5, 100)

static func is_hit(chance: int, roll: float) -> bool:
	return roll <= chance


static func damage_skill_error(skill: Dictionary) -> String:
	var kind: Variant = skill.get("damageType", "physical")
	var deals_damage: bool = skill.get("effectKind") in ["damage", "special"]
	if not deals_damage and (skill.has("damageType") or skill.has("fixedDamage") or skill.has("flatBonus")):
		return "damage fields require a damaging skill"
	if typeof(kind) != TYPE_STRING or kind not in DamageConfig.DAMAGE_TYPES:
		return "unsupported damageType"
	if skill.has("flatBonus") and not _finite_number(skill["flatBonus"]):
		return "flatBonus must be finite"
	if kind == "fixed":
		var fixed: Variant = skill.get("fixedDamage")
		if not _finite_number(fixed) or float(fixed) < 0 or floorf(float(fixed)) != float(fixed):
			return "fixedDamage must be a nonnegative integer"
	elif skill.has("fixedDamage"):
		return "fixedDamage requires fixed damageType"
	return ""


static func profile_error(profile: Variant) -> String:
	if typeof(profile) != TYPE_DICTIONARY:
		return "damageProfile must be an object"
	for field: Variant in profile:
		var value: Variant = profile[field]
		match field:
			"resistances":
				if typeof(value) != TYPE_DICTIONARY:
					return "resistances must be an object"
				for kind: Variant in value:
					if kind not in DamageConfig.TYPED_DAMAGE or typeof(value[kind]) != TYPE_STRING or not DamageConfig.RESISTANCE_FACTORS.has(value[kind]):
						return "invalid resistance for " + str(kind)
			"outgoingBonus", "incomingBonus", "damageReduction":
				if typeof(value) != TYPE_DICTIONARY:
					return str(field) + " must be an object"
				for kind: Variant in value:
					if (kind != "all" and kind not in DamageConfig.DAMAGE_TYPES) or not _finite_number(value[kind]):
						return "invalid " + str(field) + " for " + str(kind)
					if field == "damageReduction" and (float(value[kind]) < 0 or float(value[kind]) > 1):
						return "damageReduction must be between 0 and 1"
			"blocks":
				if typeof(value) != TYPE_ARRAY:
					return "blocks must be an array"
				for kind: Variant in value:
					if kind != "all" and kind not in DamageConfig.DAMAGE_TYPES:
						return "invalid block for " + str(kind)
			_:
				return "unknown damageProfile field " + str(field)
	return ""


static func damage(attack: float, defense: float, skill: Dictionary, outgoing: Dictionary, incoming: Dictionary, guarding: bool) -> Dictionary:
	var kind: String = skill.get("damageType", "physical")
	var reduction: float = _group(incoming, "damageReduction", kind)
	if guarding and kind != "fixed":
		reduction += DamageConfig.GUARD_REDUCTION
	var resistance: String = "normal"
	if kind != "fixed":
		var ratings: Dictionary = incoming.get("resistances", {})
		resistance = ratings.get(kind, "normal")
	var blocks: Array = incoming.get("blocks", [])
	var immunity: String = ""
	if "all" in blocks or kind in blocks:
		immunity = "block"
	elif resistance == "null":
		immunity = "null_resistance"
	elif reduction >= 1.0:
		immunity = "damage_reduction"
	var result: float = 0.0
	if immunity.is_empty():
		if kind == "fixed":
			result = float(skill["fixedDamage"])
		else:
			# Existing damage power is a percentage. Healing keeps its flat-HP convention.
			var power: Variant = skill["power"]
			var coefficient: float = 1.0 if power == null else float(power) / 100.0
			var base: float = maxf(0.0, attack * coefficient + float(skill.get("flatBonus", 0.0)))
			var defense_factor: float = DamageConfig.DEFENSE_K / (DamageConfig.DEFENSE_K + maxf(0, defense))
			var scaled: float = base * defense_factor * maxf(0.0, 1.0 + _group(outgoing, "outgoingBonus", kind))
			scaled *= maxf(0.0, 1.0 + _group(incoming, "incomingBonus", kind))
			result = floorf(scaled * DamageConfig.RESISTANCE_FACTORS[resistance] * (1.0 - clampf(reduction, 0.0, 1.0)))
	return {"amount": result, "damageType": kind, "resistance": resistance, "immunityReason": immunity}


static func _group(profile: Dictionary, field: String, kind: String) -> float:
	var values: Dictionary = profile.get(field, {})
	return float(values.get("all", 0.0)) + float(values.get(kind, 0.0))


static func _finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))
