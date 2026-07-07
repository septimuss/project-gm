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

export type BattleActionFeedbackKind =
  | "damage"
  | "heal"
  | "miss"
  | "critical"
  | "guard"
  | "no_effect";

export interface BattleActionFeedback {
  kind: BattleActionFeedbackKind;
  targetActorId: string;
  value?: number;
  isCritical?: boolean;
}

export interface BattleActionInput {
  attacker: BattleActor;
  defender: BattleActor;
  skill: SkillData;
  hitRoll: number;
  criticalRoll: number;
  damageRoll: number;
  spCostOverride?: number;
}

export interface BattleActionResult {
  outcome: BattleActionOutcome;
  attacker: BattleActor;
  attackerAfter: BattleActor;
  defenderBefore: BattleActor;
  defenderAfter: BattleActor;
  skill: SkillData;
  hitChance: number;
  criticalChance: number;
  isCritical: boolean;
  damage: number;
  messages: string[];
  feedbacks: BattleActionFeedback[];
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
  const spCost = input.spCostOverride ?? input.skill.spCost;
  const attackerAfter = {
    ...attacker,
    currentSp: Math.max(0, attacker.currentSp - spCost),
    isGuarding: false,
  };
  const defenderBefore = cloneBattleActor(input.defender);

  if (input.skill.effectKind === "heal") {
    const healAmount = Math.max(0, input.skill.power ?? 0);
    const recoveredHp = Math.min(
      healAmount,
      defenderBefore.stats.maxHp - defenderBefore.currentHp,
    );
    const defenderAfter = {
      ...defenderBefore,
      currentHp: Math.min(
        defenderBefore.stats.maxHp,
        defenderBefore.currentHp + healAmount,
      ),
    };

    return {
      outcome: "hit",
      attacker,
      attackerAfter,
      defenderBefore,
      defenderAfter,
      skill: input.skill,
      hitChance: 100,
      criticalChance: 0,
      isCritical: false,
      damage: 0,
      messages: [
        `${attacker.name} used ${input.skill.name}.`,
        `${defenderBefore.name} recovered ${recoveredHp} HP.`,
      ],
      feedbacks: [
        {
          kind: "heal",
          targetActorId: defenderBefore.id,
          value: recoveredHp,
        },
      ],
    };
  }

  if (input.skill.effectKind !== "damage") {
    return {
      outcome: "hit",
      attacker,
      attackerAfter,
      defenderBefore,
      defenderAfter: cloneBattleActor(defenderBefore),
      skill: input.skill,
      hitChance: 100,
      criticalChance: 0,
      isCritical: false,
      damage: 0,
      messages: [
        `${attacker.name} used ${input.skill.name}, but nothing happened.`,
      ],
      feedbacks: [
        {
          kind: "no_effect",
          targetActorId: defenderBefore.id,
        },
      ],
    };
  }

  const hitChance = calculateHitChance(input.attacker, input.defender);
  const criticalChance = calculateCriticalChance(input.attacker);

  if (!isHit(hitChance, input.hitRoll)) {
    return {
      outcome: "miss",
      attacker,
      attackerAfter,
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
      feedbacks: [
        {
          kind: "miss",
          targetActorId: defenderBefore.id,
        },
      ],
    };
  }

  const critical = isCritical(criticalChance, input.criticalRoll);
  const baseDamage = calculatePhysicalDamage({
    attacker: input.attacker,
    defender: input.defender,
    skillPower: input.skill.power ?? 100,
    damageRoll: input.damageRoll,
    isCritical: critical,
  });
  const damage = defenderBefore.isGuarding
    ? Math.max(1, Math.floor(baseDamage * 0.5))
    : baseDamage;
  const defenderAfter = {
    ...defenderBefore,
    currentHp: Math.max(0, defenderBefore.currentHp - damage),
    isGuarding: false,
  };
  const messages = [`${input.attacker.name} used ${input.skill.name}.`];

  if (defenderBefore.isGuarding) {
    messages.push(`${defenderBefore.name} guarded the attack.`);
  }

  messages.push(
    `${input.defender.name} took ${damage} damage.`,
  );

  if (critical) {
    messages.push("Critical hit!");
  }

  const feedbacks: BattleActionFeedback[] = [
    {
      kind: "damage",
      targetActorId: defenderBefore.id,
      value: damage,
      isCritical: critical,
    },
  ];

  if (defenderBefore.isGuarding) {
    feedbacks.push({
      kind: "guard",
      targetActorId: defenderBefore.id,
    });
  }

  return {
    outcome: "hit",
    attacker,
    attackerAfter,
    defenderBefore,
    defenderAfter,
    skill: input.skill,
    hitChance,
    criticalChance,
    isCritical: critical,
    damage,
    messages,
    feedbacks,
  };
}
