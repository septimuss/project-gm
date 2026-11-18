class_name BattleState
extends RefCounted

const Slots = preload("res://core/session/party_slots.gd")

var actors: Array[BattleActor] = []
var formation: BattleFormation
var _ally_slots: Dictionary = {}
var active_actor_id: String = ""
var messages: Array[String] = []

static func create(source_actors: Array[BattleActor], ally_slots: Dictionary = {}) -> Dictionary:
	var state: BattleState = BattleState.new()
	var seen: Dictionary = {}
	for actor: BattleActor in source_actors:
		if actor == null:
			return {"ok": false, "error": "invalid_actor"}
		var error: String = actor.validation_error()
		if not error.is_empty():
			return {"ok": false, "error": error}
		if seen.has(actor.id):
			return {"ok": false, "error": "duplicate_actor:" + actor.id}
		seen[actor.id] = true
		state.actors.append(actor.copy())
	if not ally_slots.is_empty():
		var ids: Array[String] = []
		for actor: BattleActor in state.actors:
			if actor.is_ally():
				ids.append(actor.id)
		if not Slots.matches_members(ally_slots, ids):
			return {"ok": false, "error": "invalid_ally_slots"}
		state._ally_slots = ally_slots.duplicate()
	state.formation = BattleFormation.new(state.actors, ally_slots)
	return {"ok": true, "state": state, "error": ""}

static func from_snapshot(snapshot: Dictionary) -> Dictionary:
	if typeof(snapshot.get("actors")) != TYPE_ARRAY or typeof(snapshot.get("activeActorId")) != TYPE_STRING or typeof(snapshot.get("messages")) != TYPE_ARRAY:
		return {"ok": false, "error": "invalid_state"}
	var entries: Array[BattleActor] = []
	for entry: Variant in snapshot["actors"]:
		if typeof(entry) != TYPE_DICTIONARY:
			return {"ok": false, "error": "invalid_actor"}
		var parsed: Dictionary = BattleActor.from_snapshot(entry)
		if not parsed["ok"]:
			return parsed
		entries.append(parsed["actor"])
	var ally_slots: Variant = snapshot.get("allySlots", {})
	if typeof(ally_slots) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalid_ally_slots"}
	var result: Dictionary = create(entries, ally_slots)
	if not result["ok"]:
		return result
	var state: BattleState = result["state"]
	state.active_actor_id = snapshot["activeActorId"]
	for message: Variant in snapshot["messages"]:
		if typeof(message) != TYPE_STRING:
			return {"ok": false, "error": "invalid_messages"}
		state.messages.append(message)
	var error: String = state.validation_error()
	return result if error.is_empty() else {"ok": false, "error": error}

func validation_error() -> String:
	var seen: Dictionary = {}
	for actor: BattleActor in actors:
		if actor == null:
			return "invalid_actor"
		var error: String = actor.validation_error()
		if not error.is_empty():
			return error
		if seen.has(actor.id):
			return "duplicate_actor:" + actor.id
		seen[actor.id] = true
	if not active_actor_id.is_empty() and not seen.has(active_actor_id):
		return "invalid_active_actor"
	return ""

func copy() -> BattleState:
	var state: BattleState = BattleState.new()
	for actor: BattleActor in actors:
		state.actors.append(actor.copy())
	state.formation = formation
	state._ally_slots = _ally_slots.duplicate()
	state.active_actor_id = active_actor_id
	state.messages = messages.duplicate()
	return state

func to_snapshot() -> Dictionary:
	var snapshots: Array[Dictionary] = []
	for actor: BattleActor in actors:
		snapshots.append(actor.to_snapshot())
	var snapshot: Dictionary = {"actors": snapshots, "activeActorId": active_actor_id, "messages": messages.duplicate()}
	if not _ally_slots.is_empty():
		snapshot["allySlots"] = _ally_slots.duplicate()
	return snapshot

func formation_bonuses(actor: BattleActor) -> Array[Dictionary]:
	return formation.contributions(actors, actor)

func formation_stats(actor: BattleActor) -> Dictionary:
	return BattleFormation.totals(formation_bonuses(actor))

func get_actor(id: String) -> BattleActor:
	for actor: BattleActor in actors:
		if actor.id == id:
			return actor.copy()
	return null

func get_active_actor() -> BattleActor:
	return get_actor(active_actor_id)

func living(side: String = "all") -> Array[BattleActor]:
	var result: Array[BattleActor] = []
	for actor: BattleActor in actors:
		if actor.current_hp > 0 and (side == "all" or (side == "allies" and actor.is_ally()) or (side == "enemies" and not actor.is_ally())):
			result.append(actor.copy())
	return result

func get_result() -> String:
	var has_allies: bool = false
	var has_enemies: bool = false
	for actor: BattleActor in actors:
		has_allies = has_allies or actor.is_ally()
		has_enemies = has_enemies or not actor.is_ally()
	if has_enemies and living("enemies").is_empty():
		return "victory"
	if has_allies and living("allies").is_empty():
		return "defeat"
	return "in_progress"

func update_actor(updated: BattleActor, new_messages: Array[String] = []) -> BattleState:
	var state: BattleState = copy()
	for index: int in range(state.actors.size()):
		if state.actors[index].id == updated.id:
			state.actors[index] = updated.copy()
	state.messages.append_array(new_messages)
	return state

func apply_action(result: Dictionary) -> BattleState:
	return update_actor(result["defenderAfter"], result["messages"])

# Finish the timeline owner's turn while retaining its ID for presentation and follow-ups.
func complete_turn(definitions: Dictionary = {}) -> Dictionary:
	var error: String = BattleEffects.state_error(self, definitions)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var completed: BattleActor = get_active_actor()
	if completed == null:
		return {"ok": false, "error": "missing_attacker"}
	var delta: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	var next: BattleState = self
	if completed.current_hp > 0.0:
		var end: Dictionary = BattleEffects.complete_actor(completed)
		for id: String in end["expiredEffectIds"]:
			delta.append("%s expired from %s." % [definitions[id]["name"], completed.name])
		next = update_actor(end["actor"], delta)
	return {"ok": true, "state": next, "messages": delta, "feedbacks": feedbacks}

func start_turn(actor_id: String, definitions: Dictionary = {}) -> Dictionary:
	var error: String = BattleEffects.state_error(self, definitions)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var actor: BattleActor = get_actor(actor_id)
	if actor == null or actor.current_hp <= 0 or BattleEffects.is_stunned(actor, definitions) or get_result() != "in_progress":
		return {"ok": false, "error": "ineligible_actor"}
	var next: BattleState = copy()
	next.active_actor_id = actor_id
	return next._start_turn(actor, definitions)

func _start_turn(actor: BattleActor, definitions: Dictionary) -> Dictionary:
	var start: Dictionary = BattleEffects.start_actor(actor, definitions)
	if not start["ok"]:
		return start
	var next: BattleState = update_actor(start["actor"], start["messages"])
	if next.get_result() != "in_progress":
		next = BattleEffects.clear_state(next)
	start["state"] = next
	return start

func party_runtime() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for actor: BattleActor in actors:
		if actor.kind == "player":
			result.append({"playerId": actor.id, "currentHp": int(actor.current_hp) if BattleActor.integral(actor.current_hp) else actor.current_hp})
	return result


