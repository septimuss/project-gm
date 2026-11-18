extends SceneTree
const PartyFixture = preload("res://dev/party_setup_fixture.gd")
const Field = preload("res://scenes/field/field_scene.gd")
const Player = preload("res://scenes/field/panel_reveal_player.gd")
const Router = preload("res://game/scene_router.gd")

class PanelFixture extends Field:
	func _panel_definition(field_id: String, panel_id: String) -> Dictionary:
		var panel: Dictionary = super._panel_definition(field_id, panel_id)
		if panel_id == "P_BATTLE_01":
			if has_meta("type_override"):
				panel["type"] = get_meta("type_override")
			if has_meta("encounter_override"):
				panel["encounterId"] = get_meta("encounter_override")
		return panel

class MaskFailureRenderer extends "res://scenes/field/field_renderer.gd":
	func begin_reveal(_panel_id: String) -> bool:
		last_error = "EXPECTED reveal mask rejected"
		return false

class MissingFramePlayer extends Player:
	func _load_frame(key: String, registry: DataRegistry) -> Texture2D:
		if key == "field_panel_reveal_battle_03":
			last_error = "EXPECTED missing reveal frame '%s' at '%s'." % [key, registry.get_asset_path(key)]
			return null
		return super._load_frame(key, registry)

class RejectingRouter extends Router:
	var attempts: int = 0
	func enter_battle(_encounter_id: String, _field_id: String, _panel_id: String) -> bool:
		attempts += 1
		return _fail("EXPECTED entry rejected")
	func to_title() -> bool:
		return _fail("EXPECTED Title rejected")

class FailingRouter extends Router:
	var attempts: int = 0
	func enter_battle(encounter_id: String, field_id: String, panel_id: String) -> bool:
		attempts += 1
		return super.enter_battle(encounter_id, field_id, panel_id)
	func _replace_scene(_packed: PackedScene) -> Error:
		return ERR_CANT_CREATE

var _passed: int = 0
var _failed: int = 0
var _session: Node
var _router: Node
var _game_time: float = 0.0
var _maximum_delta: float = 0.0
var _frames: Array[Dictionary] = []
var _finish_time: float = -1.0
var _finish_wall: int = 0
var _start_time: float = 0.0
var _start_wall: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _process(delta: float) -> bool:
	_game_time += delta
	_maximum_delta = maxf(_maximum_delta, delta)
	return false

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", message)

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

func _wait_scene(scene_name: String) -> bool:
	var deadline: float = _game_time + 3.0
	for frame: int in range(12000):
		if not _router.is_busy() and current_scene != null and current_scene.name == scene_name and current_scene.is_node_ready():
			return true
		if _game_time > deadline:
			break
		await process_frame
	_check(false, "bounded game-time readiness: " + scene_name)
	return false

func _wait_seconds(seconds: float) -> void:
	var end: float = _game_time + seconds
	for frame: int in range(12000):
		if _game_time >= end:
			return
		await process_frame
	_check(false, "bounded game-time wait")

func _wait_reveal(field: Node) -> bool:
	var end: float = _game_time + 2.5
	for frame: int in range(12000):
		if not is_instance_valid(field) or not field.is_revealing:
			return true
		if _game_time >= end:
			break
		await process_frame
	_check(false, "reveal guard must release in bounded game time")
	return false

func _sprite_ids() -> Array[int]:
	var result: Array[int] = []
	for sprite: Node in current_scene.get_node("FieldRegion/World").find_children("*", "Sprite2D", true, false):
		result.append(sprite.get_instance_id())
	return result

func _overlay_clean(field: Node) -> void:
	var overlay: Node = field.get_node("FieldRegion/World/RevealOverlay")
	var player: AnimatedSprite2D = overlay.get_node("Player")
	_check(overlay.get_child_count() == 1 and not player.visible and not player.is_active() and not player.is_playing(), "one reusable hidden/stopped player; no overlay accumulation")
	var native_callbacks: int = 0
	for connection: Dictionary in player.animation_finished.get_connections():
		var callback: Callable = connection["callable"]
		if callback.get_object() == player:
			native_callbacks += 1
	_check(native_callbacks == 0, "native completion disconnected after finish/cancel")

