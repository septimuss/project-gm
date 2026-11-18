class_name BattleEntryContext
extends RefCounted

var entry_token: int
var session_generation: int
var encounter_id: String
var return_field_id: String
var return_panel_id: String
var _party: Array[Dictionary] = []

func _init(token: int = 0, generation: int = 0, encounter: String = "", field_id: String = "", panel_id: String = "", party: Array[Dictionary] = []) -> void:
	entry_token = token
	session_generation = generation
	encounter_id = encounter
	return_field_id = field_id
	return_panel_id = panel_id
	_party = party.duplicate(true)

func get_party_snapshot() -> Array[Dictionary]:
	return _party.duplicate(true)

func copy() -> BattleEntryContext:
	return BattleEntryContext.new(entry_token, session_generation, encounter_id, return_field_id, return_panel_id, _party)

func to_dictionary() -> Dictionary:
	return {"entryToken": entry_token, "sessionGeneration": session_generation, "encounterId": encounter_id,
		"returnFieldId": return_field_id, "returnPanelId": return_panel_id, "party": get_party_snapshot()}
