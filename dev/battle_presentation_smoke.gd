extends "res://dev/battle_ui_smoke.gd"
const Pixel = preload("res://scenes/battle/battle_pixel_text.gd")
const Presenter = preload("res://scenes/battle/battle_presenter.gd")
const Layout = preload("res://scenes/battle/battle_layout.gd")
const RecoveryFixture = preload("res://dev/battle_regeneration_cleanse_fixture.gd")
class MissingResources extends Presenter:
	func _texture_path(key: String, path: String) -> Texture2D:
		if key in ["battle_font_6x13", "battle_bg_forest_01", "battle_cursor_target", "battle_command_panel", "battle_skill_panel", "battle_result_panel", "battle_actor_player_01"]:
			diagnose("EXPECTED missing texture '%s': %s" % [key, path])
			resources[key] = null
			return null
		return super._texture_path(key, path)

var empty_rows: Array[Dictionary] = []
var empty_messages: Array[String] = []
var capture_dir: String = ""
var capture_records: Array[Dictionary] = []
var completed_sections: Array[String] = []

func _capture(name: String) -> void:
	if capture_dir.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		_check(false, "capture requested without display renderer")
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	_check(image != null and image.get_size() == Vector2i(640, 360), "actual renderer logical frame " + name)
	if image != null:
		var path: String = capture_dir.path_join(name + ".png")
		_check(image.save_png(path) == OK, "save actual GPU frame " + name)
		capture_records.append({"name": name, "path": path, "windowSize": root.size, "screenTransform": str(root.get_screen_transform())})

func _glyph_checks(view: Control) -> void:
	_check(Pixel.CHARS == " 0123456789+-/ABCDEFGHIJKLMNOPQRSTUVWXYZ:!?.", "exact glyph sequence including leading space")
	_check(view.glyphs.size() == Pixel.CHARS.length() and view.glyphs[0].region == Rect2(0, 0, 6, 13), "shared atlas frame zero is space")
	for index: int in range(view.glyphs.size()):
		_check(view.glyphs[index].region == Rect2((index % 16) * 6, int(index / 16.0) * 13, 6, 13), "row-major native glyph " + str(index))
	var label: Node2D = view._pixel("GlyphFixture", Vector2(20, 20), view.ui)
	label.configure(" a@9", "center", Color("#55d982"), 2, true)
	_check(label.text == " A@9" and label.indices[0] == 0 and label.indices[1] == Pixel.CHARS.find("A") and label.indices[2] == Pixel.CHARS.find("?"), "uppercase/space/unknown faithful mapping")
	_check(label.text_width == 24 and label.start_x == -12 and label.scale == Vector2(2, 2) and label.outline and label.tint == Color("#55d982"), "width center 2x tint cardinal outline")
	label.configure("ABC", "right", Color.WHITE, 0)
	_check(label.text_width == 18 and label.start_x == -18 and label.scale == Vector2.ONE and not label.outline, "right alignment and minimum scale")
	label.configure("", "left")
	_check(label.text_width == 0 and label.indices.is_empty(), "shorter empty text releases obsolete glyph storage")
	label.letter_spacing = 1
	label.configure("ABCDE")
	_check(label.text_width == 34 and label.indices.size() == 5, "longer text rebuilds frame storage/spacing")
	label.free()

	completed_sections.append("_glyph_checks")

func _resource_checks(view: Control) -> void:
	var expected: Dictionary = {"battle_bg_forest_01": Vector2(640, 360), "battle_cursor_target": Vector2(32, 32), "battle_command_panel": Vector2(64, 72), "battle_skill_panel": Vector2(128, 96), "battle_turn_plate": Vector2(64, 32), "battle_result_panel": Vector2(320, 240), "battle_font_6x13": Vector2(96, 39)}
	for key: String in ["battle_actor_player_01", "battle_actor_player_02", "battle_actor_player_03", "battle_actor_mon_01", "battle_actor_mon_02", "battle_actor_mon_03", "battle_actor_boss_01"]:
		expected[key] = Vector2(120, 120)
		view._texture(key)
	for key: String in expected:
		_check(view.resource_sizes.get(key) == expected[key] and view.resources.get(key) != null, "native imported presentation resource " + key)
	_check(view.registry.get_asset_path("battle_skill_panel").ends_with("battle_skill_panel.PNG"), "exact skill panel case")
	_check(view.resource_diagnostics.is_empty() and view.font != null, "all production textures/atlas/Silver available")
	print("Presentation native dimensions: ", view.resource_sizes)

	completed_sections.append("_resource_checks")

