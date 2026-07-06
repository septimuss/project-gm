import {
  getSkillData,
  requireMonsterData,
  requireSkillData,
} from "../../data/DataRegistry";
import type {
  MonsterAiEntry,
  MonsterDataId,
} from "../../data/types/MonsterData";
import type { SkillData } from "../../data/types/SkillData";
import type { BattleActor } from "./BattleActor";
import { canActorUseSkill } from "./BattleActionExecutor";
import { getSelectableTargetsForSkill } from "./BattleTargeting";
import type { BattleState } from "./BattleState";

export interface EnemyBattleActionPlan {
  skill: SkillData;
  target: BattleActor;
}

export interface ChooseEnemyBattleActionInput {
  state: BattleState;
  actor: BattleActor;
}

export function chooseEnemyBattleAction(
  input: ChooseEnemyBattleActionInput,
): EnemyBattleActionPlan | undefined {
  if (
    (input.actor.kind === "monster" || input.actor.kind === "boss") &&
    input.actor.dataId
  ) {
    return chooseMonsterAiPatternAction(input, input.actor.dataId);
  }

  const skills = input.actor.skillIds.map((skillId) =>
    requireSkillData(skillId),
  );
  const selectedSkill =
    skills.find(
      (skill) =>
        skill.effectKind === "damage" && canActorUseSkill(input.actor, skill),
    ) ?? getFallbackAttackSkill(input.actor);

  if (!selectedSkill) {
    return undefined;
  }

  const target = getSelectableTargetsForSkill(
    input.state,
    input.actor,
    selectedSkill,
  )[0];

  if (!target) {
    return undefined;
  }

  return {
    skill: selectedSkill,
    target,
  };
}

function chooseMonsterAiPatternAction(
  input: ChooseEnemyBattleActionInput,
  monsterDataId: MonsterDataId,
): EnemyBattleActionPlan | undefined {
  const monsterData = requireMonsterData(monsterDataId);
  const selectedEntry = selectWeightedAiEntry(monsterData.aiPattern);
  const selectedSkill = selectedEntry
    ? getSkillForAiEntry(selectedEntry)
    : undefined;

  return (
    getActionPlanForSkill(input, selectedSkill) ??
    getActionPlanForSkill(input, getFallbackAttackSkill(input.actor))
  );
}

function selectWeightedAiEntry(
  aiPattern: MonsterAiEntry[],
): MonsterAiEntry | undefined {
  const validEntries = aiPattern.filter((entry) => entry.rate > 0);
  const totalRate = validEntries.reduce((total, entry) => total + entry.rate, 0);

  if (totalRate <= 0) {
    return undefined;
  }

  let roll = Math.random() * totalRate;

  return validEntries.find((entry) => {
    if (roll < entry.rate) {
      return true;
    }

    roll -= entry.rate;
    return false;
  });
}

function getSkillForAiEntry(entry: MonsterAiEntry): SkillData | undefined {
  if (entry.action === "attack") {
    return getSkillData("S_00");
  }

  return entry.skillId ? getSkillData(entry.skillId) : undefined;
}

function getActionPlanForSkill(
  input: ChooseEnemyBattleActionInput,
  skill: SkillData | undefined,
): EnemyBattleActionPlan | undefined {
  if (!skill || !canActorUseSkill(input.actor, skill)) {
    return undefined;
  }

  const target = getSelectableTargetsForSkill(
    input.state,
    input.actor,
    skill,
  )[0];

  if (!target) {
    return undefined;
  }

  return {
    skill,
    target,
  };
}

function getFallbackAttackSkill(actor: BattleActor): SkillData | undefined {
  const attackSkill = getSkillData("S_00");

  return canActorUseSkill(actor, attackSkill) ? attackSkill : undefined;
}