func _watch(field: Node) -> void:
	_maximum_delta = 0.0
	_frames.clear()
	_finish_time = -1.0
	_finish_wall = 0
	_start_time = _game_time
	_start_wall = Time.get_ticks_usec()
	var player: AnimatedSprite2D = field.reveal_player
	player.frame_changed.connect(_record_frame.bind(player))
	player.completed.connect(_record_completion.bind(field))

func _record_frame(player: AnimatedSprite2D) -> void:
	if not player.is_active():
		return
	if not _frames.is_empty() and _frames[-1]["frame"] == player.frame:
		return
	_frames.append({"frame": player.frame, "time": _game_time})

func _record_completion(operation_token: int, field: Node) -> void:
	if field.reveal_player.is_active() or _finish_time >= 0.0:
		return
	_finish_time = _game_time
	_finish_wall = Time.get_ticks_usec()
	var before: Dictionary = _session.get_session_snapshot()
	field._on_reveal_completed(operation_token)
	field.reveal_player.completed.emit(operation_token)
	_check(_session.get_session_snapshot() == before, "duplicate completion cannot write/reenter")
	_check(not field.is_revealing, "local reveal guard released at native completion")

func _frame_contract(field: Node) -> void:
	var player: AnimatedSprite2D = field.reveal_player
	var frames: SpriteFrames = player.sprite_frames
	_check(frames.get_frame_count(&"reveal") == 7 and not frames.get_animation_loop(&"reveal"), "seven native non-looping frames")
	_check(is_equal_approx(frames.get_animation_speed(&"reveal"), 1.0 / 0.15) and player.speed_scale == 1.0 and player.autoplay.is_empty(), "150 ms speed, no autoplay/speed override")
	for index: int in range(7):
		var texture: Texture2D = frames.get_frame_texture(&"reveal", index)
		var key: String = "field_panel_reveal_battle_%02d" % (index + 1)
		_check(texture.resource_path == _session.get_registry().get_asset_path(key) and texture.get_size() == Vector2(48, 48), "real native frame key/path " + key)
		_check(is_equal_approx(frames.get_frame_duration(&"reveal", index) / frames.get_animation_speed(&"reveal"), 0.15), "relative frame duration / FPS")
	_check(player.frame == 0 and player.visible and player.is_playing(), "frame 01 shown immediately")
	_check(player.global_position == Vector2(144, 156) and not player.centered and player.scale == Vector2.ONE and player.offset == Vector2.ZERO, "overlay top-left native placement")
	_check(player.get_parent().z_index == 6 and field.get_node("FieldRegion/World/Marker").z_index == 4 and field.get_node("FieldRegion/World/Cursor").z_index == 5, "overlay above PC/cursor, below sibling sidebar")

func _timing_contract() -> void:
	var indices: Array[int] = []
	for sample: Dictionary in _frames:
		indices.append(int(sample["frame"]))
	_check(indices == [0, 1, 2, 3, 4, 5, 6], "actual engine frame order 01 through 07")
	if indices.size() != 7:
		return
	var tolerance: float = _maximum_delta + 0.012
	for index: int in range(1, 7):
		_check(absf(float(_frames[index]["time"]) - float(_frames[index - 1]["time"]) - 0.15) <= tolerance, "measured frame interval " + str(index))
	var last_hold: float = _finish_time - float(_frames[-1]["time"])
	var total: float = _finish_time - _start_time
	_check(absf(last_hold - 0.15) <= tolerance and last_hold >= 0.15 - tolerance, "frame 07 held full duration before completion")
	_check(absf(total - 1.05) <= tolerance, "actual game-time total 1.05 seconds")
	print("Reveal timing: total %.6f s; last hold %.6f s; max delta %.6f s; wall %.6f s" % [total, last_hold, _maximum_delta, float(_finish_wall - _start_wall) / 1000000.0])
	print("Reveal frame samples: ", _frames)