func _many_snapshot(count: int) -> Dictionary:
	var source: Dictionary = _snapshot()
	var party: Dictionary = source["actors"][0]
	var enemy: Dictionary = source["actors"][-1]
	var actors: Array[Dictionary] = []
	for side: int in range(2):
		for index: int in range(count):
			var actor: Dictionary = (party if side == 0 else enemy).duplicate(true)
			actor["id"] = ("P_" if side == 0 else "E_") + str(index)
			actor["currentHp"] = 0 if index == count - 1 and count > 1 else actor["stats"]["maxHp"]
			actors.append(actor)
	return {"actors": actors, "activeActorId": "P_0", "messages": []}

func _slots() -> void:
	var positions: Array[Vector2] = [Vector2(0, 120), Vector2(120, 120), Vector2(0, 240), Vector2(120, 240), Vector2(0, 0), Vector2(120, 0)]
	for count: int in range(1, 7):
		var battle: Node = await _fixture(_many_snapshot(count), _bundles())
		for side: int in range(2):
			for index: int in range(count):
				var id: String = ("P_" if side == 0 else "E_") + str(index)
				var visual: Node2D = battle.view.actors[id]
				var expected: Vector2 = positions[index] + Vector2(400 if side == 0 else 0, 0)
				_check(visual.position == expected and visual.slot_origin == expected, "actual slot original side order " + id)
				_check(visual.z_index == 100 + int(expected.y), "source depth and stable insertion " + id)
				_check(visual.sprite.texture.get_size() == Vector2(120, 120) and visual.sprite.offset == Vector2(-60, -120) and visual.sprite.position == Vector2(60, 96), "native size bottom origin " + id)
				_check(visual.sprite.flip_h == (side == 0), "ally-only flip " + id)
				_check(visual.hp_text.position == Vector2(60, 80) and battle.view.cursors[id].position == expected + Vector2(60, 0), "HP and cursor anchors " + id)
				var dead: bool = index == count - 1 and count > 1
				_check(visual.defeated == dead and is_equal_approx(visual.modulate.a, 0.45 if dead else 1.0) and visual.sprite.modulate.a == 1, "dead retained single alpha " + id)
				_check(visual.ratio == (0.0 if dead else 1.0) and visual.border_width == (2 if side == 0 and index == 0 else 1), "HP fill clamp/active border " + id)
				_check(visual.border_color.is_equal_approx(Color("#ffd15c") if side == 0 and index == 0 else Color(Color("#4f5f72"), 0.65 if dead else 1)), "HP border source color/defeated opacity " + id)
		var before: Dictionary = battle.state.to_snapshot()
		var nodes: Array[Node] = battle.view.world.get_children()
		for refresh: int in range(5):
			battle._refresh()
		_check(before == battle.state.to_snapshot() and nodes == battle.view.world.get_children() and battle.rolls.consumed_rolls == 0 and battle.ai_rolls.consumed == 0, "refresh retains slots/core/RNG and reuses nodes")
	var overflow: Node = await _fixture(_many_snapshot(7), _bundles())
	_check(overflow.state.actors.size() == 14 and overflow.view.actors.size() == 14 and "capacity exceeded" in overflow.view.diagnostic_label.text, "beyond capacity diagnosed without gameplay truncation")
	_check(not overflow.view.actors["P_6"].visible and overflow.view.view_snapshot["actors"].has("P_6"), "unplaceable source actor explicit diagnostic snapshot")

	completed_sections.append("_slots")

