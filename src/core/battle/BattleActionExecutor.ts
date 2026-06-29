import type { SkillData } from "../../data/types/SkillData";
import type { BattleActor } from "./BattleActor";
import { createRandomBattleRolls } from "./BattleRolls";
import { resolveBattleAction } from "./BattleResolver";
import {
  advanceTurn,
  applyBattleActionResult,
  getActiveActor,
  updateBattleActor,
  type BattleState,
} from "./BattleState";

export interface ExecuteBattleSkillActionInput {
  state: BattleState;
  defender: BattleActor;
  skill: SkillData;
}

export interface ExecuteBattleSkillActionResult {
  state: BattleState;
  executed: boolean;
  reason?: "missing_attacker" | "insufficient_sp";
}

export interface ExecuteBattleGuardActionResult {
  state: BattleState;
  executed: boolean;
  reason?: "missing_actor";
}

export function canActorUseSkill(
  actor: BattleActor,
  skill?: SkillData,
): boolean {
  return skill ? actor.currentSp >= skill.spCost : false;
}

export function executeBattleSkillAction(
  input: ExecuteBattleSkillActionInput,
): ExecuteBattleSkillActionResult {
  const attacker = getActiveActor(input.state);

  if (!attacker) {
    return {
      state: input.state,
      executed: false,
      reason: "missing_attacker",
    };
  }

  if (!canActorUseSkill(attacker, input.skill)) {
    return {
      state: input.state,
      executed: false,
      reason: "insufficient_sp",
    };
  }

  const rolls = createRandomBattleRolls();
  const result = resolveBattleAction({
    attacker,
    defender: input.defender,
    skill: input.skill,
    hitRoll: rolls.hitRoll,
    criticalRoll: rolls.criticalRoll,
    damageRoll: rolls.damageRoll,
  });

  return {
    state: advanceTurn(applyBattleActionResult(input.state, result)),
    executed: true,
  };
}

export function executeBattleGuardAction(
  state: BattleState,
): ExecuteBattleGuardActionResult {
  const actor = getActiveActor(state);

  if (!actor) {
    return {
      state,
      executed: false,
      reason: "missing_actor",
    };
  }

  const guardedActor = {
    ...actor,
    isGuarding: true,
  };

  return {
    state: advanceTurn(
      updateBattleActor(state, guardedActor, [`${actor.name} is guarding.`]),
    ),
    executed: true,
  };
}
