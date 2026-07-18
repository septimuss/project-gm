import Phaser from "phaser";
import type { BattleActionFeedback } from "../core/battle/BattleResolver";
import type { BattleActor } from "../core/battle/BattleActor";
import {
  createMonsterBattleActor,
  createPlayerBattleActor,
} from "../core/battle/BattleActorFactory";
import {
  canActorUseSkill,
  executeBattleGuardAction,
  executeBattleMultiTargetSkillAction,
  executeBattleSkillAction,
} from "../core/battle/BattleActionExecutor";
import { PLAYER_BATTLE_COMMANDS } from "../core/battle/BattleCommand";
import { chooseEnemyBattleAction } from "../core/battle/BattleEnemyAi";
import {
  clearAllBattleEffects,
  completeBattleTurn,
  createBattleState,
  getActiveActor,
  getBattleResult,
  isActorDefeated,
  type BattleState,
} from "../core/battle/BattleState";
import { getSelectableTargetsForSkill } from "../core/battle/BattleTargeting";
import {
  requireEncounterData,
  requireBattleEffectData,
  requireMonsterData,
  requirePlayerData,
  requireSkillData,
} from "../data/DataRegistry";
import { chapter1PartyPlayerIds } from "../data/chapter1";
import type { EncounterData } from "../data/types/EncounterData";
import type { FieldId } from "../data/types/FieldData";
import type { SkillData } from "../data/types/SkillData";
import type { BattleEffectData } from "../data/types/BattleEffectData";
import type { PlayerId } from "../data/types/ids";
import { validateChapter1Data } from "../data/validateData";
import {
  BATTLE_ACTOR_PLACEHOLDER_HEIGHT,
  BATTLE_ACTOR_PLACEHOLDER_WIDTH,
  type BattleSlotLayout,
  getBattleActorSlot,
  getBattleActorPosition,
  getBattleHpBarPosition,
  getBattleTargetCursorPosition,
} from "../game/battleLayout";
import {
  ACTION_FEEDBACK_WAIT_MS,
  ACTIVE_HP_BORDER_COLOR,
  COMMAND_PANEL_BACKGROUND_COLOR,
  COMMAND_PANEL_GAP,
  COMMAND_PANEL_OFFSET_Y_FROM_SLOT_TOP,
  COMMAND_PANEL_ROW_HEIGHT,
  COMMAND_PANEL_WIDTH,
  DAMAGE_TEXT_COLOR,
  EFFECT_ICON_BUFF_COLOR,
  EFFECT_ICON_DEBUFF_COLOR,
  EFFECT_ICON_GAP,
  EFFECT_ICON_OFFSET_Y_FROM_HP_BAR,
  EFFECT_ICON_OVERFLOW_COLOR,
  EFFECT_ICON_SIZE,
  EFFECT_ICON_STATUS_COLOR,
  FLOATING_FEEDBACK_DURATION_MS,
  FLOATING_FEEDBACK_OUTLINE_COLOR,
  FLOATING_FEEDBACK_OUTLINE_THICKNESS,
  FLOATING_FEEDBACK_RISE_Y,
  FLOATING_FEEDBACK_STACK_OFFSET_Y,
  HEAL_TEXT_COLOR,
  HP_BAR_HEIGHT,
  HP_BAR_WIDTH,
  HP_EMPTY_COLOR,
  HP_FILL_COLOR,
  HP_TEXT_OFFSET_Y_FROM_BAR,
  MISS_TEXT_COLOR,
  NORMAL_HP_BORDER_COLOR,
  SKILL_PANEL_ROW_HEIGHT,
  SKILL_PANEL_WIDTH,
  TARGET_CURSOR_HEIGHT,
  TARGET_CURSOR_WIDTH,
  TURN_LABEL_Y,
} from "../game/battleVisualConfig";
import {
  getOrCreatePlayerRuntimeState,
  updatePlayerRuntimeState,
} from "../game/PlayerRuntimeStore";
import { SceneKeys } from "../game/SceneKeys";
import { BattlePixelText } from "../game/ui/BattlePixelText";
import {
  BATTLE_PIXEL_FONT_FRAME_HEIGHT,
  SILVER_FONT_KEY,
} from "../game/ui/battlePixelFontConfig";
import { resetVerticalSliceRuntime } from "../game/VerticalSliceRuntime";

type PendingSkillSource = "command" | "skill";
type BattleUiPhase =
  | "command"
  | "skill_select"
  | "target_select"
  | "action_feedback"
  | "message"
  | "battle_end";

interface BattleSceneData {
  encounterId?: string;
  returnFieldId?: FieldId;
  returnPanelId?: string;
}

interface BattleResultPayload {
  battleResult: "victory" | "defeat";
  encounterId: string;
  returnFieldId?: FieldId;
  returnPanelId?: string;
}

interface MenuPanelBounds {
  x: number;
  y: number;
  width: number;
  height: number;
}

type BattleActorBody =
  | Phaser.GameObjects.Rectangle
  | Phaser.GameObjects.Image;

type BattleTargetCursor =
  | Phaser.GameObjects.Image
  | Phaser.GameObjects.Triangle;

type BattleMenuPanelBackground =
  | Phaser.GameObjects.Image
  | Phaser.GameObjects.Rectangle;

const DEFAULT_ENCOUNTER_ID = "ENC_001";
const MENU_PANEL_PADDING = 6;
const ENEMY_ACTION_DELAY_MS = 300;

export class BattleScene extends Phaser.Scene {
  private battleState?: BattleState;
  private worldLayer?: Phaser.GameObjects.Layer;
  private uiLayer?: Phaser.GameObjects.Layer;
  private worldCamera?: Phaser.Cameras.Scene2D.Camera;
  private uiCamera?: Phaser.Cameras.Scene2D.Camera;
  private actorContainersById = new Map<string, Phaser.GameObjects.Container>();
  private actorSlotById = new Map<string, BattleSlotLayout>();
  private actorBodyById = new Map<string, BattleActorBody>();
  private actorHpTextById = new Map<string, BattlePixelText>();
  private actorHpBarBackgroundById = new Map<
    string,
    Phaser.GameObjects.Rectangle
  >();
  private actorHpBarFillById = new Map<string, Phaser.GameObjects.Rectangle>();
  private actorHpBarBorderById = new Map<
    string,
    Phaser.GameObjects.Rectangle
  >();
  private actorEffectIconContainersById = new Map<
    string,
    Phaser.GameObjects.Container
  >();
  private targetCursors: BattleTargetCursor[] = [];
  private turnLabelPlate?: Phaser.GameObjects.Image;
  private turnLabelText?: BattlePixelText;
  private battleResultOverlay?: Phaser.GameObjects.Container;
  private battleResultTitleText?: BattlePixelText;
  private battleResultPromptText?: Phaser.GameObjects.Text;
  private debugMessageText?: Phaser.GameObjects.Text;
  private commandPanelBackground?: BattleMenuPanelBackground;
  private menuRows: BattlePixelText[] = [];
  private skillPanelBackground?: BattleMenuPanelBackground;
  private skillMenuRows: BattlePixelText[] = [];
  private hintText?: Phaser.GameObjects.Text;
  private validationText?: Phaser.GameObjects.Text;
  private attackSkill?: SkillData;
  private uiPhase: BattleUiPhase = "command";
  private selectedCommandIndex = 0;
  private selectedSkillIndex = 0;
  private selectedTargetIndex = 0;
  private pendingSkill?: SkillData;
  private pendingSkillSource?: PendingSkillSource;
  private actionFeedbackCursorTargetIds: string[] = [];
  private missingBattleTextureWarnings = new Set<string>();
  private debugMessagesVisible = false;
  private actionFeedbackTimer?: Phaser.Time.TimerEvent;
  private enemyActionTimer?: Phaser.Time.TimerEvent;
  private battleTurnNumber = 1;
  private encounterId = DEFAULT_ENCOUNTER_ID;
  private returnFieldId?: FieldId;
  private returnPanelId?: string;
  private battleResultPayload?: BattleResultPayload;

  constructor() {
    super(SceneKeys.Battle);
  }

