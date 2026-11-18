class_name BattleExitResult
extends RefCounted

var outcome: String
var entry_token: int = 0
var session_generation: int = 0
var encounter_id: String = ""
var return_field_id: String = ""
var return_panel_id: String = ""
var _party: Array[Dictionary] = []

func _init(result: String = "", entry: BattleEntryContext = null, party: Array[Dictionary] = []) -> void:
	outcome = result
	if entry != null:
		entry_token = entry.entry_token
		session_generation = entry.session_generation
		encounter_id = entry.encounter_id
		return_field_id = entry.return_field_id
		return_panel_id = entry.return_panel_id
	_party = party.duplicate(true)

func get_party_snapshot() -> Array[Dictionary]:
	return _party.duplicate(true)

func copy() -> BattleExitResult:
	var entry: BattleEntryContext = BattleEntryContext.new(entry_token, session_generation, encounter_id, return_field_id, return_panel_id)
	return BattleExitResult.new(outcome, entry, _party)

func matches(entry: BattleEntryContext) -> bool:
	return entry != null and entry_token == entry.entry_token and session_generation == entry.session_generation and encounter_id == entry.encounter_id and return_field_id == entry.return_field_id and return_panel_id == entry.return_panel_id