func _normal_reveal() -> void:
	_check(_router.to_title(), "initial Title")
	if not await _wait_scene("TitleScene"):
		return
	_key(KEY_ENTER)
	if not await _wait_scene("PartySetup"):
		return
	PartyFixture.confirm_default()
	if not await _wait_scene("FieldScene"):
		return
	var field: Node = current_scene
	var identity: Array[int] = _sprite_ids()
	_check(_session.update_party([{"playerId": "PLAYER_01", "currentHp": 12}]), "persistent ordered party fixture")
	_check(_session.set_panel_cleared("FIELD_001", "P_BATTLE_03", true), "unrelated hidden-cleared progress fixture")
	var party: Array[Dictionary] = _session.get_party_snapshot()
	var before_panels: Dictionary = _session.get_field_snapshot()["panelStates"]
	var transitions: int = _router.get_transition_count()
	_watch(field)
	_key(KEY_ENTER)
	_record_frame(field.reveal_player)
	_check(field.is_revealing and _session.get_field_snapshot()["currentPanelId"] == "P_BATTLE_01" and not _session.get_field_snapshot().has("selectedTargetPanelId"), "ordinary hidden move commits PC and clears selection")
	_check(_session.get_field_snapshot()["panelStates"] == before_panels, "persistent state stays hidden during playback")
	_check("State: revealing" in field.field_info.text and not field.get_node("FieldRegion/World/Cursor").visible, "transient revealing sidebar and hidden cursor")
	_check(field.get_node("FieldRegion/World/Marker").visible and not field.get_node("FieldRegion/World/Panels/P_BATTLE_01").visible, "hide destination only; retain PC")
	for panel: Sprite2D in field.get_node("FieldRegion/World/Panels").get_children():
		_check(panel.visible == (str(panel.name) != "P_BATTLE_01"), "other panel visibility retained: " + str(panel.name))
	_frame_contract(field)
	var snapshot: Dictionary = _session.get_session_snapshot()
	var token: int = field._operation_token
	for repeat: int in range(3):
		_check(field.refresh_from_session(), "read-only refresh during reveal")
		_check(not field.get_node("FieldRegion/World/Panels/P_BATTLE_01").visible and field.reveal_player.frame == 0, "refresh preserves mask/overlay")
	field.reveal_player.animation_finished.emit()
	field.reveal_player.completed.emit(token)
	_check(field.is_revealing and _session.get_session_snapshot() == snapshot, "premature animation/completion signals ignored")
	for code: Key in [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_B]:
		_key(code)
		_key(code, true)
	_check(_session.get_session_snapshot() == snapshot and _router.get_transition_count() == transitions and not _router.is_busy(), "selection/Enter/B/echo blocked during reveal")
	_check(_sprite_ids() == identity and identity.size() == 90, "90 persistent sprites retained during overlay playback")
	await _wait_seconds(0.9)
	_check(current_scene == field and field.is_revealing and not _router.is_busy(), "no Battle request before final frame duration")
	if not await _wait_scene("BattleScene"):
		return
	_timing_contract()
	var entry: BattleEntryContext = _router.get_battle_entry()
	_check(entry.encounter_id == "ENC_001" and entry.return_field_id == "FIELD_001" and entry.return_panel_id == "P_BATTLE_01" and entry.get_party_snapshot() == party, "actual router entry transport and ordered party")
	var expected_panels: Dictionary = before_panels.duplicate(true)
	expected_panels["P_BATTLE_01"]["revealState"] = "revealed"
	_check(_session.get_field_snapshot()["panelStates"] == expected_panels and _session.get_field_snapshot()["selectedTargetPanelId"] == "P_BATTLE_02", "only destination revealed and first outgoing selected")
	_check(_router.get_transition_count() == transitions + 1 and _session.get_party_snapshot() == party, "exactly one accepted Battle replacement; no HP/SP write")
	var first_entry_token: int = entry.entry_token
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return
	field = current_scene
	_overlay_clean(field)
	for repeat: int in range(4):
		_check(field.refresh_from_session(), "Battle-return presentation refresh")
		await process_frame
	_check(_session.get_party_snapshot() == party and not _router.is_busy() and not _router.has_active_battle() and _router.get_transition_count() == transitions + 2, "Battle Escape preserves party and does not automatically reenter")
	_check(field.get_node("FieldRegion/World/Panels/P_BATTLE_01").visible and field.get_node("FieldRegion/World/Panels/P_BATTLE_01").texture.resource_path == _session.get_registry().get_asset_path("field_panel_battle"), "restored revealed panel image")
	_check(_session.set_selected_target("FIELD_001", "P_START"), "reverse move away fixture")
	_key(KEY_ENTER)
	_check(current_scene == field and not field.is_revealing, "revealed non-encounter arrival stays in Field")
	_key(KEY_ENTER)
	_check(_router.is_busy() and not field.is_revealing and not field.reveal_player.is_active(), "revealed encounter revisit enters without replay")
	_key(KEY_ENTER)
	if not await _wait_scene("BattleScene"):
		return
	_check(_router.get_battle_entry().entry_token > first_entry_token, "revisit has exactly a new router-owned entry")
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return