  create(data: BattleSceneData = {}): void {
    this.clearCurrentBattleEffects();
    this.battleState = undefined;
    this.clearBattleInputHandlers();
    this.events.once(
      Phaser.Scenes.Events.SHUTDOWN,
      this.handleBattleSceneShutdown,
      this,
    );
    this.setupBattleCameraLayers();
    this.bindBattleInputHandlers();
    this.uiPhase = "command";
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.actionFeedbackCursorTargetIds = [];
    this.debugMessagesVisible = false;
    this.actionFeedbackTimer?.remove(false);
    this.actionFeedbackTimer = undefined;
    this.cancelEnemyActionTimer();
    this.battleTurnNumber = 1;
    this.encounterId = data.encounterId ?? DEFAULT_ENCOUNTER_ID;
    this.returnFieldId = data.returnFieldId;
    this.returnPanelId = data.returnPanelId;
    this.battleResultPayload = undefined;
    const validationErrors = validateChapter1Data();

    if (validationErrors.length > 0) {
      this.addValidationText([
        "Battle Test",
        "Data validation errors:",
        ...validationErrors,
        "",
        "Press ESC to return field",
      ]);
      return;
    }

    const partyActors = this.createPlayerPartyActors();
    const encounter = requireEncounterData(this.encounterId);
    const enemies = this.createEnemiesFromEncounter(encounter);
    this.attackSkill = requireSkillData("S_00");
    this.battleState = createBattleState([...partyActors, ...enemies]);
    this.createBattleWorldObjects();
    this.createBattleTextObjects();
    this.syncUiPhaseWithState();

    this.redrawBattleText();
  }

  private createPlayerPartyActors(): BattleActor[] {
    return chapter1PartyPlayerIds.map((playerId) => {
      const playerData = requirePlayerData(playerId);
      const playerRuntimeState = getOrCreatePlayerRuntimeState(playerData);

      return createPlayerBattleActor({
        id: playerData.id,
        name: playerData.name,
        level: playerData.level,
        stats: playerData.stats,
        skillIds: playerData.skillIds,
        currentHp: playerRuntimeState.currentHp,
        currentSp: playerRuntimeState.currentSp,
        battleSpriteKey: playerData.battleSpriteKey,
      });
    });
  }

  private createEnemiesFromEncounter(encounter: EncounterData): BattleActor[] {
    const entries = encounter.enemies.flatMap((entry) =>
      Array.from({ length: entry.count ?? 1 }, () => entry.monsterId),
    );
    const monsterTotals = entries.reduce<Map<string, number>>((totals, id) => {
      totals.set(id, (totals.get(id) ?? 0) + 1);
      return totals;
    }, new Map<string, number>());
    const monsterIndexes = new Map<string, number>();

    return entries.map((monsterId) => {
      const monsterData = requireMonsterData(monsterId);
      const nextIndex = (monsterIndexes.get(monsterId) ?? 0) + 1;
      monsterIndexes.set(monsterId, nextIndex);

      const needsSuffix = (monsterTotals.get(monsterId) ?? 0) > 1;
      const suffix = this.getEnemyNameSuffix(nextIndex);

      return createMonsterBattleActor(monsterData, {
        id: `${monsterId}_${nextIndex}`,
        name: needsSuffix ? `${monsterData.name} ${suffix}` : monsterData.name,
      });
    });
  }

  private getEnemyNameSuffix(index: number): string {
    if (index >= 1 && index <= 26) {
      return String.fromCharCode(64 + index);
    }

    return index.toString();
  }

  private setupBattleCameraLayers(): void {
    this.cameras.cameras
      .filter((camera) => camera !== this.cameras.main)
      .forEach((camera) => this.cameras.remove(camera));

    this.worldLayer = this.add.layer();
    this.uiLayer = this.add.layer();

    this.worldCamera = this.cameras.main;
    this.worldCamera.setScroll(0, 0);
    this.worldCamera.setZoom(1);
    this.worldCamera.setRotation(0);

    this.uiCamera = this.cameras.add(0, 0, this.scale.width, this.scale.height);
    this.uiCamera.setScroll(0, 0);
    this.uiCamera.setZoom(1);
    this.uiCamera.setRotation(0);

    this.worldCamera.ignore(this.uiLayer);
    this.uiCamera.ignore(this.worldLayer);
  }

  private createBattleWorldObjects(): void {
    this.worldLayer?.removeAll(true);
    this.actorContainersById.clear();
    this.actorSlotById.clear();
    this.actorBodyById.clear();
    this.actorHpTextById.clear();
    this.actorHpBarBackgroundById.clear();
    this.actorHpBarFillById.clear();
    this.actorHpBarBorderById.clear();
    this.actorEffectIconContainersById.clear();
    this.targetCursors = [];
    this.actionFeedbackCursorTargetIds = [];

    this.addBattleBackground();
    this.createBattleActorPlaceholders();
    this.refreshBattleActorVisuals();
  }

  private addBattleBackground(): void {
    if (this.hasBattleTexture("battle_bg_forest_01")) {
      const background = this.add.image(0, 0, "battle_bg_forest_01");
      background.setOrigin(0, 0);
      this.worldLayer?.add(background);
      return;
    }

    const background = this.add.rectangle(
      0,
      0,
      this.scale.width,
      this.scale.height,
      0x101018,
    );
    background.setOrigin(0, 0);
    this.worldLayer?.add(background);
  }

  private hasBattleTexture(textureKey: string): boolean {
    if (this.textures.exists(textureKey)) {
      return true;
    }

    if (
      import.meta.env.DEV &&
      !this.missingBattleTextureWarnings.has(textureKey)
    ) {
      console.warn(`Missing battle texture: ${textureKey}`);
      this.missingBattleTextureWarnings.add(textureKey);
    }

    return false;
  }

  private createBattleActorPlaceholders(): void {
    if (!this.battleState) {
      return;
    }

    let allyIndex = 0;
    let enemyIndex = 0;

    this.battleState.actors.forEach((actor) => {
      const actorAllyIndex = this.isAllyActor(actor) ? allyIndex++ : 0;
      const actorEnemyIndex =
        actor.kind === "monster" || actor.kind === "boss" ? enemyIndex++ : 0;
      const slot = getBattleActorSlot(actor, actorAllyIndex, actorEnemyIndex);
      const position = getBattleActorPosition(
        actor,
        actorAllyIndex,
        actorEnemyIndex,
      );
      const hpBarPosition = getBattleHpBarPosition(slot);
      const hpBarLocalX = Math.round(hpBarPosition.x - position.x);
      const hpBarLocalY = Math.round(hpBarPosition.y - position.y);
      const container = this.add.container(position.x, position.y);
      container.setDepth(100 + slot.y);
      const body = this.createBattleActorBody(actor);
      const hpBarBackground = this.add.rectangle(
        hpBarLocalX,
        hpBarLocalY,
        HP_BAR_WIDTH,
        HP_BAR_HEIGHT,
        HP_EMPTY_COLOR,
      );
      const hpBarFill = this.add.rectangle(
        hpBarLocalX - HP_BAR_WIDTH / 2,
        hpBarLocalY,
        HP_BAR_WIDTH,
        HP_BAR_HEIGHT,
        HP_FILL_COLOR,
      );
      const hpBarBorder = this.add.rectangle(
        hpBarLocalX,
        hpBarLocalY,
        HP_BAR_WIDTH,
        HP_BAR_HEIGHT,
      );
      const hpText = new BattlePixelText(
        this,
        hpBarLocalX,
        hpBarLocalY + HP_TEXT_OFFSET_Y_FROM_BAR,
      )
        .setAlign("center")
        .setTint(0xffffff);
      const effectIconContainer = this.add.container(
        hpBarLocalX,
        hpBarLocalY + EFFECT_ICON_OFFSET_Y_FROM_HP_BAR,
      );

      hpBarFill.setOrigin(0, 0.5);
      if (this.isActorPlaceholderBody(body)) {
        body.setStrokeStyle(2, 0xffffff, 0.45);
      }
      hpBarBorder.setStrokeStyle(1, NORMAL_HP_BORDER_COLOR, 1);
      container.add([
        body,
        hpBarBackground,
        hpBarFill,
        hpBarBorder,
        hpText,
        effectIconContainer,
      ]);
      this.worldLayer?.add(container);

      this.actorContainersById.set(actor.id, container);
      this.actorSlotById.set(actor.id, slot);
      this.actorBodyById.set(actor.id, body);
      this.actorHpTextById.set(actor.id, hpText);
      this.actorHpBarBackgroundById.set(actor.id, hpBarBackground);
      this.actorHpBarFillById.set(actor.id, hpBarFill);
      this.actorHpBarBorderById.set(actor.id, hpBarBorder);
      this.actorEffectIconContainersById.set(actor.id, effectIconContainer);
    });
  }

