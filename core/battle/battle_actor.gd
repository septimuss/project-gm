class_name BattleActor
extends RefCounted

const ElementConfig = preload("res://data/battle_element_config.gd")
const TimelineConfig = preload("res://data/battle_timeline_config.gd")
const ResourceConfig = preload("res://data/battle_resource_config.gd")
const STAT_KEYS: PackedStringArray = ["maxHp", "maxSp", "str", "vit", "dex", "int", "atk", "def", "cri"]
var id: String = ""
var kind: String = ""
var name: String = ""
var level: int = 1
var stats: Dictionary = {}
var speed: float = TimelineConfig.DEFAULT_SPEED
var current_hp: float = 0.0
var current_sp: int = 0
var sp_role: String = ""
var damage_profile: Dictionary = {}
var is_guarding: bool = false
var element: String = ""
var element_stacks: int = 0
var active_effects: Array[Dictionary] = []
var skill_ids: Array[String] = []
var follow_up_skill_id: String = ""
var formation_passive: Dictionary = {}
var data_id: String = ""
var has_data_id: bool = false
var battle_sprite_key: String = ""
var has_battle_sprite_key: bool = false

static func integral(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value))

static func from_snapshot(snapshot: Dictionary) -> Dictionary:
	if typeof(snapshot.get("activeEffects", [])) != TYPE_ARRAY:
		return {"ok": false, "error": "invalid_effects"}
	var effects_error: String = effect_entries_error(snapshot.get("activeEffects", []))
	if not effects_error.is_empty():
		return {"ok": false, "error": effects_error}
	for key: String in ["id", "kind", "name"]:
		if typeof(snapshot.get(key)) != TYPE_STRING or str(snapshot[key]).is_empty():
			return {"ok": false, "error": "invalid_actor_" + key}
	if snapshot["kind"] not in ["player", "summon", "monster", "boss"]:
		return {"ok": false, "error": "invalid_actor_kind"}
	if not integral(snapshot.get("level")) or int(snapshot["level"]) < 1:
		return {"ok": false, "error": "invalid_actor_level"}
	if typeof(snapshot.get("stats")) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalid_actor_stats"}
	for key: String in STAT_KEYS:
		if not integral(snapshot["stats"].get(key)) or int(snapshot["stats"][key]) < 0:
			return {"ok": false, "error": "invalid_actor_stat:" + key}
	for key: String in ["currentHp", "currentSp"]:
		if typeof(snapshot.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(snapshot[key])) or (key == "currentSp" and not integral(snapshot[key])):
			return {"ok": false, "error": "invalid_actor_" + key}
	if typeof(snapshot.get("isGuarding")) != TYPE_BOOL or typeof(snapshot.get("skillIds")) != TYPE_ARRAY:
		return {"ok": false, "error": "invalid_actor_guard_or_skills"}
	for skill: Variant in snapshot["skillIds"]:
		if typeof(skill) != TYPE_STRING or str(skill).is_empty():
			return {"ok": false, "error": "invalid_actor_skill"}
	for key: String in ["dataId", "battleSpriteKey", "spRole", "followUpSkillId"]:
		if snapshot.has(key) and typeof(snapshot[key]) != TYPE_STRING:
			return {"ok": false, "error": "invalid_actor_" + key}
	var profile: Variant = snapshot.get("damageProfile", {})
	var profile_error: String = BattleFormula.profile_error(profile)
	if not profile_error.is_empty():
		return {"ok": false, "error": profile_error}
	var passive: Variant = snapshot.get("formationPassive", {})
	var passive_error: String = BattleFormation.passive_error(passive)
	if not passive_error.is_empty():
		return {"ok": false, "error": passive_error}
	var speed_value: Variant = snapshot.get("speed", TimelineConfig.DEFAULT_SPEED)
	if typeof(speed_value) not in [TYPE_INT, TYPE_FLOAT]:
		return {"ok": false, "error": "invalid_actor_speed"}
	if typeof(snapshot.get("element", "")) != TYPE_STRING or not integral(snapshot.get("elementStacks", 0)):
		return {"ok": false, "error": "invalid_element_stacks"}
	var actor: BattleActor = BattleActor.new()
	actor.element = snapshot.get("element", "")
	actor.element_stacks = int(snapshot.get("elementStacks", 0))
	actor.speed = float(speed_value)
	actor.sp_role = snapshot.get("spRole", "")
	actor.follow_up_skill_id = snapshot.get("followUpSkillId", "")
	actor.formation_passive = passive.duplicate(true)
	actor.damage_profile = profile.duplicate(true)
	actor.id = snapshot["id"]
	actor.kind = snapshot["kind"]
	actor.name = snapshot["name"]
	actor.level = int(snapshot["level"])
	for key: String in STAT_KEYS:
		actor.stats[key] = int(snapshot["stats"][key])
	actor.current_hp = float(snapshot["currentHp"])
	actor.current_sp = int(snapshot["currentSp"])
	actor.is_guarding = snapshot["isGuarding"]
	for effect: Dictionary in snapshot.get("activeEffects", []):
		actor.active_effects.append(effect.duplicate(true))
	for skill: String in snapshot["skillIds"]:
		actor.skill_ids.append(skill)
	actor.has_data_id = snapshot.has("dataId")
	actor.data_id = str(snapshot.get("dataId", ""))
	actor.has_battle_sprite_key = snapshot.has("battleSpriteKey")
	actor.battle_sprite_key = str(snapshot.get("battleSpriteKey", ""))
	var error: String = actor.validation_error()
	return {"ok": true, "actor": actor, "error": ""} if error.is_empty() else {"ok": false, "error": error}

