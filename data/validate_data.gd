extends RefCounted

const ResourceConfig = preload("res://data/battle_resource_config.gd")

const CATEGORIES: PackedStringArray = ["players", "monsters", "skills", "battle_effects", "encounters", "fields"]
const ID_PATTERNS: Dictionary = {
	"players": "^PLAYER_[0-9]+$", "monsters": "^(MON|BOSS)_[0-9]+$",
	"skills": "^S_[0-9]+$", "fields": "^FIELD_[0-9]+$",
}
const PANEL_ASSETS: Dictionary = {
	"start": "field_panel_start", "battle": "field_panel_battle",
	"event": "field_panel_event", "town": "field_panel_town", "boss": "field_panel_boss",
}

var _errors: PackedStringArray = []
var _warnings: PackedStringArray = []
var _sources: Dictionary = {}
var _assets: Dictionary = {}

func validate(dataset: Dictionary, sources: Dictionary) -> Dictionary:
	_errors.clear()
	_warnings.clear()
	_sources = sources
	var records: Dictionary = {}
	for category: String in CATEGORIES:
		records[category] = _records(dataset.get(category), category)
	_assets = _object(dataset.get("assets"), _context("assets"), "root")
	_validate_assets()
	var skills: Dictionary = _ids(records["skills"])
	var effects: Dictionary = _ids(records["battle_effects"])
	var monsters: Dictionary = _ids(records["monsters"])
	var players: Dictionary = _ids(records["players"])
	var encounters: Dictionary = _ids(records["encounters"])
	for index: int in range(records["players"].size()):
		_validate_actor(records["players"][index], _context("players", index, records["players"][index]), skills, false)
	for index: int in range(records["monsters"].size()):
		_validate_actor(records["monsters"][index], _context("monsters", index, records["monsters"][index]), skills, true)
	for index: int in range(records["skills"].size()):
		_validate_skill(records["skills"][index], _context("skills", index, records["skills"][index]), effects, skills)
	for index: int in range(records["battle_effects"].size()):
		_validate_effect(records["battle_effects"][index], _context("battle_effects", index, records["battle_effects"][index]))
	for index: int in range(records["encounters"].size()):
		_validate_encounter(records["encounters"][index], _context("encounters", index, records["encounters"][index]), monsters, players, skills)
	for index: int in range(records["fields"].size()):
		_validate_field(records["fields"][index], _context("fields", index, records["fields"][index]), encounters)
	var party: Array = _array(dataset.get("party"), _context("party"), "root")
	for index: int in range(party.size()):
		_reference(party[index], players, _context("party", index), "playerId")
	return {"errors": _errors.duplicate(), "warnings": _warnings.duplicate()}

func _context(category: String, index: int = -1, record: Dictionary = {}) -> String:
	return "[%s] %s record %s (index %s)" % [category, _sources.get(category, category), record.get("id", "<unknown>"), index]

func _error(context: String, property: String, reason: String) -> void:
	_errors.append("%s property %s: %s" % [context, property, reason])

func _warning(context: String, property: String, reason: String) -> void:
	_warnings.append("%s property %s: %s" % [context, property, reason])

func _object(value: Variant, context: String, property: String) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		_error(context, property, "expected object, got " + type_string(typeof(value)))
		return {}
	return value

func _array(value: Variant, context: String, property: String) -> Array:
	if typeof(value) != TYPE_ARRAY:
		_error(context, property, "expected array, got " + type_string(typeof(value)))
		return []
	return value

func _string(record: Dictionary, property: String, context: String, allow_empty: bool = false) -> bool:
	var value: Variant = record.get(property)
	if typeof(value) != TYPE_STRING or (not allow_empty and value.is_empty()):
		_error(context, property, "expected " + ("string" if allow_empty else "nonempty string"))
		return false
	return true

func _optional_string(record: Dictionary, property: String, context: String) -> void:
	if record.has(property):
		_string(record, property, context, true)

func _number(value: Variant, context: String, property: String, integral: bool = false, minimum: float = -INF, maximum: float = INF) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		_error(context, property, "expected finite number")
		return false
	var number: float = float(value)
	if not is_finite(number) or (integral and number != floor(number)) or number < minimum or number > maximum:
		_error(context, property, "invalid value %s; expected %s in [%s, %s]" % [value, "integer" if integral else "finite number", minimum, maximum])
		return false
	return true

func _enum(record: Dictionary, property: String, options: Array, context: String) -> void:
	if not _string(record, property, context):
		return
	if record[property] not in options:
		_error(context, property, "unsupported value " + str(record[property]))

