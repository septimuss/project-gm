extends RefCounted

# Development resource paths only. No gameplay definitions or mutable session state.
# Preserve filename case, including battle_skill_panel.PNG.
const IMAGE_PATHS: Array[String] = [
	"res://assets/battle/backgrounds/battle_bg_forest_01.png",
	"res://assets/battle/bosses/battle_actor_boss_01.png",
	"res://assets/battle/monsters/battle_actor_mon_01.png",
	"res://assets/battle/monsters/battle_actor_mon_02.png",
	"res://assets/battle/monsters/battle_actor_mon_03.png",
	"res://assets/battle/monsters/battle_actor_mon_04.png",
	"res://assets/battle/monsters/battle_actor_mon_05.png",
	"res://assets/battle/monsters/battle_actor_mon_06.png",
	"res://assets/battle/players/battle_actor_player_01.png",
	"res://assets/battle/players/battle_actor_player_02.png",
	"res://assets/battle/players/battle_actor_player_03.png",
	"res://assets/field/actors/field_pc_marker.png",
	"res://assets/field/cursors/field_cursor_select.png",
	"res://assets/field/lines/field_line_e.png",
	"res://assets/field/lines/field_line_n.png",
	"res://assets/field/lines/field_line_ne.png",
	"res://assets/field/lines/field_line_nw.png",
	"res://assets/field/lines/field_line_s.png",
	"res://assets/field/lines/field_line_se.png",
	"res://assets/field/lines/field_line_sw.png",
	"res://assets/field/lines/field_line_w.png",
	"res://assets/field/panels/field_panel_battle.png",
	"res://assets/field/panels/field_panel_battle_cleared.png",
	"res://assets/field/panels/field_panel_boss.png",
	"res://assets/field/panels/field_panel_event.png",
	"res://assets/field/panels/field_panel_hidden_question.png",
	"res://assets/field/panels/field_panel_start.png",
	"res://assets/field/panels/field_panel_town.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_01.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_02.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_03.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_04.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_05.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_06.png",
	"res://assets/field/panels/reveal/battle/field_panel_reveal_battle_07.png",
	"res://assets/field/tiles/test/field_tile_test_grass_01.png",
	"res://assets/field/tiles/test/field_tile_test_grass_02.png",
	"res://assets/field/tiles/test/field_tile_test_road_01.png",
	"res://assets/field/tiles/test/field_tile_test_rock_01.png",
	"res://assets/fonts/battle_font_6x13.png",
	"res://assets/ui/battle_command_panel.png",
	"res://assets/ui/battle_cursor_target.png",
	"res://assets/ui/battle_result_panel.png",
	"res://assets/ui/battle_skill_panel.PNG",
	"res://assets/ui/battle_turn_plate.png",
]

const FONT_PATHS: Array[String] = [
	"res://assets/fonts/Silver.ttf",
]

static func load_all() -> Dictionary[String, Resource]:
	var loaded: Dictionary[String, Resource] = {}
	for path: String in IMAGE_PATHS:
		var texture: Resource = ResourceLoader.load(path, "Texture2D")
		if texture is Texture2D:
			loaded[path] = texture
		else:
			push_error("Asset load failed (Texture2D): " + path)
	for path: String in FONT_PATHS:
		var font: Resource = ResourceLoader.load(path, "FontFile")
		if font is FontFile:
			loaded[path] = font
		else:
			push_error("Asset load failed (FontFile): " + path)
	print("Asset smoke: %d / %d resources loaded" % [loaded.size(), IMAGE_PATHS.size() + FONT_PATHS.size()])
	return loaded