  private refreshBattleActorVisuals(): void {
    if (!this.battleState) {
      return;
    }

    this.battleState.actors.forEach((actor) => {
      const container = this.actorContainersById.get(actor.id);
      const body = this.actorBodyById.get(actor.id);
      const hpText = this.actorHpTextById.get(actor.id);
      const hpBarFill = this.actorHpBarFillById.get(actor.id);

      if (!container || !body || !hpText || !hpBarFill) {
        return;
      }

      const defeated = isActorDefeated(actor);
      const currentHp = Math.max(0, actor.currentHp);
      const hpRatio = Phaser.Math.Clamp(currentHp / actor.stats.maxHp, 0, 1);

      container.setAlpha(defeated ? 0.45 : 1);
      if (this.isActorPlaceholderBody(body)) {
        body.setFillStyle(this.getActorBodyColor(actor), defeated ? 0.45 : 1);
      }
      hpText.setText(`${currentHp}/${actor.stats.maxHp}`);
      hpBarFill.width = HP_BAR_WIDTH * hpRatio;
      this.syncActorEffectIcons(actor);
    });

    this.updateActorVisualStates();
  }

  private syncActorEffectIcons(actor: BattleActor): void {
    const iconContainer = this.actorEffectIconContainersById.get(actor.id);

    if (!iconContainer) {
      return;
    }

    iconContainer.removeAll(true);
    const categoryOrder = { buff: 0, debuff: 1, status: 2 } as const;
    const definitions = actor.activeEffects
      .map((effect) => requireBattleEffectData(effect.effectId))
      .sort(
        (a, b) =>
          categoryOrder[a.category] - categoryOrder[b.category] ||
          a.id.localeCompare(b.id),
      );
    const maximumSlots = Math.max(
      1,
      Math.floor(
        (HP_BAR_WIDTH + EFFECT_ICON_GAP) /
          (EFFECT_ICON_SIZE + EFFECT_ICON_GAP),
      ),
    );
    const visibleDefinitions =
      definitions.length > maximumSlots
        ? definitions.slice(0, maximumSlots - 1)
        : definitions;
    const hasOverflow = definitions.length > maximumSlots;
    const iconCount = visibleDefinitions.length + (hasOverflow ? 1 : 0);
    const rowWidth =
      iconCount * EFFECT_ICON_SIZE + Math.max(0, iconCount - 1) * EFFECT_ICON_GAP;
    const startX = Math.round(-rowWidth / 2 + EFFECT_ICON_SIZE / 2);

    visibleDefinitions.forEach((definition, index) => {
      const icon = this.createEffectIcon(definition);
      icon.setPosition(
        startX + index * (EFFECT_ICON_SIZE + EFFECT_ICON_GAP),
        0,
      );
      iconContainer.add(icon);
    });

    if (hasOverflow) {
      const overflowIcon = this.createEffectOverflowIcon();
      overflowIcon.setPosition(
        startX + visibleDefinitions.length * (EFFECT_ICON_SIZE + EFFECT_ICON_GAP),
        0,
      );
      iconContainer.add(overflowIcon);
    }
  }

  private createEffectIcon(
    definition: BattleEffectData,
  ): Phaser.GameObjects.Container | Phaser.GameObjects.Image {
    if (
      definition.iconTextureKey &&
      this.textures.exists(definition.iconTextureKey)
    ) {
      return this.add
        .image(0, 0, definition.iconTextureKey)
        .setDisplaySize(EFFECT_ICON_SIZE, EFFECT_ICON_SIZE)
        .setOrigin(0.5);
    }

    const color = this.getEffectCategoryColor(definition);
    const icon = this.add.container(0, 0);
    const background = this.add.rectangle(
      0,
      0,
      EFFECT_ICON_SIZE,
      EFFECT_ICON_SIZE,
      color,
    );
    background.setStrokeStyle(1, 0xffffff, 0.8);
    icon.add(background);

    if (definition.id === "attack_up") {
      icon.add([
        this.add.rectangle(0, 1, 2, 4, 0xffffff),
        this.add.rectangle(-2, -1, 2, 2, 0xffffff),
        this.add.rectangle(2, -1, 2, 2, 0xffffff),
      ]);
    } else if (definition.id === "defense_down") {
      icon.add(this.add.rectangle(0, 0, 6, 2, 0xffffff).setAngle(-45));
    } else {
      icon.add([
        this.add.rectangle(-2, -1, 2, 2, 0xffffff),
        this.add.rectangle(1, 1, 2, 2, 0xffffff),
      ]);
    }

    return icon;
  }

  private createEffectOverflowIcon(): Phaser.GameObjects.Container {
    const icon = this.add.container(0, 0);
    const background = this.add.rectangle(
      0,
      0,
      EFFECT_ICON_SIZE,
      EFFECT_ICON_SIZE,
      EFFECT_ICON_OVERFLOW_COLOR,
    );
    background.setStrokeStyle(1, 0xffffff, 0.8);
    icon.add(background);
    icon.add([
      this.add.rectangle(-2, 0, 1, 1, 0xffffff),
      this.add.rectangle(0, 0, 1, 1, 0xffffff),
      this.add.rectangle(2, 0, 1, 1, 0xffffff),
    ]);

    return icon;
  }

  private getEffectCategoryColor(definition: BattleEffectData): number {
    if (definition.category === "buff") {
      return EFFECT_ICON_BUFF_COLOR;
    }

    if (definition.category === "debuff") {
      return EFFECT_ICON_DEBUFF_COLOR;
    }

    return EFFECT_ICON_STATUS_COLOR;
  }

  private updateActorVisualStates(): void {
    if (!this.battleState) {
      return;
    }

    const activeActor = getActiveActor(this.battleState);
    const selectedTarget = this.getSelectedTargetActor();

    this.battleState.actors.forEach((actor) => {
      const body = this.actorBodyById.get(actor.id);
      const hpBarBorder = this.actorHpBarBorderById.get(actor.id);

      if (!body || !hpBarBorder) {
        return;
      }

      const defeated = isActorDefeated(actor);
      const active = activeActor?.id === actor.id;
      const selected = selectedTarget?.id === actor.id;

      if (defeated) {
        if (this.isActorPlaceholderBody(body)) {
          body.setStrokeStyle(2, 0xffffff, 0.35);
        }
        hpBarBorder.setStrokeStyle(1, NORMAL_HP_BORDER_COLOR, 0.65);
        return;
      }

      hpBarBorder.setStrokeStyle(
        active ? 2 : 1,
        active ? ACTIVE_HP_BORDER_COLOR : NORMAL_HP_BORDER_COLOR,
        1,
      );

      if (selected) {
        if (this.isActorPlaceholderBody(body)) {
          body.setStrokeStyle(4, 0x66e6ff, 1);
        }
        return;
      }

      if (this.isActorPlaceholderBody(body)) {
        body.setStrokeStyle(2, 0xffffff, 0.45);
      }
    });
  }

  private getSelectedTargetActor(): BattleActor | undefined {
    if (this.uiPhase !== "target_select" || !this.pendingSkill) {
      return undefined;
    }

    return this.getSelectableTargets(this.pendingSkill)[this.selectedTargetIndex];
  }

  private getActorBodyColor(actor: BattleActor): number {
    if (this.isAllyActor(actor)) {
      return 0x2450a4;
    }

    return actor.kind === "boss" ? 0x7a2f7a : 0x8a3f2b;
  }

  private createBattleActorBody(actor: BattleActor): BattleActorBody {
    if (actor.battleSpriteKey && this.hasBattleTexture(actor.battleSpriteKey)) {
      const sprite = this.add.image(0, 0, actor.battleSpriteKey);
      sprite.setOrigin(0.5, 1);
      sprite.setFlipX(this.shouldFlipActorSprite(actor));

      return sprite;
    }

    return this.add
      .rectangle(
      0,
      0,
      BATTLE_ACTOR_PLACEHOLDER_WIDTH,
      BATTLE_ACTOR_PLACEHOLDER_HEIGHT,
      this.getActorBodyColor(actor),
      )
      .setOrigin(0.5, 1);
  }

  private isActorPlaceholderBody(
    body: BattleActorBody,
  ): body is Phaser.GameObjects.Rectangle {
    return body instanceof Phaser.GameObjects.Rectangle;
  }

  private isAllyActor(actor: BattleActor): boolean {
    return actor.kind === "player" || actor.kind === "summon";
  }

