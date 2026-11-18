extends Control
const PixelText = preload("res://scenes/battle/battle_pixel_text.gd")
const ActorView = preload("res://scenes/battle/battle_actor_view.gd")
const Layout = preload("res://scenes/battle/battle_layout.gd")
const ATLAS_PATH: String = "res://assets/fonts/battle_font_6x13.png"
const FONT_PATH: String = "res://assets/fonts/Silver.ttf"
const NORMAL: Color = Color.WHITE
const SELECTED: Color = Color("#ffe082")
const DISABLED: Color = Color("#8393a3")

class Marker extends Node2D:
	var cursor: bool = false
	func _draw() -> void:
		var points: PackedVector2Array = PackedVector2Array([Vector2(-9, -8), Vector2(9, -8), Vector2(0, 8)]) if cursor else PackedVector2Array([Vector2(0, 0), Vector2(4, 3), Vector2(0, 6)])
		draw_colored_polygon(points, Color("#ffe082"))

var world: Node2D
var camera: Camera2D
var fixed_layer: CanvasLayer
var ui: Node2D
var background: Sprite2D
var command_panel: TextureRect
var skill_panel: TextureRect
var turn_plate: Sprite2D
var turn_text: Node2D
var party_sp_text: Node2D
var result_root: Node2D
var result_plate: Sprite2D
var result_title: Node2D
var hint_label: Label
var diagnostic_label: Label
var actors: Dictionary = {}
var cursors: Dictionary = {}
var menu_rows: Array[Node2D] = []
var skill_rows: Array[Node2D] = []
var command_markers: Array[Node2D] = []
var skill_markers: Array[Node2D] = []
var glyphs: Array[AtlasTexture] = []
var resource_diagnostics: Array[String] = []
var resources: Dictionary = {}
var resource_sizes: Dictionary = {}
var font: Font
var registry: DataRegistry
var turn_number: int = 0
var view_snapshot: Dictionary = {}
var last_feedback: Array[Dictionary] = []
var float_nodes: Array[Node2D] = []
var float_tweens: Dictionary = {}
var _timeline_tweens: Dictionary[String, Tween] = {}
const TIMELINE_MOVE_SECONDS: float = 1.25
var emitted_count: int = 0
var impact_count: int = 0
var _last_event: int = 0
var _token: int = -1
var _generation: int = -1
var _visuals_enabled: bool = true
var _impact_elapsed: float = 1.0
var _zoom_tween: Tween
var _impact_sequence: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(640, 360)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	registry = get_node("/root/GameSession").get_registry()
	font = ResourceLoader.load(FONT_PATH) as Font if ResourceLoader.exists(FONT_PATH, "Font") else null
	if font == null:
		diagnose("Missing font: " + FONT_PATH)
	var atlas: Texture2D = _texture_path("battle_font_6x13", ATLAS_PATH)
	glyphs = PixelText.slice_atlas(atlas)
	if glyphs.is_empty():
		diagnose("Atlas parity UNVERIFIED: " + ATLAS_PATH)
	world = Node2D.new()
	world.name = "World"
	add_child(world)
	camera = Camera2D.new()
	camera.name = "WorldCamera"
	camera.position = Vector2(320, 180)
	camera.position_smoothing_enabled = false
	world.add_child(camera)
	background = _sprite("ForestBackground", _texture("battle_bg_forest_01"), Vector2.ZERO, world)
	background.centered = false
	if background.texture == null:
		var fallback: ColorRect = ColorRect.new()
		fallback.color = Color("#101018")
		fallback.size = Vector2(640, 360)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		world.add_child(fallback)
	fixed_layer = CanvasLayer.new()
	fixed_layer.name = "FixedUI"
	fixed_layer.layer = 10
	add_child(fixed_layer)
	ui = Node2D.new()
	ui.name = "UI"
	fixed_layer.add_child(ui)
	command_panel = _panel("CommandPanel", "battle_command_panel")
	skill_panel = _panel("SkillPanel", "battle_skill_panel")
	turn_plate = _sprite("TurnPlate", _texture("battle_turn_plate"), Vector2(320, 18), ui)
	turn_text = _pixel("Turn", Vector2(320, 12), ui)
	turn_text.configure("TIME", "center")
	party_sp_text = _pixel("PartySP", Vector2(16, 12), ui)
	party_sp_text.visible = false
	for index: int in range(Layout.COMMANDS.size()):
		var row: Node2D = _pixel("Command%d" % index, Vector2.ZERO, ui)
		menu_rows.append(row)
		command_markers.append(_marker(ui))
	result_root = Node2D.new()
	result_root.name = "ResultOverlay"
	result_root.position = Vector2(320, 180)
	ui.add_child(result_root)
	result_plate = _sprite("ResultPanel", _texture("battle_result_panel"), Vector2.ZERO, result_root)
	if result_plate.texture == null:
		var fallback: ColorRect = ColorRect.new()
		fallback.position = Vector2(-110, -46)
		fallback.size = Vector2(220, 92)
		fallback.color = Color(0.06, 0.09, 0.12, 0.9)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_root.add_child(fallback)
	result_title = _pixel("ResultTitle", Vector2(0, -21), result_root)
	var prompt: Label = _label("ResultPrompt", Rect2(-100, 24, 200, 24), 16, result_root)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.text = "Press Enter"
	result_root.visible = false
	hint_label = _label("KeyHint", Rect2(16, 328, 600, 28), 16, ui)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Errors/rejections sit below native result artwork (bottom y=300).
	diagnostic_label = _label("Diagnostic", Rect2(16, 303, 600, 24), 14, ui)
	diagnostic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reset_camera()

