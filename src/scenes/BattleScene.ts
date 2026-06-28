import Phaser from "phaser";
import { createMonsterBattleActor } from "../core/battle/BattleActorFactory";
import { resolveBattleAction } from "../core/battle/BattleResolver";
import { requireMonsterData, requireSkillData } from "../data/DataRegistry";
import { validateChapter1Data } from "../data/validateData";
import { SceneKeys } from "../game/SceneKeys";

export class BattleScene extends Phaser.Scene {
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
    const attack = requireSkillData("S_00");
    const guardBreak = requireSkillData("S_01");
    const goblinAction = resolveBattleAction({
      attacker: goblin,
      defender: slime,
      skill: guardBreak,
      hitRoll: 30,
      criticalRoll: 80,
      damageRoll: 50,
    });
    const slimeAfterGuardBreak = goblinAction.defenderAfter;
    const slimeAction = resolveBattleAction({
      attacker: slimeAfterGuardBreak,
      defender: goblin,
      skill: attack,
      hitRoll: 40,
      criticalRoll: 90,
      damageRoll: 50,
    });

    this.addBattleText([
      "Battle Test",
      "",
      "Goblin action result",
      ...goblinAction.messages,
      `Slime HP: ${goblinAction.defenderBefore.currentHp} -> ${goblinAction.defenderAfter.currentHp}`,
      "",
      "Slime action result",
      ...slimeAction.messages,
      `Goblin HP: ${slimeAction.defenderBefore.currentHp} -> ${slimeAction.defenderAfter.currentHp}`,
      "",
      "Press ESC to return field",
    ]);
    this.bindReturnToField();
  }

  private addBattleText(lines: string[]): void {
    this.add.text(16, 16, lines.join("\n"), {
      fontFamily: "monospace",
      fontSize: "10px",
      color: "#ffffff",
      lineSpacing: 4,
      wordWrap: { width: 288 },
    });
  }

  private bindReturnToField(): void {
    this.input.keyboard?.once("keydown-ESC", () => {
      this.scene.start(SceneKeys.Field);
    });
  }
}