func _records(value: Variant, category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	var entries: Array = _array(value, _context(category), "root")
	for index: int in range(entries.size()):
		var context: String = _context(category, index)
		if typeof(entries[index]) != TYPE_DICTIONARY:
			_error(context, "root", "expected record object")
			continue
		var record: Dictionary = entries[index]
		context = _context(category, index, record)
		if _string(record, "id", context):
			var id: String = record["id"]
			if seen.has(id):
				_error(context, "id", "duplicate ID " + id)
			seen[id] = true
			if ID_PATTERNS.has(category):
				var pattern: RegEx = RegEx.create_from_string(ID_PATTERNS[category])
				if pattern.search(id) == null:
					_error(context, "id", "invalid category ID format")
		result.append(record)
	return result

func _ids(records: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for record: Dictionary in records:
		if typeof(record.get("id")) == TYPE_STRING and not result.has(record["id"]):
			result[record["id"]] = record
	return result

func _reference(value: Variant, known_ids: Dictionary, context: String, property: String, optional: bool = false) -> void:
	if optional and typeof(value) == TYPE_STRING and value.is_empty():
		return
	if typeof(value) != TYPE_STRING or value.is_empty() or not known_ids.has(value):
		_error(context, property, "unknown or invalid reference " + str(value))

func _asset(value: Variant, context: String, property: String, prefix: String = "") -> void:
	if typeof(value) != TYPE_STRING or value.is_empty() or not _assets.has(value):
		_error(context, property, "unmapped asset key " + str(value))
	elif not prefix.is_empty() and not value.begins_with(prefix):
		_error(context, property, "asset key must start with " + prefix)

func _validate_assets() -> void:
	for key: Variant in _assets:
		var context: String = _context("assets")
		var path: Variant = _assets[key]
		if typeof(key) != TYPE_STRING or typeof(path) != TYPE_STRING or not path.begins_with("res://assets/") or ".." in path:
			_error(context, str(key), "expected project-relative res://assets/ path")
			continue
		if not _exact_resource_case(path):
			_error(context, str(key), "missing resource or incorrect filename case: " + path)
		elif not ResourceLoader.exists(path, "Texture2D") or not (ResourceLoader.load(path, "Texture2D") is Texture2D):
			_error(context, str(key), "cannot load Texture2D: " + path)

func _exact_resource_case(path: String) -> bool:
	var parts: PackedStringArray = path.trim_prefix("res://").split("/")
	var directory: String = "res://"
	for index: int in range(parts.size() - 1):
		if not DirAccess.get_directories_at(directory).has(parts[index]):
			return false
		directory = directory.path_join(parts[index])
	var filename: String = parts[-1]
	var entries: PackedStringArray = DirAccess.get_files_at(directory)
	# Imported resources may only have sidecars in an exported PCK.
	return entries.has(filename) or entries.has(filename + ".import") or entries.has(filename + ".remap")

func _validate_actor(record: Dictionary, context: String, skills: Dictionary, monster: bool) -> void:
	_string(record, "name", context)
	_number(record.get("level"), context, "level", true, 1)
	if record.has("damageProfile"):
		var profile_error: String = BattleFormula.profile_error(record["damageProfile"])
		if not profile_error.is_empty():
			_error(context, "damageProfile", profile_error)
	if record.has("formationPassive"):
		_validate_formation_passive(record["formationPassive"], context, "formationPassive")
	if record.has("spRole"):
		_enum(record, "spRole", ResourceConfig.CLASS_SP.keys(), context)
	if record.has("speed"):
		_number(record["speed"], context, "speed", false, 0, preload("res://data/battle_timeline_config.gd").MAX_SPEED)
	var stats: Dictionary = _object(record.get("stats"), context, "stats")
	for key: Variant in stats:
		if key not in BattleActor.STAT_KEYS:
			_error(context, "stats." + str(key), "unsupported actor stat")
	for key: String in BattleActor.STAT_KEYS:
		_number(stats.get(key), context, "stats." + key, true, 1 if key == "maxHp" else 0, 100 if key == "cri" else INF)
	for retired: String in ["currentSp", "isGuarding"]:
		if record.has(retired):
			_error(context, retired, "retired actor field")
	var skill_ids: Array = _array(record.get("skillIds"), context, "skillIds")
	for index: int in range(skill_ids.size()):
		_reference(skill_ids[index], skills, context, "skillIds[%d]" % index)
	if record.has("followUpSkillId"):
		_follow_up_reference(record["followUpSkillId"], skills, context, "followUpSkillId")
	_optional_string(record, "battleSpriteKey", context)
	if typeof(record.get("battleSpriteKey")) == TYPE_STRING and not record["battleSpriteKey"].is_empty():
		_asset(record["battleSpriteKey"], context, "battleSpriteKey")
	if not monster:
		return
	_string(record, "effectKey", context, true)
	var drops: Array = _array(record.get("drops"), context, "drops")
	for index: int in range(drops.size()):
		var drop: Dictionary = _object(drops[index], context, "drops[%d]" % index)
		if _string(drop, "itemId", context):
			if RegEx.create_from_string("^IT_[0-9]+$").search(drop["itemId"]) == null:
				_error(context, "drops[%d].itemId" % index, "invalid item ID format; item definitions are not present in the source")
		_number(drop.get("rate"), context, "drops[%d].rate" % index, false, 0, 100)
	var pattern: Array = _array(record.get("aiPattern"), context, "aiPattern")
	var total: float = 0.0
	var all_rates_valid: bool = true
	for index: int in range(pattern.size()):
		var entry: Dictionary = _object(pattern[index], context, "aiPattern[%d]" % index)
		var location: String = context + " aiPattern[%d]" % index
		_enum(entry, "action", ["attack", "skill"], location)
		if _number(entry.get("rate"), location, "rate"):
			total += float(entry["rate"])
			if float(entry["rate"]) <= 0:
				_warning(location, "rate", "AI ignores nonpositive weights")
		else:
			all_rates_valid = false
		_optional_string(entry, "skillId", location)
		if entry.get("action") == "skill":
			var id: Variant = entry.get("skillId")
			_reference(id, skills, location, "skillId")
			if typeof(id) == TYPE_STRING and skills.has(id):
				if id not in skill_ids:
					_error(location, "skillId", "actor does not own " + id)
				if skills[id].get("skillType") == "follow_up":
					_error(location, "skillId", "expected an ordinary-turn skill")
		elif entry.get("action") == "attack" and typeof(entry.get("skillId")) == TYPE_STRING and not entry["skillId"].is_empty():
			_error(location, "skillId", "attack action should not have a skillId")
		if entry.has("skillId"):
			_reference(entry["skillId"], skills, location, "skillId", true)
	if all_rates_valid and total != 100.0:
		_warning(context, "aiPattern.rate", "positive weights are relative (authored total %s)" % total)

func _validate_skill(record: Dictionary, context: String, effects: Dictionary, skills: Dictionary) -> void:
	_string(record, "name", context)
	var activation: Variant = record.get("skillType", "battle")
	_number(record.get("spCost"), context, "spCost", true, 0, INF if activation == "battle" else 0)
	if record.has("partySpCost"):
		_error(context, "partySpCost", "retired field; use spCost")
	if record.has("skillType"):
		_enum(record, "skillType", ["normal", "battle", "follow_up"], context)
	if record.has("basicSp"):
		_number(record["basicSp"], context, "basicSp", true, 0)
	if record.has("cooldownSeconds"):
		_number(record["cooldownSeconds"], context, "cooldownSeconds", false, 0)
	if record.has("spReward"):
		var reward: Dictionary = _object(record["spReward"], context, "spReward")
		_enum(reward, "trigger", ResourceConfig.REWARD_TRIGGERS, context + " spReward")
		_number(reward.get("amount"), context, "spReward.amount", true, 0)
	if record.has("timelineDelay"):
		_number(record["timelineDelay"], context, "timelineDelay", false, 0)
	if record.has("timelineShift"):
		_number(record["timelineShift"], context, "timelineShift")
	_enum(record, "target", ["enemy_one", "enemy_all", "ally_one", "ally_all", "self"], context)
	_enum(record, "effectKind", ["damage", "heal", "buff", "debuff", "special", "application", "cleanse"], context)
	if not record.has("power"):
		_error(context, "power", "required numeric-or-null key is omitted")
	elif record["power"] != null and record.get("effectKind") == "cleanse":
		_error(context, "power", "cleanse requires null")
	elif record["power"] != null:
		_number(record["power"], context, "power")
	if record.has("targetRow"):
		_enum(record, "targetRow", BattleTargeting.ROW_POLICIES, context)
	var damage_error: String = BattleFormula.damage_skill_error(record)
	if not damage_error.is_empty():
		_error(context, "damage parameters", damage_error)
	var follow_up_error: String = BattleResolver.follow_up_error(record)
	if not follow_up_error.is_empty():
		_error(context, "followUp", follow_up_error)
	elif record.has("followUp") and record["followUp"].has("skillId"):
		_reference(record["followUp"]["skillId"], skills, context, "followUp.skillId")
	var element_error: String = BattleResolver.application_error(record)
	if not element_error.is_empty():
		_error(context, "appliedElement", element_error)
	elif record.has("appliedElement"):
		var reaction: Dictionary = BattleResolver.ElementConfig.REACTIONS[record["appliedElement"]]
		_reference(reaction["status"], effects, context, "reaction.status")
	_optional_string(record, "effectKey", context)
	if record.has("appliedEffectId"):
		_reference(record["appliedEffectId"], effects, context, "appliedEffectId", true)

func _validate_effect(record: Dictionary, context: String) -> void:
	_string(record, "name", context)
	_string(record, "description", context, true)
	_enum(record, "category", ["buff", "debuff", "status"], context)
	if not record.has("durationSeconds"):
		_number(record.get("defaultDurationTurns"), context, "defaultDurationTurns", true, 1)
	_optional_string(record, "iconTextureKey", context)
	if typeof(record.get("iconTextureKey")) == TYPE_STRING and not record["iconTextureKey"].is_empty():
		_asset(record["iconTextureKey"], context, "iconTextureKey")
	if record.has("statModifiers"):
		var modifiers: Dictionary = _object(record["statModifiers"], context, "statModifiers")
		for key: String in ["atkPercent", "defPercent"]:
			if modifiers.has(key):
				_number(modifiers[key], context, "statModifiers." + key, false, -1, 1)
	if record.has("startOfTurn"):
		var periodic: Dictionary = _object(record["startOfTurn"], context, "startOfTurn")
		_enum(periodic, "kind", ["max_hp_percent_damage"], context + " startOfTurn")
		if _number(periodic.get("percent"), context, "startOfTurn.percent", false, -1, 1):
			if float(periodic["percent"]) <= 0:
				_error(context, "startOfTurn.percent", "must be positive")
	var error: String = BattleEffects.definition_error(record)
	if not error.is_empty():
		_error(context, "effect mechanics", error)

func _follow_up_reference(id: Variant, skills: Dictionary, context: String, property: String) -> void:
	_reference(id, skills, context, property)
	if typeof(id) == TYPE_STRING and skills.has(id) and skills[id].get("skillType") != "follow_up":
		_error(context, property, "expected a follow-up skill")

func _validate_formation_passive(passive: Variant, context: String, property: String) -> void:
	var error: String = BattleFormation.passive_error(passive)
	if not error.is_empty():
		_error(context, property, error)

func _validate_encounter(record: Dictionary, context: String, monsters: Dictionary, players: Dictionary, skills: Dictionary) -> void:
	if record.has("partyFormationPassives"):
		var passives: Dictionary = _object(record["partyFormationPassives"], context, "partyFormationPassives")
		for id: Variant in passives:
			_reference(id, players, context, "partyFormationPassives.playerId")
			_validate_formation_passive(passives[id], context, "partyFormationPassives." + str(id))
	if record.has("partyFollowUps"):
		var equipment: Dictionary = _object(record["partyFollowUps"], context, "partyFollowUps")
		for id: Variant in equipment:
			_reference(id, players, context, "partyFollowUps.playerId")
			_follow_up_reference(equipment[id], skills, context, "partyFollowUps.skillId")
	if record.has("partySkills"):
		var grants: Dictionary = _object(record["partySkills"], context, "partySkills")
		for id: Variant in grants:
			_reference(id, players, context, "partySkills.playerId")
			for skill_id: Variant in _array(grants[id], context, "partySkills." + str(id)):
				_reference(skill_id, skills, context, "partySkills.skillId")
	if record.has("partySp"):
		_error(context, "partySp", "retired field; use sideSp.allies")
	if record.has("sideSp"):
		var sides: Dictionary = _object(record["sideSp"], context, "sideSp")
		for side: Variant in sides:
			var field: String = "sideSp." + str(side)
			if side not in ["allies", "enemies"]:
				_error(context, field, "unknown side")
				continue
			var settings: Dictionary = _object(sides[side], context, field)
			_number(settings.get("starting"), context, field + ".starting", true, 0)
			_number(settings.get("max"), context, field + ".max", true, 0)
	var enemies: Array = _array(record.get("enemies"), context, "enemies")
	if enemies.is_empty():
		_error(context, "enemies", "must contain at least one enemy entry")
	for index: int in range(enemies.size()):
		var enemy: Dictionary = _object(enemies[index], context, "enemies[%d]" % index)
		_reference(enemy.get("monsterId"), monsters, context, "enemies[%d].monsterId" % index)
		# Absent count means one in the source, without writing a default into the definition.
		if enemy.has("count"):
			_number(enemy["count"], context, "enemies[%d].count" % index, true, 1)

func _grid(placement: Dictionary, field: Dictionary, context: String, property: String) -> void:
	for axis: String in ["gridX", "gridY"]:
		if _number(placement.get(axis), context, property + "." + axis, true, 0):
			var size_key: String = "width" if axis == "gridX" else "height"
			var extent: Variant = field.get(size_key)
			if typeof(extent) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(extent)):
				if float(placement[axis]) >= float(extent):
					_error(context, property + "." + axis, "outside field grid")

func _validate_field(record: Dictionary, context: String, encounters: Dictionary) -> void:
	_string(record, "name", context)
	for key: String in ["width", "height", "tileSize"]:
		_number(record.get(key), context, key, true, 1)
	_string(record, "startPanelId", context)
	var panels: Array = _array(record.get("panels"), context, "panels")
	var panel_ids: Dictionary = {}
	var coordinates: Dictionary = {}
	for index: int in range(panels.size()):
		var panel: Dictionary = _object(panels[index], context, "panels[%d]" % index)
		var location: String = context + " panel " + str(panel.get("id", index))
		_unique_id(panel, panel_ids, location)
		_grid(panel, record, location, "position")
		if typeof(panel.get("gridX")) in [TYPE_INT, TYPE_FLOAT] and typeof(panel.get("gridY")) in [TYPE_INT, TYPE_FLOAT]:
			var coordinate: String = "%s,%s" % [panel["gridX"], panel["gridY"]]
			if coordinates.has(coordinate):
				_error(location, "position", "multiple panels at " + coordinate)
			coordinates[coordinate] = true
		_enum(panel, "type", ["start", "battle", "event", "town", "boss"], location)
		_enum(panel, "initialRevealState", ["hidden", "revealed"], location)
		if panel.get("type") in ["battle", "boss"]:
			_reference(panel.get("encounterId"), encounters, location, "encounterId")
		elif panel.has("encounterId"):
			_reference(panel["encounterId"], encounters, location, "encounterId", true)
		if PANEL_ASSETS.has(panel.get("type")):
			_asset(PANEL_ASSETS[panel["type"]], location, "type (panel asset)", "field_panel_")
		if panel.get("initialRevealState") == "hidden":
			_asset("field_panel_hidden_question", location, "initialRevealState (panel asset)")
	_reference(record.get("startPanelId"), panel_ids, context, "startPanelId")
	var layers: Array = _array(record.get("tileLayers"), context, "tileLayers")
	var layer_ids: Dictionary = {}
	for index: int in range(layers.size()):
		var layer: Dictionary = _object(layers[index], context, "tileLayers[%d]" % index)
		var location: String = context + " tileLayers[%d]" % index
		_unique_id(layer, layer_ids, location)
		var tiles: Array = _array(layer.get("tiles"), location, "tiles")
		for tile_index: int in range(tiles.size()):
			var tile: Dictionary = _object(tiles[tile_index], location, "tiles[%d]" % tile_index)
			_grid(tile, record, location, "tiles[%d]" % tile_index)
			_asset(tile.get("tileAssetId"), location, "tiles[%d].tileAssetId" % tile_index, "field_tile_")
	var lines: Array = _array(record.get("lines"), context, "lines")
	var line_ids: Dictionary = {}
	for index: int in range(lines.size()):
		var line: Dictionary = _object(lines[index], context, "lines[%d]" % index)
		var location: String = context + " line " + str(line.get("id", index))
		_unique_id(line, line_ids, location)
		_reference(line.get("fromPanelId"), panel_ids, location, "fromPanelId")
		_reference(line.get("toPanelId"), panel_ids, location, "toPanelId")
		_enum(line, "direction", ["N", "NE", "E", "SE", "S", "SW", "W", "NW"], location)
		var tiles: Array = _array(line.get("visualTiles"), location, "visualTiles")
		for tile_index: int in range(tiles.size()):
			var tile: Dictionary = _object(tiles[tile_index], location, "visualTiles[%d]" % tile_index)
			_grid(tile, record, location, "visualTiles[%d]" % tile_index)
			_asset(tile.get("lineAssetId"), location, "visualTiles[%d].lineAssetId" % tile_index, "field_line_")
	# Explicit source direction is ordering metadata; never infer it from endpoints or visualTiles.

func _unique_id(record: Dictionary, seen: Dictionary, context: String) -> void:
	if _string(record, "id", context):
		if seen.has(record["id"]):
			_error(context, "id", "duplicate ID " + record["id"])
		seen[record["id"]] = true
