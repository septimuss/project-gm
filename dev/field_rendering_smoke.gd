extends SceneTree
const PartyFixture = preload("res://dev/party_setup_fixture.gd")
# Integration checks use actual Autoloads, nodes and independently inspected Phaser geometry.
class AssetLookupFixture extends DataRegistry:
	var source: DataRegistry
	var override_key: String = ""
	var override_path: String = ""
	func get_asset_path(key: String) -> String:
		return override_path if key == override_key else source.get_asset_path(key)

var _passed: int = 0
var _failed: int = 0
var _session: Node
var _router: Node
var _registry: DataRegistry

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", message)

func _wait_scene(scene_name: String) -> bool:
	for frame: int in range(120):
		if not _router.is_busy() and current_scene != null and current_scene.name == scene_name and current_scene.is_node_ready():
			return true
		await process_frame
	_check(false, "bounded scene readiness: " + scene_name)
	return false

func _key(code: Key, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if not echo:
		event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _texture(sprite: Sprite2D, key: String, message: String) -> void:
	_check(sprite.texture != null and sprite.texture.resource_path == _registry.get_asset_path(key), message)

func _placement(sprite: Sprite2D, placement: Dictionary, key: String, message: String) -> void:
	# Source fieldLayout.ts constants + FieldScene.ts setOrigin(0, 0), not renderer helpers.
	var expected: Vector2 = Vector2(int(placement["gridX"]) * 48, 12 + int(placement["gridY"]) * 48)
	_check(sprite.global_position == expected, message + " source world position")
	_check(not sprite.centered and sprite.scale == Vector2.ONE and sprite.rotation == 0, message + " anchor/unit transform")
	_check(sprite.get_rect() == Rect2(Vector2.ZERO, Vector2(48, 48)), message + " native bounds")
	_check(Rect2(0, 0, 480, 360).encloses(Rect2(sprite.global_position, sprite.get_rect().size)), message + " field bounds")
	_texture(sprite, key, message + " mapped texture")

func _all_placements() -> void:
	var world: Node2D = current_scene.get_node("FieldRegion/World")
	var definition: Dictionary = _session.get_field_definition("FIELD_001")
	var layers: Node2D = world.get_node("TileLayers")
	var ground_count: int = 0
	_check(layers.get_child_count() == definition["tileLayers"].size(), "tile layer definition order/count")
	for index: int in range(definition["tileLayers"].size()):
		var layer: Dictionary = definition["tileLayers"][index]
		var container: Node = layers.get_child(index)
		_check(str(container.name) == layer["id"] and container.get_child_count() == layer["tiles"].size(), "tile layer ID/count")
		for tile_index: int in range(layer["tiles"].size()):
			var tile: Dictionary = layer["tiles"][tile_index]
			_placement(container.get_child(tile_index) as Sprite2D, tile, str(tile["tileAssetId"]), "ground %d" % ground_count)
			ground_count += 1
	var line_count: int = 0
	var lines: Node2D = world.get_node("Lines")
	for line: Dictionary in definition["lines"]:
		for tile: Dictionary in line["visualTiles"]:
			var sprite: Sprite2D = lines.get_child(line_count) as Sprite2D
			_placement(sprite, tile, str(tile["lineAssetId"]), "line %d" % line_count)
			_check(sprite.get_meta("definition_id") == line["id"], "line source ID/order including preserved typo")
			line_count += 1
	_check(ground_count == 70 and line_count == 12 and lines.get_child_count() == 12, "70 ground / 6 line definitions / 12 line sprites")
	_check(definition["lines"].size() == 6 and world.get_node("Panels").get_child_count() == 6, "six lines and panels")
	for index: int in range(definition["panels"].size()):
		var panel: Dictionary = definition["panels"][index]
		var sprite: Sprite2D = world.get_node("Panels").get_child(index) as Sprite2D
		var key: String = "field_panel_start" if panel["id"] == "P_START" else "field_panel_hidden_question"
		_placement(sprite, panel, key, "panel " + str(panel["id"]))
		_check(str(sprite.name) == panel["id"], "panel source order")
	_check(world.position == Vector2.ZERO and world.scale == Vector2.ONE, "no inherited field transform")
	var ordered: Array[String] = ["TileLayers", "Lines", "Panels", "Marker", "Cursor", "RevealOverlay"]
	for index: int in range(ordered.size()):
		var layer: Node2D = world.get_node(ordered[index])
		_check(str(world.get_child(index).name) == ordered[index] and layer.z_index == index + 1 and layer.z_as_relative and not layer.y_sort_enabled, "explicit layer hierarchy: " + ordered[index])
	_check(world.get_node("RevealOverlay").get_child_count() == 1 and not world.get_node("RevealOverlay/Player").visible and not world.get_node("RevealOverlay/Player").is_active(), "one reserved inactive reveal player")
	_check(current_scene.get_node("FieldRegion").clip_contents, "world clipped before sidebar")
	_check(current_scene.get_node("FieldRegion/Background").z_index == 0 and current_scene.get_node("SideUI").z_index == 10, "background/sidebar layer ordering")
	var sidebar: Control = current_scene.get_node("SideUI")
	_check(sidebar.get_global_rect() == Rect2(480, 0, 160, 360), "source sidebar bounds")
	for label: Label in sidebar.get_children():
		_check(sidebar.get_global_rect().encloses(label.get_global_rect()), "sidebar control stays inside: " + str(label.name))
		_check(label.get_minimum_size().y <= label.size.y, "sidebar text height fits: " + str(label.name))
	_check("Enter: move" in current_scene.get_node("SideUI/NavigationHints").text and "debug" in current_scene.get_node("SideUI/NavigationHints").text, "accurate T06 input hints")

func _marker_cursor(current_position: Vector2, selected_position: Vector2, selected: bool) -> void:
	var world: Node2D = current_scene.get_node("FieldRegion/World")
	var marker: Sprite2D = world.get_node("Marker")
	var cursor: Sprite2D = world.get_node("Cursor")
	_check(marker.is_visible_in_tree() and marker.global_position == current_position, "PC source position (no 4px inset)")
	_check(not marker.centered and marker.scale == Vector2.ONE and marker.get_rect() == Rect2(0, 0, 40, 40), "PC native 40x40 top-left bounds")
	_texture(marker, "field_pc_marker", "PC mapped texture")
	_check(cursor.visible == selected and (not selected or cursor.global_position == selected_position), "cursor absent/selected position")
	_check(not cursor.centered and cursor.get_rect() == Rect2(0, 0, 48, 48), "cursor native 48x48 top-left bounds")
	_texture(cursor, "field_cursor_select", "cursor mapped texture")

func _refresh_read_only() -> void:
	var before: Dictionary = _session.get_session_snapshot()
	var definitions: Dictionary = _registry.get_dataset_snapshot()
	var world: Node = current_scene.get_node("FieldRegion/World")
	var identities: Array[int] = []
	for sprite: Node in world.find_children("*", "Sprite2D", true, false):
		identities.append(sprite.get_instance_id())
	for repeat: int in range(8):
		_check(current_scene.refresh_from_session(), "explicit repeated refresh")
	var after_ids: Array[int] = []
	for sprite: Node in world.find_children("*", "Sprite2D", true, false):
		after_ids.append(sprite.get_instance_id())
	_check(identities == after_ids and identities.size() == 90, "90 stable sprites / identical nodes, no static rebuild")
	_check(_session.get_session_snapshot() == before and _registry.get_dataset_snapshot() == definitions, "rendering is session/registry read-only")

func _dynamic_checks() -> void:
	_check(_session.set_selected_target("FIELD_001", "P_BATTLE_04"), "selected fixture")
	_check(_session.set_current_panel("FIELD_001", "P_BATTLE_02"), "location fixture")
	_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_02", "revealed"), "revealed fixture")
	_check(_session.set_panel_cleared("FIELD_001", "P_BATTLE_02", true), "battle clear fixture")
	_check(_session.set_panel_reveal("FIELD_001", "P_BOSS_01", "revealed") and _session.set_panel_cleared("FIELD_001", "P_BOSS_01", true), "boss clear fixture")
	_check(_session.set_panel_cleared("FIELD_001", "P_BATTLE_03", true), "hidden and cleared fixture")
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12}]), "damaged party fixture")
	_check(current_scene.refresh_from_session(), "dynamic explicit refresh")
	var panels: Node = current_scene.get_node("FieldRegion/World/Panels")
	_texture(panels.get_node("P_BATTLE_02"), "field_panel_battle_cleared", "revealed cleared battle texture")
	_texture(panels.get_node("P_BOSS_01"), "field_panel_boss", "cleared boss retains boss image")
	_texture(panels.get_node("P_BATTLE_03"), "field_panel_hidden_question", "hidden has priority over clear")
	_marker_cursor(Vector2(240, 60), Vector2(240, 204), true)
	var info: String = current_scene.get_node("SideUI/FieldInfo").text
	_check(info == "FIELD_001\nCurrent: P_BATTLE_02\nTarget: P_BATTLE_04\nState: revealed\nCleared: Yes", "current/selected/state/clear sidebar")
	_check(current_scene.get_node("SideUI/PartyInfo").text == "Party\nHero\nHP 12/36\nCleric\nHP 30/30\nGuard\nHP 44/44", "ordered definition names/maxima and runtime HP")
	_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_04", "revealed") and _session.set_panel_cleared("FIELD_001", "P_BATTLE_04", true), "cleared destination isolates rendering/movement from T07 entry")
	_refresh_read_only()
	var before: Dictionary = _session.get_session_snapshot()
	var selected_ids: Array[String] = ["P_BATTLE_01", "P_BATTLE_04", "P_BATTLE_01", "P_BATTLE_04"]
	var selection_index: int = 0
	for code: Key in [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]:
		_key(code)
		await process_frame
		var action: String = "field_select_previous" if code in [KEY_UP, KEY_LEFT] else "field_select_next"
		_check(current_scene.get_node("SideUI/SelectionDiagnostic").text == "Last action:\n" + action, "arrow diagnostic")
		_check(_session.get_field_snapshot()["currentPanelId"] == "P_BATTLE_02" and _session.get_field_snapshot()["selectedTargetPanelId"] == selected_ids[selection_index], "arrow selects without moving")
		selection_index += 1
	_check(_session.get_session_snapshot() == before, "opposite arrow cycles preserve progress")
	_key(KEY_ENTER)
	_key(KEY_RIGHT, true)
	await process_frame
	var expected: Dictionary = before.duplicate(true)
	expected["fields"]["FIELD_001"]["currentPanelId"] = "P_BATTLE_04"
	expected["fields"]["FIELD_001"]["selectedTargetPanelId"] = "P_BATTLE_02"
	_check(_session.get_session_snapshot() == expected and current_scene.name == "FieldScene", "Enter moves and picks first outgoing target; echo ignored")
	_marker_cursor(Vector2(240, 204), Vector2(240, 60), true)
	before = expected
	var world: Node2D = current_scene.get_node("FieldRegion/World")
	var invalid: Dictionary = _session.get_field_snapshot()
	invalid["selectedTargetPanelId"] = "P_MISSING"
	_check(world.refresh_snapshot(invalid) and not world.get_node("Cursor").visible and "P_MISSING" in world.last_error, "invalid selection hides cursor with useful diagnostic")
	invalid = _session.get_field_snapshot()
	invalid["panelStates"].erase("P_START")
	_check(not world.refresh_snapshot(invalid) and "P_START" in world.last_error and not world.visible, "missing panel snapshot diagnoses safely")
	invalid = _session.get_field_snapshot()
	invalid["currentPanelId"] = "P_MISSING"
	_check(not world.refresh_snapshot(invalid) and "currentPanelId" in world.last_error, "unknown current panel safely diagnosed")
	invalid = _session.get_field_snapshot()
	invalid["fieldId"] = "FIELD_999"
	_check(not world.refresh_snapshot(invalid) and "fieldId" in world.last_error, "wrong runtime field safely diagnosed")
	_check(_session.get_session_snapshot() == before and current_scene.refresh_from_session(), "invalid copied fixtures never write persistent state")
	await process_frame
	for label: Label in current_scene.get_node("SideUI").get_children():
		_check(label.get_minimum_size().y <= label.size.y, "dynamic sidebar text height fits: " + str(label.name))

