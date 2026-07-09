import {
  FIELD_GRID_HEIGHT,
  FIELD_GRID_WIDTH,
  FIELD_TILE_SIZE,
} from "../../game/fieldLayout";
import type {
  FieldDefinition,
  FieldTileAssetId,
  FieldTilePlacement,
} from "../types/FieldData";

const tilePattern: FieldTileAssetId[] = [
  "field_tile_test_grass_01",
  "field_tile_test_grass_02",
  "field_tile_test_road_01",
  "field_tile_test_rock_01",
];

const groundTiles: FieldTilePlacement[] = Array.from(
  { length: FIELD_GRID_WIDTH * FIELD_GRID_HEIGHT },
  (_, index) => {
    const gridX = index % FIELD_GRID_WIDTH;
    const gridY = Math.floor(index / FIELD_GRID_WIDTH);
    const roadBias = gridY === 3 || (gridX === 5 && (gridY === 2 || gridY === 4));

    return {
      gridX,
      gridY,
      tileAssetId: roadBias
        ? "field_tile_test_road_01"
        : tilePattern[(gridX + gridY) % tilePattern.length],
    };
  },
);

export const testField001: FieldDefinition = {
  id: "FIELD_001",
  name: "Test Field 001",
  width: FIELD_GRID_WIDTH,
  height: FIELD_GRID_HEIGHT,
  tileSize: FIELD_TILE_SIZE,
  startPanelId: "P_START",
  tileLayers: [
    {
      id: "ground",
      tiles: groundTiles,
    },
  ],
  panels: [
  {
    id: "P_START",
    gridX: 1,
    gridY: 3,
    type: "start",
    initialRevealState: "revealed",
  },
  {
    id: "P_BATTLE_01",
    gridX: 3,
    gridY: 3,
    type: "battle",
    initialRevealState: "hidden",
    encounterId: "ENC_001",
  },
  {
    id: "P_BATTLE_02",
    gridX: 5,
    gridY: 1,
    type: "battle",
    initialRevealState: "hidden",
    encounterId: "ENC_002",
  },
  {
    id: "P_BATTLE_03",
    gridX: 4,
    gridY: 5,
    type: "battle",
    initialRevealState: "hidden",
    encounterId: "ENC_001",
  },
  {
    id: "P_BOSS_01",
    gridX: 8,
    gridY: 3,
    type: "boss",
    initialRevealState: "hidden",
    encounterId: "ENC_BOSS_001",
  },
  {
    id: "P_BATTLE_04",
    gridX: 5,
    gridY: 4,
    type: "battle",
    initialRevealState: "hidden",
    encounterId: "ENC_002",
  },
],
lines: [
  {
    id: "L_START_TO_BATTLE_01",
    fromPanelId: "P_START",
    toPanelId: "P_BATTLE_01",
    direction: "E",
    visualTiles: [
      { gridX: 2, gridY: 3, lineAssetId: "field_line_e" },
    ],
  },
  {
    id: "L_BATTLE_01_TO_BATTLE_02",
    fromPanelId: "P_BATTLE_01",
    toPanelId: "P_BATTLE_02",
    direction: "NE",
    visualTiles: [
      { gridX: 3, gridY: 2, lineAssetId: "field_line_n" },
      { gridX: 3, gridY: 1, lineAssetId: "field_line_ne" },
      { gridX: 4, gridY: 1, lineAssetId: "field_line_e" },
    ],
  },
  {
    id: "L_BATTLE_01_TO_BATTLLE_03",
    fromPanelId: "P_BATTLE_01",
    toPanelId: "P_BATTLE_03",
    direction: "E",
    visualTiles: [
      { gridX: 3, gridY: 4, lineAssetId: "field_line_s" },
      { gridX: 3, gridY: 5, lineAssetId: "field_line_se" },
    ],
  },
  {
    id: "L_BATTLE_04_TO_BATTLE_02",
    fromPanelId: "P_BATTLE_04",
    toPanelId: "P_BATTLE_02",
    direction: "E",
    visualTiles: [
      { gridX: 5, gridY: 3, lineAssetId: "field_line_n" },
    ],
  },
  {
    id: "L_BATTLE_02_TO_BATTLE_04",
    fromPanelId: "P_BATTLE_02",
    toPanelId: "P_BATTLE_04",
    direction: "E",
    visualTiles: [
      { gridX: 5, gridY: 2, lineAssetId: "field_line_n" },
    ],
  },
  {
    id: "L_BATTLE_03_TO_BATTLE_04",
    fromPanelId: "P_BATTLE_03",
    toPanelId: "P_BATTLE_04",
    direction: "E",
    visualTiles: [
      { gridX: 5, gridY: 5, lineAssetId: "field_line_sw" },
    ],
  },
  {
    id: "L_BATTLE_04_TO_BOSS_01",
    fromPanelId: "P_BATTLE_04",
    toPanelId: "P_BOSS_01",
    direction: "E",
    visualTiles: [
      { gridX: 6, gridY: 4, lineAssetId: "field_line_e" },
      { gridX: 7, gridY: 4, lineAssetId: "field_line_sw" },
      { gridX: 7, gridY: 3, lineAssetId: "field_line_ne" },
    ],
  },
]
};

export const testFields: FieldDefinition[] = [testField001];
