extends Control

const Slots = preload("res://core/session/party_slots.gd")
const PAGE_SIZE: int = 9
const NORMAL: Color = Color("#263732")
const EDGE: Color = Color("#40584d")
const ACCENT: Color = Color("#d6ef9b")
const INK: Color = Color("#e6eddf")
const MUTED: Color = Color("#a5b8a9")
const ACTIONS: Array[StringName] = [&"party_left", &"party_right", &"party_up", &"party_down",
	&"party_page_previous", &"party_page_next", &"party_place", &"confirm", &"cancel"]

enum Mode { ROSTER, HOLDING, PLACED, CONFIRM, STARTING }

var mode: Mode = Mode.ROSTER
var focus_index: int = 0
var slot_index: int = 0
var choice_index: int = 1
var draft: Array = []

var _registry: DataRegistry
var _roster: Array[Dictionary] = []
var _textures: Dictionary[String, Texture2D] = {}
var _held_id: String = ""
var _pressed_keys: Dictionary[int, bool] = {}
var _roster_cells: Array[Panel] = []
var _formation_cells: Array[Panel] = []
var _cell_styles: Array[StyleBoxFlat] = []
var _choices: Array[Panel] = []
var _skill_rows: Array[Label] = []

@onready var _router: Node = get_node("/root/SceneRouter")
@onready var _details_scroll: ScrollContainer = %DetailsScroll


func _ready() -> void:
	var session: Node = get_node("/root/GameSession")
	_registry = session.get_registry()
	_router.transition_finished.connect(_route_finished)
	var initial: Dictionary = _router.load_party_draft()
	draft = initial["slots"]
	%Status.text = initial["message"]
	if not draft.is_empty():
		_roster.assign(_registry.get_definitions("players"))
	for player: Dictionary in _roster:
		var path: String = _registry.get_asset_path(player.get("battleSpriteKey", ""))
		var texture: Texture2D
		if not path.is_empty() and ResourceLoader.exists(path, "Texture2D"):
			texture = ResourceLoader.load(path, "Texture2D") as Texture2D
		_textures[player["id"]] = texture

	_cell_styles = [_style(NORMAL, EDGE), _style(Color("#33453a"), ACCENT, 2)]
	for index: int in range(PAGE_SIZE):
		_roster_cells.append(_add_cell(%RosterGrid, Vector2(96, 70)))
	for index: int in range(Slots.SLOT_COUNT):
		_formation_cells.append(_add_cell(%FormationGrid, Vector2(98, 60), str(index + 1)))
	_choices = [%StartChoice, %BackChoice]
	_skill_rows = [%Skill1, %Skill2, %Skill3]
	_update_details()
	_refresh()