static func effect_entries_error(entries: Array) -> String:
	var seen: Dictionary = {}
	for effect: Variant in entries:
		if typeof(effect) != TYPE_DICTIONARY or typeof(effect.get("effectId")) != TYPE_STRING or str(effect["effectId"]).is_empty() or typeof(effect.get("sourceActorId")) != TYPE_STRING or str(effect["sourceActorId"]).is_empty():
			return "invalid_effect_entry"
		if effect.has("expiresAt"):
			if effect.has("remainingTurns") or not _nonnegative_number(effect["expiresAt"]):
				return "invalid_effect_entry"
			if effect.has("nextTickAt") and not _nonnegative_number(effect["nextTickAt"]):
				return "invalid_effect_entry"
		elif not integral(effect.get("remainingTurns")) or int(effect["remainingTurns"]) < 1 or effect.has("nextTickAt"):
			return "invalid_effect_entry"
		if effect.has("charges") and (not integral(effect["charges"]) or int(effect["charges"]) < 1):
			return "invalid_effect_entry"
		if seen.has(effect["effectId"]):
			return "duplicate_effect:" + str(effect["effectId"])
		seen[effect["effectId"]] = true
	return ""

static func _nonnegative_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= 0.0

func validation_error() -> String:
	var passive_error: String = BattleFormation.passive_error(formation_passive)
	if not passive_error.is_empty():
		return passive_error
	if element_stacks < 0 or element_stacks > ElementConfig.MAX_STACKS or (element.is_empty() != (element_stacks == 0)) or (not element.is_empty() and not ElementConfig.REACTIONS.has(element)):
		return "invalid_element_stacks"
	var effects_error: String = effect_entries_error(active_effects)
	if not effects_error.is_empty():
		return effects_error
	if id.is_empty() or name.is_empty() or kind not in ["player", "summon", "monster", "boss"] or level < 1:
		return "invalid_actor"
	for key: String in STAT_KEYS:
		if not integral(stats.get(key)) or int(stats[key]) < 0:
			return "invalid_actor_stat:" + key
	var profile_error: String = BattleFormula.profile_error(damage_profile)
	if not profile_error.is_empty():
		return profile_error
	if not sp_role.is_empty() and not ResourceConfig.CLASS_SP.has(sp_role):
		return "invalid_sp_role"
	if not is_finite(speed) or speed < 0.0 or speed > TimelineConfig.MAX_SPEED:
		return "invalid_actor_speed"
	if not is_finite(current_hp) or current_hp < 0 or current_hp > int(stats["maxHp"]) or current_sp < 0 or current_sp > int(stats["maxSp"]):
		return "invalid_actor_hp_sp"
	for skill: String in skill_ids:
		if skill.is_empty():
			return "invalid_actor_skill"
	return ""

func copy() -> BattleActor:
	var actor: BattleActor = BattleActor.new()
	actor.id = id
	actor.kind = kind
	actor.name = name
	actor.level = level
	actor.stats = stats.duplicate(true)
	actor.speed = speed
	actor.current_hp = current_hp
	actor.current_sp = current_sp
	actor.sp_role = sp_role
	actor.damage_profile = damage_profile.duplicate(true)
	actor.is_guarding = is_guarding
	actor.element = element
	actor.element_stacks = element_stacks
	actor.active_effects = active_effects.duplicate(true)
	actor.skill_ids = skill_ids.duplicate()
	actor.follow_up_skill_id = follow_up_skill_id
	actor.formation_passive = formation_passive.duplicate(true)
	actor.data_id = data_id
	actor.has_data_id = has_data_id
	actor.battle_sprite_key = battle_sprite_key
	actor.has_battle_sprite_key = has_battle_sprite_key
	return actor

func to_snapshot() -> Dictionary:
	var snapshot: Dictionary = {"id": id, "kind": kind, "name": name, "level": level,
		"stats": stats.duplicate(true), "currentHp": current_hp, "currentSp": current_sp,
		"isGuarding": is_guarding, "activeEffects": active_effects.duplicate(true), "skillIds": skill_ids.duplicate()}
	if not formation_passive.is_empty():
		snapshot["formationPassive"] = formation_passive.duplicate(true)
	if not follow_up_skill_id.is_empty():
		snapshot["followUpSkillId"] = follow_up_skill_id
	if element_stacks > 0:
		snapshot["element"] = element
		snapshot["elementStacks"] = element_stacks
	if not damage_profile.is_empty():
		snapshot["damageProfile"] = damage_profile.duplicate(true)
	if not sp_role.is_empty():
		snapshot["spRole"] = sp_role
	if speed != TimelineConfig.DEFAULT_SPEED:
		snapshot["speed"] = speed
	if has_data_id:
		snapshot["dataId"] = data_id
	if has_battle_sprite_key:
		snapshot["battleSpriteKey"] = battle_sprite_key
	return snapshot

func is_ally() -> bool:
	return kind in ["player", "summon"]