func _fixture_world() -> Node2D:
	var packed: PackedScene = load("res://scenes/field/field_scene.tscn")
	var holder: Control = packed.instantiate()
	var world: Node2D = holder.get_node("FieldRegion/World")
	world.get_parent().remove_child(world)
	holder.free()
	root.add_child(world)
	return world

func _resource_diagnostics() -> void:
	var before: Dictionary = _session.get_session_snapshot()
	var definition: Dictionary = _session.get_field_definition("FIELD_001")
	var key: String = str(definition["tileLayers"][0]["tiles"][0]["tileAssetId"])
	for path: String in ["", "res://assets/field/missing_texture.png", "res://scenes/field/field_renderer.gd"]:
		var fixture: AssetLookupFixture = AssetLookupFixture.new()
		fixture.source = _registry
		fixture.override_key = key
		fixture.override_path = path
		var world: Node2D = _fixture_world()
		_check(not world.configure(definition, fixture) and "FIELD_001" in world.last_error and key in world.last_error and "ground" in world.last_error, "missing key/path/wrong resource useful diagnosis: " + path)
		_check(not world.visible, "failed resource presentation hidden")
		var count: int = world.get_node("TileLayers").get_child_count()
		_check(not world.configure(definition, fixture) and world.get_node("TileLayers").get_child_count() == count, "failed configure retries do not accumulate nodes")
		world.free()
	# Event/town rules are tested on copied definitions, never on the real registry.
	var copied: Dictionary = definition.duplicate(true)
	copied["panels"][0]["type"] = "event"
	copied["panels"][1]["type"] = "town"
	var runtime: Dictionary = _session.get_field_snapshot()
	runtime["panelStates"]["P_BATTLE_01"]["revealState"] = "revealed"
	var world: Node2D = _fixture_world()
	_check(world.configure(copied, _registry) and world.refresh_snapshot(runtime), "isolated event/town presentation")
	_texture(world.get_node("Panels/P_START"), "field_panel_event", "revealed event image")
	_texture(world.get_node("Panels/P_BATTLE_01"), "field_panel_town", "revealed town image")
	world.free()
	_check(_session.get_session_snapshot() == before and _session.get_field_definition("FIELD_001") == definition, "resource/type fixtures preserve session and definitions")

