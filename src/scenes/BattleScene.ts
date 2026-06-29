import Phaser from "phaser";
import {
  createMonsterBattleActor,
  createPlayerBattleActor,
} from "../core/battle/BattleActorFactory";
import { resolveBattleAction } from "../core/battle/BattleResolver";
import {
  advanceTurn,
  applyBattleActionResult,
  createBattleState,
  getActiveActor,
  getActorById,
  getBattleResult,
  getLivingAllies,
  getLivingEnemies,
  isActorDefeated,
  type BattleState,
} from "../core/battle/BattleState";
import { createRandomBattleRolls } from "../core/battle/BattleRolls";
import {
  requireMonsterData,
  requirePlayerData,
  requireSkillData,
} from "../data/DataRegistry";
import type { SkillData } from "../data/types/SkillData";
import { validateChapter1Data } from "../data/validateData";
import { SceneKeys } from "../game/SceneKeys";

type BattleCommand = "Attack" | "Skill" | "Escape";
type BattleUiPhase =
  | "command"
  | "skill_select"
  | "target_select"
  | "message"
  | "battle_end";

const PLAYER_COMMANDS: BattleCommand[] = ["Attack", "Skill", "Escape"];
const SKILL_MENU_ITEMS = ["Guard Break", "Back"] as const;

export class BattleScene extends Phaser.Scene {
  private battleState?: BattleState;
  private battleText?: Phaser.GameObjects.Text;
  private attackSkill?: SkillData;
  private guardBreakSkill?: SkillData;
  private uiPhase: BattleUiPhase = "command";
  private selectedCommandIndex = 0;
  private selectedSkillIndex = 0;
  private selectedTargetIndex = 0;
  private pendingSkill?: SkillData;

  constructor() {
    super(SceneKeys.Battle);
  }

  create(): void {
    this.clearBattleInputHandlers();
    this.bindBattleInputHandlers();
    this.uiPhase = "command";
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    const validationErrors = validateChapter1Data();

    if (validationErrors.length > 0) {
      this.addBattleText([
        "Battle Test",
        "Data validation errors:",
        ...validationErrors,
        "",
        "Press ESC to return field",
      ]);
      return;
    }

    const playerData = requirePlayerData("PLAYER_01");
    const player = createPlayerBattleActor({
      id: playerData.id,
      name: playerData.name,
      level: playerData.level,
      stats: playerData.stats,
      skillIds: playerData.skillIds,
    });
    const goblin = createMonsterBattleActor(requireMonsterData("MON_02"));
    this.attackSkill = requireSkillData("S_00");
    this.guardBreakSkill = requireSkillData("S_01");
    this.battleState = createBattleState([player, goblin]);
    this.syncUiPhaseWithState();

    this.redrawBattleText();
  }