func _style(fill: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(3)
	return box


func _add_cell(grid: GridContainer, cell_size: Vector2, number: String = "") -> Panel:
	var panel: Panel = Panel.new()
	panel.custom_minimum_size = cell_size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(panel)

	var sprite: TextureRect = TextureRect.new()
	sprite.name = "Sprite"
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(sprite)
	sprite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sprite.offset_left = 4
	sprite.offset_top = 4
	sprite.offset_right = -4
	sprite.offset_bottom = -4

	var placeholder: Label = Label.new()
	placeholder.name = "Placeholder"
	placeholder.text = "?"
	placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	placeholder.add_theme_color_override("font_color", MUTED)
	placeholder.add_theme_font_size_override("font_size", 21)
	panel.add_child(placeholder)
	placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not number.is_empty():
		var slot_label: Label = Label.new()
		slot_label.text = number
		slot_label.position = Vector2(7, 4)
		slot_label.add_theme_color_override("font_color", MUTED)
		slot_label.add_theme_font_size_override("font_size", 10)
		panel.add_child(slot_label)
	return panel


func _show_cell(panel: Panel, id: Variant, selected: bool) -> void:
	panel.add_theme_stylebox_override("panel", _cell_styles[int(selected)])
	var sprite: TextureRect = panel.get_node("Sprite")
	sprite.texture = _textures.get(id) if id != null else null
	panel.get_node("Placeholder").visible = id != null and sprite.texture == null
	panel.set_meta("player_id", id if id != null else "")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pressed_keys.clear()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null:
		return
	var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if not key.pressed:
		_pressed_keys.erase(code)
		return
	for action: StringName in ACTIONS:
		if not key.is_action_pressed(action, true):
			continue
		get_viewport().set_input_as_handled()
		if key.is_echo() or _pressed_keys.has(code):
			return
		_pressed_keys[code] = true
		if not _router.is_busy():
			_handle_action(action, key.ctrl_pressed)
		return


func _handle_action(action: StringName, ctrl: bool) -> void:
	if mode == Mode.STARTING:
		return
	if action == &"cancel":
		if mode == Mode.ROSTER:
			if not _router.to_title():
				%Status.text = _router.get_last_error()
		else:
			mode = Mode.ROSTER
		_refresh()
		return
	if _roster.is_empty():
		return
	match mode:
		Mode.ROSTER:
			_roster_action(action, ctrl)
		Mode.HOLDING:
			if action == &"party_place":
				var old_index: int = draft.find(_held_id)
				if old_index >= 0:
					draft[old_index] = null
				draft[slot_index] = _held_id
				mode = Mode.PLACED
			else:
				slot_index = _adjacent(slot_index, 2, Slots.SLOT_COUNT, _direction(action))
		Mode.PLACED:
			if action == &"confirm":
				mode = Mode.CONFIRM
				choice_index = 1
		Mode.CONFIRM:
			if action in [&"party_up", &"party_down"]:
				choice_index = 1 - choice_index
			elif action == &"confirm":
				if choice_index == 1:
					mode = Mode.ROSTER
				else:
					_start()
	_refresh()


func _roster_action(action: StringName, ctrl: bool) -> void:
	if ctrl and action in [&"party_up", &"party_down"]:
		_details_scroll.scroll_vertical += -18 if action == &"party_up" else 18
		return
	var page: int = _page()
	var first: int = page * PAGE_SIZE
	var previous: int = focus_index
	match action:
		&"party_page_previous", &"party_page_next":
			var destination: int = page + (-1 if action == &"party_page_previous" else 1)
			if destination >= 0 and destination < _pages():
				focus_index = destination * PAGE_SIZE
		&"party_place":
			_held_id = _roster[focus_index]["id"]
			slot_index = _initial_slot(_held_id)
			mode = Mode.HOLDING
		_:
			focus_index = first + _adjacent(focus_index - first, 3, mini(PAGE_SIZE, _roster.size() - first), _direction(action))
	if focus_index != previous:
		_update_details()


func _initial_slot(id: String) -> int:
	var occupied: int = draft.find(id)
	if occupied >= 0:
		return occupied
	for slot: int in Slots.ORDER:
		if draft[slot - 1] == null:
			return slot - 1
	return Slots.ORDER[0] - 1


func _direction(action: StringName) -> Vector2i:
	match action:
		&"party_left": return Vector2i.LEFT
		&"party_right": return Vector2i.RIGHT
		&"party_up": return Vector2i.UP
		&"party_down": return Vector2i.DOWN
	return Vector2i.ZERO


func _adjacent(index: int, columns: int, count: int, direction: Vector2i) -> int:
	var column: int = index % columns + direction.x
	var candidate: int = index + direction.x + direction.y * columns
	return candidate if column >= 0 and column < columns and candidate >= 0 and candidate < count else index


func _page() -> int:
	return floori(float(focus_index) / PAGE_SIZE)


func _pages() -> int:
	return maxi(1, ceili(float(_roster.size()) / PAGE_SIZE))


func _start() -> void:
	%ConfirmationError.text = ""
	if _router.start_party_game(draft):
		mode = Mode.STARTING
	else:
		%ConfirmationError.text = _router.get_last_error()


func _route_finished(scene_key: String, success: bool) -> void:
	if mode == Mode.STARTING and scene_key == "field" and not success:
		mode = Mode.CONFIRM
		%ConfirmationError.text = _router.get_last_error()
		_refresh()


func _update_details() -> void:
	_details_scroll.scroll_vertical = 0
	if _roster.is_empty():
		return
	var player: Dictionary = _roster[focus_index]
	var stats: Dictionary = player["stats"]
	%CharacterName.text = player["name"]
	var detail: PackedStringArray = [
		"Level %s   /   SP role %s" % [int(player["level"]), player.get("spRole", "—")],
		"HP %s     ATK %s     DEF %s     CRI %s%%" % [int(stats["maxHp"]), int(stats["atk"]), int(stats["def"]), int(stats["cri"])],
	]
	for key: String in player:
		var value: Variant = player[key]
		if key in ["id", "name", "level", "spRole", "stats", "skillIds"] or not _has_detail(value):
			continue
		var text: String = JSON.stringify(value) if typeof(value) in [TYPE_ARRAY, TYPE_DICTIONARY] else str(value)
		detail.append("%s  %s" % [key, text])
	%DetailsText.text = "\n".join(detail)
	var skills: Array = player.get("skillIds", [])
	for index: int in range(_skill_rows.size()):
		var row: Label = _skill_rows[index]
		row.visible = index < skills.size() or (index == 0 and skills.is_empty())
		row.text = _skill_text(_registry.get_skill(skills[index])) if index < skills.size() else "No skills"


func _has_detail(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL: return false
		TYPE_STRING, TYPE_ARRAY, TYPE_DICTIONARY: return not value.is_empty()
		_: return true


func _skill_text(skill: Dictionary) -> String:
	if skill.is_empty():
		return "Skill unavailable"
	var damage_type: String = skill.get("damageType", "physical") if skill["effectKind"] in ["damage", "special"] else "—"
	var power: Variant = skill["power"]
	var power_text: String = "—" if power == null else (str(int(power)) if BattleActor.integral(power) else str(power))
	return "%s  /  %s  /  %s\nSP %s  ·  %s  ·  Power %s" % [
		skill["name"], skill.get("skillType", "battle"), damage_type, int(skill["spCost"]), skill["target"], power_text]


func _refresh() -> void:
	var first: int = _page() * PAGE_SIZE
	for index: int in range(PAGE_SIZE):
		var roster_index: int = first + index
		var id: Variant = _roster[roster_index]["id"] if roster_index < _roster.size() else null
		_show_cell(_roster_cells[index], id, id != null and roster_index == focus_index)
	%Page.text = "Page %d / %d" % [_page() + 1, _pages()]
	%Formation.visible = mode in [Mode.HOLDING, Mode.PLACED, Mode.CONFIRM, Mode.STARTING]
	if %Formation.visible:
		for index: int in range(Slots.SLOT_COUNT):
			var id: Variant = _held_id if mode == Mode.HOLDING and index == slot_index else draft[index]
			_show_cell(_formation_cells[index], id, index == slot_index)
	%ConfirmLayer.visible = mode in [Mode.CONFIRM, Mode.STARTING]
	if %ConfirmLayer.visible:
		for index: int in range(_choices.size()):
			_choices[index].add_theme_stylebox_override("panel", _cell_styles[int(index == choice_index)])
	if mode == Mode.ROSTER:
		%ConfirmationError.text = ""
	match mode:
		Mode.ROSTER:
			%Hint.text = "Arrows  Browse    PgUp/PgDn  Page    Space  Pick up    Ctrl+↑/↓  Details    Esc  Title" if not _roster.is_empty() else "Esc  Title"
		Mode.HOLDING:
			%Hint.text = "Arrows  Move    Space  Place    Esc  Cancel placement"
		Mode.PLACED:
			%Hint.text = "Enter  Confirm party    Esc  Character list"
		Mode.CONFIRM:
			%Hint.text = "↑/↓  Choose    Enter  Select    Esc  Character list"
		Mode.STARTING:
			%Hint.text = "Starting game…"