func _routes() -> void:
	_key(KEY_B)
	_key(KEY_B, true)
	if not await _wait_scene("BattleScene"):
		return
	_check(_router.get_battle_entry().return_panel_id == "P_BATTLE_01", "debug first uncleared source encounter")
	var before: Dictionary = _session.get_session_snapshot()
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return
	_check(_session.get_session_snapshot()["fields"] == before["fields"] and _session.get_party_snapshot() == before["party"], "Battle escape preserves field/party")
	_texture(current_scene.get_node("FieldRegion/World/Panels/P_BATTLE_01"), "field_panel_battle", "debug reveal renders on replacement Field")
	_texture(current_scene.get_node("FieldRegion/World/Panels/P_BATTLE_02"), "field_panel_battle_cleared", "prior clear survives replacement")
	_texture(current_scene.get_node("FieldRegion/World/Panels/P_BOSS_01"), "field_panel_boss", "boss clear survives replacement")
	_marker_cursor(Vector2(144, 156), Vector2(240, 60), true)
	_check("HP 12/36" in current_scene.get_node("SideUI/PartyInfo").text, "damaged party renders after reentry")
	_refresh_read_only()
	before = _session.get_session_snapshot()
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_key(KEY_F2)
	if not await _wait_scene("AssetPreview"):
		return
	_check(current_scene.resources.size() == 46, "Preview resources preserved")
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(_session.get_session_snapshot() == before, "Title/Preview returns preserve session")
	_check(_router.to_field(), "resume existing Field")
	if not await _wait_scene("FieldScene"):
		return
	_check("P_BATTLE_01" in current_scene.get_node("SideUI/FieldInfo").text, "resumed current panel displayed")
	_check(_router.to_title(), "Title before standalone safety")
	if not await _wait_scene("TitleScene"):
		return
	_check(_session.reset_progress(), "explicit isolated standalone reset")
	before = _session.get_session_snapshot()
	_check(change_scene_to_file("res://scenes/field/field_scene.tscn") == OK, "direct standalone start")
	if not await _wait_scene("FieldScene"):
		return
	_check("No live field" in current_scene.get_node("SideUI/FieldInfo").text and not current_scene.get_node("FieldRegion/World").visible, "standalone sidebar diagnosis, no fabricated map")
	_check(_session.get_session_snapshot() == before, "standalone read creates no game")
	_key(KEY_B)
	await process_frame
	_check(current_scene.name == "FieldScene" and not _session.has_game(), "standalone B safe rejection")
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_check(not _session.has_game(), "standalone Escape safe Title")
	_key(KEY_ENTER)
	if not await _wait_scene("PartySetup"):
		return
	PartyFixture.confirm_default()
	if not await _wait_scene("FieldScene"):
		return
	_marker_cursor(Vector2(48, 156), Vector2(144, 156), true)
	_check("HP 36/36" in current_scene.get_node("SideUI/PartyInfo").text, "normal Title Enter shows fresh map/party")

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_check(PartyFixture.isolate(_router), "isolated Party Setup save")
	_registry = _session.get_registry()
	_check(_session.definitions_ready() and not _session.has_game(), "real Autoload readiness")
	var before_definitions: Dictionary = _registry.get_dataset_snapshot()
	_check(_router.start_new_game(), "actual router new game")
	if await _wait_scene("FieldScene"):
		_check(current_scene.refresh_from_session(), "initial refresh: " + current_scene.get_node("SideUI/FieldInfo").text)
		_all_placements()
		_marker_cursor(Vector2(48, 156), Vector2(144, 156), true)
		_refresh_read_only()
		_check(_session.set_selected_target("FIELD_001"), "explicit absent-target render fixture")
		_check(current_scene.refresh_from_session(), "refresh absent target without normalization")
		_marker_cursor(Vector2(48, 156), Vector2.ZERO, false)
		_refresh_read_only()
		_check(_session.set_selected_target("FIELD_001", "P_BATTLE_01") and current_scene.refresh_from_session(), "restore connected target render fixture")
		_resource_diagnostics()
		await _dynamic_checks()
		await _routes()
	_check(_registry.get_dataset_snapshot() == before_definitions, "registry unchanged through fixtures and routes")
	print("Field rendering smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

