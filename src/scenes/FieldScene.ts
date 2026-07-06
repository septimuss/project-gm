import Phaser from "phaser";
import { requireFieldData } from "../data/DataRegistry";
import type {
  Direction8,
  FieldDefinition,
  FieldPanelDefinition,
  FieldRuntimeState,
} from "../data/types/FieldData";
import {
  FIELD_AREA_HEIGHT,
  FIELD_AREA_WIDTH,
  FIELD_ORIGIN_X,
  FIELD_ORIGIN_Y,
  FIELD_PANEL_OFFSET,
  FIELD_SIDE_UI_WIDTH,
  FIELD_TILE_SIZE,
} from "../game/fieldLayout";
import { SceneKeys } from "../game/SceneKeys";

interface ConnectedFieldTarget {
  panelId: string;
  direction: Direction8;
}

const DIRECTION_ORDER: Direction8[] = [
  "N",
  "NE",
  "E",
  "SE",
  "S",
  "SW",
  "W",
  "NW",
];

const OPPOSITE_DIRECTIONS: Record<Direction8, Direction8> = {
  N: "S",
  NE: "SW",
  E: "W",
  SE: "NW",
  S: "N",
  SW: "NE",
  W: "E",
  NW: "SE",
};

export class FieldScene extends Phaser.Scene {
  private tileLayer?: Phaser.GameObjects.Layer;
  private lineLayer?: Phaser.GameObjects.Layer;
  private panelLayer?: Phaser.GameObjects.Layer;
  private actorLayer?: Phaser.GameObjects.Layer;
  private cursorLayer?: Phaser.GameObjects.Layer;
  private uiLayer?: Phaser.GameObjects.Layer;
  private runtimeState?: FieldRuntimeState;

  constructor() {
    super(SceneKeys.Field);
  }

  create(): void {
    this.clearFieldInputHandlers();
    this.bindFieldInputHandlers();

    let field: FieldDefinition;

    try {
      field = requireFieldData("FIELD_001");
    } catch {
      this.showFieldError();
      return;
    }

    this.runtimeState = this.createFieldRuntimeState(field);
    this.createFieldLayers();
    this.renderField(field, this.runtimeState);
  }

  private createFieldRuntimeState(field: FieldDefinition): FieldRuntimeState {
    const currentPanelId = field.startPanelId;
    const firstTarget = this.findConnectedTargets(field, currentPanelId)[0];

    return {
      fieldId: field.id,
      currentPanelId,
      selectedTargetPanelId: firstTarget?.panelId,
      panelStates: Object.fromEntries(
        field.panels.map((panel) => [
          panel.id,
          {
            revealState: panel.initialRevealState,
            cleared: false,
          },
        ]),
      ),
    };
  }

  private createFieldLayers(): void {
    this.tileLayer = this.add.layer();
    this.lineLayer = this.add.layer();
    this.panelLayer = this.add.layer();
    this.actorLayer = this.add.layer();
    this.cursorLayer = this.add.layer();
    this.uiLayer = this.add.layer();
  }

  private renderField(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    this.renderBackgroundAreas();
    this.renderTileLayers(field);
    this.renderLineVisualTiles(field);
    this.renderPanels(field, runtimeState);
    this.renderPcMarker(field, runtimeState);
    this.renderSelectionCursor(field, runtimeState);
    this.renderSideUi(runtimeState);
  }

  private renderBackgroundAreas(): void {
    const fieldBackground = this.add
      .rectangle(0, 0, FIELD_AREA_WIDTH, FIELD_AREA_HEIGHT, 0x152018)
      .setOrigin(0, 0);
    const sideBackground = this.add
      .rectangle(
        FIELD_AREA_WIDTH,
        0,
        FIELD_SIDE_UI_WIDTH,
        FIELD_AREA_HEIGHT,
        0x14141f,
      )
      .setOrigin(0, 0);

    this.tileLayer?.add(fieldBackground);
    this.uiLayer?.add(sideBackground);
  }

  private renderTileLayers(field: FieldDefinition): void {
    for (const layer of field.tileLayers) {
      for (const tile of layer.tiles) {
        const tileImage = this.add
          .image(
            FIELD_ORIGIN_X + tile.gridX * FIELD_TILE_SIZE,
            FIELD_ORIGIN_Y + tile.gridY * FIELD_TILE_SIZE,
            tile.tileAssetId,
          )
          .setOrigin(0, 0);

        this.tileLayer?.add(tileImage);
      }
    }
  }