func bind_context(token: int, generation: int) -> void:
	_token = token
	_generation = generation
	_visuals_enabled = true

func diagnose(message: String) -> void:
	if message not in resource_diagnostics:
		resource_diagnostics.append(message)

func _texture_path(key: String, path: String) -> Texture2D:
	if resources.has(key):
		return resources[key]
	var texture: Texture2D = ResourceLoader.load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path, "Texture2D") else null
	resources[key] = texture
	if texture == null:
		diagnose("Missing texture '%s': %s" % [key, path])
	else:
		resource_sizes[key] = texture.get_size()
	return texture

func _texture(key: String) -> Texture2D:
	return _texture_path(key, registry.get_asset_path(key) if registry != null else "")

func _load_actor_texture(key: String, definitions: DataRegistry) -> Texture2D:
	return _texture_path(key, definitions.get_asset_path(key))

func _sprite(node_name: String, texture: Texture2D, point: Vector2, parent: Node) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = node_name
	sprite.texture = texture
	sprite.position = point.round()
	parent.add_child(sprite)
	return sprite

func _pixel(node_name: String, point: Vector2, parent: Node) -> Node2D:
	var label: Node2D = PixelText.new()
	label.name = node_name
	label.frames = glyphs
	label.fallback_font = font if font != null else ThemeDB.fallback_font
	label.position = point.round()
	parent.add_child(label)
	return label

func _label(node_name: String, bounds: Rect2, font_size: int, parent: Node) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.position = bounds.position
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", NORMAL)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 1)
	parent.add_child(label)
	label.size = bounds.size
	return label

func _panel(node_name: String, key: String) -> TextureRect:
	var panel: TextureRect = TextureRect.new()
	panel.name = node_name
	panel.texture = _texture(key)
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_SCALE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(panel)
	if panel.texture == null:
		var fallback: ColorRect = ColorRect.new()
		fallback.color = Color("#101820")
		fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(fallback)
	return panel

func _marker(parent: Node) -> Node2D:
	var marker: Node2D = Marker.new()
	parent.add_child(marker)
	return marker

func _build_actors(state: BattleState) -> void:
	for actor: BattleActor in state.actors:
		if actors.has(actor.id):
			continue
		var slot_id: int = state.formation.slot_id(actor.id)
		var visual: Node2D = ActorView.new()
		visual.name = "Actor_" + actor.id
		var origin: Vector2 = Layout.slot(actor.is_ally(), slot_id)
		visual.setup(actor, origin, _load_actor_texture(actor.battle_sprite_key, registry) if actor.has_battle_sprite_key else null, glyphs, font if font != null else ThemeDB.fallback_font)
		if slot_id > Layout.ORDER.size():
			visual.visible = false
			diagnose("Source slot capacity exceeded: %s (slot %d); actor retained in state/snapshot." % [actor.id, slot_id])
		elif visual.sprite.texture == null:
			diagnose("Missing actor body '%s': %s" % [actor.id, actor.battle_sprite_key])
		world.add_child(visual)
		actors[actor.id] = visual
		var cursor: Node2D = _sprite("Cursor_" + actor.id, _texture("battle_cursor_target"), origin + Vector2(60, 0), world)
		if cursor.texture == null:
			cursor.queue_free()
			cursor = _marker(world)
			cursor.cursor = true
			cursor.position = origin + Vector2(60, 0)
		cursor.z_index = 700
		cursor.visible = false
		cursors[actor.id] = cursor

