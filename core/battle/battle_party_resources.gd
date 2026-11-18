class_name BattlePartyResources
extends RefCounted

const Config = preload("res://data/battle_resource_config.gd")

class Pool:
	var sp: int
	var cap: int

	func _init(settings: Dictionary) -> void:
		cap = int(settings.get("max", Config.MAX_SP))
		sp = clampi(int(settings.get("starting", Config.STARTING_SP)), 0, cap)

	func gain(amount: int) -> void:
		sp += mini(amount, cap - sp)

var allies: Pool
var enemies: Pool
var _cooldown_ends: Dictionary[String, Dictionary] = {}


func _init(settings: Dictionary = {}) -> void:
	allies = Pool.new(settings.get("allies", {}))
	enemies = Pool.new(settings.get("enemies", {}))


func copy() -> BattlePartyResources:
	var result: BattlePartyResources = BattlePartyResources.new({
		"allies": {"starting": allies.sp, "max": allies.cap},
		"enemies": {"starting": enemies.sp, "max": enemies.cap},
	})
	result._cooldown_ends = _cooldown_ends.duplicate(true)
	return result


func pool(actor: BattleActor) -> Pool:
	return allies if actor.is_ally() else enemies


static func is_normal(skill: Dictionary) -> bool:
	return skill.get("skillType", "battle") == "normal"


static func skill_cost(skill: Dictionary) -> int:
	return int(skill["spCost"]) if skill.get("skillType", "battle") == "battle" else 0


func remaining(actor_id: String, skill_id: String, battle_seconds: float) -> float:
	var ends: Dictionary = _cooldown_ends.get(actor_id, {})
	var seconds: float = float(ends.get(skill_id, 0.0)) - battle_seconds
	return seconds if seconds > 1e-9 else 0.0


func unavailable_reason(actor: BattleActor, skill: Dictionary, battle_seconds: float, follow_up: bool = false) -> String:
	var id: String = skill["id"]
	if follow_up != (skill.get("skillType") == "follow_up"):
		return "Invalid activation kind"
	if follow_up:
		if actor.follow_up_skill_id != id:
			return "Follow-up is not equipped"
	elif id != "S_00" and id not in actor.skill_ids:
		return "Skill is not owned"
	if not is_normal(skill) and remaining(actor.id, id, battle_seconds) > 0.0:
		return "On cooldown"
	if pool(actor).sp < skill_cost(skill):
		return "Not enough party SP"
	return ""


# Commit on the staged resources only after availability is checked.
func commit(actor: BattleActor, skill: Dictionary, battle_seconds: float) -> void:
	if is_normal(skill):
		return
	pool(actor).sp -= skill_cost(skill)
	start_cooldown(actor.id, skill, battle_seconds)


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
	for change: Dictionary in hp_changes:
		healed = healed or float(change["healed"]) > 0.0
		if float(change["damage"]) <= 0.0:
			continue
		damaged = true
		var target_id: String = change["targetId"]
		if rewarded_defenders.has(target_id):
			continue
		var target: BattleActor = state.get_actor(target_id)
		if target.sp_role == "defender":
			pool(target).gain(Config.CLASS_SP["defender"])
			rewarded_defenders[target_id] = true

	var source_pool: Pool = pool(actor)
	if is_normal(skill) and damaged:
		source_pool.gain(int(skill.get("basicSp", 0)))
	if actor.sp_role == "supporter" or (actor.sp_role == "healer" and healed):
		source_pool.gain(Config.CLASS_SP[actor.sp_role])
	var reward: Dictionary = skill.get("spReward", {})
	var trigger: String = reward.get("trigger", "")
	if trigger == "on_use" or (trigger == "on_damage" and damaged) or (trigger == "on_heal" and healed):
		source_pool.gain(int(reward["amount"]))
