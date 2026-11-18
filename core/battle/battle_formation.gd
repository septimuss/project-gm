class_name BattleFormation
extends RefCounted

const Roles = preload("res://data/battle_resource_config.gd")
const Config = preload("res://data/battle_timeline_config.gd")

var _slots: Dictionary[String, int] = {}
var _rows: Dictionary[String, String] = {}
var _encounter_order: Dictionary[String, int] = {}


func _init(actors: Array[BattleActor], ally_slots: Dictionary = {}) -> void:
	var allies: int = 0
	var enemies: int = 0
	for actor: BattleActor in actors:
		var index: int = allies if actor.is_ally() else enemies
		var default_slot: int = Config.FORMATION_SLOT_IDS[index] if index < Config.FORMATION_SLOT_IDS.size() else index + 1
		var slot: int = int(ally_slots.get(actor.id, default_slot)) if actor.is_ally() else default_slot
		_encounter_order[actor.id] = _encounter_order.size()
		_slots[actor.id] = slot
		# Allies face left; enemies face right. The middle-facing column is front.
		var left_column: bool = (slot - 1) % 2 == 0
		_rows[actor.id] = "front" if left_column == actor.is_ally() else "rear"
		if actor.is_ally():
			allies += 1
		else:
			enemies += 1


func slot_id(actor_id: String) -> int:
	return _slots.get(actor_id, 0)


func row(actor_id: String) -> String:
	return _rows.get(actor_id, "")


func acts_first(id: String, speed: float, other_id: String, other_speed: float) -> bool:
	if speed != other_speed:
		return speed > other_speed
	if slot_id(id) != slot_id(other_id):
		return slot_id(id) < slot_id(other_id)
	return _encounter_order[id] < _encounter_order[other_id]

static func passive_error(passive: Variant) -> String:
	if typeof(passive) != TYPE_DICTIONARY:
		return "expected formation passive object"
	if passive.is_empty():
		return ""
	for key: String in ["sourceSlots", "recipientSlots"]:
		var slots: Variant = passive.get(key)
		if typeof(slots) != TYPE_ARRAY or slots.is_empty():
			return "expected occupied slots for " + key
		for slot: Variant in slots:
			if not BattleActor.integral(slot) or int(slot) not in Config.FORMATION_SLOT_IDS:
				return "invalid slot for " + key
	if passive.get("stat") not in ["atk", "def", "speed"] or not BattleActor.integral(passive.get("amount")):
		return "expected ATK, DEF, or SPEED and a flat integer amount"
	if passive.has("recipientClass") and (typeof(passive["recipientClass"]) != TYPE_STRING or not Roles.CLASS_SP.has(passive["recipientClass"])):
		return "invalid recipient class"
	return ""

func contributions(actors: Array[BattleActor], recipient: BattleActor) -> Array[Dictionary]:
	var bonuses: Array[Dictionary] = []
	if recipient.current_hp <= 0.0:
		return bonuses
	for source: BattleActor in actors:
		var passive: Dictionary = source.formation_passive
		if source.current_hp <= 0.0 or source.is_ally() != recipient.is_ally() or passive.is_empty():
			continue
		if not _has_slot(passive["sourceSlots"], slot_id(source.id)) or not _has_slot(passive["recipientSlots"], slot_id(recipient.id)):
			continue
		if passive.has("recipientClass") and passive["recipientClass"] != recipient.sp_role:
			continue
		bonuses.append({"sourceId": source.id, "sourceName": source.name, "stat": passive["stat"], "amount": passive["amount"]})
	return bonuses

static func totals(bonuses: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for bonus: Dictionary in bonuses:
		var stat: String = bonus["stat"]
		result[stat] = float(result.get(stat, 0.0)) + float(bonus["amount"])
	return result

static func _has_slot(slots: Array, id: int) -> bool:
	# JSON stores slot IDs as floats.
	for slot: Variant in slots:
		if int(slot) == id:
			return true
	return false