func _cleared_and_boss() -> void:
	var field: Node = current_scene
	_check(_session.set_panel_cleared("FIELD_001", "P_BATTLE_01", true), "revealed cleared battle fixture")
	_check(_session.set_selected_target("FIELD_001", "P_START"), "away from cleared battle")
	_key(KEY_ENTER)
	var identity: Array[int] = _sprite_ids()
	_key(KEY_ENTER)
	_check(current_scene == field and not field.is_revealing and not _router.is_busy() and not _router.has_active_battle(), "revealed cleared battle traversable, no encounter")
	_check(_sprite_ids() == identity, "instant arrivals retain sprite identities")
	_check(_session.set_current_panel("FIELD_001", "P_BATTLE_04") and _session.set_selected_target("FIELD_001", "P_BOSS_01"), "connected hidden boss fixture")
	var party: Array[Dictionary] = _session.get_party_snapshot()
	_key(KEY_ENTER)
	_check(not field.is_revealing and not field.reveal_player.is_active() and _session.get_field_snapshot()["panelStates"]["P_BOSS_01"]["revealState"] == "revealed", "hidden boss instant reveal without battle-frame reuse")
	if not await _wait_scene("BattleScene"):
		return
	_check(_router.get_battle_entry().encounter_id == "ENC_BOSS_001" and _router.get_battle_entry().return_panel_id == "P_BOSS_01", "instant boss enters correct encounter once")
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return
	field = current_scene
	_check(_session.set_panel_cleared("FIELD_001", "P_BOSS_01", true), "cleared boss fixture")
	_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_04", "revealed") and _session.set_panel_cleared("FIELD_001", "P_BATTLE_04", true), "cleared battle return path fixture")
	_key(KEY_ENTER)
	_check(_session.set_selected_target("FIELD_001", "P_BOSS_01"), "revisit cleared boss")
	_key(KEY_ENTER)
	_check(current_scene == field and not _router.is_busy() and _session.get_party_snapshot() == party, "revealed cleared boss traversable without encounter/party change")
	_check(field.get_node("FieldRegion/World/Panels/P_BOSS_01").texture.resource_path == _session.get_registry().get_asset_path("field_panel_boss"), "cleared boss artwork unchanged")
	for id: String in ["P_BATTLE_03", "P_BATTLE_02"]:
		_check(_session.set_current_panel("FIELD_001", "P_BATTLE_01") and _session.set_selected_target("FIELD_001", id), "connected hidden-cleared animation fixture")
		_check(_session.set_panel_reveal("FIELD_001", id, "hidden") and _session.set_panel_cleared("FIELD_001", id, true), "hidden precedes cleared reveal fixture")
		identity = _sprite_ids()
		_key(KEY_ENTER)
		_check(field.is_revealing and not _router.is_busy(), "hidden cleared battle still animates")
		if not await _wait_reveal(field):
			return
		_check(current_scene == field and not _router.is_busy() and _session.get_field_snapshot()["panelStates"][id] == {"revealState": "revealed", "cleared": true}, "hidden cleared reveal completes without Battle")
		_check(_sprite_ids() == identity and identity.size() == 90, "repeated reveal retains all persistent nodes")
		_overlay_clean(field)

func _fixture_field(options: Dictionary = {}, missing_frame: bool = false) -> bool:
	_check(_session.start_new_game(), "explicit isolated fixture new game")
	var base: PackedScene = load("res://scenes/field/field_scene.tscn")
	var holder: Control = base.instantiate()
	holder.set_script(PanelFixture)
	for key: String in options:
		holder.set_meta(key, options[key])
	if options.get("mask_failure", false):
		holder.get_node("FieldRegion/World").set_script(MaskFailureRenderer)
	if missing_frame:
		holder.get_node("FieldRegion/World/RevealOverlay/Player").set_script(MissingFramePlayer)
	var packed: PackedScene = PackedScene.new()
	_check(packed.pack(holder) == OK, "isolated scene fixture packs")
	holder.free()
	_check(change_scene_to_packed(packed) == OK, "isolated fixture changes scene")
	return await _wait_scene("FieldScene")

