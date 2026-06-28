import Phaser from "phaser";
import { createMonsterBattleActor } from "../core/battle/BattleActorFactory";
import { resolveBattleAction } from "../core/battle/BattleResolver";
import {
  advanceTurn,
  applyBattleActionResult,
  createBattleState,
  getActiveActor,
  getActorById,
  type BattleState,
} from "../core/battle/BattleState";
import { requireMonsterData, requireSkillData } from "../data/DataRegistry";
import type { SkillData } from "../data/types/SkillData";
import { validateChapter1Data } from "../data/validateData";
import { SceneKeys } from "../game/SceneKeys";

export class BattleScene extends Phaser.Scene {
  private battleState?: BattleState;
  private battleText?: Phaser.GameObjects.Text;
  private attackSkill?: SkillData;
  private guardBreakSkill?: SkillData;

  constructor() {
    super(SceneKeys.Battle);
  }

  create(): void {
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

    const slime = createMonsterBattleActor(requireMonsterData("MON_01"));
    const goblin = createMonsterBattleActor(requireMonsterData("MON_02"));
    this.attackSkill = requireSkillData("S_00");
    this.guardBreakSkill = requireSkillData("S_01");
    this.battleState = createBattleState([slime, goblin]);

    this.redrawBattleText();
    this.input.keyboard?.on("keydown-SPACE", () => {
      this.resolveNextAction();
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

  private resolveNextAction(): void {
    if (!this.battleState || !this.attackSkill || !this.guardBreakSkill) {
      return;
    }

    const activeActor = getActiveActor(this.battleState);

    if (!activeActor) {
      return;
    }

    const isGoblinTurn = activeActor.id === "MON_02";
    const defender = getActorById(
      this.battleState,
      isGoblinTurn ? "MON_01" : "MON_02",
    );

    if (!defender) {
      return;
    }

    const result = resolveBattleAction({
      attacker: activeActor,
      defender,
      skill: isGoblinTurn ? this.guardBreakSkill : this.attackSkill,
      hitRoll: isGoblinTurn ? 30 : 40,
      criticalRoll: isGoblinTurn ? 80 : 90,
      damageRoll: 50,
    });

    this.battleState = advanceTurn(
      applyBattleActionResult(this.battleState, result),
    );
    this.redrawBattleText();
  }

  private redrawBattleText(): void {
    if (!this.battleState) {
      return;
    }

    const slime = getActorById(this.battleState, "MON_01");
    const goblin = getActorById(this.battleState, "MON_02");
    const activeActor = getActiveActor(this.battleState);
    const recentMessages = this.battleState.messages.slice(-6);

    this.addBattleText([
      "Battle Test",
      "",
      slime ? `Slime HP: ${slime.currentHp}/${slime.stats.maxHp}` : "Slime HP: ?",
      goblin
        ? `Goblin HP: ${goblin.currentHp}/${goblin.stats.maxHp}`
        : "Goblin HP: ?",
      "",
      `Current turn: ${activeActor?.name ?? "None"}`,
      "",
      "Recent messages:",
      ...(recentMessages.length > 0 ? recentMessages : ["No actions yet."]),
      "",
      "Press SPACE to resolve next action",
      "Press ESC to return field",
    ]);
  }

  private bindReturnToField(): void {
    this.input.keyboard?.once("keydown-ESC", () => {
      this.scene.start(SceneKeys.Field);
    });
  }
}
