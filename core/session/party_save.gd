extends RefCounted

const Slots = preload("res://core/session/party_slots.gd")
const DEFAULT_PATH: String = "user://party.json"

var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = ProjectSettings.globalize_path(path)


func load_draft(registry: DataRegistry) -> Dictionary:
	var fallback: Array = Slots.default_slots(registry)
	if fallback.is_empty():
		return {"slots": [], "message": "Party definitions are unavailable. Press Esc to return to Title."}
	if not FileAccess.file_exists(_path) and not DirAccess.dir_exists_absolute(_path):
		return {"slots": fallback, "message": ""}
	var file: FileAccess = FileAccess.open(_path, FileAccess.READ)
	var parser: JSON = JSON.new()
	var value: Variant
	if file != null and parser.parse(file.get_as_text()) == OK:
		value = parser.data
	if typeof(value) == TYPE_DICTIONARY and Slots.validation_error(value.get("slots"), registry).is_empty():
		return {"slots": value["slots"], "message": ""}
	return {"slots": fallback, "message": "Saved party is invalid. The default party is loaded."}


# Publish a verified same-directory file and keep a copy until scene replacement is accepted.
func replace(slots: Array) -> Dictionary:
	if DirAccess.dir_exists_absolute(_path):
		return {"ok": false, "error": "The party save path is a directory."}
	var suffix: String = ".%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var temporary: String = _path + suffix + ".tmp"
	var previous: String = _path + suffix + ".previous" if FileAccess.file_exists(_path) else ""
	var payload: String = JSON.stringify({"slots": slots}, "\t") + "\n"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write party save (%s)." % FileAccess.get_open_error()}
	file.store_string(payload)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK or FileAccess.get_file_as_string(temporary) != payload:
		DirAccess.remove_absolute(temporary)
		return {"ok": false, "error": "Could not verify the party save."}
	if not previous.is_empty():
		var copy_error: Error = DirAccess.copy_absolute(_path, previous)
		if copy_error != OK:
			DirAccess.remove_absolute(temporary)
			DirAccess.remove_absolute(previous)
			return {"ok": false, "error": "Could not keep the previous party save (%s)." % copy_error}
	var replace_error: Error = DirAccess.rename_absolute(temporary, _path)
	if replace_error != OK:
		DirAccess.remove_absolute(temporary)
		if not previous.is_empty() and not FileAccess.file_exists(_path):
			var recovery: String = rollback(previous)
			if not recovery.is_empty():
				return {"ok": false, "error": recovery}
		else:
			discard_backup(previous)
		return {"ok": false, "error": "Could not replace the party save (%s)." % replace_error}
	return {"ok": true, "previous": previous}


func rollback(previous: String) -> String:
	var error: Error = DirAccess.remove_absolute(_path) if previous.is_empty() else DirAccess.rename_absolute(previous, _path)
	if error == OK:
		return ""
	if previous.is_empty():
		return "Could not remove the rejected party save (%s)." % error
	return "Could not restore the party save (%s). Backup: %s" % [error, previous]


func discard_backup(previous: String) -> void:
	if not previous.is_empty() and DirAccess.remove_absolute(previous) != OK:
		push_warning("Could not remove the previous party save: " + previous)