func _fallback_and_types() -> void:
	for type: String in ["start", "event", "town"]:
		if not await _fixture_field({"type_override": type}):
			return
		var field: Node = current_scene
		var identity: Array[int] = _sprite_ids()
		var party: Array[Dictionary] = _session.get_party_snapshot()
		_key(KEY_ENTER)
		_check(not field.is_revealing and not field.reveal_player.is_active() and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["revealState"] == "revealed", "instant hidden " + type)
		_check(current_scene == field and not _router.is_busy() and not _router.has_active_battle() and _session.get_party_snapshot() == party, "non-encounter type does not start new system " + type)
		_check(_sprite_ids() == identity, "instant type retains nodes")
		_overlay_clean(field)
	if not await _fixture_field({}, true):
		return
	var field: Node = current_scene
	var transitions: int = _router.get_transition_count()
	print("EXPECTED_FALLBACK missing frame 03 through scoped loader override")
	_key(KEY_ENTER)
	_check(not field.is_revealing and not field.reveal_player.is_active() and "field_panel_reveal_battle_03" in field.last_reveal_diagnostic and "res://assets/" in field.last_reveal_diagnostic, "missing frame instant fallback with exact key/path")
	if not await _wait_scene("BattleScene"):
		return
	_check(_router.get_transition_count() == transitions + 1 and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["revealState"] == "revealed", "fallback still evaluates and enters once")
	_key(KEY_ESCAPE)
	if not await _wait_scene("FieldScene"):
		return
	for encounter: String in ["", "ENC_MISSING"]:
		if not await _fixture_field({"encounter_override": encounter}):
			return
		field = current_scene
		_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_01", "revealed"), "revealed invalid/missing encounter fixture")
		_key(KEY_ENTER)
		_check(current_scene == field and not _router.is_busy() and not field.is_revealing and "Encounter unavailable" in field.status.text, "invalid/missing encounter leaves usable Field")
		var token: int = field._operation_token
		field._on_reveal_completed(token)
		field._try_enter_arrival_encounter(token)
		_check(not _router.is_busy() and not _router.has_active_battle(), "invalid encounter completion cannot retry per frame")

func _swap_router(field: Node, replacement: Node) -> Node:
	var original: Node = field.router
	original.transition_finished.disconnect(field._on_transition_finished)
	field.router = replacement
	replacement.transition_finished.connect(field._on_transition_finished)
	return original

func _restore_router(field: Node, original: Node) -> void:
	field.router.transition_finished.disconnect(field._on_transition_finished)
	field.router = original
	original.transition_finished.connect(field._on_transition_finished)

func _entry_failures() -> void:
	if not await _fixture_field({"mask_failure": true}):
		return
	var mask_field: Node = current_scene
	print("EXPECTED_VIEW_FAILURE reveal mask rejected")
	_key(KEY_ENTER)
	_check(not mask_field.is_revealing and not _router.is_busy() and "EXPECTED reveal mask rejected" in mask_field.status.text, "failed view setup releases guard and preserves diagnostic")
	_check(_session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["revealState"] == "hidden", "failed view setup leaves incomplete reveal hidden")
	_overlay_clean(mask_field)
	for immediate_failure: bool in [false, true]:
		if not await _fixture_field():
			return
		var field: Node = current_scene
		_check(_session.set_panel_reveal("FIELD_001", "P_BATTLE_01", "revealed"), "revealed route-failure fixture")
		var failure: Node = FailingRouter.new() if immediate_failure else RejectingRouter.new()
		root.add_child(failure)
		var original: Node = _swap_router(field, failure)
		print("EXPECTED_ROUTE_FAILURE ", "immediate replacement" if immediate_failure else "request rejection")
		_key(KEY_ENTER)
		for frame: int in range(120):
			if not failure.is_busy():
				break
			await process_frame
		_check(current_scene == field and not failure.is_busy() and not failure.has_active_battle() and not field.is_revealing, "entry failure unlocks coherent revealed Field")
		_check(("Immediate" if immediate_failure else "EXPECTED") in field.status.text, "entry failure reports router diagnostic")
		var before: Dictionary = _session.get_session_snapshot()
		var token: int = field._operation_token
		for repeat: int in range(3):
			field.refresh_from_session()
			field._on_reveal_completed(token)
			field._try_enter_arrival_encounter(token)
			await process_frame
		_check(failure.attempts == 1 and _session.get_session_snapshot() == before, "entry failure never loops on refresh/duplicate completion")
		_check(_session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["revealState"] == "revealed" and _session.set_selected_target("FIELD_001", "P_START"), "failure does not undo reveal or leave persistent lock")
		_restore_router(field, original)
		failure.queue_free()
		await process_frame