  private shouldFlipActorSprite(actor: BattleActor): boolean {
    return this.isAllyActor(actor);
  }

  private createTargetCursor(): BattleTargetCursor {
    if (this.hasBattleTexture("battle_cursor_target")) {
      const cursor = this.add.image(0, 0, "battle_cursor_target");
      cursor.setOrigin(0.5);
      cursor.setVisible(false);
      cursor.setDepth(1000);
      this.worldLayer?.add(cursor);
      this.targetCursors.push(cursor);

      return cursor;
    }

    const cursor = this.add.triangle(
      0,
      0,
      0,
      0,
      TARGET_CURSOR_WIDTH,
      0,
      TARGET_CURSOR_WIDTH / 2,
      TARGET_CURSOR_HEIGHT,
      0xffcc66,
    );
    cursor.setOrigin(0.5);
    cursor.setVisible(false);
    cursor.setDepth(1000);
    this.worldLayer?.add(cursor);
    this.targetCursors.push(cursor);

    return cursor;
  }

  private showTargetCursorsForActors(targets: BattleActor[]): void {
    let visibleCursorCount = 0;

    targets.forEach((target) => {
      const slot = this.actorSlotById.get(target.id);

      if (!slot) {
        return;
      }

      const cursor =
        this.targetCursors[visibleCursorCount] ?? this.createTargetCursor();
      const position = getBattleTargetCursorPosition(slot);

      cursor.setPosition(position.x, position.y);
      cursor.setVisible(true);
      visibleCursorCount += 1;
    });

    this.targetCursors.forEach((cursor, index) => {
      if (index >= visibleCursorCount) {
        cursor.setVisible(false);
      }
    });
  }

  private updateTargetCursors(): void {
    if (!this.battleState || this.uiPhase === "battle_end") {
      this.hideTargetCursors();
      return;
    }

    if (this.uiPhase === "action_feedback") {
      const targets = this.battleState.actors.filter((actor) =>
        this.actionFeedbackCursorTargetIds.includes(actor.id),
      );

      this.showTargetCursorsForActors(targets);
      return;
    }

    if (this.uiPhase === "target_select" && this.pendingSkill) {
      const targets = this.getSelectableTargets(this.pendingSkill);
      const target = targets[this.selectedTargetIndex];

      if (target) {
        this.showTargetCursorsForActors([target]);
      } else {
        this.hideTargetCursors();
      }

      return;
    }

    if (this.uiPhase === "skill_select") {
      const selectedSkill = this.getActiveActorSkills()[this.selectedSkillIndex];

      if (selectedSkill && this.isMultiTargetSkill(selectedSkill)) {
        this.showTargetCursorsForActors(this.getSelectableTargets(selectedSkill));
      } else {
        this.hideTargetCursors();
      }

      return;
    }

    this.hideTargetCursors();
  }

  private hideTargetCursors(): void {
    this.targetCursors.forEach((cursor) => {
      cursor.setVisible(false);
    });
  }

  private resetBattleCamera(duration = 120): void {
    if (!this.worldCamera) {
      return;
    }

    this.tweens.killTweensOf(this.worldCamera);
    this.tweens.add({
      targets: this.worldCamera,
      scrollX: 0,
      scrollY: 0,
      zoom: 1,
      duration,
      ease: "Sine.easeOut",
    });
  }

  private playBattleImpactCameraEffect(): void {
    if (!this.worldCamera) {
      return;
    }

    this.tweens.killTweensOf(this.worldCamera);
    this.worldCamera.shake(100, 0.006);
    this.focusBattleCameraOn(
      this.scale.width / 2,
      this.scale.height / 2,
      1.25,
      80,
    );
    this.time.delayedCall(90, () => {
      this.resetBattleCamera(120);
    });
  }

  private focusBattleCameraOn(
    x: number,
    y: number,
    zoom = 1.15,
    duration = 160,
  ): void {
    if (!this.worldCamera) {
      return;
    }

    this.tweens.killTweensOf(this.worldCamera);
    this.worldCamera.pan(x, y, duration, "Sine.easeOut", true);
    this.worldCamera.zoomTo(zoom, duration, "Sine.easeOut", true);
  }

  private addValidationText(lines: string[]): void {
    this.clearBattleTextObjects();
    this.validationText?.destroy();
    this.validationText = this.add.text(16, 16, lines.join("\n"), {
      fontFamily: SILVER_FONT_KEY,
      fontSize: "10px",
      color: "#ffffff",
      lineSpacing: 4,
      wordWrap: { width: 288 },
    });
    this.uiLayer?.add(this.validationText);
  }

  private createBattleTextObjects(): void {
    this.validationText?.destroy();
    this.clearBattleTextObjects();

    if (this.hasBattleTexture("battle_turn_plate")) {
      this.turnLabelPlate = this.add
        .image(this.scale.width / 2, TURN_LABEL_Y, "battle_turn_plate")
        .setOrigin(0.5);
      this.uiLayer?.add(this.turnLabelPlate);
    }

    this.turnLabelText = new BattlePixelText(
      this,
      this.scale.width / 2,
      TURN_LABEL_Y - Math.floor(BATTLE_PIXEL_FONT_FRAME_HEIGHT / 2),
    )
      .setAlign("center")
      .setTint(0xffffff);
    this.uiLayer?.add(this.turnLabelText);
    this.commandPanelBackground = this.createMenuPanelBackground(
      "battle_command_panel",
      COMMAND_PANEL_WIDTH,
      COMMAND_PANEL_ROW_HEIGHT * PLAYER_BATTLE_COMMANDS.length +
        MENU_PANEL_PADDING * 2,
    );
    this.skillPanelBackground = this.createMenuPanelBackground(
      "battle_skill_panel",
      SKILL_PANEL_WIDTH,
      SKILL_PANEL_ROW_HEIGHT * 2 + MENU_PANEL_PADDING * 2,
    );
    this.hintText = this.createBattleText(16, 328, 600, "9px", 0);
    this.debugMessageText = this.add.text(16, 180, "", {
      fontFamily: SILVER_FONT_KEY,
      fontSize: "8px",
      color: "#c9f7ff",
      lineSpacing: 2,
      backgroundColor: "#101820",
      wordWrap: { width: 420 },
    });
    this.debugMessageText.setPadding(6, 4, 6, 4);
    this.debugMessageText.setVisible(false);
    this.uiLayer?.add(this.debugMessageText);
    this.createBattleResultOverlay();
  }

  private createMenuPanelBackground(
    textureKey: string,
    width: number,
    height: number,
  ): BattleMenuPanelBackground {
    const background = this.hasBattleTexture(textureKey)
      ? this.add.image(0, 0, textureKey)
      : this.add.rectangle(
          0,
          0,
          width,
          height,
          COMMAND_PANEL_BACKGROUND_COLOR,
          0.88,
        );

    background.setOrigin(0, 0);

    if (background instanceof Phaser.GameObjects.Rectangle) {
      background.setStrokeStyle(1, 0xffffff, 0.45);
    }

    this.setMenuPanelBackgroundSize(background, width, height);
    background.setVisible(false);
    this.uiLayer?.add(background);

    return background;
  }

  private setMenuPanelBackgroundBounds(
    background: BattleMenuPanelBackground,
    bounds: MenuPanelBounds,
  ): void {
    background.setPosition(bounds.x, bounds.y);
    this.setMenuPanelBackgroundSize(background, bounds.width, bounds.height);
  }

  private setMenuPanelBackgroundSize(
    background: BattleMenuPanelBackground,
    width: number,
    height: number,
  ): void {
    if (background instanceof Phaser.GameObjects.Image) {
      background.setDisplaySize(width, height);
      return;
    }

    background.width = width;
    background.height = height;
  }

  private createBattleText(
    x: number,
    y: number,
    wordWrapWidth: number,
    fontSize = "9px",
    lineSpacing = 1,
  ): Phaser.GameObjects.Text {
    const text = this.add.text(x, y, "", {
      fontFamily: SILVER_FONT_KEY,
      fontSize,
      color: "#ffffff",
      lineSpacing,
      wordWrap: { width: wordWrapWidth },
    });
    this.uiLayer?.add(text);
    return text;
  }