func _menus() -> void:
	var six: Dictionary = _many_snapshot(6)
	# All six live to expose source menu geometry at every party slot.
	for actor: Dictionary in six["actors"]:
		actor["currentHp"] = actor["stats"]["maxHp"]
		if actor["kind"] == "player":
			actor["skillIds"] = ["S_00", "S_01", "S_02", "S_03", "S_04", "S_05", "S_06", "S_07"]
	var expected_command: Array[Vector2] = [Vector2(292, 140), Vector2(412, 140), Vector2(292, 260), Vector2(412, 260), Vector2(292, 20), Vector2(412, 20)]
	for index: int in range(6):
		six["activeActorId"] = "P_" + str(index)
		var battle: Node = await _fixture(six, _bundles())
		_check(battle.view.command_panel.position == expected_command[index] and battle.view.command_panel.size == Vector2(104, 78), "source command helpers at party slot " + str(index))
		_key(KEY_DOWN)
		_key(KEY_ENTER)
		_check(battle.view.skill_panel.visible and battle.view.skill_panel.size == Vector2(160, 210) and battle.view.skill_rows.size() == 9, "full nine Hero rows no scrolling")
		_check(battle.view.skill_panel.position.x == expected_command[index].x - 164 and battle.view.skill_panel.position.y == minf(expected_command[index].y, 144), "source attached skill clamp " + str(index))
		_check(battle.view.skill_rows[0].text == "PARTY SP 30/30" and battle.view.skill_rows[-1].text == "  BACK", "SP header/original skills/Back")
		for row: Node2D in battle.view.skill_rows:
			_check(row.text_width <= 148 and row.position == row.position.round(), "atlas row fits exact panel/static pixels")
		_check(battle.view.command_markers[1].visible and battle.view.skill_markers[1].visible and not "?" in battle.view.menu_rows[1].text, "separate selection marker reserves source prefix without unknown glyph")
		if index == 0:
			_check(battle.view.hint_label.position == Vector2(16, 40), "full panel moves readable fixed hint to clear top band")
			await _capture("hero_full_skills")
		var before: Dictionary = battle.state.to_snapshot()
		_key(KEY_ESCAPE)
		_check(battle.phase == Battle.Phase.COMMAND and before == battle.state.to_snapshot(), "menu cancellation unchanged")

	completed_sections.append("_menus")

