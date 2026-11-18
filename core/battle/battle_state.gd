class_name BattleState
extends RefCounted

var actors: Array[BattleActor] = []
var formation: BattleFormation
var turn_order_actor_ids: Array[String] = []
var turn_index: int = 0
var messages: Array[String] = []

static func create(source_actors: Array[BattleActor]) -> Dictionary:
	var state: BattleState = BattleState.new()
	var ordered: Array[Dictionary] = []
	var seen: Dictionary = {}
	for index: int in range(source_actors.size()):
		var actor: BattleActor = source_actors[index]
		if actor == null:
			return {"ok": false, "error": "invalid_actor"}
		var error: String = actor.validation_error()
		if not error.is_empty():
			return {"ok": false, "error": error}
		if seen.has(actor.id):
			return {"ok": false, "error": "duplicate_actor:" + actor.id}
		seen[actor.id] = true
		state.actors.append(actor.copy())
		ordered.append({"id": actor.id, "dex": int(actor.stats["dex"]), "index": index})
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["index"]) < int(b["index"]) if a["dex"] == b["dex"] else int(a["dex"]) > int(b["dex"]))
	for entry: Dictionary in ordered:
		state.turn_order_actor_ids.append(str(entry["id"]))
	state.formation = BattleFormation.new(state.actors)
	return {"ok": true, "state": state, "error": ""}

static func from_snapshot(snapshot: Dictionary) -> Dictionary:
	if typeof(snapshot.get("actors")) != TYPE_ARRAY or typeof(snapshot.get("turnOrderActorIds")) != TYPE_ARRAY or not BattleActor.integral(snapshot.get("turnIndex")) or typeof(snapshot.get("messages")) != TYPE_ARRAY:
		return {"ok": false, "error": "invalid_state"}
	var entries: Array[BattleActor] = []
	for entry: Variant in snapshot["actors"]:
		if typeof(entry) != TYPE_DICTIONARY:
			return {"ok": false, "error": "invalid_actor"}
		var parsed: Dictionary = BattleActor.from_snapshot(entry)
		if not parsed["ok"]:
			return parsed
		entries.append(parsed["actor"])
	var result: Dictionary = create(entries)
	if not result["ok"]:
		return result
	var state: BattleState = result["state"]
	state.turn_order_actor_ids.clear()
	for id: Variant in snapshot["turnOrderActorIds"]:
		if typeof(id) != TYPE_STRING:
			return {"ok": false, "error": "invalid_turn_order"}
		state.turn_order_actor_ids.append(id)
	state.turn_index = int(snapshot["turnIndex"])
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
	var order_seen: Dictionary = {}
	for id: String in turn_order_actor_ids:
		if not seen.has(id) or order_seen.has(id):
			return "invalid_turn_order"
		order_seen[id] = true
	if seen.size() != order_seen.size() or (not turn_order_actor_ids.is_empty() and (turn_index < 0 or turn_index >= turn_order_actor_ids.size())) or (turn_order_actor_ids.is_empty() and turn_index != 0):
		return "invalid_turn_order"
	return ""

func copy() -> BattleState:
	var state: BattleState = BattleState.new()
	for actor: BattleActor in actors:
		state.actors.append(actor.copy())
	state.formation = formation
	state.turn_order_actor_ids = turn_order_actor_ids.duplicate()
	state.turn_index = turn_index
	state.messages = messages.duplicate()
	return state

func to_snapshot() -> Dictionary:
	var snapshots: Array[Dictionary] = []
	for actor: BattleActor in actors:
		snapshots.append(actor.to_snapshot())
	return {"actors": snapshots, "turnOrderActorIds": turn_order_actor_ids.duplicate(),
		"turnIndex": turn_index, "messages": messages.duplicate()}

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
	return get_actor(turn_order_actor_ids[turn_index]) if turn_index >= 0 and turn_index < turn_order_actor_ids.size() else null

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
	var attacker: BattleActor = result["attackerAfter"]
	var defender: BattleActor = result["defenderAfter"]
	if attacker.id == defender.id:
		defender = defender.copy()
		defender.current_sp = attacker.current_sp
		defender.is_guarding = attacker.is_guarding
	var state: BattleState = update_actor(attacker)
	return state.update_actor(defender, result["messages"])

func advance_turn() -> BattleState:
	if not validation_error().is_empty():
		return null
	var state: BattleState = copy()
	if get_result() != "in_progress" or turn_order_actor_ids.is_empty():
		return state
	for offset: int in range(1, turn_order_actor_ids.size() + 1):
		var next_index: int = (turn_index + offset) % turn_order_actor_ids.size()
		var actor: BattleActor = get_actor(turn_order_actor_ids[next_index])
		if actor != null and actor.current_hp > 0:
			state.turn_index = next_index
			break
	return state

# Age the current actor once. With a timeline, the next start is scheduled separately.
# Round-based core callers still use the original combined effect transition.
# Additive messages contains the transition delta, after the action's messages.
func complete_turn(definitions: Dictionary = {}, advance_initiative: bool = true) -> Dictionary:
	var error: String = BattleEffects.state_error(self, definitions)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var delta: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	# A timeline action sequence may still have live follow-ups after a side falls.
	if advance_initiative and get_result() != "in_progress":
		return {"ok": true, "state": BattleEffects.clear_state(self), "messages": delta, "feedbacks": feedbacks}
	var next: BattleState = copy()
	var completed: BattleActor = get_active_actor()
	if completed != null and completed.current_hp > 0:
		var end: Dictionary = BattleEffects.complete_actor(completed)
		for id: String in end["expiredEffectIds"]:
			delta.append("%s expired from %s." % [definitions[id]["name"], completed.name])
		next = next.update_actor(end["actor"], delta)
	if not advance_initiative:
		return {"ok": true, "state": next, "messages": delta, "feedbacks": feedbacks}
	next = next.advance_turn()
	for transition: int in range(maxi(1, turn_order_actor_ids.size())):
		if next.get_result() != "in_progress":
			return {"ok": true, "state": BattleEffects.clear_state(next), "messages": delta, "feedbacks": feedbacks}
		var active: BattleActor = next.get_active_actor()
		if active == null:
			return {"ok": true, "state": BattleEffects.clear_state(next), "messages": delta, "feedbacks": feedbacks}
		var start: Dictionary = next._start_turn(active, definitions)
		if not start["ok"]:
			return start
		next = start["state"]
		delta.append_array(start["messages"])
		feedbacks.append_array(start["feedbacks"])
		if next.get_result() != "in_progress":
			return {"ok": true, "state": BattleEffects.clear_state(next), "messages": delta, "feedbacks": feedbacks}
		if next.get_active_actor().current_hp > 0:
			return {"ok": true, "state": next, "messages": delta, "feedbacks": feedbacks}
		next = next.advance_turn()
	return {"ok": true, "state": BattleEffects.clear_state(next), "messages": delta, "feedbacks": feedbacks}

func start_turn(actor_id: String, definitions: Dictionary = {}) -> Dictionary:
	var error: String = BattleEffects.state_error(self, definitions)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var actor: BattleActor = get_actor(actor_id)
	if actor == null or actor.current_hp <= 0 or BattleEffects.is_stunned(actor, definitions) or get_result() != "in_progress":
		return {"ok": false, "error": "ineligible_actor"}
	var next: BattleState = copy()
	next.turn_index = next.turn_order_actor_ids.find(actor_id)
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
			result.append({"playerId": actor.id, "currentHp": int(actor.current_hp) if BattleActor.integral(actor.current_hp) else actor.current_hp, "currentSp": actor.current_sp})
	return result


