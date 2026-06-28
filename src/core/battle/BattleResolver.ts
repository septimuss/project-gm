import type { SkillData } from "../../data/types/SkillData";
import type { BattleActor } from "./BattleActor";
import {
  calculateCriticalChance,
  calculateHitChance,
  calculatePhysicalDamage,
  isCritical,
  isHit,
} from "./BattleFormula";

export type BattleActionOutcome = "hit" | "miss";

export interface BattleActionInput {
  attacker: BattleActor;
  defender: BattleActor;
  skill: SkillData;
  hitRoll: number;
  criticalRoll: number;
  damageRoll: number;
}

export interface BattleActionResult {
  outcome: BattleActionOutcome;
  attacker: BattleActor;
  defenderBefore: BattleActor;
  defenderAfter: BattleActor;
  skill: SkillData;
  hitChance: number;
  criticalChance: number;
  isCritical: boolean;
  damage: number;
  messages: string[];
}

function cloneBattleActor(actor: BattleActor): BattleActor {
  return {
    ...actor,
    stats: { ...actor.stats },
    skillIds: [...actor.skillIds],
  };
}

export function resolveBattleAction(
  input: BattleActionInput,
): BattleActionResult {
  const attacker = cloneBattleActor(input.attacker);
  const defenderBefore = cloneBattleActor(input.defender);
  const hitChance = calculateHitChance(input.attacker, input.defender);
  const criticalChance = calculateCriticalChance(input.attacker);

  if (!isHit(hitChance, input.hitRoll)) {
    return {
      outcome: "miss",
      attacker,
      defenderBefore,
      defenderAfter: cloneBattleActor(defenderBefore),
      skill: input.skill,
      hitChance,
      criticalChance,
      isCritical: false,
      damage: 0,
      messages: [
        `${input.attacker.name} used ${input.skill.name}, but ${input.defender.name} evaded it.`,
      ],
    };
  }

  const critical = isCritical(criticalChance, input.criticalRoll);
  const damage = calculatePhysicalDamage({
    attacker: input.attacker,
    defender: input.defender,
    skillPower: input.skill.power ?? 100,
    damageRoll: input.damageRoll,
    isCritical: critical,
  });
  const defenderAfter = {
    ...defenderBefore,
    currentHp: Math.max(0, defenderBefore.currentHp - damage),
  };
  const messages = [
    `${input.attacker.name} used ${input.skill.name}.`,
    `${input.defender.name} took ${damage} damage.`,
  ];

  if (critical) {
    messages.push("Critical hit!");
  }

  return {
    outcome: "hit",
    attacker,
    defenderBefore,
    defenderAfter,
    skill: input.skill,
    hitChance,
    criticalChance,
    isCritical: critical,
    damage,
    messages,
  };
}
