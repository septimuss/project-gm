class_name BattlePartyResources
extends RefCounted

const Config = preload("res://data/battle_resource_config.gd")

var sp: int
var cap: int
var _cooldown_ends: Dictionary[String, Dictionary] = {}


func _init(settings: Dictionary = {}) -> void:
	cap = int(settings.get("max", Config.MAX_SP))
	sp = clampi(int(settings.get("starting", Config.STARTING_SP)), 0, cap)


func copy() -> BattlePartyResources:
	var result: BattlePartyResources = BattlePartyResources.new({"starting": sp, "max": cap})
	result._cooldown_ends = _cooldown_ends.duplicate(true)
	return result


static func is_normal(skill: Dictionary) -> bool:
	return skill.get("skillType", "battle") == "normal"


static func skill_cost(skill: Dictionary) -> int:
	return 0 if is_normal(skill) else int(skill.get("partySpCost", skill.get("spCost", 0)))


func remaining(actor_id: String, skill_id: String, battle_seconds: float) -> float:
	var ends: Dictionary = _cooldown_ends.get(actor_id, {})
	var seconds: float = float(ends.get(skill_id, 0.0)) - battle_seconds
	return seconds if seconds > 1e-9 else 0.0


func unavailable_reason(actor: BattleActor, skill: Dictionary, battle_seconds: float) -> String:
	if actor == null or not actor.is_ally() or actor.current_hp <= 0:
		return "Ally cannot act"
	if is_normal(skill):
		return ""
	var id: String = skill["id"]
	if id not in actor.skill_ids:
		return "Skill is not owned"
	if remaining(actor.id, id, battle_seconds) > 0.0:
		return "On cooldown"
	if sp < skill_cost(skill):
		return "Not enough party SP"
	return ""


# Called on the action's staged copy after target and availability checks.
func commit(actor_id: String, skill: Dictionary, battle_seconds: float) -> void:
	if is_normal(skill):
		return
	sp -= skill_cost(skill)
	start_cooldown(actor_id, skill, battle_seconds)


func start_cooldown(actor_id: String, skill: Dictionary, battle_seconds: float) -> void:
	var duration: float = float(skill.get("cooldownSeconds", Config.COOLDOWN_SECONDS))
	if duration > 0.0:
		var ends: Dictionary = _cooldown_ends.get(actor_id, {})
		ends[skill["id"]] = battle_seconds + duration
		_cooldown_ends[actor_id] = ends


func award(state: BattleState, actor: BattleActor, skill: Dictionary, hp_changes: Array[Dictionary]) -> void:
	var damaged: bool = false
	var healed: bool = false
	var rewarded_defenders: Dictionary[String, bool] = {}
	var gain: int = 0
	for change: Dictionary in hp_changes:
		healed = healed or float(change.get("healed", maxf(0.0, change["delta"]))) > 0.0
		if float(change.get("damage", maxf(0.0, -float(change["delta"])))) > 0.0:
			damaged = true
			var target_id: String = change["targetId"]
			if rewarded_defenders.has(target_id):
				continue
			var target: BattleActor = state.get_actor(target_id)
			if target.is_ally() and target.sp_role == "defender":
				gain += Config.CLASS_SP["defender"]
				rewarded_defenders[target_id] = true
	if actor.is_ally():
		if is_normal(skill) and damaged:
			gain += int(skill.get("basicSp", 0))
		if actor.sp_role == "supporter" or (actor.sp_role == "healer" and healed):
			gain += Config.CLASS_SP[actor.sp_role]
		var reward: Dictionary = skill.get("spReward", {})
		var trigger: String = reward.get("trigger", "")
		if trigger == "on_use" or (trigger == "on_damage" and damaged) or (trigger == "on_heal" and healed):
			gain += int(reward["amount"])
	sp = mini(sp + gain, cap)