func _effects_and_feedback() -> void:
	var snapshot: Dictionary = _active_snapshot()
	_set_actor(snapshot, "PLAYER_01", {"currentHp": 12.5})
	var battle: Node = await _fixture(snapshot, _bundles(30, 1), {"ally_sp": 0})
	_check(battle.view.actors["PLAYER_01"].hp_text.text == "12.5/36" and is_equal_approx(battle.view.actors["PLAYER_01"].ratio, 12.5 / 36.0), "fractional HP truthful without state rounding")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	for step: int in range(battle.skill_options().size()):
		battle._refresh()
		for row: Node2D in battle.view.skill_rows:
			_check(row.text_width <= 148, "NO SP source long line compact fit")
		_key(KEY_DOWN)
	_check("Not enough party SP" in battle.view.hint_label.text or battle.skill_index == 0, "full unavailable reason remains inspectable")
	battle.skill_index = 1
	battle._refresh()
	await _capture("hero_no_sp")
	_key(KEY_ESCAPE)
	_key(KEY_UP)
	_key(KEY_ENTER)
	_check(battle.view.cursors["MON_02_1"].visible and not battle.view.command_panel.visible and not battle.view.skill_panel.visible, "single enemy cursor with no target-name menu")
	await _capture("enemy_target")
	_key(KEY_ENTER)
	_check(battle.view.last_feedback.size() == 1 and battle.view.last_feedback[0]["text"].begins_with("CRIT -") and battle.view.last_feedback[0]["color"] == Color("#ff5656"), "actual executor critical emits source red text")
	_check(battle.view.view_snapshot["cursorIds"].is_empty() and battle.view.impact_count == 1, "single action clears cursor/impact once")
	var before: Dictionary = battle.state.to_snapshot()
	var emitted: int = battle.view.emitted_count
	var fixed: Vector2 = battle.view.turn_text.get_global_transform_with_canvas().origin
	var first_float: Node2D = battle.view.float_nodes[0]
	var float_origin: Vector2 = first_float.position
	await _seconds(0.04)
	_check(battle.view.camera.zoom.x > 1 and battle.view.camera.offset != Vector2.ZERO and battle.view.turn_text.get_global_transform_with_canvas().origin == fixed, "world zoom/shake while fixed UI stays put")
	_check(battle.view.float_nodes[0].position.y < float_origin.y and battle.view.float_nodes[0].modulate.a < 1, "float rises/fades on independent tween")
	await _capture("critical_impact")
	for refresh: int in range(8):
		battle._refresh()
	_check(before == battle.state.to_snapshot() and emitted == battle.view.emitted_count and battle.view.impact_count == 1, "redraw cannot replay feedback or effects/RNG")
	await _seconds(0.22)
	_check(battle.view.camera.zoom.is_equal_approx(Vector2.ONE) and battle.view.camera.offset == Vector2.ZERO and battle.phase == Battle.Phase.ACTION_FEEDBACK, "camera neutral after impact while feedback still plays")
	await _capture("critical_feedback")
	await _seconds(0.56)
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and not battle.view.float_nodes.is_empty(), "presentation holds the timeline through the damage float")
	await _seconds(0.31)
	# An enemy may have started new feedback; only the previous node must be gone.
	_check(not is_instance_valid(first_float), "damage float cleaned and timeline ready to resume")

	battle = await _fixture(_active_snapshot(), _bundles())
	var actor: BattleActor = battle.state.get_actor("PLAYER_01")
	var definitions: Dictionary = battle.effect_definitions.duplicate(true)
	var entries: Array[Dictionary] = []
	for id: String in ["poison", "defense_down", "attack_up"]:
		actor = BattleEffects.apply(actor, definitions[id], actor.id)["actor"]
	entries = BattleEffects.indicators(actor, definitions)
	var visual: Node2D = battle.view.actors[actor.id]
	visual.refresh(actor, true, false, entries, {})
	_check(visual.effect_ids == ["attack_up", "defense_down", "poison"] and visual.visible_effects.size() == 3 and visual.icons.size() == 5, "actual effects category/ID order and reusable five slots")
	for index: int in range(3):
		_check(visual.icons[index].position == Vector2(50 + index * 10, 100), "effect row centered native eight/gap two")
	for index: int in range(3):
		entries.append({"id": "fixture_" + str(index), "category": "status"})
	var icon_nodes: Array[Sprite2D] = visual.icons.duplicate()
	visual.refresh(actor, true, false, entries, {})
	_check(visual.visible_effects.size() == 5 and visual.visible_effects[-1]["id"] == "..." and visual.effect_ids.size() == 6, "overflow four plus grey ellipsis retains diagnostic IDs")
	entries.clear()
	visual.refresh(actor, true, false, entries, {})
	_check(visual.icons == icon_nodes and visual.visible_effects.is_empty() and not visual.icons[0].visible, "effect removal reuses slots")

	# Scene-local view fixture, with copied live state and explicit event metadata.
	var event: Dictionary = {"id": 100, "token": battle.entry.entry_token, "generation": battle.entry.session_generation, "actionKind": "", "cursorTargets": ["MON_02_1"],
		"feedbacks": [{"kind": "damage", "targetActorId": "PLAYER_01", "value": 2}, {"kind": "heal", "targetActorId": "PLAYER_01", "value": 3}, {"kind": "immune", "targetActorId": "MON_02_1"}, {"kind": "damage", "targetActorId": "PLAYER_01", "value": 4, "isCritical": true}, {"kind": "no_effect", "targetActorId": "PLAYER_01"}]}
	before = battle.state.to_snapshot()
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "Presentation fixture", definitions, event)
	_check(battle.view.last_feedback.size() == 4 and battle.view.last_feedback[0]["origin"] == Vector2(460, 120) and battle.view.last_feedback[1]["origin"] == Vector2(460, 102) and battle.view.last_feedback[3]["origin"] == Vector2(460, 84), "per-actor feedback stack/no-effect ignored")
	_check(battle.view.last_feedback[1]["text"] == "+3" and battle.view.last_feedback[1]["color"] == Color("#55d982") and battle.view.last_feedback[2]["text"] == "IMMUNE" and battle.view.last_feedback[3]["text"] == "CRIT -4", "heal, immunity, and individual critical text/colors")
	_check(battle.view.turn_number == 0 and battle.view.impact_count == 0 and battle.view.view_snapshot["cursorIds"] == ["MON_02_1"], "presentation alone cannot advance the turn counter or create impact")
	emitted = battle.view.emitted_count
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "Presentation fixture", definitions, event)
	_check(battle.view.emitted_count == emitted and battle.view.turn_number == 0 and before == battle.state.to_snapshot(), "same event read-only/idempotent")
	await _capture("stacked_damage_heal_and_immunity")
	var concurrent: Dictionary = event.duplicate(true)
	concurrent["id"] = 101
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "", definitions, concurrent)
	_check(battle.view.float_nodes.size() == 8 and battle.view.turn_number == 0 and battle.state.to_snapshot() == before, "two live events coexist without advancing core/round")
	emitted = battle.view.emitted_count
	await _seconds(1.15)
	_check(battle.view.float_nodes.is_empty() and battle.view.float_tweens.is_empty(), "1100ms temporary visuals cleaned completely")
	var late: Dictionary = event.duplicate(true)
	late["id"] = 102
	late["token"] = -1
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "", definitions, late)
	_check(battle.view.emitted_count == emitted, "stale token view event ignored")
	late["token"] = battle.entry.entry_token
	late["generation"] = -1
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "", definitions, late)
	_check(battle.view.emitted_count == emitted, "stale generation view event ignored")
	late["generation"] = battle.entry.session_generation
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "", definitions, late)
	_check(battle.view.float_nodes.size() == 4, "later concurrent event remains bounded")
	battle.view.cancel_visuals()
	_check(battle.view.float_nodes.is_empty() and battle.view.float_tweens.is_empty() and battle.view.camera.zoom == Vector2.ONE, "cancel stops floats/tweens/reset callbacks")
	late["id"] = 103
	battle.view.render(battle.state, "ACTION_FEEDBACK", empty_rows, 0, "", empty_rows, empty_messages, "", "", definitions, late)
	_check(battle.view.emitted_count == emitted + 4, "cancelled scene cannot reemit late event")

	completed_sections.append("_effects_and_feedback")