func _row_bounds(row: Node2D, marker: Node2D, panel: Rect2, index: int) -> void:
	row.position = (panel.position + Vector2(6, 10 + index * 22)).round()
	marker.position = row.position + Vector2(3, 3)

func _menu(state: BattleState, phase_name: String, rows: Array[Dictionary], selected: int, hint: String, command_selected: int, resource_text: String) -> String:
	var active: BattleActor = state.get_active_actor() if state != null else null
	var visual: Node2D = actors.get(active.id) if active != null else null
	var command_bounds: Rect2 = Layout.command(visual.slot_origin, active.is_ally()) if visual != null else Rect2(530, 56, 104, Layout.COMMANDS.size() * 22 + 12)
	command_panel.position = command_bounds.position
	command_panel.size = command_bounds.size
	command_panel.visible = phase_name in ["COMMAND", "SKILL_SELECT"]
	for index: int in range(menu_rows.size()):
		var row: Node2D = menu_rows[index]
		_row_bounds(row, command_markers[index], command_bounds, index)
		row.configure("  " + Layout.COMMANDS[index], "left", SELECTED if index == command_selected else NORMAL)
		row.visible = command_panel.visible
		command_markers[index].visible = row.visible and index == command_selected
	var count: int = rows.size() + 1 if phase_name == "SKILL_SELECT" else 0
	while skill_rows.size() < count:
		skill_rows.append(_pixel("Skill%d" % skill_rows.size(), Vector2.ZERO, ui))
		skill_markers.append(_marker(ui))
	var skill_bounds: Rect2 = Layout.skill(command_bounds, active.is_ally() if active != null else true, count * 22 + 12)
	skill_panel.position = skill_bounds.position
	skill_panel.size = skill_bounds.size
	skill_panel.visible = count > 0
	for index: int in range(skill_rows.size()):
		var row: Node2D = skill_rows[index]
		row.visible = index < count
		skill_markers[index].visible = row.visible and index == selected + 1
		if not row.visible:
			continue
		_row_bounds(row, skill_markers[index], skill_bounds, index)
		var text: String = resource_text
		var reason: String = ""
		if index > 0:
			var option: Dictionary = rows[index - 1]
			reason = str(option.get("reason", ""))
			var suffix: String = ""
			if option.has("cost"):
				var seconds: float = ceilf(maxf(0.0, float(option["cooldown"]) - 1e-9) * 10.0) / 10.0
				suffix = " %sSP %.1fS" % [option["cost"], seconds]
			text = "  " + str(option["text"]).left(maxi(1, 22 - suffix.length())) + suffix
			if index == selected + 1 and not reason.is_empty():
				hint += " / %s: %s" % [option["text"], reason]
		var color: Color = DISABLED if not reason.is_empty() else (SELECTED if index == selected + 1 else NORMAL)
		row.configure(text, "left", color)
	return hint

