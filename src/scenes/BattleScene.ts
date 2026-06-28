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

const PLAYER_COMMANDS: BattleCommand[] = ["Attack", "Skill", "Escape"];

export class BattleScene extends Phaser.Scene {
  private battleState?: BattleState;
  private battleText?: Phaser.GameObjects.Text;
  private attackSkill?: SkillData;
  private guardBreakSkill?: SkillData;
  private selectedCommandIndex = 0;

  constructor() {
    super(SceneKeys.Battle);
  }

  create(): void {
    this.clearBattleInputHandlers();
    this.selectedCommandIndex = 0;
    const validationErrors = validateChapter1Data();

    if (validationErrors.length > 0) {
      this.addBattleText([
        "Battle Test",
        "Data validation errors:",
        ...validationErrors,
        "",
        "Press ESC to return field",
      ]);
      this.bindReturnToField();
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

    this.redrawBattleText();
    this.input.keyboard?.on("keydown-SPACE", () => {
      this.resolveEnemyTurn();
    });
    this.input.keyboard?.on("keydown-UP", () => {
      this.moveCommandSelection(-1);
    });
    this.input.keyboard?.on("keydown-DOWN", () => {
      this.moveCommandSelection(1);
    });
    this.input.keyboard?.on("keydown-ENTER", () => {
      this.confirmCommand();
    });
    this.bindReturnToField();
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

  private moveCommandSelection(direction: number): void {
    if (!this.isCommandMenuActive()) {
      return;
    }

    this.selectedCommandIndex =
      (this.selectedCommandIndex + direction + PLAYER_COMMANDS.length) %
      PLAYER_COMMANDS.length;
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

    this.resolvePlayerCommand(command);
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
      skill: command === "Skill" ? this.guardBreakSkill : this.attackSkill,
      hitRoll: rolls.hitRoll,
      criticalRoll: rolls.criticalRoll,
      damageRoll: rolls.damageRoll,
    });

    this.battleState = advanceTurn(
      applyBattleActionResult(this.battleState, result),
    );
    this.selectedCommandIndex = 0;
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
    this.redrawBattleText();
  }

  private isCommandMenuActive(): boolean {
    if (!this.battleState) {
      return false;
    }

    if (getBattleResult(this.battleState) !== "in_progress") {
      return false;
    }

    const activeActor = getActiveActor(this.battleState);

    return activeActor?.kind === "player";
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
    const commandMenu = this.isCommandMenuActive()
      ? [
          "Commands:",
          ...PLAYER_COMMANDS.map((command, index) =>
            index === this.selectedCommandIndex ? `> ${command}` : `  ${command}`,
          ),
          "",
          "UP/DOWN select, ENTER confirm",
        ]
      : [];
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
      ...commandMenu,
      battleResult === "in_progress"
        ? this.isCommandMenuActive()
          ? "Choose a command"
          : "Press SPACE to resolve enemy action"
        : "Battle ended",
      "Press ESC to return field",
    ]);
  }

  private bindReturnToField(): void {
    this.input.keyboard?.once("keydown-ESC", () => {
      this.scene.start(SceneKeys.Field);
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
