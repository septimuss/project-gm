import type { SkillData } from "../../data/types/SkillData";
import type { BattleActor } from "./BattleActor";
import {
  getLivingAllies,
  getLivingEnemies,
  type BattleState,
} from "./BattleState";

export function getSelectableTargetsForSkill(
  state: BattleState,
  attacker: BattleActor,
  skill: SkillData,
): BattleActor[] {
  switch (skill.target) {
    case "enemy_one":
    case "enemy_all":
      return getOpposingSideActors(state, attacker);

    case "ally_one":
    case "ally_all":
      return getSameSideActors(state, attacker);

    case "self":
      return [attacker];
  }
}

function getSameSideActors(
  state: BattleState,
  attacker: BattleActor,
): BattleActor[] {
  return isAlly(attacker) ? getLivingAllies(state) : getLivingEnemies(state);
}

function getOpposingSideActors(
  state: BattleState,
  attacker: BattleActor,
): BattleActor[] {
  return isAlly(attacker) ? getLivingEnemies(state) : getLivingAllies(state);
}

function isAlly(actor: BattleActor): boolean {
  return actor.kind === "player" || actor.kind === "summon";
}
