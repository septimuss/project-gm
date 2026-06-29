import type { SkillData } from "../../data/types/SkillData";
import type { BattleActor } from "./BattleActor";
import {
  getActiveActor,
  getLivingAllies,
  getLivingEnemies,
  type BattleState,
} from "./BattleState";

export function getSelectableTargetsForSkill(
  state: BattleState,
  skill: SkillData,
): BattleActor[] {
  switch (skill.target) {
    case "enemy_one":
    case "enemy_all":
      return getLivingEnemies(state);

    case "ally_one":
    case "ally_all":
      return getLivingAllies(state);

    case "self": {
      const activeActor = getActiveActor(state);

      return activeActor ? [activeActor] : [];
    }
  }
}
