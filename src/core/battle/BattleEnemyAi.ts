import { requireSkillData } from "../../data/DataRegistry";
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

function getFallbackAttackSkill(actor: BattleActor): SkillData | undefined {
  const attackSkill = requireSkillData("S_00");

  return canActorUseSkill(actor, attackSkill) ? attackSkill : undefined;
}