  private renderLineVisualTiles(field: FieldDefinition): void {
    for (const line of field.lines) {
      for (const visualTile of line.visualTiles) {
        const lineImage = this.add
          .image(
            FIELD_ORIGIN_X + visualTile.gridX * FIELD_TILE_SIZE,
            FIELD_ORIGIN_Y + visualTile.gridY * FIELD_TILE_SIZE,
            visualTile.lineAssetId,
          )
          .setOrigin(0, 0);

        this.lineLayer?.add(lineImage);
      }
    }
  }

  private renderPanels(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    for (const panel of field.panels) {
      const panelPosition = this.getPanelPixelPosition(panel);
      const panelImage = this.add
        .image(
          panelPosition.x,
          panelPosition.y,
          this.getPanelAssetId(panel, runtimeState),
        )
        .setOrigin(0, 0);

      this.panelLayer?.add(panelImage);
    }
  }

  private renderPcMarker(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    const currentPanel = this.findPanelById(field, runtimeState.currentPanelId);

    if (!currentPanel) {
      return;
    }

    const markerPosition = this.getPanelPixelPosition(currentPanel);
    const markerImage = this.add
      .image(markerPosition.x, markerPosition.y, "field_pc_marker")
      .setOrigin(0, 0);

    this.actorLayer?.add(markerImage);
  }

  private renderSelectionCursor(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    const targetPanelId = runtimeState.selectedTargetPanelId;

    if (!targetPanelId) {
      return;
    }

    const targetPanel = this.findPanelById(field, targetPanelId);

    if (!targetPanel) {
      return;
    }

    const cursorPosition = this.getPanelPixelPosition(targetPanel);
    const cursorImage = this.add
      .image(cursorPosition.x, cursorPosition.y, "field_cursor_select")
      .setOrigin(0, 0);

    this.cursorLayer?.add(cursorImage);
  }

  private renderSideUi(runtimeState: FieldRuntimeState): void {
    const targetText = runtimeState.selectedTargetPanelId ?? "None";
    const uiText = this.add.text(
      FIELD_AREA_WIDTH + 12,
      16,
      [
        runtimeState.fieldId,
        `Current: ${runtimeState.currentPanelId}`,
        `Target: ${targetText}`,
        "",
        "Movement input next task",
        "ESC Title",
      ].join("\n"),
      {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#ffffff",
        lineSpacing: 6,
        wordWrap: { width: FIELD_SIDE_UI_WIDTH - 24 },
      },
    );

    this.uiLayer?.add(uiText);
  }

  private getPanelAssetId(
    panel: FieldPanelDefinition,
    runtimeState: FieldRuntimeState,
  ): string {
    const panelState = runtimeState.panelStates[panel.id];

    if (panelState?.revealState === "hidden") {
      return "field_panel_hidden_question";
    }

    if (panel.type === "battle" && panelState?.cleared) {
      return "field_panel_battle_cleared";
    }

    return `field_panel_${panel.type}`;
  }

  private getPanelPixelPosition(panel: FieldPanelDefinition): Phaser.Math.Vector2 {
    return new Phaser.Math.Vector2(
      FIELD_ORIGIN_X + panel.gridX * FIELD_TILE_SIZE + FIELD_PANEL_OFFSET,
      FIELD_ORIGIN_Y + panel.gridY * FIELD_TILE_SIZE + FIELD_PANEL_OFFSET,
    );
  }

  private findPanelById(
    field: FieldDefinition,
    panelId: string,
  ): FieldPanelDefinition | undefined {
    return field.panels.find((panel) => panel.id === panelId);
  }

  private findConnectedTargets(
    field: FieldDefinition,
    currentPanelId: string,
  ): ConnectedFieldTarget[] {
    const targets = field.lines.flatMap((line): ConnectedFieldTarget[] => {
      if (currentPanelId === line.fromPanelId) {
        return [{ panelId: line.toPanelId, direction: line.direction }];
      }

      if (currentPanelId === line.toPanelId) {
        return [
          {
            panelId: line.fromPanelId,
            direction: OPPOSITE_DIRECTIONS[line.direction],
          },
        ];
      }

      return [];
    });

    return targets.sort(
      (left, right) =>
        DIRECTION_ORDER.indexOf(left.direction) -
        DIRECTION_ORDER.indexOf(right.direction),
    );
  }

  private showFieldError(): void {
    this.add.text(16, 16, "Missing field data.", {
      fontFamily: "monospace",
      fontSize: "12px",
      color: "#ffffff",
    });
  }

  private bindFieldInputHandlers(): void {
    this.input.keyboard?.on("keydown-ESC", () => {
      this.scene.start(SceneKeys.Title);
    });
  }

  private clearFieldInputHandlers(): void {
    this.input.keyboard?.removeAllListeners("keydown-ESC");
  }
}
