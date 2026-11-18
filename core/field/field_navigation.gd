class_name FieldNavigation
extends RefCounted
# Stateless rules; connectivity is supplied by line endpoints/directions only.
const DIRECTIONS: PackedStringArray = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const OPPOSITE: Dictionary[String, String] = {
	"N": "S", "NE": "SW", "E": "W", "SE": "NW",
	"S": "N", "SW": "NE", "W": "E", "NW": "SE",
}

static func find_connected_targets(field: Dictionary, current_panel_id: String) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	var lines: Array = field.get("lines", [])
	for index: int in range(lines.size()):
		var line: Dictionary = lines[index]
		var target_id: String = ""
		var direction: String = ""
		# The from branch takes priority, including a self-loop.
		if current_panel_id == line["fromPanelId"]:
			target_id = str(line["toPanelId"])
			direction = str(line["direction"])
		elif current_panel_id == line["toPanelId"]:
			target_id = str(line["fromPanelId"])
			direction = OPPOSITE[str(line["direction"])]
		else:
			continue
		targets.append({"panelId": target_id, "direction": direction, "lineIndex": index})
	targets.sort_custom(_candidate_before)
	return targets

static func _candidate_before(left: Dictionary, right: Dictionary) -> bool:
	var left_rank: int = DIRECTIONS.find(str(left["direction"]))
	var right_rank: int = DIRECTIONS.find(str(right["direction"]))
	return int(left["lineIndex"]) < int(right["lineIndex"]) if left_rank == right_rank else left_rank < right_rank

static func normalize_selected_target(field: Dictionary, snapshot: Dictionary) -> String:
	var targets: Array[Dictionary] = find_connected_targets(field, str(snapshot.get("currentPanelId", "")))
	var selected: String = str(snapshot.get("selectedTargetPanelId", ""))
	return selected if _target_index(targets, selected) >= 0 else _first_target(targets)

static func cycle_target(field: Dictionary, snapshot: Dictionary, step: int) -> String:
	var targets: Array[Dictionary] = find_connected_targets(field, str(snapshot.get("currentPanelId", "")))
	var index: int = _target_index(targets, str(snapshot.get("selectedTargetPanelId", "")))
	if targets.is_empty() or index < 0:
		return _first_target(targets)
	return str(targets[posmod(index + step, targets.size())]["panelId"])

static func movement_decision(field: Dictionary, snapshot: Dictionary) -> Dictionary:
	if field.is_empty() or snapshot.get("fieldId", "") != field.get("id", ""):
		return _reject("Move rejected: incompatible field.")
	var current: String = str(snapshot.get("currentPanelId", ""))
	var selected: String = str(snapshot.get("selectedTargetPanelId", ""))
	if not _has_panel(field, current) or selected.is_empty():
		return _reject("Move rejected: no valid selected target.")
	var targets: Array[Dictionary] = find_connected_targets(field, current)
	if _target_index(targets, selected) < 0:
		return _reject("Move rejected: target is not connected.")
	var states: Dictionary = snapshot.get("panelStates", {})
	if not _has_panel(field, selected) or typeof(states.get(selected)) != TYPE_DICTIONARY:
		return _reject("Move rejected: destination is unavailable.")
	var next_target: String = _first_target(find_connected_targets(field, selected))
	if not next_target.is_empty() and not _has_panel(field, next_target):
		return _reject("Move rejected: outgoing target is unavailable.")
	return {"ok": true, "error": "", "destinationId": selected, "nextTargetId": next_target}

static func _has_panel(field: Dictionary, panel_id: String) -> bool:
	for panel: Dictionary in field.get("panels", []):
		if panel["id"] == panel_id:
			return true
	return false

static func _target_index(targets: Array[Dictionary], selected: String) -> int:
	for index: int in range(targets.size()):
		if targets[index]["panelId"] == selected:
			return index
	return -1

static func _first_target(targets: Array[Dictionary]) -> String:
	return "" if targets.is_empty() else str(targets[0]["panelId"])

static func _reject(message: String) -> Dictionary:
	return {"ok": false, "error": message}