func _recovery_presentation() -> void:
	var snapshot: Dictionary = _active_snapshot()
	var caster_id: String = "PLAYER_01"
	var target_id: String = "PLAYER_02"
	snapshot["actors"][0]["skillIds"].append("S_903")
	var target: BattleActor = BattleState.from_snapshot(snapshot)["state"].get_actor(target_id)
	target.current_hp = float(target.stats["maxHp"]) - 3.0
	var registry: DataRegistry = _session.get_registry()
	var definitions: Dictionary = BattleEffects.from_registry(registry)
	for id: String in ["defense_down", "poison", "shock"]:
		target = BattleEffects.apply(target, definitions[id], caster_id)["actor"]
	_set_actor(snapshot, target_id, {"currentHp": target.current_hp, "activeEffects": target.active_effects})
	var battle: Node = await _fixture(snapshot, _bundles(), {"ally_sp": 10, "ready_next": [target_id]})
	if battle == null:
		return
	var fixture_registry: DataRegistry = DataRegistry.new()
	if not fixture_registry.load_from_dataset(RecoveryFixture.dataset(registry.get_dataset_snapshot())):
		_check(false, "recovery scene fixture registry: " + str(fixture_registry.get_errors()))
		return
	battle.registry = fixture_registry
	battle.effect_definitions = BattleEffects.from_registry(fixture_registry)
	target = BattleEffects.apply(target, battle.effect_definitions["regeneration"], caster_id)["actor"]
	battle.state = battle.state.update_actor(target)
	battle._refresh()
	_check(battle.view.actors[target_id].effect_ids == ["regeneration", "defense_down", "poison", "shock"],
		"scene shows the initial regeneration and harmful indicators")
	_skill_select(battle, "S_903")
	_check(battle.phase == Battle.Phase.TARGET_SELECT and battle.selectable_ids() == [caster_id, target_id, "PLAYER_03"],
		"single cleanse opens the normal target cursor and allows a stunned ally")
	_key(KEY_DOWN)
	var before: float = battle.timeline.elapsed_seconds
	var positions: Dictionary = battle.timeline.positions.duplicate()
	await _seconds(0.1)
	_check(battle.timeline.elapsed_seconds == before and battle.timeline.positions == positions,
		"target selection pauses the regeneration clock")
	_key(KEY_ENTER)
	_check(battle.view.actors[target_id].effect_ids == ["regeneration"]
		and battle.view.actors[target_id].hp_text.text == "%d/%d" % [target.current_hp, target.stats["maxHp"]]
		and battle.view.last_feedback.size() == 1 and battle.view.last_feedback[0]["actorId"] == target_id
		and _floating_text(battle) == "CLEANSED" and battle.view.impact_count == 0, "cleanse updates indicators immediately with one floating message and no HP or camera effect")
	var emitted: int = battle.view.emitted_count
	battle._refresh()
	_check(battle.view.emitted_count == emitted, "redrawing the same action does not repeat the cleanse popup")
	await _capture("cleanse")
	if not await _phase(battle, Battle.Phase.COMMAND):
		return
	_check(battle.state.active_actor_id == target_id and battle.timeline.elapsed_seconds < 1.0
		and battle.state.get_actor(target_id).current_hp == target.current_hp, "cleansed ally advances from its existing position and suffers no poison")
	var acting_time: float = battle.timeline.elapsed_seconds
	await _seconds(0.1)
	_check(battle.timeline.elapsed_seconds == acting_time, "command selection pauses the regeneration clock")
	_key(KEY_UP)
	_key(KEY_ENTER)
	if not await _phase(battle, Battle.Phase.ADVANCING):
		return
	if not await _phase(battle, Battle.Phase.ACTION_FEEDBACK):
		return
	var max_hp: int = int(target.stats["maxHp"])
	_check(battle.timeline.elapsed_seconds == 1.0 and battle.view.actors[target_id].hp_text.text == "%d/%d" % [max_hp, max_hp]
		and _floating_text(battle) == "+3" and battle.view.last_feedback[0]["actorId"] == target_id,
		"clock healing updates the scene HP and shows the actual +3 gain")
	_check(battle.party_resources.allies.sp == 8 and battle.executed_actions == 2 and battle.executed_follow_ups == 0,
		"clock healing leaves cast SP, action count and follow-up count alone")
	await _seconds(0.15)
	_check(battle.timeline.elapsed_seconds == 1.0 and battle.phase == Battle.Phase.ACTION_FEEDBACK,
		"healing feedback pauses the battle clock")
	await _capture("regeneration_tick")


