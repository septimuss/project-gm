import Phaser from "phaser";
import type { BattleActor } from "../core/battle/BattleActor";
import {
  createMonsterBattleActor,
  createPlayerBattleActor,
} from "../core/battle/BattleActorFactory";
import {
  canActorUseSkill,
  executeBattleGuardAction,
  executeBattleSkillAction,
} from "../core/battle/BattleActionExecutor";
import { PLAYER_BATTLE_COMMANDS } from "../core/battle/BattleCommand";
import { chooseEnemyBattleAction } from "../core/battle/BattleEnemyAi";
import {
  advanceTurn,
  createBattleState,
  getActiveActor,
  getBattleResult,
  isActorDefeated,
  type BattleState,
} from "../core/battle/BattleState";
import { getSelectableTargetsForSkill } from "../core/battle/BattleTargeting";
import {
  requireMonsterData,
  requirePlayerData,
  requireSkillData,
} from "../data/DataRegistry";
import type { SkillData } from "../data/types/SkillData";
import { validateChapter1Data } from "../data/validateData";
import { SceneKeys } from "../game/SceneKeys";

type PendingSkillSource = "command" | "skill";
type BattleUiPhase =
  | "command"
  | "skill_select"
  | "target_select"
  | "message"
  | "battle_end";

export class BattleScene extends Phaser.Scene {
  private battleState?: BattleState;
  private battleText?: Phaser.GameObjects.Text;
  private attackSkill?: SkillData;
  private uiPhase: BattleUiPhase = "command";
  private selectedCommandIndex = 0;
  private selectedSkillIndex = 0;
  private selectedTargetIndex = 0;
  private pendingSkill?: SkillData;
  private pendingSkillSource?: PendingSkillSource;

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
    this.pendingSkillSource = undefined;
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
    const goblinData = requireMonsterData("MON_02");
    const enemies = [
      createMonsterBattleActor(goblinData, {
        id: "MON_02_A",
        name: `${goblinData.name} A`,
      }),
      createMonsterBattleActor(goblinData, {
        id: "MON_02_B",
        name: `${goblinData.name} B`,
      }),
      createMonsterBattleActor(goblinData, {
        id: "MON_02_C",
        name: `${goblinData.name} C`,
      }),
    ];
    this.attackSkill = requireSkillData("S_00");
    this.battleState = createBattleState([player, ...enemies]);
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
      this.pendingSkillSource = undefined;
      this.selectedSkillIndex = 0;
      this.redrawBattleText();
      return;
    }

    if (this.uiPhase === "target_select") {
      this.uiPhase = this.pendingSkillSource === "skill" ? "skill_select" : "command";
      this.pendingSkill = undefined;
      this.pendingSkillSource = undefined;
      this.selectedTargetIndex = 0;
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
    const targetCount = targets.length + 1;

    this.selectedTargetIndex =
      (this.selectedTargetIndex + direction + targetCount) % targetCount;
    this.redrawBattleText();
  }

  private confirmCommand(): void {
    if (!this.isCommandMenuActive()) {
      return;
    }

    const command = PLAYER_BATTLE_COMMANDS[this.selectedCommandIndex];

    if (command.id === "escape") {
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
    this.beginTargetSelection(this.pendingSkill, "skill");
  }

  private confirmTargetSelection(): void {
    if (!this.battleState) {
      return;
    }

    if (!this.pendingSkill) {
      this.uiPhase = "skill_select";
      this.redrawBattleText();
      return;
    }

    const targets = this.getSelectableTargets(this.pendingSkill);

    if (this.selectedTargetIndex === targets.length) {
      this.uiPhase = this.pendingSkillSource === "skill" ? "skill_select" : "command";
      this.pendingSkill = undefined;
      this.pendingSkillSource = undefined;
      this.selectedTargetIndex = 0;
      this.redrawBattleText();
      return;
    }

    const defender = targets[this.selectedTargetIndex];

    if (!defender) {
      return;
    }

    this.resolvePlayerSkill(this.pendingSkill, defender);
  }

  private beginTargetSelection(
    skill: SkillData,
    source: PendingSkillSource,
  ): void {
    const targets = this.getSelectableTargets(skill);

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

    const result = executeBattleSkillAction({
      state: this.battleState,
      defender,
      skill,
    });

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.battleState = result.state;
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.syncUiPhaseWithState();
    this.redrawBattleText();
  }

  private resolvePlayerGuard(): void {
    if (!this.battleState) {
      return;
    }

    const result = executeBattleGuardAction(this.battleState);

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.battleState = result.state;
    this.selectedCommandIndex = 0;
    this.selectedSkillIndex = 0;
    this.selectedTargetIndex = 0;
    this.pendingSkill = undefined;
    this.pendingSkillSource = undefined;
    this.syncUiPhaseWithState();
    this.redrawBattleText();
  }

  private resolveEnemyTurn(): void {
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
      this.battleState = advanceTurn(this.battleState);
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
      this.battleState = advanceTurn(this.battleState);
      this.syncUiPhaseWithState();
      this.redrawBattleText();
      return;
    }

    const result = executeBattleSkillAction({
      state: this.battleState,
      defender: actionPlan.target,
      skill: actionPlan.skill,
    });

    if (!result.executed) {
      this.redrawBattleText();
      return;
    }

    this.battleState = result.state;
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
      ...this.buildPartyStatusLines(),
      "",
      ...this.buildEnemyStatusLines(),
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
        ...PLAYER_BATTLE_COMMANDS.map((command, index) =>
          index === this.selectedCommandIndex
            ? `> ${command.label}`
            : `  ${command.label}`,
        ),
        "",
        "UP/DOWN select, ENTER confirm",
      ];
    }

    if (this.uiPhase === "skill_select") {
      return this.buildSkillMenuLines();
    }

    if (this.uiPhase === "target_select") {
      return this.buildTargetMenuLines();
    }

    return [];
  }

  private formatActorStatus(actor: BattleActor): string {
    const statusText = actor.currentHp <= 0
      ? " Defeated"
      : actor.isGuarding
        ? " Guarding"
        : "";

    return `${actor.name} HP: ${actor.currentHp}/${actor.stats.maxHp} SP: ${actor.currentSp}/${actor.stats.maxSp}${statusText}`;
  }

  private buildPartyStatusLines(): string[] {
    if (!this.battleState) {
      return ["Allies:", "None"];
    }

    const allies = this.battleState.actors.filter(
      (actor) => actor.kind === "player" || actor.kind === "summon",
    );

    return ["Allies:", ...allies.map((actor) => this.formatActorStatus(actor))];
  }

  private buildEnemyStatusLines(): string[] {
    if (!this.battleState) {
      return ["Enemies:", "None"];
    }

    const enemies = this.battleState.actors.filter(
      (actor) => actor.kind === "monster" || actor.kind === "boss",
    );

    return ["Enemies:", ...enemies.map((actor) => this.formatActorStatus(actor))];
  }

  private buildSkillMenuLines(): string[] {
    const skills = this.getActiveActorSkills();

    return [
      "Skills:",
      ...skills.map((skill, index) => {
        const marker = index === this.selectedSkillIndex ? ">" : " ";
        const unavailableText = this.canActiveActorUseSkill(skill)
          ? ""
          : " [Not enough SP]";

        return `${marker} ${skill.name}  SP ${skill.spCost}${unavailableText}`;
      }),
      `${this.selectedSkillIndex === skills.length ? ">" : " "} Back`,
      "",
      "UP/DOWN select, ENTER confirm",
    ];
  }

  private buildTargetMenuLines(): string[] {
    const skill = this.pendingSkill;
    const targets = skill ? this.getSelectableTargets(skill) : [];
    const title = skill ? `Targets for ${skill.name}:` : "Targets:";

    return [
      title,
      ...targets.map((target, index) =>
        index === this.selectedTargetIndex
          ? `> ${target.name}`
          : `  ${target.name}`,
      ),
      `${this.selectedTargetIndex === targets.length ? ">" : " "} Back`,
      "",
      "UP/DOWN select, ENTER confirm",
    ];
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
