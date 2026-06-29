import Phaser from "phaser";
import type { BattleActor } from "../core/battle/BattleActor";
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
type PendingSkillSource = "command" | "skill";
type BattleUiPhase =
  | "command"
  | "skill_select"
  | "target_select"
  | "message"
  | "battle_end";

const PLAYER_COMMANDS: BattleCommand[] = ["Attack", "Skill", "Escape"];

export class BattleScene extends Phaser.Scene {
  private battleState?: BattleState;
  private battleText?: Phaser.GameObjects.Text;
  private attackSkill?: SkillData;
  private enemyActionSkill?: SkillData;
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
    const goblin = createMonsterBattleActor(requireMonsterData("MON_02"));
    this.attackSkill = requireSkillData("S_00");
    this.enemyActionSkill = requireSkillData("S_01");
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
      (this.selectedCommandIndex + direction + PLAYER_COMMANDS.length) %
      PLAYER_COMMANDS.length;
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

    const command = PLAYER_COMMANDS[this.selectedCommandIndex];

    if (command === "Escape") {
      this.scene.start(SceneKeys.Field);
      return;
    }

    if (command === "Skill") {
      this.uiPhase = "skill_select";
      this.selectedSkillIndex = 0;
      this.pendingSkill = undefined;
      this.pendingSkillSource = undefined;
      this.redrawBattleText();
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

    const rolls = createRandomBattleRolls();
    const result = resolveBattleAction({
      attacker: activeActor,
      defender,
      skill,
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

    const defender = getLivingAllies(this.battleState)[0];

    if (!defender) {
      return;
    }

    const skill = this.canActorUseSkill(activeActor, this.enemyActionSkill)
      ? this.enemyActionSkill
      : this.attackSkill;

    if (!skill) {
      return;
    }

    const rolls = createRandomBattleRolls();
    const result = resolveBattleAction({
      attacker: activeActor,
      defender,
      skill,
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

    return activeActor ? this.canActorUseSkill(activeActor, skill) : false;
  }

  private canActorUseSkill(actor: BattleActor, skill?: SkillData): boolean {
    return skill ? actor.currentSp >= skill.spCost : false;
  }

  private getSelectableTargets(skill: SkillData): BattleActor[] {
    if (!this.battleState) {
      return [];
    }

    switch (skill.target) {
      case "enemy_one":
      case "enemy_all":
        return getLivingEnemies(this.battleState);

      case "ally_one":
      case "ally_all":
        return getLivingAllies(this.battleState);

      case "self": {
        const activeActor = getActiveActor(this.battleState);

        return activeActor ? [activeActor] : [];
      }
    }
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
        ? `${player.name} HP: ${player.currentHp}/${player.stats.maxHp} SP: ${player.currentSp}/${player.stats.maxSp}`
        : "Test Hero HP: ?",
      goblin
        ? `Goblin HP: ${goblin.currentHp}/${goblin.stats.maxHp} SP: ${goblin.currentSp}/${goblin.stats.maxSp}`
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
      return this.buildSkillMenuLines();
    }

    if (this.uiPhase === "target_select") {
      return this.buildTargetMenuLines();
    }

    return [];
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
