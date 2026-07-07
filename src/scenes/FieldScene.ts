import Phaser from "phaser";
import { requireFieldData, requirePlayerData } from "../data/DataRegistry";
import { chapter1PartyPlayerIds } from "../data/chapter1";
import type {
  Direction8,
  FieldDefinition,
  FieldId,
  FieldPanelDefinition,
  FieldPanelRuntimeState,
  FieldRuntimeState,
  PanelType,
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
import {
  getOrCreateFieldRuntimeState,
  resetFieldRuntimeState,
} from "../game/FieldRuntimeStore";
import { getOrCreatePlayerRuntimeState } from "../game/PlayerRuntimeStore";
import { SceneKeys } from "../game/SceneKeys";

interface ConnectedFieldTarget {
  panelId: string;
  direction: Direction8;
}

interface FieldSceneData {
  startMode?: "new_game" | "return_from_battle";
  battleResult?: "victory" | "defeat";
  encounterId?: string;
  returnFieldId?: FieldId;
  returnPanelId?: string;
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

const REVEAL_FRAME_DURATION_MS = 150;

export class FieldScene extends Phaser.Scene {
  private field?: FieldDefinition;
  private tileLayer?: Phaser.GameObjects.Layer;
  private lineLayer?: Phaser.GameObjects.Layer;
  private panelLayer?: Phaser.GameObjects.Layer;
  private actorLayer?: Phaser.GameObjects.Layer;
  private cursorLayer?: Phaser.GameObjects.Layer;
  private revealLayer?: Phaser.GameObjects.Layer;
  private uiLayer?: Phaser.GameObjects.Layer;
  private runtimeState?: FieldRuntimeState;
  private pcMarker?: Phaser.GameObjects.Image;
  private selectionCursor?: Phaser.GameObjects.Image;
  private sideUiText?: Phaser.GameObjects.Text;
  private panelImagesById = new Map<string, Phaser.GameObjects.Image>();
  private isRevealAnimationPlaying = false;

  constructor() {
    super(SceneKeys.Field);
  }

  create(data: FieldSceneData = {}): void {
    this.clearFieldInputHandlers();
    this.clearFieldVisualObjects();
    this.bindFieldInputHandlers();

    let field: FieldDefinition;

    try {
      field = requireFieldData("FIELD_001");
    } catch {
      this.showFieldError();
      return;
    }

    this.field = field;
    this.runtimeState =
      data.startMode === "new_game"
        ? resetFieldRuntimeState(field)
        : getOrCreateFieldRuntimeState(field);

    if (data.startMode !== "new_game") {
      this.applyBattleResultData(field, this.runtimeState, data);
    }

    this.normalizeSelectedTarget(field, this.runtimeState);
    this.panelImagesById.clear();
    this.isRevealAnimationPlaying = false;
    this.createFieldLayers();
    this.renderField(field, this.runtimeState);
  }

  private clearFieldVisualObjects(): void {
    this.children.removeAll(true);
    this.panelImagesById.clear();
    this.tileLayer = undefined;
    this.lineLayer = undefined;
    this.panelLayer = undefined;
    this.actorLayer = undefined;
    this.cursorLayer = undefined;
    this.revealLayer = undefined;
    this.uiLayer = undefined;
    this.pcMarker = undefined;
    this.selectionCursor = undefined;
    this.sideUiText = undefined;
  }

  private createFieldLayers(): void {
    this.tileLayer = this.add.layer();
    this.lineLayer = this.add.layer();
    this.panelLayer = this.add.layer();
    this.actorLayer = this.add.layer();
    this.cursorLayer = this.add.layer();
    this.revealLayer = this.add.layer();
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

      this.panelImagesById.set(panel.id, panelImage);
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
    this.pcMarker = this.add
      .image(markerPosition.x, markerPosition.y, "field_pc_marker")
      .setOrigin(0, 0);

    this.actorLayer?.add(this.pcMarker);
  }

  private renderSelectionCursor(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    this.selectionCursor = this.add
      .image(0, 0, "field_cursor_select")
      .setOrigin(0, 0);

    this.cursorLayer?.add(this.selectionCursor);
    this.updateSelectionCursorPosition(field, runtimeState);
  }

  private renderSideUi(runtimeState: FieldRuntimeState): void {
    this.sideUiText = this.add.text(
      FIELD_AREA_WIDTH + 12,
      16,
      this.buildSideUiText(runtimeState),
      {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#ffffff",
        lineSpacing: 6,
        wordWrap: { width: FIELD_SIDE_UI_WIDTH - 24 },
      },
    );

    this.uiLayer?.add(this.sideUiText);
  }

  private buildSideUiText(runtimeState: FieldRuntimeState): string {
    const partyStatusLines = this.buildPartyStatusLines();
    const targetText = runtimeState.selectedTargetPanelId ?? "None";
    const currentPanelState =
      runtimeState.panelStates[runtimeState.currentPanelId];
    const stateText = this.isRevealAnimationPlaying
      ? "revealing"
      : (currentPanelState?.revealState ?? "unknown");

    return [
      runtimeState.fieldId,
      `Current: ${runtimeState.currentPanelId}`,
      `Target: ${targetText}`,
      `State: ${stateText}`,
      "",
      "Party",
      ...partyStatusLines,
      "",
      "Arrow Keys Select",
      "ENTER Move",
      "ESC Title",
    ].join("\n");
  }

  private buildPartyStatusLines(): string[] {
    return chapter1PartyPlayerIds.map((playerId) => {
      const playerData = requirePlayerData(playerId);
      const playerRuntimeState = getOrCreatePlayerRuntimeState(playerData);
      const displayName = playerData.name.replace("Test ", "");

      return `${displayName} ${playerRuntimeState.currentHp}/${playerData.stats.maxHp} ${playerRuntimeState.currentSp}/${playerData.stats.maxSp}`;
    });
  }

  private updateFieldDynamicObjects(): void {
    if (!this.field || !this.runtimeState) {
      return;
    }

    this.updatePcMarkerPosition(this.field, this.runtimeState);
    this.updateSelectionCursorPosition(this.field, this.runtimeState);
    this.sideUiText?.setText(this.buildSideUiText(this.runtimeState));
  }

  private updatePcMarkerPosition(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    const currentPanel = this.findPanelById(field, runtimeState.currentPanelId);

    if (!currentPanel) {
      this.pcMarker?.setVisible(false);
      return;
    }

    const markerPosition = this.getPanelPixelPosition(currentPanel);
    this.pcMarker?.setPosition(markerPosition.x, markerPosition.y);
    this.pcMarker?.setVisible(true);
  }

  private updateSelectionCursorPosition(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    const targetPanelId = runtimeState.selectedTargetPanelId;
    const targetPanel = targetPanelId
      ? this.findPanelById(field, targetPanelId)
      : undefined;

    if (!targetPanel) {
      this.selectionCursor?.setVisible(false);
      return;
    }

    const cursorPosition = this.getPanelPixelPosition(targetPanel);
    this.selectionCursor?.setPosition(cursorPosition.x, cursorPosition.y);
    this.selectionCursor?.setVisible(true);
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

  private updatePanelVisual(panelId: string): void {
    if (!this.field || !this.runtimeState) {
      return;
    }

    const panel = this.getPanelById(panelId);
    const panelImage = this.panelImagesById.get(panelId);

    if (!panel || !panelImage) {
      return;
    }

    panelImage.setTexture(this.getPanelAssetId(panel, this.runtimeState));
    panelImage.setVisible(true);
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

  private getPanelById(panelId: string): FieldPanelDefinition | undefined {
    return this.field
      ? this.findPanelById(this.field, panelId)
      : undefined;
  }

  private getPanelState(
    panelId: string,
  ): FieldPanelRuntimeState | undefined {
    return this.runtimeState?.panelStates[panelId];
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

  private normalizeSelectedTarget(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
  ): void {
    const connectedTargets = this.findConnectedTargets(
      field,
      runtimeState.currentPanelId,
    );
    const selectedTargetIsConnected = connectedTargets.some(
      (target) => target.panelId === runtimeState.selectedTargetPanelId,
    );

    if (!selectedTargetIsConnected) {
      runtimeState.selectedTargetPanelId = connectedTargets[0]?.panelId;
    }
  }

  private applyBattleResultData(
    field: FieldDefinition,
    runtimeState: FieldRuntimeState,
    data: FieldSceneData,
  ): void {
    if (data.battleResult !== "victory") {
      return;
    }

    if (data.returnFieldId !== field.id || !data.returnPanelId) {
      return;
    }

    const returnPanel = this.findPanelById(field, data.returnPanelId);
    const returnPanelState = runtimeState.panelStates[data.returnPanelId];

    if (!returnPanel || !returnPanelState) {
      return;
    }

    runtimeState.currentPanelId = returnPanel.id;
    returnPanelState.revealState = "revealed";
    returnPanelState.cleared = true;
    runtimeState.selectedTargetPanelId = this.findConnectedTargets(
      field,
      returnPanel.id,
    )[0]?.panelId;
  }

  private moveTargetSelection(direction: number): void {
    if (!this.field || !this.runtimeState || this.isRevealAnimationPlaying) {
      return;
    }

    const connectedTargets = this.findConnectedTargets(
      this.field,
      this.runtimeState.currentPanelId,
    );

    if (connectedTargets.length === 0) {
      this.runtimeState.selectedTargetPanelId = undefined;
      this.updateFieldDynamicObjects();
      return;
    }

    const currentTargetIndex = connectedTargets.findIndex(
      (target) => target.panelId === this.runtimeState?.selectedTargetPanelId,
    );

    if (currentTargetIndex < 0) {
      this.runtimeState.selectedTargetPanelId = connectedTargets[0]?.panelId;
      this.updateFieldDynamicObjects();
      return;
    }

    const nextIndex =
      (currentTargetIndex + direction + connectedTargets.length) %
      connectedTargets.length;

    this.runtimeState.selectedTargetPanelId =
      connectedTargets[nextIndex]?.panelId;
    this.updateFieldDynamicObjects();
  }

  private moveToSelectedTarget(): void {
    if (
      !this.field ||
      !this.runtimeState?.selectedTargetPanelId ||
      this.isRevealAnimationPlaying
    ) {
      return;
    }

    const targetPanelId = this.runtimeState.selectedTargetPanelId;
    this.runtimeState.currentPanelId = targetPanelId;
    this.updatePcMarkerPosition(this.field, this.runtimeState);

    const targetPanelState = this.getPanelState(targetPanelId);

    if (targetPanelState?.revealState === "hidden") {
      this.isRevealAnimationPlaying = true;
      this.runtimeState.selectedTargetPanelId = undefined;
      this.updateSelectionCursorPosition(this.field, this.runtimeState);
      this.sideUiText?.setText(this.buildSideUiText(this.runtimeState));
      this.revealPanel(targetPanelId, () => {
        this.refreshTargetsAfterMove();
        this.isRevealAnimationPlaying = false;
        this.updateFieldDynamicObjects();
        this.tryStartBattleFromCurrentPanel();
      });
      return;
    }

    this.refreshTargetsAfterMove();
    this.updateFieldDynamicObjects();
    this.tryStartBattleFromCurrentPanel();
  }

  private refreshTargetsAfterMove(): void {
    if (!this.field || !this.runtimeState) {
      return;
    }

    const connectedTargets = this.findConnectedTargets(
      this.field,
      this.runtimeState.currentPanelId,
    );

    this.runtimeState.selectedTargetPanelId = connectedTargets[0]?.panelId;
  }

  private tryStartBattleFromCurrentPanel(): boolean {
    if (!this.field || !this.runtimeState) {
      return false;
    }

    const panel = this.getPanelById(this.runtimeState.currentPanelId);

    if (!panel || (panel.type !== "battle" && panel.type !== "boss")) {
      return false;
    }

    const panelState = this.getPanelState(panel.id);

    if (
      !panelState ||
      panelState.revealState !== "revealed" ||
      panelState.cleared ||
      !panel.encounterId
    ) {
      return false;
    }

    this.scene.start(SceneKeys.Battle, {
      encounterId: panel.encounterId,
      returnFieldId: this.field.id,
      returnPanelId: panel.id,
    });

    return true;
  }

  private revealPanel(panelId: string, onComplete: () => void): void {
    const panel = this.getPanelById(panelId);
    const panelState = this.getPanelState(panelId);

    if (!panel || !panelState || panelState.revealState === "revealed") {
      onComplete();
      return;
    }

    console.log("Reveal requested", {
      panelId,
      panelType: panel.type,
      revealState: panelState.revealState,
    });

    const revealFrameKeys = this.getPanelRevealFrameKeys(panel.type);

    if (!revealFrameKeys) {
      console.log("Instant reveal", {
        panelId: panel.id,
        panelType: panel.type,
      });
      panelState.revealState = "revealed";
      this.updatePanelVisual(panelId);
      console.log("Reveal complete", {
        panelId: panel.id,
      });
      onComplete();
      return;
    }

    this.playBattlePanelRevealAnimation(panel, () => {
      panelState.revealState = "revealed";
      this.updatePanelVisual(panelId);
      console.log("Reveal complete", {
        panelId: panel.id,
      });
      onComplete();
    });
  }

  private playBattlePanelRevealAnimation(
    panel: FieldPanelDefinition,
    onComplete: () => void,
  ): void {
    const revealFrameKeys = this.getPanelRevealFrameKeys(panel.type);
    const panelImage = this.panelImagesById.get(panel.id);

    if (!revealFrameKeys) {
      onComplete();
      return;
    }

    const missingFrameKeys = revealFrameKeys.filter(
      (frameKey) => !this.textures.exists(frameKey),
    );

    if (missingFrameKeys.length > 0) {
      console.warn("Missing reveal animation frames", missingFrameKeys);
      console.log("Instant reveal", {
        panelId: panel.id,
        panelType: panel.type,
      });
      onComplete();
      return;
    }

    console.log("Playing battle reveal animation", {
      panelId: panel.id,
      frameKeys: revealFrameKeys,
    });

    panelImage?.setVisible(false);

    const revealImage = this.add
      .image(
        FIELD_ORIGIN_X + panel.gridX * FIELD_TILE_SIZE,
        FIELD_ORIGIN_Y + panel.gridY * FIELD_TILE_SIZE,
        revealFrameKeys[0],
      )
      .setOrigin(0, 0);
    revealImage.setDepth(100);

    this.revealLayer?.add(revealImage);

    let frameIndex = 0;

    console.log("Reveal frame", {
      panelId: panel.id,
      frameKey: revealFrameKeys[frameIndex],
    });

    const timer = this.time.addEvent({
      delay: REVEAL_FRAME_DURATION_MS,
      repeat: revealFrameKeys.length - 1,
      callback: () => {
        frameIndex += 1;
        const frameKey = revealFrameKeys[frameIndex];

        if (!frameKey) {
          timer.remove(false);
          revealImage.destroy();
          onComplete();
          return;
        }

        console.log("Reveal frame", {
          panelId: panel.id,
          frameKey,
        });
        revealImage.setTexture(frameKey);
      },
    });
  }

  private getPanelRevealFrameKeys(panelType: PanelType): string[] | undefined {
    if (panelType !== "battle") {
      return undefined;
    }

    return [
      "field_panel_reveal_battle_01",
      "field_panel_reveal_battle_02",
      "field_panel_reveal_battle_03",
      "field_panel_reveal_battle_04",
      "field_panel_reveal_battle_05",
      "field_panel_reveal_battle_06",
      "field_panel_reveal_battle_07",
    ];
  }

  private showFieldError(): void {
    this.add.text(16, 16, "Missing field data.", {
      fontFamily: "monospace",
      fontSize: "12px",
      color: "#ffffff",
    });
  }

  private bindFieldInputHandlers(): void {
    this.input.keyboard?.on("keydown-UP", () => {
      this.moveTargetSelection(-1);
    });
    this.input.keyboard?.on("keydown-LEFT", () => {
      this.moveTargetSelection(-1);
    });
    this.input.keyboard?.on("keydown-DOWN", () => {
      this.moveTargetSelection(1);
    });
    this.input.keyboard?.on("keydown-RIGHT", () => {
      this.moveTargetSelection(1);
    });
    this.input.keyboard?.on("keydown-ENTER", () => {
      this.moveToSelectedTarget();
    });
    this.input.keyboard?.on("keydown-ESC", () => {
      this.scene.start(SceneKeys.Title);
    });
  }

  private clearFieldInputHandlers(): void {
    this.input.keyboard?.removeAllListeners("keydown-UP");
    this.input.keyboard?.removeAllListeners("keydown-LEFT");
    this.input.keyboard?.removeAllListeners("keydown-DOWN");
    this.input.keyboard?.removeAllListeners("keydown-RIGHT");
    this.input.keyboard?.removeAllListeners("keydown-ENTER");
    this.input.keyboard?.removeAllListeners("keydown-ESC");
  }
}
