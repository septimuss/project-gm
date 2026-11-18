extends RefCounted

const Config = preload("res://data/battle_timeline_config.gd")
# Absorb floating-point rounding from subdividing an update, in seconds.
const TIME_EPSILON: float = BattleEffectClock.EPSILON

var positions: Dictionary[String, float] = {}
var elapsed_seconds: float = 0.0
var _formation: BattleFormation


func _init(actors: Array[BattleActor], formation: BattleFormation = null) -> void:
	_formation = formation if formation != null else BattleFormation.new(actors)
	for actor: BattleActor in actors:
		positions[actor.id] = Config.INITIAL_POSITION


# Interleave timeline crossings with battle-time effects. Feedback pauses the simulation.
func advance_battle(delta: float, state: BattleState, definitions: Dictionary) -> Dictionary:
	var remaining: float = maxf(0.0, delta)
	var next: BattleState = state
	var messages: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	while next.get_result() == "in_progress":
		var event_time: float = BattleEffectClock.next_timestamp(next.actors)
		var previous: float = elapsed_seconds
		var ready: String = advance(minf(remaining, maxf(0.0, event_time - previous)), next.actors, definitions, next)
		remaining = maxf(0.0, remaining - (elapsed_seconds - previous))
		if event_time > elapsed_seconds + TIME_EPSILON:
			return {"ok": true, "state": next, "ready": ready, "messages": messages, "feedbacks": feedbacks}
		var events: Dictionary = BattleEffectClock.resolve_due(next, elapsed_seconds, definitions)
		if not events["ok"]:
			return events
		next = events["state"]
		messages.append_array(events["messages"])
		feedbacks.append_array(events["feedbacks"])
		if not feedbacks.is_empty():
			break
	return {"ok": true, "state": next, "ready": "", "messages": messages, "feedbacks": feedbacks}


# Stop at the first crossing. The caller owns the pause and drops unused frame time.
func advance(delta: float, actors: Array[BattleActor], definitions: Dictionary = {}, state: BattleState = null) -> String:
	var speeds: Dictionary[String, float] = {}
	var crossings: Dictionary[String, float] = {}
	var elapsed: float = maxf(0.0, delta)
	var first_crossing: float = INF
	for actor: BattleActor in actors:
		if actor.current_hp <= 0 or BattleEffects.is_stunned(actor, definitions):
			continue
		var flat: float = state.formation_stats(actor).get("speed", 0.0) if state != null else 0.0
		var speed: float = BattleEffects.effective_speed(actor, definitions, flat)
		speeds[actor.id] = speed
		var remaining: float = Config.READY_POSITION - positions[actor.id]
		if remaining == 0.0:
			crossings[actor.id] = 0.0
		elif speed > 0.0:
			crossings[actor.id] = remaining * 10.0 / speed
		if crossings.has(actor.id):
			first_crossing = minf(first_crossing, crossings[actor.id])

	var reached: bool = first_crossing <= elapsed or (elapsed > 0.0 and first_crossing <= elapsed + TIME_EPSILON)
	if reached:
		elapsed = minf(elapsed, first_crossing)
	elapsed_seconds += elapsed
	var winner: BattleActor
	for actor: BattleActor in actors:
		if not speeds.has(actor.id):
			continue
		var crossing: float = crossings.get(actor.id, INF)
		var simultaneous: bool = reached and crossing <= first_crossing + (TIME_EPSILON if first_crossing > 0.0 else 0.0)
		if simultaneous:
			positions[actor.id] = Config.READY_POSITION
			if winner == null or _formation.acts_first(actor.id, speeds[actor.id], winner.id, speeds[winner.id]):
				winner = actor
		else:
			positions[actor.id] = minf(Config.READY_POSITION, positions[actor.id] + elapsed * speeds[actor.id] / 10.0)
	return winner.id if winner != null else ""


func apply_setback(id: String, delay: float) -> void:
	move_actor(id, -delay)


func move_actor(id: String, delta: float) -> Dictionary:
	if not positions.has(id) or not is_finite(delta):
		return {}
	var before: float = positions[id]
	var after: float = clampf(before + delta, 0.0, Config.READY_POSITION)
	if before == after:
		return {}
	positions[id] = after
	return {"actorId": id, "before": before, "after": after}

