import {
  FIELD_GRID_HEIGHT,
  FIELD_GRID_WIDTH,
  FIELD_TILE_SIZE,
} from "../../game/fieldLayout";
import field001LayoutJson from "./fields/FIELD_001.layout.json";
import type {
  FieldDefinition,
  FieldLineDefinition,
  FieldPanelDefinition,
  FieldTileAssetId,
  FieldTilePlacement,
} from "../types/FieldData";

interface FieldLayoutJson {
  fieldId: string;
  panels: FieldPanelDefinition[];
  lines: FieldLineDefinition[];
}

const field001Layout = field001LayoutJson as FieldLayoutJson;

if (field001Layout.fieldId !== "FIELD_001") {
  throw new Error(`FIELD_001 layout JSON fieldId mismatch: ${field001Layout.fieldId}`);
}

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
  panels: field001Layout.panels,
  lines: field001Layout.lines,
};

export const testFields: FieldDefinition[] = [testField001];