func _cancellation_and_stale() -> void:
	if not await _fixture_field():
		return
	var field: Node = current_scene
	var identity: Array[int] = _sprite_ids()
	_key(KEY_ENTER)
	await _wait_seconds(0.1)
	var token: int = field._operation_token
	var incomplete: Dictionary = _session.get_session_snapshot()
	var rejecting: Node = RejectingRouter.new()
	root.add_child(rejecting)
	var original: Node = _swap_router(field, rejecting)
	_key(KEY_ESCAPE)
	_check(current_scene == field and field.is_revealing and field.reveal_player.is_active() and _session.get_session_snapshot() == incomplete, "rejected Escape preserves valid playback")
	_restore_router(field, original)
	rejecting.queue_free()
	_key(KEY_ESCAPE)
	_check(not field.is_revealing and _session.get_session_snapshot() == incomplete and _sprite_ids() == identity, "accepted Escape cancels view only; incomplete reveal stays hidden")
	field._on_reveal_completed(token)
	_check(_session.get_session_snapshot() == incomplete and not _router.has_active_battle(), "cancelled callback cannot reveal or enter")
	if not await _wait_scene("TitleScene"):
		return
	await _wait_seconds(1.1)
	_check(not _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["revealState"] == "revealed" and not _router.has_active_battle(), "scene-owned playback cannot mutate after exit")
	_check(_router.to_field(), "resume cancelled incomplete reveal")
	if not await _wait_scene("FieldScene"):
		return
	_check(_session.get_field_snapshot()["currentPanelId"] == "P_BATTLE_01" and _session.get_field_snapshot()["panelStates"]["P_BATTLE_01"]["revealState"] == "hidden" and not current_scene.is_revealing and not _router.is_busy(), "Field entry never replays incomplete reveal or enters encounter")
	_key(KEY_ESCAPE)
	if not await _wait_scene("TitleScene"):
		return
	_key(KEY_ENTER)
	if not await _wait_scene("PartySetup"):
		return
	PartyFixture.confirm_default()
	if not await _wait_scene("FieldScene"):
		return
	var fresh: Dictionary = _session.get_session_snapshot()
	current_scene._on_reveal_completed(token)
	await _wait_seconds(0.1)
	_check(_session.get_session_snapshot() == fresh and not _router.has_active_battle(), "old operation cannot mutate replacement/new-game Field")
	_key(KEY_ENTER)
	field = current_scene
	_check(_session.start_new_game(), "explicit same-scene generation replacement fixture")
	fresh = _session.get_session_snapshot()
	if not await _wait_reveal(field):
		return
	_check(_session.get_session_snapshot() == fresh and not _router.has_active_battle() and not field.is_revealing, "native stale completion rejected by generation")
	_overlay_clean(field)
	_check(field.normalize_selection(), "recover presentation/selection after explicit generation fixture")
	_key(KEY_ENTER)
	_check(_session.set_current_panel("FIELD_001", "P_START"), "external panel-change stale fixture")
	fresh = _session.get_session_snapshot()
	if not await _wait_reveal(field):
		return
	_check(_session.get_session_snapshot() == fresh and not _router.has_active_battle(), "stale arrival cannot reveal different current panel")
	_overlay_clean(field)

func _run() -> void:
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_check(PartyFixture.isolate(_router), "isolated Party Setup save")
	var definitions: Dictionary = _session.get_registry().get_dataset_snapshot()
	await _normal_reveal()
	if current_scene != null and current_scene.name == "FieldScene":
		await _cleared_and_boss()
		await _fallback_and_types()
		await _entry_failures()
		await _cancellation_and_stale()
	else:
		_check(false, "normal flow must end in Field for fixture checks")
	_check(_session.get_registry().get_dataset_snapshot() == definitions, "all reveals/fixtures preserve real registry definitions")
	print("Field reveal smoke: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