  private renderPixelTextRows(
    rows: BattlePixelText[],
    lines: string[],
    x: number,
    y: number,
    rowHeight: number,
  ): void {
    const rowY =
      Math.round(y) +
      Math.floor((rowHeight - BATTLE_PIXEL_FONT_FRAME_HEIGHT) / 2);

    lines.forEach((line, index) => {
      const row = rows[index] ?? this.createPixelTextRow(rows);
      row
        .setText(line)
        .setPosition(Math.round(x), rowY + index * rowHeight)
        .setVisible(true);
    });

    for (let index = lines.length; index < rows.length; index += 1) {
      rows[index].setVisible(false);
    }
  }

  private createPixelTextRow(rows: BattlePixelText[]): BattlePixelText {
    const row = new BattlePixelText(this, 0, 0).setTint(0xffffff);
    row.setVisible(false);
    this.uiLayer?.add(row);
    rows.push(row);

    return row;
  }

  private setPixelTextRowsVisible(
    rows: BattlePixelText[],
    visible: boolean,
  ): void {
    rows.forEach((row) => row.setVisible(visible));
  }

  private destroyPixelTextRows(rows: BattlePixelText[]): void {
    rows.forEach((row) => row.destroy());
  }

  private clearBattleTextObjects(): void {
    this.turnLabelPlate?.destroy();
    this.turnLabelText?.destroy();
    this.battleResultOverlay?.destroy(true);
    this.debugMessageText?.destroy();
    this.commandPanelBackground?.destroy();
    this.destroyPixelTextRows(this.menuRows);
    this.skillPanelBackground?.destroy();
    this.destroyPixelTextRows(this.skillMenuRows);
    this.hintText?.destroy();
    this.turnLabelPlate = undefined;
    this.turnLabelText = undefined;
    this.battleResultOverlay = undefined;
    this.battleResultTitleText = undefined;
    this.battleResultPromptText = undefined;
    this.debugMessageText = undefined;
    this.commandPanelBackground = undefined;
    this.menuRows = [];
    this.skillPanelBackground = undefined;
    this.skillMenuRows = [];
    this.hintText = undefined;
  }

  private handleMoveSelection(direction: number): void {
    if (this.uiPhase === "command") {
      this.moveCommandSelection(direction);
      return;
    }

    if (this.uiPhase === "skill_select") {
      this.moveSkillSelection(direction);
      return;
    }

    if (this.uiPhase === "target_select") {
      this.moveTargetSelection(direction);
    }
  }

  private handleConfirm(): void {
    if (this.uiPhase === "battle_end") {
      this.confirmBattleEnd();
      return;
    }

    if (this.uiPhase === "message") {
      return;
    }

    if (this.uiPhase === "command") {
      this.confirmCommand();
      return;
    }

    if (this.uiPhase === "skill_select") {
      this.confirmSkillSelection();
      return;
    }

    if (this.uiPhase === "target_select") {
      this.confirmTargetSelection();
    }
  }

  private handleBack(): void {
    if (this.uiPhase === "target_select") {
      this.cancelTargetSelection();
    }
  }

  private createBattleResultOverlay(): void {
    const overlay = this.add.container(
      this.scale.width / 2,
      this.scale.height / 2,
    );
    const background = this.hasBattleTexture("battle_result_panel")
      ? this.add.image(0, 0, "battle_result_panel")
      : this.add.rectangle(0, 0, 220, 92, 0x000000, 0.72);
    const titleText = new BattlePixelText(this, 0, -21)
      .setAlign("center")
      .setScale(2)
      .setTint(0xffffff);
    const promptText = this.add
      .text(0, 24, "Press Enter", {
        fontFamily: SILVER_FONT_KEY,
        fontSize: "10px",
        color: "#ffffff",
      })
      .setOrigin(0.5);

    if (background instanceof Phaser.GameObjects.Rectangle) {
      background.setStrokeStyle(1, 0xffffff, 0.6);
    }
    overlay.add([background, titleText, promptText]);
    overlay.setVisible(false);
    this.uiLayer?.add(overlay);

    this.battleResultOverlay = overlay;
    this.battleResultTitleText = titleText;
    this.battleResultPromptText = promptText;
  }

  private handleCancel(): void {
    if (this.uiPhase === "battle_end" || this.uiPhase === "action_feedback") {
      return;
    }

    if (this.uiPhase === "skill_select") {
      this.uiPhase = "command";
      this.pendingSkill = undefined;
      this.pendingSkillSource = undefined;
      this.selectedSkillIndex = 0;
      this.redrawBattleText();
      return;
    }

    if (this.uiPhase === "target_select") {
      this.cancelTargetSelection();
      return;
    }

    this.cancelEnemyActionTimer();
    this.clearCurrentBattleEffects();
    this.scene.start(SceneKeys.Field);
  }

  private moveCommandSelection(direction: number): void {
    if (!this.isCommandMenuActive()) {
      return;
    }

    this.selectedCommandIndex =
      (this.selectedCommandIndex + direction + PLAYER_BATTLE_COMMANDS.length) %
      PLAYER_BATTLE_COMMANDS.length;
    this.redrawBattleText();
  }

  private moveSkillSelection(direction: number): void {
    if (!this.canAcceptPlayerInput() || this.uiPhase !== "skill_select") {
      return;
    }

    const optionCount = this.getActiveActorSkills().length + 1;

    this.selectedSkillIndex =
      (this.selectedSkillIndex + direction + optionCount) % optionCount;
    this.redrawBattleText();
  }

  private moveTargetSelection(direction: number): void {
    if (!this.canAcceptPlayerInput() || this.uiPhase !== "target_select") {
      return;
    }

    const targets = this.pendingSkill
      ? this.getSelectableTargets(this.pendingSkill)
      : [];
    const targetCount = targets.length;

    if (targetCount === 0) {
      this.cancelTargetSelection();
      return;
    }

    this.selectedTargetIndex =
      (this.selectedTargetIndex + direction + targetCount) % targetCount;
    this.updateTargetCursors();
    this.updateActorVisualStates();
    this.redrawBattleText();
  }

  private confirmCommand(): void {
    if (!this.isCommandMenuActive()) {
      return;
    }

    const command = PLAYER_BATTLE_COMMANDS[this.selectedCommandIndex];

    if (command.id === "escape") {
      this.cancelEnemyActionTimer();
      this.clearCurrentBattleEffects();
      this.scene.start(SceneKeys.Field);
      return;
    }

    if (command.id === "skill") {
      this.uiPhase = "skill_select";
      this.selectedSkillIndex = 0;
      this.pendingSkill = undefined;
      this.pendingSkillSource = undefined;
      this.redrawBattleText();
      return;
    }

    if (command.id === "guard") {
      this.resolvePlayerGuard();
      return;
    }

    if (!this.attackSkill) {
      return;
    }

    this.beginTargetSelection(this.attackSkill, "command");
  }

  private confirmSkillSelection(): void {
    if (!this.canAcceptPlayerInput()) {
      return;
    }

    const skills = this.getActiveActorSkills();

    if (this.selectedSkillIndex === skills.length) {
      this.uiPhase = "command";
      this.pendingSkill = undefined;
      this.pendingSkillSource = undefined;
      this.selectedSkillIndex = 0;
      this.redrawBattleText();
      return;
    }

    const selectedSkill = skills[this.selectedSkillIndex];

    if (!selectedSkill || !this.canActiveActorUseSkill(selectedSkill)) {
      this.redrawBattleText();
      return;
    }

    this.pendingSkill = selectedSkill;

    if (this.isMultiTargetSkill(selectedSkill)) {
      this.resolvePlayerMultiTargetSkill(selectedSkill);
      return;
    }

    this.beginTargetSelection(this.pendingSkill, "skill");
  }

  private confirmTargetSelection(): void {
    if (!this.battleState) {
      return;
    }

    if (!this.pendingSkill) {
      this.cancelTargetSelection();
      return;
    }

    const targets = this.getSelectableTargets(this.pendingSkill);

    if (targets.length === 0) {
      this.cancelTargetSelection();
      return;
    }

    const defender = targets[this.selectedTargetIndex];

    if (!defender) {
      this.cancelTargetSelection();
      return;
    }

    this.hideTargetCursors();
    this.resolvePlayerSkill(this.pendingSkill, defender);
  }

  private cancelTargetSelection(): void {
    this.uiPhase = this.pendingSkillSource === "skill" ? "skill_select" : "command";
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.selectedTargetIndex = 0;
    this.hideTargetCursors();
    this.redrawBattleText();
  }