func _targets_results() -> void:
	var heal_snapshot: Dictionary = _active_snapshot("PLAYER_02")
	_set_actor(heal_snapshot, "PLAYER_01", {"currentHp": 12})
	_set_actor(heal_snapshot, "PLAYER_02", {"currentHp": 20})
	var battle: Node = await _fixture(heal_snapshot, _bundles())
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	var options: Array[Dictionary] = battle.skill_options()
	for index: int in range(options.size()):
		if options[index]["id"] == "S_05":
			battle.skill_index = index
			battle._refresh()
	_check(battle.view.view_snapshot["cursorIds"] == ["PLAYER_01", "PLAYER_02", "PLAYER_03"], "multi ally preview preserves living array order")
	await _capture("multi_ally_preview")
	_skill_select(battle, "S_02")
	_check(battle.view.cursors["PLAYER_01"].visible and battle.view.view_snapshot["selectedActorId"] == "PLAYER_01", "single ally Heal target native cursor")
	await _capture("ally_target")
	_key(KEY_ESCAPE)
	_check(battle.phase == Battle.Phase.SKILL_SELECT, "ally target cancel restores original Skill selection")
	_skill_select(battle, "S_05")
	_check(battle.view.view_snapshot["cursorIds"] == ["PLAYER_01", "PLAYER_02", "PLAYER_03"] and battle.view.impact_count == 0, "multi-heal intended feedback cursors and no camera impact")
	await _capture("multi_heal_feedback")
	battle = await _fixture(_active_snapshot(), _bundles())
	_skill_select(battle, "S_06")
	_check(battle.phase == Battle.Phase.ACTION_FEEDBACK and battle.view.last_feedback.is_empty() and battle.view.impact_count == 0 and battle.view.actors["PLAYER_01"].effect_ids == ["attack_up"], "self Focus visible effect no invented feedback/impact")
	await _capture("focus_effect")

	# Actual poison, debuff, protection, and Wait playback.
	battle = await _fixture(_active_snapshot(), _bundles())
	_skill_select(battle, "S_03")
	_key(KEY_ENTER)
	_check("poison" in battle.view.actors["MON_02_1"].effect_ids and battle.view.last_feedback[0]["kind"] == "damage", "executed Sting poison icon plus actual damage")
	await _capture("poison_sting")
	battle = await _fixture(_active_snapshot(), _bundles())
	_skill_select(battle, "S_07")
	_key(KEY_ENTER)
	_check("defense_down" in battle.view.actors["MON_02_1"].effect_ids and battle.view.impact_count == 0, "executed debuff icon without impact")
	await _capture("defense_down")
	battle = await _fixture(_active_snapshot(), _bundles())
	var guarded_target: BattleActor = battle.state.get_actor("MON_02_1")
	guarded_target = BattleEffects.apply(guarded_target, battle.effect_definitions["protection"], guarded_target.id)["actor"]
	battle.state = battle.state.update_actor(guarded_target)
	_skill_select(battle, "S_07")
	_key(KEY_ENTER)
	_check(battle.view.last_feedback[0]["text"] == "DEBUFF BLOCKED" and battle.rolls.consumed_rolls == 0,
		"protection blocks the debuff without a critical draw")
	await _capture("blocked_debuff")
	battle = await _fixture(_active_snapshot(), _bundles())
	_key(KEY_UP)
	_key(KEY_ENTER)
	_check(battle.view.last_feedback.is_empty() and battle.view.impact_count == 0 and battle.COMMANDS == ["Attack", "Battle Skill", "Wait"],
		"Wait has no invented feedback or Guard action")

	var snapshot: Dictionary = _active_snapshot()
	_set_actor(snapshot, "MON_02_1", {"kind": "boss", "battleSpriteKey": "battle_actor_boss_01", "currentHp": 1})
	battle = await _fixture(snapshot, _bundles())
	_check(battle.view.actors["MON_02_1"].sprite.texture == battle.view.resources["battle_actor_boss_01"] and battle.view.actors["MON_02_1"].slot_origin == Vector2(0, 120), "boss native body source slot")
	await _capture("boss_placement_fixture")
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	await _phase(battle, Battle.Phase.RESULT)
	_check(battle.view.result_root.visible and battle.view.result_root.position == Vector2(320, 180) and battle.view.result_title.text == "VICTORY" and battle.view.result_title.scale == Vector2(2, 2), "actual victory native panel and 2x title")
	_check(battle.view.view_snapshot["cursorIds"].is_empty() and "Field" in battle.view.hint_label.text and battle.view.result_title.position == Vector2(0, -21), "result hides cursors and keeps truthful destination")
	var party: Array[Dictionary] = _session.get_party_snapshot()
	var hp_actor: BattleActor = battle.state.get_actor("PLAYER_01")
	hp_actor.current_hp = 12.5
	battle.state = battle.state.update_actor(hp_actor)
	battle._refresh()
	_key(KEY_ENTER)
	_check(battle.phase == Battle.Phase.RESULT and "Retry" in battle.view.diagnostic_label.text and not battle.result_in_flight and _session.get_party_snapshot() == party, "fractional result rejects visibly without lost state/progress")
	await _capture("victory_retry")
	hp_actor.current_hp = 12
	battle.state = battle.state.update_actor(hp_actor)
	battle._refresh()
	await _capture("victory")
	_key(KEY_ENTER)
	_check(battle.result_in_flight and battle.view.float_nodes.is_empty(), "actual accepted result cleans visuals/in-flight gate")
	_key(KEY_ENTER)
	await _scene("FieldScene")

	_check(_router.debug_open_battle(), "new encounter after cleaned victory")
	await _scene("BattleScene")
	snapshot = _snapshot()
	for actor: Dictionary in snapshot["actors"]:
		if actor["kind"] == "player":
			actor["currentHp"] = 0
	battle = await _fixture(snapshot, _bundles())
	_check(battle.phase == Battle.Phase.RESULT and battle.view.result_title.text == "DEFEAT" and "Title" in battle.view.hint_label.text, "defeat fixture actual result overlay")
	await _capture("defeat_fixture")
	_key(KEY_ENTER)
	await _scene("TitleScene")
	_check(not _session.has_game(), "defeat commit preserves existing reset")
	_check(_router.start_new_game(), "fresh game for accepted Escape cleanup")
	await _scene("FieldScene")
	_check(_router.debug_open_battle(), "new active entry")
	await _scene("BattleScene")
	battle = await _fixture(_active_snapshot(), _bundles())
	var view: Control = battle.view
	party = _session.get_party_snapshot()
	_key(KEY_ESCAPE)
	_check(view.float_nodes.is_empty() and not view._visuals_enabled and _session.get_party_snapshot() == party, "accepted Escape cancels visuals without persistent HP write")
	await _scene("FieldScene")
	await _seconds(0.25)
	_check(not is_instance_valid(view), "departed scene callbacks/nodes freed")
	if not capture_dir.is_empty():
		_check(_router.debug_open_battle(), "display resize entry")
		await _scene("BattleScene")
		battle = current_scene
		var fixed: Vector2 = battle.view.turn_text.position
		for window_size: Vector2i in [Vector2i(1280, 720), Vector2i(1000, 700)]:
			root.size = window_size
			await _seconds(0.1)
			var transform: Transform2D = root.get_screen_transform()
			_check(transform.x == Vector2(2, 0) and transform.origin == Vector2.ZERO if window_size == Vector2i(1280, 720) else transform.x == Vector2(1, 0) and transform.origin == Vector2(180, 170), "integer scale/centered letterbox transform")
			_check(root.get_visible_rect().size == Vector2(640, 360) and battle.view.turn_text.position == fixed, "display resize logical coordinates/fixed UI")
			await _capture("resize_" + str(window_size.x) + "x" + str(window_size.y))
		_key(KEY_ESCAPE)
		await _scene("FieldScene")

	completed_sections.append("_targets_results")

