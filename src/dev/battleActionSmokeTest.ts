import { createMonsterBattleActor } from "../core/battle/BattleActorFactory";
import { resolveBattleAction } from "../core/battle/BattleResolver";
import { requireMonsterData, requireSkillData } from "../data/DataRegistry";
import { validateChapter1Data } from "../data/validateData";

export function runBattleActionSmokeTest(): void {
  const validationErrors = validateChapter1Data();

  if (validationErrors.length > 0) {
    console.warn("Battle action smoke test skipped.", {
      validationErrors,
    });
    return;
  }

  const slimeData = requireMonsterData("MON_01");
  const goblinData = requireMonsterData("MON_02");
  const attackSkill = requireSkillData("S_00");
  const guardBreakSkill = requireSkillData("S_01");
  const slime = createMonsterBattleActor(slimeData);
  const goblin = createMonsterBattleActor(goblinData);

  const guardBreakResult = resolveBattleAction({
    attacker: goblin,
    defender: slime,
    skill: guardBreakSkill,
    hitRoll: 30,
    criticalRoll: 80,
    damageRoll: 50,
  });
  const slimeAfterGuardBreak = guardBreakResult.defenderAfter;
  const attackResult = resolveBattleAction({
    attacker: slimeAfterGuardBreak,
    defender: goblin,
    skill: attackSkill,
    hitRoll: 40,
    criticalRoll: 90,
    damageRoll: 50,
  });

  console.log("Battle action smoke test result", {
    validationErrors,
    actors: {
      slime,
      goblin,
    },
    actions: {
      guardBreak: guardBreakResult,
      attack: attackResult,
    },
    finalHp: {
      slime: slimeAfterGuardBreak.currentHp,
      goblin: attackResult.defenderAfter.currentHp,
    },
  });
}