  private beginTargetSelection(
    skill: SkillData,
    source: PendingSkillSource,
  ): void {
    const targets = this.getSelectableTargets(skill);

    if (this.isMultiTargetSkill(skill)) {
      this.resolvePlayerMultiTargetSkill(skill);
      return;
    }

    if (skill.target === "self") {
      const activeActor = this.battleState
        ? getActiveActor(this.battleState)
        : undefined;

      if (activeActor) {
        this.pendingSkill = skill;
        this.pendingSkillSource = source;
        this.resolvePlayerSkill(skill, activeActor);
      }

      return;
    }

    if (targets.length === 0) {
      return;
    }

    this.pendingSkill = skill;
    this.pendingSkillSource = source;
    this.selectedTargetIndex = 0;
    this.uiPhase = "target_select";
    this.updateTargetCursors();
    this.updateActorVisualStates();
    this.redrawBattleText();
  }

  private resolvePlayerSkill(skill: SkillData, defender: BattleActor): void {
    if (!this.battleState) {
      return;
    }

    const activeActor = getActiveActor(this.battleState);

    if (!activeActor) {
      return;
    }

    const previousTurnIndex = this.battleState.turnIndex;
    const result = executeBattleSkillAction({
      state: this.battleState,
      defender,
      skill,
    });

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.applyBattleStateAfterTurnAdvance(result.state, previousTurnIndex);
    this.refreshBattleActorVisuals();
    this.actionFeedbackCursorTargetIds = [];
    this.showBattleFeedbacks(result.feedbacks ?? []);
    if (skill.effectKind === "damage" || skill.effectKind === "special") {
      this.playBattleImpactCameraEffect();
    }
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.enterActionFeedbackPhase();
  }

  private resolvePlayerMultiTargetSkill(skill: SkillData): void {
    if (!this.battleState) {
      return;
    }

    const defenders = this.getSelectableTargets(skill);

    if (defenders.length === 0) {
      this.redrawBattleText();
      return;
    }

    const previousTurnIndex = this.battleState.turnIndex;
    const result = executeBattleMultiTargetSkillAction({
      state: this.battleState,
      defenders,
      skill,
    });

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.applyBattleStateAfterTurnAdvance(result.state, previousTurnIndex);
    this.refreshBattleActorVisuals();
    this.actionFeedbackCursorTargetIds = defenders.map((defender) => defender.id);
    this.showBattleFeedbacks(result.feedbacks ?? []);
    if (skill.effectKind === "damage" || skill.effectKind === "special") {
      this.playBattleImpactCameraEffect();
    }
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.enterActionFeedbackPhase();
  }

  private resolvePlayerGuard(): void {
    if (!this.battleState) {
      return;
    }

    const previousTurnIndex = this.battleState.turnIndex;
    const result = executeBattleGuardAction(this.battleState);

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.applyBattleStateAfterTurnAdvance(result.state, previousTurnIndex);
    this.refreshBattleActorVisuals();
    this.showBattleFeedbacks(result.feedbacks ?? []);
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.enterActionFeedbackPhase();
  }

  private resolveEnemyTurn(): void {
    this.cancelEnemyActionTimer();

    if (!this.battleState) {
      return;
    }

    if (getBattleResult(this.battleState) !== "in_progress") {
      return;
    }

    const activeActor = getActiveActor(this.battleState);

    if (!activeActor) {
      return;
    }

    if (isActorDefeated(activeActor)) {
      const previousTurnIndex = this.battleState.turnIndex;
      const transition = completeBattleTurn(this.battleState);
      this.applyBattleStateAfterTurnAdvance(transition.state, previousTurnIndex);
      this.refreshBattleActorVisuals();
      this.showBattleFeedbacks(transition.feedbacks);
      this.syncUiPhaseWithState();
      this.redrawBattleText();
      return;
    }

    if (activeActor.kind !== "monster" && activeActor.kind !== "boss") {
      return;
    }

    const actionPlan = chooseEnemyBattleAction({
      state: this.battleState,
      actor: activeActor,
    });

    if (!actionPlan) {
      const previousTurnIndex = this.battleState.turnIndex;
      const transition = completeBattleTurn(this.battleState);
      this.applyBattleStateAfterTurnAdvance(transition.state, previousTurnIndex);
      this.refreshBattleActorVisuals();
      this.showBattleFeedbacks(transition.feedbacks);
      this.syncUiPhaseWithState();
      this.redrawBattleText();
      return;
    }

    const previousTurnIndex = this.battleState.turnIndex;
    const result = executeBattleSkillAction({
      state: this.battleState,
      defender: actionPlan.target,
      skill: actionPlan.skill,
    });

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.applyBattleStateAfterTurnAdvance(result.state, previousTurnIndex);
    this.refreshBattleActorVisuals();
    this.showBattleFeedbacks(result.feedbacks ?? []);
    if (
      actionPlan.skill.effectKind === "damage" ||
      actionPlan.skill.effectKind === "special"
    ) {
      this.playBattleImpactCameraEffect();
    }
    this.enterActionFeedbackPhase();
  }

  private applyBattleStateAfterTurnAdvance(
    nextState: BattleState,
    previousTurnIndex: number,
  ): void {
    if (
      getBattleResult(nextState) === "in_progress" &&
      nextState.turnIndex < previousTurnIndex
    ) {
      this.battleTurnNumber += 1;
    }

    this.battleState = nextState;
  }

  private enterActionFeedbackPhase(): void {
    this.cancelEnemyActionTimer();
    this.uiPhase = "action_feedback";
    this.redrawBattleText();
    this.actionFeedbackTimer?.remove(false);
    this.actionFeedbackTimer = this.time.delayedCall(
      ACTION_FEEDBACK_WAIT_MS,
      () => {
        if (this.uiPhase !== "action_feedback") {
          return;
        }

        this.actionFeedbackTimer = undefined;
        this.actionFeedbackCursorTargetIds = [];
        this.hideTargetCursors();
        this.syncUiPhaseWithState();
        this.refreshBattleActorVisuals();
        this.redrawBattleText();
      },
    );
  }

  private scheduleEnemyActionIfNeeded(): void {
    if (!this.isEnemyTurnPending()) {
      this.cancelEnemyActionTimer();
      return;
    }

    if (this.enemyActionTimer) {
      return;
    }

    this.enemyActionTimer = this.time.delayedCall(
      ENEMY_ACTION_DELAY_MS,
      () => {
        this.enemyActionTimer = undefined;

        if (this.isEnemyTurnPending()) {
          this.resolveEnemyTurn();
        }
      },
    );
  }

  private cancelEnemyActionTimer(): void {
    this.enemyActionTimer?.remove(false);
    this.enemyActionTimer = undefined;
  }

  private isEnemyTurnPending(): boolean {
    if (!this.battleState) {
      return false;
    }

    if (this.uiPhase === "battle_end" || this.uiPhase === "action_feedback") {
      return false;
    }

    if (getBattleResult(this.battleState) !== "in_progress") {
      return false;
    }

    const activeActor = getActiveActor(this.battleState);

    return activeActor?.kind === "monster" || activeActor?.kind === "boss";
  }

  private showBattleFeedbacks(feedbacks: BattleActionFeedback[]): void {
    const stackCountsByActorId = new Map<string, number>();

    feedbacks.forEach((feedback) => {
      const display = this.formatBattleFeedback(feedback);

      if (!display) {
        return;
      }

      const slot = this.actorSlotById.get(feedback.targetActorId);

      if (!slot) {
        return;
      }

      const stackIndex = stackCountsByActorId.get(feedback.targetActorId) ?? 0;
      stackCountsByActorId.set(feedback.targetActorId, stackIndex + 1);
      const feedbackPosition = getBattleTargetCursorPosition(slot);

      const text = new BattlePixelText(
        this,
        feedbackPosition.x,
        feedbackPosition.y -
          stackIndex * FLOATING_FEEDBACK_STACK_OFFSET_Y,
        display.text,
      )
        .setAlign("center")
        .setOutline(
          FLOATING_FEEDBACK_OUTLINE_COLOR,
          FLOATING_FEEDBACK_OUTLINE_THICKNESS,
        )
        .setTint(display.color);
      text.setDepth(1100);

      this.worldLayer?.add(text);

      this.tweens.add({
        targets: text,
        y: text.y - FLOATING_FEEDBACK_RISE_Y,
        alpha: 0,
        duration: FLOATING_FEEDBACK_DURATION_MS,
        ease: "Sine.easeOut",
        onComplete: () => {
          text.destroy();
        },
      });
    });
  }