func render(state: BattleState, phase_name: String, rows: Array[Dictionary], selected: int, selected_id: String, _feedbacks: Array[Dictionary], messages: Array[String], diagnostic: String, hint: String, definitions: Dictionary = {}, event: Dictionary = {}, preview_ids: Array[String] = [], command_selected: int = 0, positions: Dictionary = {}, turns: int = 0, resource_text: String = "") -> void:
	var active: BattleActor
	var formation_by_actor: Dictionary = {}
	turn_number = turns
	if state != null:
		_build_actors(state)
		if phase_name in ["COMMAND", "SKILL_SELECT", "TARGET_SELECT", "ENEMY_WAIT", "ACTION_FEEDBACK"]:
			active = state.get_active_actor()
		if phase_name == "ACTION_FEEDBACK":
			var action: Dictionary = event.get("action", {})
			if action.has("actorId"):
				active = state.get_actor(action["actorId"])
		for actor: BattleActor in state.actors:
			var indicators: Array[Dictionary] = BattleEffects.indicators(actor, definitions)
			var textures: Dictionary = {}
			for definition: Dictionary in indicators:
				if definition.has("iconTextureKey"):
					textures[definition["iconTextureKey"]] = _texture(str(definition["iconTextureKey"]))
			var bonuses: Array[Dictionary] = state.formation_bonuses(actor)
			formation_by_actor[actor.id] = bonuses
			actors[actor.id].refresh(actor, active != null and active.id == actor.id, actor.id == selected_id,
				indicators, textures, BattleFormation.totals(bonuses))
	_adopt_event(event)
	var cursor_ids: Array[String] = []
	if phase_name == "TARGET_SELECT" and not selected_id.is_empty():
		cursor_ids.append(selected_id)
	elif phase_name == "SKILL_SELECT":
		cursor_ids.assign(preview_ids)
	elif phase_name == "ACTION_FEEDBACK":
		cursor_ids.assign(event.get("cursorTargets", []))
	for id: String in cursors:
		cursors[id].visible = id in cursor_ids and actors[id].visible
	if phase_name == "RESULT":
		reset_camera()
	result_root.visible = phase_name == "RESULT"
	result_title.configure(state.get_result() if state != null else "", "center", NORMAL, 2)
	turn_text.configure("TURN %d" % turn_number if turn_number > 0 else "TIME", "center")
	party_sp_text.configure(resource_text, "left", NORMAL, 1, true)
	party_sp_text.visible = not resource_text.is_empty()
	var focus_id: String = selected_id if not selected_id.is_empty() else (active.id if active != null else "")
	var formation_lines: PackedStringArray = []
	for bonus: Dictionary in formation_by_actor.get(focus_id, []):
		var value: float = float(bonus["amount"])
		formation_lines.append("%s%s %s from %s" % ["+" if value >= 0.0 else "", Layout.number(value),
			str(bonus["stat"]).to_upper(), bonus["sourceName"]])
	if not formation_lines.is_empty():
		hint += " / Formation: " + ", ".join(formation_lines)
	hint_label.text = _menu(state, phase_name, rows, selected, hint, command_selected, resource_text)
	hint_label.position = Vector2(16, 328)
	# Native source panels can extend into the bottom hint band (nine rows).
	# Keep their exact placement; move only the fixed hint to the clear top band.
	for panel: TextureRect in [command_panel, skill_panel]:
		if panel.visible and panel.get_rect().intersects(Rect2(16, 328, 600, 28)):
			hint_label.position = Vector2(16, 40)
	hint_label.z_index = 20
	diagnostic_label.z_index = 21
	diagnostic_label.text = diagnostic if not diagnostic.is_empty() else "; ".join(resource_diagnostics)
	diagnostic_label.visible = not diagnostic_label.text.is_empty()
	view_snapshot = {"phase": phase_name, "activeActorId": active.id if active != null else "", "selectedActorId": selected_id, "cursorIds": cursor_ids.duplicate(), "messages": messages.duplicate(), "eventId": _last_event, "turnNumber": turn_number, "token": _token, "generation": _generation, "actors": {}}
	for id: String in actors:
		var visual: Node2D = actors[id]
		view_snapshot["actors"][id] = {"id": id, "name": visual.actor_name, "slot": visual.slot_origin, "slotId": state.formation.slot_id(id), "row": state.formation.row(id), "visible": visual.visible, "hpText": visual.hp_text.text, "effectIds": visual.effect_ids.duplicate(), "formation": formation_by_actor.get(id, []), "defeated": visual.defeated}

	update_timeline(positions)

func update_timeline(positions: Dictionary) -> void:
	for id: String in actors:
		var nodes: float = float(positions.get(id, 0.0))
		if not _timeline_tweens.has(id):
			actors[id].set_timeline_position(nodes)
		view_snapshot["actors"][id]["timelinePosition"] = nodes

func is_presenting() -> bool:
	return not _timeline_tweens.is_empty() or not float_tweens.is_empty() or (_zoom_tween != null and _zoom_tween.is_running()) or (_impact_sequence != null and _impact_sequence.is_running())