  private addBattleText(lines: string[]): void {
    this.battleText?.destroy();
    this.battleText = this.add.text(16, 16, lines.join("\n"), {
      fontFamily: "monospace",
      fontSize: "10px",
      color: "#ffffff",
      lineSpacing: 4,
      wordWrap: { width: 288 },
    });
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

  private handleCancel(): void {
    if (this.uiPhase === "skill_select") {
      this.uiPhase = "command";
      this.pendingSkill = undefined;
      this.redrawBattleText();
      return;
    }

    if (this.uiPhase === "target_select") {
      this.uiPhase = "skill_select";
      this.redrawBattleText();
      return;
    }

    this.scene.start(SceneKeys.Field);
  }

  private moveCommandSelection(direction: number): void {
    if (!this.isCommandMenuActive()) {
      return;
    }

    this.selectedCommandIndex =
      (this.selectedCommandIndex + direction + PLAYER_COMMANDS.length) %
      PLAYER_COMMANDS.length;
    this.redrawBattleText();
  }

  private moveSkillSelection(direction: number): void {
    if (!this.canAcceptPlayerInput() || this.uiPhase !== "skill_select") {
      return;
    }

    this.selectedSkillIndex =
      (this.selectedSkillIndex + direction + SKILL_MENU_ITEMS.length) %
      SKILL_MENU_ITEMS.length;
    this.redrawBattleText();
  }

  private moveTargetSelection(direction: number): void {
    if (!this.canAcceptPlayerInput() || this.uiPhase !== "target_select") {
      return;
    }

    const targetCount = Math.max(1, getLivingEnemies(this.battleState!).length);
    this.selectedTargetIndex =
      (this.selectedTargetIndex + direction + targetCount) % targetCount;
    this.redrawBattleText();
  }

  private confirmCommand(): void {
    if (!this.isCommandMenuActive()) {
      return;
    }

    const command = PLAYER_COMMANDS[this.selectedCommandIndex];

    if (command === "Escape") {
      this.scene.start(SceneKeys.Field);
      return;
    }

    if (command === "Skill") {
      this.uiPhase = "skill_select";
      this.selectedSkillIndex = 0;
      this.pendingSkill = undefined;
      this.redrawBattleText();
      return;
    }

    this.resolvePlayerCommand(command);
  }

  private confirmSkillSelection(): void {
    if (!this.canAcceptPlayerInput() || !this.guardBreakSkill) {
      return;
    }

    const selectedSkill = SKILL_MENU_ITEMS[this.selectedSkillIndex];

    if (selectedSkill === "Back") {
      this.uiPhase = "command";
      this.pendingSkill = undefined;
      this.redrawBattleText();
      return;
    }

    this.pendingSkill = this.guardBreakSkill;
    this.resolvePlayerCommand("Skill");
  }

  private confirmTargetSelection(): void {
    this.uiPhase = "skill_select";
    this.redrawBattleText();
  }

  private resolvePlayerCommand(command: BattleCommand): void {
    if (!this.battleState || !this.attackSkill || !this.guardBreakSkill) {
      return;
    }

    const activeActor = getActiveActor(this.battleState);
    const defender = getLivingEnemies(this.battleState)[0];

    if (!activeActor || !defender || command === "Escape") {
      return;
    }

    const rolls = createRandomBattleRolls();
    const result = resolveBattleAction({
      attacker: activeActor,
      defender,
      skill:
        command === "Skill"
          ? (this.pendingSkill ?? this.guardBreakSkill)
          : this.attackSkill,
      hitRoll: rolls.hitRoll,
      criticalRoll: rolls.criticalRoll,
      damageRoll: rolls.damageRoll,
    });

    this.battleState = advanceTurn(
      applyBattleActionResult(this.battleState, result),
    );
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.syncUiPhaseWithState();
    this.redrawBattleText();
  }

  private resolveEnemyTurn(): void {
    if (!this.battleState || !this.guardBreakSkill) {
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
      this.battleState = advanceTurn(this.battleState);
      this.redrawBattleText();
      return;
    }

    if (activeActor.kind !== "monster" && activeActor.kind !== "boss") {
      return;
    }

    const defender = getLivingAllies(this.battleState)[0];

    if (!defender) {
      return;
    }

    const rolls = createRandomBattleRolls();
    const result = resolveBattleAction({
      attacker: activeActor,
      defender,
      skill: this.guardBreakSkill,
      hitRoll: rolls.hitRoll,
      criticalRoll: rolls.criticalRoll,
      damageRoll: rolls.damageRoll,
    });

    this.battleState = advanceTurn(
      applyBattleActionResult(this.battleState, result),
    );
    this.syncUiPhaseWithState();
    this.redrawBattleText();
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

  private isCommandMenuActive(): boolean {
    return this.uiPhase === "command" && this.canAcceptPlayerInput();
  }

  private syncUiPhaseWithState(): void {
    if (!this.battleState) {
      this.uiPhase = "message";
      return;
    }

    if (getBattleResult(this.battleState) !== "in_progress") {
      this.uiPhase = "battle_end";
      return;
    }

    this.uiPhase = this.canAcceptPlayerInput() ? "command" : "message";
  }

  private redrawBattleText(): void {
    if (!this.battleState) {
      return;
    }

    const player = getActorById(this.battleState, "PLAYER_01");
    const goblin = getActorById(this.battleState, "MON_02");
    const battleResult = getBattleResult(this.battleState);
    const activeActor = getActiveActor(this.battleState);
    const recentMessages = this.battleState.messages.slice(-6);
    const phaseLines = this.createPhaseTextLines();
    const resultMessage =
      battleResult === "victory"
        ? "Victory!"
        : battleResult === "defeat"
          ? "Defeat..."
          : "In progress";

    this.addBattleText([
      "Battle Test",
      "",
      `Battle result: ${resultMessage}`,
      "",
      player
        ? `${player.name} HP: ${player.currentHp}/${player.stats.maxHp}`
        : "Test Hero HP: ?",
      goblin
        ? `Goblin HP: ${goblin.currentHp}/${goblin.stats.maxHp}`
        : "Goblin HP: ?",
      "",
      `Current turn: ${
        battleResult === "in_progress" ? (activeActor?.name ?? "None") : "None"
      }`,
      "",
      "Recent messages:",
      ...(recentMessages.length > 0 ? recentMessages : ["No actions yet."]),
      "",
      ...phaseLines,
      battleResult === "in_progress"
        ? this.isCommandMenuActive()
          ? "Choose a command"
          : this.uiPhase === "skill_select"
            ? "Choose a skill"
            : this.uiPhase === "target_select"
              ? "Choose a target"
              : this.uiPhase === "message"
                ? "Press SPACE to resolve enemy action"
                : "Battle ended"
        : "Battle ended",
      "Press ESC to return field",
    ]);
  }

  private createPhaseTextLines(): string[] {
    if (this.isCommandMenuActive()) {
      return [
        "Commands:",
        ...PLAYER_COMMANDS.map((command, index) =>
          index === this.selectedCommandIndex ? `> ${command}` : `  ${command}`,
        ),
        "",
        "UP/DOWN select, ENTER confirm",
      ];
    }

    if (this.uiPhase === "skill_select") {
      return [
        "Skills:",
        ...SKILL_MENU_ITEMS.map((skill, index) =>
          index === this.selectedSkillIndex ? `> ${skill}` : `  ${skill}`,
        ),
        "",
        "UP/DOWN select, ENTER confirm",
      ];
    }

    if (this.uiPhase === "target_select") {
      const targets = getLivingEnemies(this.battleState!);
      const targetName =
        targets[this.selectedTargetIndex]?.name ?? "No target available";

      return [
        "Targets:",
        `> ${targetName}`,
        "Target selection is not implemented yet.",
      ];
    }

    return [];
  }

  private bindBattleInputHandlers(): void {
    this.input.keyboard?.on("keydown-SPACE", () => {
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
  }

  private clearBattleInputHandlers(): void {
    this.input.keyboard?.removeAllListeners("keydown-SPACE");
    this.input.keyboard?.removeAllListeners("keydown-UP");
    this.input.keyboard?.removeAllListeners("keydown-DOWN");
    this.input.keyboard?.removeAllListeners("keydown-ENTER");
    this.input.keyboard?.removeAllListeners("keydown-ESC");
  }
}