  private formatBattleFeedback(
    feedback: BattleActionFeedback,
  ): { text: string; color: number } | undefined {
    if (feedback.kind === "damage") {
      const value = feedback.value ?? 0;

      return {
        text: feedback.isCritical ? `CRIT -${value}` : `-${value}`,
        color: DAMAGE_TEXT_COLOR,
      };
    }

    if (feedback.kind === "heal") {
      return {
        text: `+${feedback.value ?? 0}`,
        color: HEAL_TEXT_COLOR,
      };
    }

    if (feedback.kind === "miss") {
      return {
        text: "MISS",
        color: MISS_TEXT_COLOR,
      };
    }

    if (feedback.kind === "critical") {
      return {
        text: feedback.value ? `CRIT -${feedback.value}` : "CRIT",
        color: DAMAGE_TEXT_COLOR,
      };
    }

    if (feedback.kind === "guard") {
      return {
        text: "GUARD",
        color: MISS_TEXT_COLOR,
      };
    }

    return undefined;
  }

  private canAcceptPlayerInput(): boolean {
    if (!this.battleState) {
      return false;
    }

    if (getBattleResult(this.battleState) !== "in_progress") {
      return false;
    }

    const activeActor = getActiveActor(this.battleState);

    return activeActor?.kind === "player";
  }

  private getActiveActorSkills(): SkillData[] {
    if (!this.battleState) {
      return [];
    }

    const activeActor = getActiveActor(this.battleState);

    if (!activeActor) {
      return [];
    }

    return activeActor.skillIds.map((skillId) => requireSkillData(skillId));
  }

  private canActiveActorUseSkill(skill: SkillData): boolean {
    if (!this.battleState) {
      return false;
    }

    const activeActor = getActiveActor(this.battleState);

    return activeActor ? canActorUseSkill(activeActor, skill) : false;
  }

  private getSelectableTargets(skill: SkillData): BattleActor[] {
    if (!this.battleState) {
      return [];
    }

    const activeActor = getActiveActor(this.battleState);

    return activeActor
      ? getSelectableTargetsForSkill(this.battleState, activeActor, skill)
      : [];
  }

  private isMultiTargetSkill(skill: SkillData): boolean {
    return skill.target === "enemy_all" || skill.target === "ally_all";
  }

  private isCommandMenuActive(): boolean {
    return this.uiPhase === "command" && this.canAcceptPlayerInput();
  }

  private syncUiPhaseWithState(): void {
    if (!this.battleState) {
      this.uiPhase = "message";
      this.updateActorVisualStates();
      this.cancelEnemyActionTimer();
      return;
    }

    if (getBattleResult(this.battleState) !== "in_progress") {
      this.battleState = clearAllBattleEffects(this.battleState);
      this.prepareBattleResultPayload();
      this.uiPhase = "battle_end";
      this.actionFeedbackCursorTargetIds = [];
      this.hideTargetCursors();
      this.updateActorVisualStates();
      this.cancelEnemyActionTimer();
      return;
    }

    this.uiPhase = this.canAcceptPlayerInput() ? "command" : "message";
    this.updateActorVisualStates();
    this.scheduleEnemyActionIfNeeded();
  }

  private confirmBattleEnd(): void {
    if (!this.battleState) {
      return;
    }

    const battleResult = getBattleResult(this.battleState);

    if (battleResult === "victory") {
      this.prepareBattleResultPayload();
      this.savePartyRuntimeFromBattleState();
      this.clearCurrentBattleEffects();
      this.cancelEnemyActionTimer();
      this.scene.start(SceneKeys.Field, this.battleResultPayload);
      return;
    }

    if (battleResult === "defeat") {
      this.clearCurrentBattleEffects();
      this.cancelEnemyActionTimer();
      resetVerticalSliceRuntime();
      this.scene.start(SceneKeys.Title);
    }
  }

  private savePartyRuntimeFromBattleState(): void {
    if (!this.battleState) {
      return;
    }

    this.battleState.actors.forEach((actor) => {
      if (actor.kind !== "player" || !this.isChapter1PartyPlayerId(actor.id)) {
        return;
      }

      const playerData = requirePlayerData(actor.id);
      updatePlayerRuntimeState(playerData, {
        currentHp: actor.currentHp,
        currentSp: actor.currentSp,
      });
    });
  }

  private isChapter1PartyPlayerId(playerId: string): playerId is PlayerId {
    return chapter1PartyPlayerIds.includes(playerId as PlayerId);
  }

  private redrawBattleText(): void {
    if (!this.battleState) {
      return;
    }

    if (
      !this.debugMessageText ||
      !this.commandPanelBackground ||
      !this.skillPanelBackground ||
      !this.hintText
    ) {
      this.createBattleTextObjects();
    }

    this.updateBattleMenuPanels();
    this.hintText?.setText(this.buildHintLine());
    this.updateTurnLabel();
    this.updateBattleResultOverlay();
    this.updateDebugMessageOverlay();
    this.updateTargetCursors();
    this.updateActorVisualStates();
  }

  private updateTurnLabel(): void {
    this.turnLabelText?.setText(`TURN ${this.battleTurnNumber}`);
    this.turnLabelPlate?.setPosition(this.scale.width / 2, TURN_LABEL_Y);
    this.turnLabelText?.setPosition(
      this.scale.width / 2,
      TURN_LABEL_Y - Math.floor(BATTLE_PIXEL_FONT_FRAME_HEIGHT / 2),
    );
  }

  private updateBattleResultOverlay(): void {
    if (
      !this.battleState ||
      !this.battleResultOverlay ||
      !this.battleResultTitleText ||
      !this.battleResultPromptText
    ) {
      return;
    }

    const battleResult = getBattleResult(this.battleState);

    if (battleResult === "in_progress") {
      this.battleResultOverlay.setVisible(false);
      return;
    }

    this.battleResultOverlay.setPosition(
      this.scale.width / 2,
      this.scale.height / 2,
    );
    this.battleResultTitleText.setText(
      battleResult === "victory" ? "VICTORY" : "DEFEAT",
    );
    this.battleResultPromptText.setText("Press Enter");
    this.battleResultOverlay.setVisible(true);
  }

  private updateBattleMenuPanels(): void {
    if (
      !this.commandPanelBackground ||
      !this.skillPanelBackground
    ) {
      return;
    }

    const commandLines = this.createPhaseTextLines();

    if (commandLines.length === 0) {
      this.commandPanelBackground.setVisible(false);
      this.setPixelTextRowsVisible(this.menuRows, false);
      this.skillPanelBackground.setVisible(false);
      this.setPixelTextRowsVisible(this.skillMenuRows, false);
      return;
    }

    const commandPanelWidth =
      this.uiPhase === "target_select" ? SKILL_PANEL_WIDTH : COMMAND_PANEL_WIDTH;
    const commandPanelHeight =
      commandLines.length * COMMAND_PANEL_ROW_HEIGHT + MENU_PANEL_PADDING * 2;
    const commandPanel = this.getCommandPanelBounds(
      commandPanelWidth,
      commandPanelHeight,
    );

    this.setMenuPanelBackgroundBounds(
      this.commandPanelBackground,
      commandPanel,
    );
    this.commandPanelBackground.setVisible(true);
    this.renderPixelTextRows(
      this.menuRows,
      commandLines,
      commandPanel.x + MENU_PANEL_PADDING,
      commandPanel.y + MENU_PANEL_PADDING,
      COMMAND_PANEL_ROW_HEIGHT,
    );

    if (this.uiPhase !== "skill_select") {
      this.skillPanelBackground.setVisible(false);
      this.setPixelTextRowsVisible(this.skillMenuRows, false);
      return;
    }

    const skillLines = this.buildSkillMenuLines();
    const skillPanelHeight =
      skillLines.length * SKILL_PANEL_ROW_HEIGHT + MENU_PANEL_PADDING * 2;
    const skillPanel = this.getAttachedSkillPanelBounds(
      commandPanel,
      skillPanelHeight,
    );

    this.setMenuPanelBackgroundBounds(this.skillPanelBackground, skillPanel);
    this.skillPanelBackground.setVisible(true);
    this.renderPixelTextRows(
      this.skillMenuRows,
      skillLines,
      skillPanel.x + MENU_PANEL_PADDING,
      skillPanel.y + MENU_PANEL_PADDING,
      SKILL_PANEL_ROW_HEIGHT,
    );
  }

