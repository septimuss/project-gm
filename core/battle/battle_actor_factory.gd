class_name BattleActorFactory
extends RefCounted

static func create_player(input: Dictionary) -> Dictionary:
	return _create(input, "player")

static func create_summon(input: Dictionary) -> Dictionary:
	return _create(input, "summon")

static func create_monster(definition: Dictionary, options: Dictionary = {}) -> Dictionary:
	var input: Dictionary = definition.duplicate(true)
	input["id"] = options.get("id", definition.get("id", ""))
	input["name"] = options.get("name", definition.get("name", ""))
	input["dataId"] = definition.get("id", "")
	input.erase("currentHp")
	input.erase("currentSp")
	return _create(input, "boss" if str(definition.get("id", "")).begins_with("BOSS_") else "monster")

static func _create(input: Dictionary, kind: String) -> Dictionary:
	if typeof(input.get("stats")) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalid_actor_stats"}
	var snapshot: Dictionary = input.duplicate(true)
	for key: String in ["currentHp", "currentSp"]:
		var maximum: String = "maxHp" if key == "currentHp" else "maxSp"
		if not BattleActor.integral(input["stats"].get(maximum)) or not BattleActor.integral(input.get(key, input["stats"][maximum])):
			return {"ok": false, "error": "invalid_actor_" + key}
		snapshot[key] = clampi(int(input.get(key, input["stats"][maximum])), 0, int(input["stats"][maximum]))
	snapshot["kind"] = kind
	snapshot["isGuarding"] = false
	snapshot["activeEffects"] = []
	return BattleActor.from_snapshot(snapshot)

static func create_from_entry(entry: BattleEntryContext, registry: DataRegistry) -> Dictionary:
	if entry == null or entry.entry_token < 1 or entry.session_generation < 0 or entry.encounter_id.is_empty() or entry.return_field_id.is_empty() or entry.return_panel_id.is_empty():
		return {"ok": false, "error": "invalid_entry"}
	if registry == null or not registry.is_ready():
		return {"ok": false, "error": "unavailable_registry"}
	var encounter: Dictionary = registry.get_encounter(entry.encounter_id)
	if encounter.is_empty():
		return {"ok": false, "error": "unknown_encounter:" + entry.encounter_id}
	return assemble(entry.get_party_snapshot(), encounter, registry)

static func assemble(party: Array[Dictionary], encounter: Dictionary, registry: DataRegistry) -> Dictionary:
	if registry == null or not registry.is_ready() or party.is_empty() or typeof(encounter.get("enemies")) != TYPE_ARRAY:
		return {"ok": false, "error": "invalid_entry_data"}
	var actors: Array[BattleActor] = []
	var seen: Dictionary = {}
	for member: Dictionary in party:
		var id: String = str(member.get("playerId", ""))
		var definition: Dictionary = registry.get_player(id)
		if definition.is_empty() or seen.has(id) or not BattleActor.integral(member.get("currentHp")) or not BattleActor.integral(member.get("currentSp")):
			return {"ok": false, "error": "invalid_party:" + id}
		seen[id] = true
		var encounter_skills: Dictionary = encounter.get("partySkills", {})
		for skill_id: String in encounter_skills.get(id, []):
			if skill_id not in definition["skillIds"]:
				definition["skillIds"].append(skill_id)
		var follow_ups: Dictionary = encounter.get("partyFollowUps", {})
		if follow_ups.has(id):
			definition["followUpSkillId"] = follow_ups[id]
		var passives: Dictionary = encounter.get("partyFormationPassives", {})
		if passives.has(id):
			definition["formationPassive"] = passives[id]
		definition["currentHp"] = member["currentHp"]
		definition["currentSp"] = member["currentSp"]
		var created: Dictionary = create_player(definition)
		if not created["ok"]:
			return created
		actors.append(created["actor"])
	var expanded: Array[String] = []
	var totals: Dictionary = {}
	for entry: Variant in encounter["enemies"]:
		if typeof(entry) != TYPE_DICTIONARY or not BattleActor.integral(entry.get("count", 1)) or int(entry.get("count", 1)) < 1:
			return {"ok": false, "error": "invalid_encounter_count"}
		var id: String = str(entry.get("monsterId", ""))
		if registry.get_monster(id).is_empty():
			return {"ok": false, "error": "unknown_monster:" + id}
		for repeat: int in range(int(entry.get("count", 1))):
			expanded.append(id)
			totals[id] = int(totals.get(id, 0)) + 1
	var indexes: Dictionary = {}
	for id: String in expanded:
		var definition: Dictionary = registry.get_monster(id)
		var index: int = int(indexes.get(id, 0)) + 1
		indexes[id] = index
		var suffix: String = String.chr(64 + index) if index <= 26 else str(index)
		var name: String = str(definition["name"]) + (" " + suffix if int(totals[id]) > 1 else "")
		var created: Dictionary = create_monster(definition, {"id": "%s_%d" % [id, index], "name": name})
		if not created["ok"]:
			return created
		actors.append(created["actor"])
	return BattleState.create(actors)