func _run() -> void:
	for arg_index: int in range(OS.get_cmdline_user_args().size()):
		if OS.get_cmdline_user_args()[arg_index] == "--capture-dir" and arg_index + 1 < OS.get_cmdline_user_args().size():
			capture_dir = OS.get_cmdline_user_args()[arg_index + 1]
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	_session = root.get_node("GameSession")
	_router = root.get_node("SceneRouter")
	_check(_router.start_new_game(), "real registered session/router entry")
	await _scene("FieldScene")
	_key(KEY_ENTER)
	await _scene("BattleScene")
	var battle: Node = current_scene
	_resource_checks(battle.view)
	var missing: Control = MissingResources.new()
	battle.add_child(missing)
	missing.render(battle.state, "COMMAND", empty_rows, 0, "", empty_rows, empty_messages, "", "Fallback fixture")
	_check(missing.glyphs.is_empty() and missing.actors["PLAYER_01"].sprite.texture == null and missing.background.texture == null and missing.cursors["PLAYER_01"].cursor, "actual missing resources use font/body/background/cursor fallbacks")
	_check(missing.actors["PLAYER_01"].body_color == Color("#2450a4") and "UNVERIFIED" in missing.diagnostic_label.text and missing.diagnostic_label.visible, "missing atlas parity and native body diagnostics")
	var diagnostic_count: int = missing.resource_diagnostics.size()
	missing.render(battle.state, "COMMAND", empty_rows, 0, "", empty_rows, empty_messages, "", "Fallback fixture")
	_check(missing.resource_diagnostics.size() == diagnostic_count, "missing key/path diagnosed once on redraw")
	missing.free()
	battle.view.camera.make_current()
	_check("_resource_checks" in completed_sections, "resource assertions completed")
	_glyph_checks(battle.view)
	_check("_glyph_checks" in completed_sections, "glyph assertions completed")
	_check(battle.view.world.get_parent() == battle.view and battle.view.ui.get_parent() == battle.view.fixed_layer and battle.view.fixed_layer.layer == 10, "actual world/Camera2D and fixed CanvasLayer structure")
	await _phase(battle, Battle.Phase.COMMAND, 11.0)
	_check(not battle.get_node("EntryDiagnostic").visible and battle.view.view_snapshot["phase"] == "COMMAND", "encounter/phase/debug removed from normal player layout")
	await _capture("command")
	await _slots()
	_check("_slots" in completed_sections, "_slots assertions completed")
	await _menus()
	_check("_menus" in completed_sections, "_menus assertions completed")
	await _effects_and_feedback()
	_check("_effects_and_feedback" in completed_sections, "_effects_and_feedback assertions completed")
	await _recovery_presentation()
	await _targets_results()
	_check("_targets_results" in completed_sections, "_targets_results assertions completed")
	if not capture_dir.is_empty():
		var file: FileAccess = FileAccess.open(capture_dir.path_join("capture_manifest.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(capture_records, "\t"))
	print("Battle presentation smoke: %d passed, %d failed; display=%s captures=%d" % [_passed, _failed, DisplayServer.get_name(), capture_records.size()])
	quit(0 if _failed == 0 else 1)