  private getCommandPanelBounds(width: number, height: number): MenuPanelBounds {
    const activeActor = this.battleState
      ? getActiveActor(this.battleState)
      : undefined;
    const activeActorSlot = activeActor
      ? this.actorSlotById.get(activeActor.id)
      : undefined;

    if (!activeActor || !activeActorSlot) {
      return {
        x: this.clampPanelX(this.scale.width - width - MENU_PANEL_PADDING, width),
        y: this.clampPanelY(56, height),
        width,
        height,
      };
    }

    const rightX = activeActorSlot.x + activeActorSlot.width + COMMAND_PANEL_GAP;
    const leftX = activeActorSlot.x - COMMAND_PANEL_GAP - width;
    const preferredX = activeActorSlot.side === "right" ? leftX : rightX;
    const fallbackX = activeActorSlot.side === "right" ? rightX : leftX;
    const x = this.canPlacePanelX(preferredX, width)
      ? preferredX
      : fallbackX;

    return {
      x: this.clampPanelX(x, width),
      y: this.clampPanelY(
        activeActorSlot.y + COMMAND_PANEL_OFFSET_Y_FROM_SLOT_TOP,
        height,
      ),
      width,
      height,
    };
  }

  private getAttachedSkillPanelBounds(
    commandPanel: MenuPanelBounds,
    height: number,
  ): MenuPanelBounds {
    const activeActor = this.battleState
      ? getActiveActor(this.battleState)
      : undefined;
    const activeActorSlot = activeActor
      ? this.actorSlotById.get(activeActor.id)
      : undefined;
    const rightX = commandPanel.x + commandPanel.width + COMMAND_PANEL_GAP;
    const leftX = commandPanel.x - SKILL_PANEL_WIDTH - COMMAND_PANEL_GAP;
    const preferredX = activeActorSlot?.side === "right" ? leftX : rightX;
    const fallbackX = activeActorSlot?.side === "right" ? rightX : leftX;
    const x = this.canPlacePanelX(preferredX, SKILL_PANEL_WIDTH)
      ? preferredX
      : fallbackX;

    return {
      x: this.clampPanelX(x, SKILL_PANEL_WIDTH),
      y: this.clampPanelY(commandPanel.y, height),
      width: SKILL_PANEL_WIDTH,
      height,
    };
  }

  private clampPanelX(x: number, width: number): number {
    return Phaser.Math.Clamp(
      x,
      MENU_PANEL_PADDING,
      this.scale.width - width - MENU_PANEL_PADDING,
    );
  }

  private canPlacePanelX(x: number, width: number): boolean {
    return (
      x >= MENU_PANEL_PADDING &&
      x + width <= this.scale.width - MENU_PANEL_PADDING
    );
  }

  private clampPanelY(y: number, height: number): number {
    return Phaser.Math.Clamp(
      y,
      MENU_PANEL_PADDING,
      this.scale.height - height - MENU_PANEL_PADDING,
    );
  }

  private prepareBattleResultPayload(): void {
    if (!this.battleState || this.battleResultPayload) {
      return;
    }

    const battleResult = getBattleResult(this.battleState);

    if (battleResult === "victory" || battleResult === "defeat") {
      this.battleState = clearAllBattleEffects(this.battleState);
      this.battleResultPayload = {
        battleResult,
        encounterId: this.encounterId,
        returnFieldId: this.returnFieldId,
        returnPanelId: this.returnPanelId,
      };
    }
  }

  private buildHintLine(): string {
    if (!this.battleState) {
      return this.withDebugHint("ESC return field");
    }

    const battleResult = getBattleResult(this.battleState);

    if (battleResult === "victory") {
      return this.withDebugHint("ENTER return field");
    }

    if (battleResult === "defeat") {
      return this.withDebugHint("ENTER return title");
    }

    if (this.isCommandMenuActive()) {
      return this.withDebugHint("UP/DOWN select ENTER confirm | ESC field");
    }

    if (this.uiPhase === "skill_select") {
      return this.withDebugHint("UP/DOWN select ENTER confirm | ESC back");
    }

    if (this.uiPhase === "target_select") {
      return this.withDebugHint("UP/DOWN target ENTER confirm | C back");
    }

    if (this.uiPhase === "message") {
      return this.withDebugHint("Enemy action...");
    }

    if (this.uiPhase === "action_feedback") {
      return this.withDebugHint("");
    }

    return this.withDebugHint("ESC return field");
  }

  private withDebugHint(hint: string): string {
    if (!import.meta.env.DEV) {
      return hint;
    }

    const debugHint = this.debugMessagesVisible
      ? "D hide debug messages"
      : "D debug messages";

    return hint ? `${hint} | ${debugHint}` : debugHint;
  }

  private toggleDebugMessageOverlay(): void {
    if (!import.meta.env.DEV) {
      return;
    }

    this.debugMessagesVisible = !this.debugMessagesVisible;
    this.redrawBattleText();
  }

  private updateDebugMessageOverlay(): void {
    if (!this.debugMessageText) {
      return;
    }

    if (!import.meta.env.DEV || !this.debugMessagesVisible) {
      this.debugMessageText.setVisible(false);
      return;
    }

    const recentMessages = this.battleState?.messages.slice(-6) ?? [];
    this.debugMessageText.setText([
      "Debug Messages",
      ...(recentMessages.length > 0 ? recentMessages : ["No messages yet."]),
    ].join("\n"));
    this.debugMessageText.setVisible(true);
  }

  private createPhaseTextLines(): string[] {
    if (this.uiPhase === "battle_end") {
      return [];
    }

    if (this.uiPhase === "command" || this.uiPhase === "skill_select") {
      return PLAYER_BATTLE_COMMANDS.map((command, index) =>
        index === this.selectedCommandIndex
          ? `> ${command.label}`
          : `  ${command.label}`,
      );
    }

    return [];
  }


  private buildSkillMenuLines(): string[] {
    const skills = this.getActiveActorSkills();
    const activeActor = this.battleState
      ? getActiveActor(this.battleState)
      : undefined;

    return [
      activeActor
        ? `SP ${activeActor.currentSp}/${activeActor.stats.maxSp}`
        : "SP 0/0",
      ...skills.map((skill, index) => {
        const marker = index === this.selectedSkillIndex ? ">" : " ";
        const unavailableText = this.canActiveActorUseSkill(skill)
          ? ""
          : "  NO SP";

        return `${marker} ${skill.name}  SP ${skill.spCost}${unavailableText}`;
      }),
      `${this.selectedSkillIndex === skills.length ? ">" : " "} Back`,
    ];
  }

  private bindBattleInputHandlers(): void {
    this.input.keyboard?.on("keydown-SPACE", () => {
      if (this.uiPhase === "battle_end") {
        this.confirmBattleEnd();
        return;
      }

      if (this.uiPhase === "message") {
        this.resolveEnemyTurn();
      }
    });
    this.input.keyboard?.on("keydown-UP", () => {
      this.handleMoveSelection(-1);
    });
    this.input.keyboard?.on("keydown-DOWN", () => {
      this.handleMoveSelection(1);
    });
    this.input.keyboard?.on("keydown-ENTER", () => {
      this.handleConfirm();
    });
    this.input.keyboard?.on("keydown-ESC", () => {
      this.handleCancel();
    });
    this.input.keyboard?.on("keydown-C", () => {
      this.handleBack();
    });
    this.input.keyboard?.on("keydown-D", () => {
      this.toggleDebugMessageOverlay();
    });
  }

  private clearBattleInputHandlers(): void {
    this.input.keyboard?.removeAllListeners("keydown-SPACE");
    this.input.keyboard?.removeAllListeners("keydown-UP");
    this.input.keyboard?.removeAllListeners("keydown-DOWN");
    this.input.keyboard?.removeAllListeners("keydown-ENTER");
    this.input.keyboard?.removeAllListeners("keydown-ESC");
    this.input.keyboard?.removeAllListeners("keydown-C");
    this.input.keyboard?.removeAllListeners("keydown-D");
  }

  private clearCurrentBattleEffects(): void {
    if (this.battleState) {
      this.battleState = clearAllBattleEffects(this.battleState);
    }
  }

  private handleBattleSceneShutdown(): void {
    this.clearCurrentBattleEffects();
    this.actionFeedbackTimer?.remove(false);
    this.actionFeedbackTimer = undefined;
    this.cancelEnemyActionTimer();
    this.clearBattleInputHandlers();
  }
}
