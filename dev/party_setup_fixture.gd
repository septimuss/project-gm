extends RefCounted

const Save = preload("res://core/session/party_save.gd")


static func isolate(router: Node) -> bool:
	if router.has_meta("party_fixture_directory"):
		return true
	var directory: DirAccess = DirAccess.create_temp("gm-party-smoke")
	if directory == null:
		return false
	router.set_meta("party_fixture_directory", directory)
	router._party_save = Save.new(directory.get_current_dir().path_join("party.json"))
	return true


static func send_key(code: Key, pressed: bool, echo: bool = false, ctrl: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	event.ctrl_pressed = ctrl
	Input.parse_input_event(event)
	Input.flush_buffered_events()


static func press(code: Key, ctrl: bool = false) -> void:
	send_key(code, true, false, ctrl)
	send_key(code, false, false, ctrl)


static func confirm_default(confirm: Key = KEY_ENTER) -> void:
	press(KEY_SPACE)
	press(KEY_SPACE)
	press(confirm)
	press(KEY_UP)
	press(confirm)
