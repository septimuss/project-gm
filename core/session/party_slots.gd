extends RefCounted

const Timeline = preload("res://data/battle_timeline_config.gd")
const ORDER = Timeline.FORMATION_SLOT_IDS
const SLOT_COUNT: int = 6


static func default_slots(registry: DataRegistry) -> Array:
	if registry == null or not registry.is_ready():
		return []
	var party: Array[String] = registry.get_party_ids()
	if party.is_empty() or party.size() > SLOT_COUNT:
		return []
	var slots: Array = []
	slots.resize(SLOT_COUNT)
	for index: int in range(party.size()):
		slots[ORDER[index] - 1] = party[index]
	return slots if validation_error(slots, registry).is_empty() else []


static func validation_error(slots: Variant, registry: DataRegistry) -> String:
	if typeof(slots) != TYPE_ARRAY or slots.size() != SLOT_COUNT:
		return "A formation needs exactly six slots."
	var seen: Dictionary = {}
	for id: Variant in slots:
		if id == null:
			continue
		if typeof(id) != TYPE_STRING or registry.get_player(id).is_empty():
			return "The formation includes an unknown character."
		if seen.has(id):
			return "A character may occupy only one slot."
		seen[id] = true
	return "Place at least one character." if seen.is_empty() else ""


static func player_slots(slots: Array) -> Dictionary:
	var mapping: Dictionary = {}
	for index: int in range(slots.size()):
		if slots[index] != null:
			mapping[slots[index]] = index + 1
	return mapping


static func default_mapping(party: Array[Dictionary]) -> Dictionary:
	var mapping: Dictionary = {}
	for index: int in range(mini(party.size(), SLOT_COUNT)):
		mapping[party[index].get("playerId", "")] = ORDER[index]
	return mapping


static func matches_members(mapping: Dictionary, ids: Array[String]) -> bool:
	if mapping.size() != ids.size():
		return false
	var occupied: Array[int] = []
	for id: String in ids:
		var slot: Variant = mapping.get(id)
		if not BattleActor.integral(slot) or int(slot) not in ORDER or int(slot) in occupied:
			return false
		occupied.append(int(slot))
	return true
