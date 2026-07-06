import type { FieldAssetDefinition } from "../types/FieldData";

export const fieldTileAssets: FieldAssetDefinition[] = [
  {
    id: "field_tile_test_grass_01",
    path: "/assets/field/tiles/test/field_tile_test_grass_01.png",
  },
  {
    id: "field_tile_test_grass_02",
    path: "/assets/field/tiles/test/field_tile_test_grass_02.png",
  },
  {
    id: "field_tile_test_road_01",
    path: "/assets/field/tiles/test/field_tile_test_road_01.png",
  },
  {
    id: "field_tile_test_rock_01",
    path: "/assets/field/tiles/test/field_tile_test_rock_01.png",
  },
];

export const fieldPanelAssets: FieldAssetDefinition[] = [
  {
    id: "field_panel_hidden_question",
    path: "/assets/field/panels/field_panel_hidden_question.png",
  },
  {
    id: "field_panel_start",
    path: "/assets/field/panels/field_panel_start.png",
  },
  {
    id: "field_panel_battle",
    path: "/assets/field/panels/field_panel_battle.png",
  },
  {
    id: "field_panel_battle_cleared",
    path: "/assets/field/panels/field_panel_battle_cleared.png",
  },
  {
    id: "field_panel_event",
    path: "/assets/field/panels/field_panel_event.png",
  },
  {
    id: "field_panel_town",
    path: "/assets/field/panels/field_panel_town.png",
  },
  {
    id: "field_panel_boss",
    path: "/assets/field/panels/field_panel_boss.png",
  },
];

export const fieldPanelRevealAssets: FieldAssetDefinition[] = [
  {
    id: "field_panel_reveal_battle_01",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_01.png",
  },
  {
    id: "field_panel_reveal_battle_02",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_02.png",
  },
  {
    id: "field_panel_reveal_battle_03",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_03.png",
  },
  {
    id: "field_panel_reveal_battle_04",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_04.png",
  },
  {
    id: "field_panel_reveal_battle_05",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_05.png",
  },
  {
    id: "field_panel_reveal_battle_06",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_06.png",
  },
  {
    id: "field_panel_reveal_battle_07",
    path: "/assets/field/panels/reveal/battle/field_panel_reveal_battle_07.png",
  },
];

export const fieldLineAssets: FieldAssetDefinition[] = [
  { id: "field_line_n", path: "/assets/field/lines/field_line_n.png" },
  { id: "field_line_ne", path: "/assets/field/lines/field_line_ne.png" },
  { id: "field_line_e", path: "/assets/field/lines/field_line_e.png" },
  { id: "field_line_se", path: "/assets/field/lines/field_line_se.png" },
  { id: "field_line_s", path: "/assets/field/lines/field_line_s.png" },
  { id: "field_line_sw", path: "/assets/field/lines/field_line_sw.png" },
  { id: "field_line_w", path: "/assets/field/lines/field_line_w.png" },
  { id: "field_line_nw", path: "/assets/field/lines/field_line_nw.png" },
];

export const fieldCursorAssets: FieldAssetDefinition[] = [
  {
    id: "field_cursor_select",
    path: "/assets/field/cursors/field_cursor_select.png",
  },
];

export const fieldActorAssets: FieldAssetDefinition[] = [
  {
    id: "field_pc_marker",
    path: "/assets/field/actors/field_pc_marker.png",
  },
];

export const fieldAssets: FieldAssetDefinition[] = [
  ...fieldTileAssets,
  ...fieldPanelAssets,
  ...fieldPanelRevealAssets,
  ...fieldLineAssets,
  ...fieldCursorAssets,
  ...fieldActorAssets,
];
