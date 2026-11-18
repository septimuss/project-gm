class_name DataRegistry
extends RefCounted

const Validator = preload("res://data/validate_data.gd")
const DATA_FILES: Dictionary[String, String] = {
	"players": "res://data/chapter1/players.json",
	"party": "res://data/chapter1/party.json",
	"monsters": "res://data/chapter1/monsters.json",
	"skills": "res://data/chapter1/skills.json",
	"battle_effects": "res://data/chapter1/battle_effects.json",
	"encounters": "res://data/chapter1/encounters.json",
	"assets": "res://data/asset_paths.json",
	"field_definition": "res://data/field/FIELD_001.definition.json",
}
const LAYOUT_PATH: String = "res://data/field/fields/FIELD_001.layout.json"

var _ready: bool = false
var _errors: PackedStringArray = []
var _warnings: PackedStringArray = []
var _dataset: Dictionary = {}
var _players: Dictionary[String, Dictionary] = {}
var _monsters: Dictionary[String, Dictionary] = {}
var _skills: Dictionary[String, Dictionary] = {}
var _effects: Dictionary[String, Dictionary] = {}
var _encounters: Dictionary[String, Dictionary] = {}
var _fields: Dictionary[String, Dictionary] = {}

func is_ready() -> bool:
	return _ready

func get_errors() -> PackedStringArray:
	return _errors.duplicate()

func get_warnings() -> PackedStringArray:
	return _warnings.duplicate()

# Overrides permit isolated file fixtures without changing the authored dataset.
func load_and_validate(file_overrides: Dictionary[String, String] = {}) -> bool:
	_reset()
	var paths: Dictionary[String, String] = DATA_FILES.duplicate()
	for category: String in file_overrides:
		if not paths.has(category):
			_errors.append("[files] unknown category: " + category)
		else:
			paths[category] = file_overrides[category]
	var candidate: Dictionary = {}
	for category: String in paths:
		if category != "field_definition":
			candidate[category] = _read_json(paths[category], category)
	var metadata: Variant = _read_json(paths["field_definition"], "fields")
	var layout_path: String = LAYOUT_PATH
	candidate["fields"] = []
	if typeof(metadata) != TYPE_DICTIONARY:
		_errors.append("[fields] %s property root: expected object" % paths["field_definition"])
	elif typeof(metadata.get("layoutPath")) != TYPE_STRING or not metadata["layoutPath"].begins_with("res://"):
		_errors.append("[fields] %s property layoutPath: expected res:// path" % paths["field_definition"])
	else:
		layout_path = metadata["layoutPath"]
		var layout: Variant = _read_json(layout_path, "fields")
		if typeof(layout) != TYPE_DICTIONARY:
			_errors.append("[fields] %s property root: expected layout object" % layout_path)
		else:
			if metadata.has("panels") or metadata.has("lines"):
				_errors.append("[fields] %s property panels/lines: author these only in layoutPath" % paths["field_definition"])
			if typeof(layout.get("fieldId")) != TYPE_STRING or layout.get("fieldId") != metadata.get("id"):
				_errors.append("[fields] %s ID %s property fieldId: does not match definition ID %s" % [layout_path, layout.get("fieldId"), metadata.get("id")])
			var field: Dictionary = metadata.duplicate(true)
			field.erase("layoutPath")
			field["panels"] = layout.get("panels")
			field["lines"] = layout.get("lines")
			candidate["fields"].append(field)
	var sources: Dictionary = paths.duplicate()
	sources["fields"] = paths["field_definition"] + " | " + layout_path
	return _validate_and_commit(candidate, sources)

# Complete assembled definitions; useful for isolated in-memory authoring checks.
func load_from_dataset(candidate: Dictionary) -> bool:
	_reset()
	return _validate_and_commit(candidate, _default_sources())

