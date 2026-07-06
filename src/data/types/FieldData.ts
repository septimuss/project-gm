export type FieldId = `FIELD_${string}`;

export type FieldTileAssetId = `field_tile_${string}`;
export type FieldPanelAssetId = `field_panel_${string}`;
export type FieldLineAssetId = `field_line_${string}`;

export type PanelType = "start" | "battle" | "event" | "town" | "boss";

export type PanelRevealState = "hidden" | "revealed";

export type Direction8 = "N" | "NE" | "E" | "SE" | "S" | "SW" | "W" | "NW";

export interface FieldAssetDefinition {
  id: string;
  path: string;
}

export interface FieldTileLayerDefinition {
  id: string;
  tiles: FieldTilePlacement[];
}

export interface FieldTilePlacement {
  gridX: number;
  gridY: number;
  tileAssetId: FieldTileAssetId;
}

export interface FieldDefinition {
  id: FieldId;
  name: string;
  width: number;
  height: number;
  tileSize: number;
  startPanelId: string;
  tileLayers: FieldTileLayerDefinition[];
  panels: FieldPanelDefinition[];
  lines: FieldLineDefinition[];
}

export interface FieldPanelDefinition {
  id: string;
  gridX: number;
  gridY: number;
  type: PanelType;
  initialRevealState: PanelRevealState;
  encounterId?: string;
}

export interface FieldLineDefinition {
  id: string;
  fromPanelId: string;
  toPanelId: string;
  direction: Direction8;
  visualTiles: FieldLineTilePlacement[];
}

export interface FieldLineTilePlacement {
  gridX: number;
  gridY: number;
  lineAssetId: FieldLineAssetId;
}

export interface FieldRuntimeState {
  fieldId: FieldId;
  currentPanelId: string;
  selectedTargetPanelId?: string;
  panelStates: Record<string, FieldPanelRuntimeState>;
}

export interface FieldPanelRuntimeState {
  revealState: PanelRevealState;
  cleared: boolean;
}
