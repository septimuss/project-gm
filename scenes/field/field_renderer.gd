extends Node2D
# Presentation only: snapshots are consumed, never written back.
const GRID_ORIGIN: Vector2 = Vector2(0, 12)

@onready var tile_layers: Node2D = $TileLayers
@onready var line_layer: Node2D = $Lines
@onready var panel_layer: Node2D = $Panels
@onready var marker: Sprite2D = $Marker
@onready var cursor: Sprite2D = $Cursor

var last_error: String = ""
var _definition: Dictionary = {}
var _revealing_panel_id: String = ""
var _configuration_error: String = ""
var _registry: DataRegistry
var _textures: Dictionary = {}
var _panels: Dictionary = {}
var _panel_sprites: Dictionary = {}

func configure(definition: Dictionary, registry: DataRegistry) -> bool:
	last_error = ""
	if not _definition.is_empty():
		if _definition == definition and _registry == registry:
			return true if _configuration_error.is_empty() else _fail(_configuration_error)
		return _fail("Field definition changed; create a new Field presentation.")
	if definition.is_empty() or registry == null:
		return _fail("Field renderer: missing validated definition or registry.")
	_registry = registry
	_definition = definition.duplicate(true)
	for layer: Dictionary in definition["tileLayers"]:
		var container: Node2D = Node2D.new()
		container.name = str(layer["id"])
		tile_layers.add_child(container)
		for placement: Dictionary in layer["tiles"]:
			if not _add_sprite(container, placement, str(placement["tileAssetId"]), str(layer["id"])):
				_configuration_error = last_error
				return false
	for line: Dictionary in definition["lines"]:
		for placement: Dictionary in line["visualTiles"]:
			if not _add_sprite(line_layer, placement, str(placement["lineAssetId"]), str(line["id"])):
				_configuration_error = last_error
				return false
	for panel: Dictionary in definition["panels"]:
		var id: String = str(panel["id"])
		_panels[id] = panel.duplicate(true)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = id
		sprite.centered = false
		sprite.position = _position(panel)
		panel_layer.add_child(sprite)
		_panel_sprites[id] = sprite
	marker.texture = _texture("field_pc_marker", "PC marker")
	cursor.texture = _texture("field_cursor_select", "selection cursor")
	_configuration_error = last_error
	return last_error.is_empty()

func refresh_snapshot(snapshot: Dictionary) -> bool:
	last_error = ""
	cursor.hide()
	if _definition.is_empty() or snapshot.get("fieldId", "") != _definition["id"]:
		return _fail("Field %s: incompatible runtime fieldId." % _definition.get("id", "(missing)"))
	if typeof(snapshot.get("panelStates")) != TYPE_DICTIONARY:
		return _fail("Field %s: missing runtime panelStates." % _definition["id"])
	var states: Dictionary = snapshot["panelStates"]
	var current_id: String = str(snapshot.get("currentPanelId", ""))
	if not _panels.has(current_id):
		return _fail("Field %s: unknown currentPanelId '%s'." % [_definition["id"], current_id])
	# Validate the complete dynamic update before changing displayed panels.
	var updates: Dictionary = {}
	for id: String in _panels:
		if typeof(states.get(id)) != TYPE_DICTIONARY:
			return _fail("Field %s / panel %s: missing runtime state." % [_definition["id"], id])
		var state: Dictionary = states[id]
		if state.get("revealState", "") not in ["hidden", "revealed"] or typeof(state.get("cleared")) != TYPE_BOOL:
			return _fail("Field %s / panel %s: incompatible revealState/cleared." % [_definition["id"], id])
		var panel: Dictionary = _panels[id]
		var key: String = "field_panel_" + str(panel["type"])
		if state["revealState"] == "hidden":
			key = "field_panel_hidden_question"
		elif panel["type"] == "battle" and state["cleared"]:
			key = "field_panel_battle_cleared"
		var texture: Texture2D = _texture(key, "panel " + id)
		if texture == null:
			return false
		updates[id] = texture
	for id: String in updates:
		var sprite: Sprite2D = _panel_sprites[id]
		sprite.texture = updates[id]
		sprite.visible = id != _revealing_panel_id
	marker.position = _position(_panels[current_id])
	marker.show()
	var selected_id: String = str(snapshot.get("selectedTargetPanelId", ""))
	if not selected_id.is_empty():
		if _panels.has(selected_id):
			cursor.position = _position(_panels[selected_id])
			cursor.show()
		else:
			last_error = "Field %s: unknown selected target '%s'; cursor hidden." % [_definition["id"], selected_id]
	show()
	return true

# Transient view mask; refresh updates textures without resurrecting this one panel.
func begin_reveal(panel_id: String) -> bool:
	if not _panel_sprites.has(panel_id) or not _revealing_panel_id.is_empty():
		last_error = "Cannot mask reveal panel '%s'." % panel_id
		return false
	_revealing_panel_id = panel_id
	_panel_sprites[panel_id].hide()
	return true

func end_reveal() -> void:
	if _panel_sprites.has(_revealing_panel_id):
		_panel_sprites[_revealing_panel_id].show()
	_revealing_panel_id = ""

func get_panel_position(panel_id: String) -> Vector2:
	var sprite: Sprite2D = _panel_sprites[panel_id]
	return sprite.position

func _position(placement: Dictionary) -> Vector2:
	return GRID_ORIGIN + Vector2(int(placement["gridX"]), int(placement["gridY"])) * int(_definition["tileSize"])

func _add_sprite(parent: Node2D, placement: Dictionary, key: String, owner_id: String) -> bool:
	var texture: Texture2D = _texture(key, owner_id)
	if texture == null:
		return false
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = "Placement_%03d" % parent.get_child_count()
	sprite.centered = false
	sprite.position = _position(placement)
	sprite.texture = texture
	sprite.set_meta("definition_id", owner_id)
	sprite.set_meta("asset_key", key)
	parent.add_child(sprite)
	return true

func _texture(key: String, context: String) -> Texture2D:
	if _textures.has(key):
		return _textures[key] as Texture2D
	var path: String = _registry.get_asset_path(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		_fail("Field %s / %s: missing asset '%s' at '%s'." % [_definition["id"], context, key, path])
		return null
	var resource: Resource = ResourceLoader.load(path)
	if not resource is Texture2D:
		_fail("Field %s / %s: asset '%s' at '%s' is not Texture2D." % [_definition["id"], context, key, path])
		return null
	var texture: Texture2D = resource as Texture2D
	_textures[key] = texture
	return texture

func _fail(message: String) -> bool:
	last_error = message
	hide()
	marker.hide()
	cursor.hide()
	return false