func _adopt_event(event: Dictionary) -> void:
	if event.is_empty() or not _visuals_enabled or int(event.get("id", 0)) <= _last_event or int(event.get("token", -2)) != _token or int(event.get("generation", -2)) != _generation:
		return
	_last_event = int(event["id"])
	for movement: Dictionary in event.get("timelineMoves", []):
		_animate_timeline_move(movement)
	last_feedback.clear()
	var stack: Dictionary = {}
	for feedback: Dictionary in event.get("feedbacks", []):
		var id: String = str(feedback.get("targetActorId", ""))
		if not actors.has(id) or not actors[id].visible:
			continue
		var kind: String = str(feedback.get("kind", ""))
		var text: String = ""
		var color: Color = Color("#c9ced6")
		var value: String = Layout.number(float(feedback.get("value", 0)))
		match kind:
			"damage", "critical":
				text = ("CRIT -" if feedback.get("isCritical", false) or kind == "critical" else "-") + value
				if kind == "critical" and not feedback.has("value"):
					text = "CRIT"
				var resistance: String = feedback.get("resistance", "")
				if resistance in ["weak", "resist"]:
					text = resistance.to_upper() + " " + text
				if feedback.has("label"):
					text = str(feedback["label"]).to_upper() + " " + text
				color = Color("#ff5656")
			"heal":
				text = "+" + value
				color = Color("#55d982")
			"miss": text = "MISS"
			"immune": text = "IMMUNE"
			"guard": text = "GUARD"
			"element": text = "%s X%s" % [str(feedback["element"]).to_upper(), value]
			"reaction": text = str(feedback["element"]).to_upper() + " REPULSION"
			"status": text = str(feedback["label"]).to_upper()
			"follow_up":
				text = str(feedback["label"]).to_upper()
				color = SELECTED
			"application_blocked": text = str(feedback["label"]).to_upper() + " BLOCKED"
			_: continue
		var offset: int = int(stack.get(id, 0)) * 18
		stack[id] = int(stack.get(id, 0)) + 1
		var origin: Vector2 = actors[id].slot_origin
		var point: Vector2 = origin + Vector2(60, 36 + offset if origin.y < 36 else -offset)
		var floating: Node2D = _pixel("Floating%d" % emitted_count, point, world)
		floating.configure(text, "center", color, 1, true)
		floating.z_index = 800
		emitted_count += 1
		float_nodes.append(floating)
		last_feedback.append({"actorId": id, "kind": kind, "text": text, "color": color, "origin": point, "eventId": _last_event})
		var tween: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(floating, "position:y", point.y - 18, 1.1)
		tween.tween_property(floating, "modulate:a", 0.0, 1.1)
		tween.chain().tween_callback(_finish_float.bind(floating))
		float_tweens[floating.get_instance_id()] = tween
	if str(event.get("actionKind", "")) in ["damage", "special"]:
		_impact()

func _animate_timeline_move(movement: Dictionary) -> void:
	var id: String = movement["actorId"]
	if not actors.has(id) or not actors[id].visible:
		return
	var marker: Node2D = actors[id]
	var before: float = movement["before"]
	var after: float = movement["after"]
	marker.set_timeline_position(before)
	var tween: Tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_timeline_tweens[id] = tween
	tween.tween_method(marker.set_timeline_position, before, after, TIMELINE_MOVE_SECONDS)
	tween.tween_callback(_finish_timeline_move.bind(id, after))

func _finish_timeline_move(id: String, after: float) -> void:
	actors[id].set_timeline_position(after)
	_timeline_tweens.erase(id)

func _finish_float(floating: Node2D) -> void:
	if not is_instance_valid(floating):
		return
	float_tweens.erase(floating.get_instance_id())
	float_nodes.erase(floating)
	floating.queue_free()

func _impact() -> void:
	reset_camera()
	impact_count += 1
	_impact_elapsed = 0.0
	_zoom_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_property(camera, "zoom", Vector2.ONE * 1.25, 0.08)
	_impact_sequence = create_tween()
	_impact_sequence.tween_interval(0.09)
	_impact_sequence.tween_callback(_reset_zoom)

func _reset_zoom() -> void:
	if not _visuals_enabled:
		return
	if _zoom_tween != null:
		_zoom_tween.kill()
	_zoom_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_property(camera, "zoom", Vector2.ONE, 0.12)

func _process(delta: float) -> void:
	if _impact_elapsed < 0.1:
		_impact_elapsed += delta
		# Phaser normalized strength -> logical screen amplitude (640,360)*0.006.
		# Local deterministic oscillation uses no combat, AI or global RNG.
		camera.offset = Vector2(sin(_impact_elapsed * 613), cos(_impact_elapsed * 457)) * Vector2(640, 360) * 0.006 if _impact_elapsed < 0.1 else Vector2.ZERO

func reset_camera() -> void:
	if _zoom_tween != null:
		_zoom_tween.kill()
	if _impact_sequence != null:
		_impact_sequence.kill()
	_impact_elapsed = 1.0
	if is_instance_valid(camera):
		camera.position = Vector2(320, 180)
		camera.zoom = Vector2.ONE
		camera.offset = Vector2.ZERO

func cancel_visuals() -> void:
	_visuals_enabled = false
	reset_camera()
	for tween: Tween in float_tweens.values():
		tween.kill()
	float_tweens.clear()
	for tween: Tween in _timeline_tweens.values():
		tween.kill()
	_timeline_tweens.clear()
	for floating: Node2D in float_nodes:
		if is_instance_valid(floating):
			floating.queue_free()
	float_nodes.clear()

func _exit_tree() -> void:
	cancel_visuals()