func _read_json(path: String, category: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_errors.append("[%s] %s property file: cannot open (error %s)" % [category, path, FileAccess.get_open_error()])
		return null
	var parser: JSON = JSON.new()
	var result: Error = parser.parse(file.get_as_text())
	if result != OK:
		_errors.append("[%s] %s line %d property JSON: %s" % [category, path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data

func _default_sources() -> Dictionary:
	var sources: Dictionary = DATA_FILES.duplicate()
	sources["fields"] = DATA_FILES["field_definition"] + " | " + LAYOUT_PATH
	return sources

func _validate_and_commit(candidate: Dictionary, sources: Dictionary) -> bool:
	var validator: RefCounted = Validator.new()
	var diagnostics: Dictionary = validator.validate(candidate, sources)
	_errors.append_array(diagnostics["errors"])
	_warnings.append_array(diagnostics["warnings"])
	if not _errors.is_empty():
		return false
	_dataset = candidate.duplicate(true)
	_players = _index(_dataset["players"])
	_monsters = _index(_dataset["monsters"])
	_skills = _index(_dataset["skills"])
	_effects = _index(_dataset["battle_effects"])
	_encounters = _index(_dataset["encounters"])
	_fields = _index(_dataset["fields"])
	_ready = true
	return true

func _index(records: Array) -> Dictionary[String, Dictionary]:
	var result: Dictionary[String, Dictionary] = {}
	for record: Dictionary in records:
		result[record["id"]] = record
	return result

func _reset() -> void:
	_ready = false
	_errors.clear()
	_warnings.clear()
	_dataset.clear()
	_players.clear()
	_monsters.clear()
	_skills.clear()
	_effects.clear()
	_encounters.clear()
	_fields.clear()

func _lookup(index: Dictionary[String, Dictionary], category: String, id: String, required: bool) -> Dictionary:
	if _ready and index.has(id):
		return index[id].duplicate(true)
	if required:
		_errors.append("[%s] %s ID %s property lookup: %s" % [category, _default_sources()[category], id, "unknown ID" if _ready else "registry is not ready"])
	return {}

func get_player(id: String) -> Dictionary:
	return _lookup(_players, "players", id, false)

func require_player(id: String) -> Dictionary:
	return _lookup(_players, "players", id, true)

# Boss definitions share the source monster category.
func get_monster(id: String) -> Dictionary:
	return _lookup(_monsters, "monsters", id, false)

func require_monster(id: String) -> Dictionary:
	return _lookup(_monsters, "monsters", id, true)

func get_skill(id: String) -> Dictionary:
	return _lookup(_skills, "skills", id, false)

func require_skill(id: String) -> Dictionary:
	return _lookup(_skills, "skills", id, true)

func get_battle_effect(id: String) -> Dictionary:
	return _lookup(_effects, "battle_effects", id, false)

func require_battle_effect(id: String) -> Dictionary:
	return _lookup(_effects, "battle_effects", id, true)

func get_encounter(id: String) -> Dictionary:
	return _lookup(_encounters, "encounters", id, false)

func require_encounter(id: String) -> Dictionary:
	return _lookup(_encounters, "encounters", id, true)

func get_field(id: String) -> Dictionary:
	return _lookup(_fields, "fields", id, false)

func require_field(id: String) -> Dictionary:
	return _lookup(_fields, "fields", id, true)

func get_party_ids() -> Array[String]:
	var result: Array[String] = []
	if _ready:
		for id: String in _dataset["party"]:
			result.append(id)
	return result

# Array order and every nested value are preserved; all consumer data is copied.
func get_definitions(category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _ready and category in ["players", "monsters", "skills", "battle_effects", "encounters", "fields"]:
		for record: Dictionary in _dataset[category]:
			result.append(record.duplicate(true))
	return result

func get_dataset_snapshot() -> Dictionary:
	return _dataset.duplicate(true) if _ready else {}

func get_asset_path(key: String) -> String:
	return str(_dataset["assets"].get(key, "")) if _ready else ""
