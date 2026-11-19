class_name BattleEffectClock
extends RefCounted

# Tick before expiring statuses at the same timestamp.
const EPSILON: float = 1e-10

static func next_timestamp(actors: Array[BattleActor]) -> float:
	var next: float = INF
	for actor: BattleActor in actors:
		if actor.current_hp <= 0.0:
			continue
		for effect: Dictionary in actor.active_effects:
			if not effect.has("expiresAt"):
				continue
			next = minf(next, float(effect["expiresAt"]))
			next = minf(next, float(effect.get("nextTickAt", INF)))
	return next

static func resolve_due(state: BattleState, now: float, definitions: Dictionary) -> Dictionary:
	var next: BattleState = state.copy()
	var messages: Array[String] = []
	var feedbacks: Array[Dictionary] = []
	for actor: BattleActor in next.actors:
		if actor.current_hp <= 0.0:
			continue
		for effect: Dictionary in actor.active_effects.duplicate():
			if actor.current_hp <= 0.0:
				break
			if not actor.active_effects.has(effect):
				continue
			var due: float = float(effect.get("nextTickAt", INF))
			if due > now + EPSILON or due > float(effect.get("expiresAt", INF)) + EPSILON:
				continue
			var id: String = effect["effectId"]
			var definition: Dictionary = definitions[id]
			if definition.has("intervalHeal"):
				var heal: Dictionary = definition["intervalHeal"]
				effect["nextTickAt"] = due + float(heal["seconds"])
				var healed: float = minf(float(heal["amount"]), float(actor.stats["maxHp"]) - actor.current_hp)
				if healed > 0.0:
					actor.current_hp += healed
					var amount_text: String = str(int(healed)) if BattleActor.integral(healed) else str(healed)
					messages.append("%s recovered %s HP from %s." % [actor.name, amount_text, definition["name"]])
					feedbacks.append({"kind": "heal", "targetActorId": actor.id, "value": healed})
				continue
			var source: BattleActor = next.get_actor(effect["sourceActorId"])
			var output: Dictionary = BattleResolver.periodic_damage(source, actor, definition, definitions, next.formation_stats(actor))
			if not output["ok"]:
				return output
			effect["nextTickAt"] = due + float(definition["intervalDamage"]["seconds"])
			messages.append("%s ticked on %s." % [definition["name"], actor.name])
			messages.append_array(output["messages"])
			for item: Dictionary in output["feedbacks"]:
				if item["kind"] == "damage":
					item["label"] = definition["name"]
				feedbacks.append(item)
	for actor: BattleActor in next.actors:
		for index: int in range(actor.active_effects.size() - 1, -1, -1):
			var effect: Dictionary = actor.active_effects[index]
			if float(effect.get("expiresAt", INF)) <= now + EPSILON:
				messages.append("%s expired from %s." % [definitions[effect["effectId"]]["name"], actor.name])
				actor.active_effects.remove_at(index)
	next.messages.append_array(messages)
	return {"ok": true, "state": next, "messages": messages, "feedbacks": feedbacks}
