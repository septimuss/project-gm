class_name BattleFollowUpSequence
extends RefCounted

var _skills: Dictionary
var _effects: Dictionary
var _battle_seconds: float
var _queue: Array[Dictionary] = []
var _committed: Dictionary[String, bool] = {}


func _init(skills: Dictionary, effects: Dictionary, battle_seconds: float) -> void:
	_skills = skills
	_effects = effects
	_battle_seconds = battle_seconds


# Observe each event once. Later targets may already have changed the live state.
func observe(events: Array, party: BattlePartyResources) -> void:
	for event: Dictionary in events:
		var observed: BattleState = event.get("state")
		if observed == null:
			continue
		var candidates: Array[Dictionary] = []
		for actor: BattleActor in observed.actors:
			var skill: Dictionary = _skills.get(actor.follow_up_skill_id, {})
			if not _eligible(actor, skill, party) or not _matches(observed, actor, skill["followUp"], event):
				continue
			candidates.append({"actorId": actor.id, "skillId": skill["id"], "targetId": event["targetId"],
				"speed": BattleEffects.effective_speed(actor, _effects, observed.formation_stats(actor).get("speed", 0.0))})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return observed.formation.acts_first(a["actorId"], a["speed"], b["actorId"], b["speed"]))
		_queue.append_array(candidates)


func resolve_next(state: BattleState, party: BattlePartyResources, rolls: BattleRolls) -> Dictionary:
	while not _queue.is_empty():
		var candidate: Dictionary = _queue.pop_front()
		var actor: BattleActor = state.get_actor(candidate["actorId"])
		var skill: Dictionary = _skills.get(candidate["skillId"], {})
		if not _eligible(actor, skill, party):
			continue
		var legal: Dictionary = BattleTargeting.for_skill(state, actor.id, skill)
		if not legal["ok"]:
			return {"executed": false, "reason": legal["error"]}
		var ids: Array[String] = legal["ids"]
		if ids.is_empty():
			continue
		if skill["target"] not in ["enemy_all", "ally_all"]:
			var preferred: String = candidate["targetId"]
			ids = [preferred if preferred in ids else ids[0]]
		var output: Dictionary = BattleActionExecutor.execute_skill(
			state, skill, ids, rolls, _effects, party, _battle_seconds, actor.id)
		if output["executed"]:
			_committed[actor.id] = true
		return output
	return {}


func _eligible(actor: BattleActor, skill: Dictionary, party: BattlePartyResources) -> bool:
	return actor != null and actor.current_hp > 0.0 and not _committed.has(actor.id) \
		and skill.get("skillType") == "follow_up" and actor.follow_up_skill_id == skill["id"] \
		and not BattleEffects.is_stunned(actor, _effects) \
		and party.unavailable_reason(actor, skill, _battle_seconds, true).is_empty()


func _matches(state: BattleState, actor: BattleActor, rule: Dictionary, event: Dictionary) -> bool:
	if rule["event"] != event["event"] or (rule.has("skillId") and rule["skillId"] != event["skillId"]) \
			or (rule.has("actionKind") and rule["actionKind"] != event["actionKind"]):
		return false
	var subject: BattleActor = state.get_actor(event["actorId"] if rule["subject"] == "source" else event["targetId"])
	if subject == null:
		return false
	match str(rule["relation"]):
		"any": return true
		"self": return subject.id == actor.id
		"ally": return subject.is_ally() == actor.is_ally()
		"enemy": return subject.is_ally() != actor.is_ally()
	return false
