import type { SkillData } from "../../data/types/SkillData";
import type { BattleActor } from "./BattleActor";
import { applyBattleEffect } from "./BattleEffects";
import { requireBattleEffectData } from "../../data/DataRegistry";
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
    activeEffects: actor.activeEffects.map((effect) => ({ ...effect })),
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

  if (
    input.skill.effectKind === "buff" ||
    input.skill.effectKind === "debuff"
  ) {
    const effectId = input.skill.appliedEffectId;

    if (!effectId) {
      return createNoEffectResult(
        attacker,
        attackerAfter,
        defenderBefore,
        input.skill,
      );
    }

    const definition = requireBattleEffectData(effectId);
    const hostile = input.skill.effectKind === "debuff";
    const hitChance = hostile
      ? calculateHitChance(input.attacker, input.defender)
      : 100;

    if (hostile && !isHit(hitChance, input.hitRoll)) {
      return createMissResult(
        attacker,
        attackerAfter,
        defenderBefore,
        input.skill,
        hitChance,
        0,
      );
    }

    const defenderAfter = applyBattleEffect(
      defenderBefore,
      definition,
      attacker.id,
    );

    return {
      outcome: "hit",
      attacker,
      attackerAfter,
      defenderBefore,
      defenderAfter,
      skill: input.skill,
      hitChance,
      criticalChance: 0,
      isCritical: false,
      damage: 0,
      messages: [
        `${attacker.name} used ${input.skill.name}.`,
        `${defenderBefore.name} gained ${definition.name}.`,
      ],
      feedbacks: [],
    };
  }

  if (
    input.skill.effectKind !== "damage" &&
    input.skill.effectKind !== "special"
  ) {
    return createNoEffectResult(
      attacker,
      attackerAfter,
      defenderBefore,
      input.skill,
    );
  }

  const hitChance = calculateHitChance(input.attacker, input.defender);
  const criticalChance = calculateCriticalChance(input.attacker);

  if (!isHit(hitChance, input.hitRoll)) {
    return createMissResult(
      attacker,
      attackerAfter,
      defenderBefore,
      input.skill,
      hitChance,
      criticalChance,
    );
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
  let defenderAfter = {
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

  if (input.skill.appliedEffectId && defenderAfter.currentHp > 0) {
    const definition = requireBattleEffectData(input.skill.appliedEffectId);
    defenderAfter = applyBattleEffect(
      defenderAfter,
      definition,
      attacker.id,
    );
    messages.push(`${defenderBefore.name} gained ${definition.name}.`);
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

function createNoEffectResult(
  attacker: BattleActor,
  attackerAfter: BattleActor,
  defenderBefore: BattleActor,
  skill: SkillData,
): BattleActionResult {
  return {
    outcome: "hit",
    attacker,
    attackerAfter,
    defenderBefore,
    defenderAfter: cloneBattleActor(defenderBefore),
    skill,
    hitChance: 100,
    criticalChance: 0,
    isCritical: false,
    damage: 0,
    messages: [`${attacker.name} used ${skill.name}, but nothing happened.`],
    feedbacks: [{ kind: "no_effect", targetActorId: defenderBefore.id }],
  };
}

function createMissResult(
  attacker: BattleActor,
  attackerAfter: BattleActor,
  defenderBefore: BattleActor,
  skill: SkillData,
  hitChance: number,
  criticalChance: number,
): BattleActionResult {
  return {
    outcome: "miss",
    attacker,
    attackerAfter,
    defenderBefore,
    defenderAfter: cloneBattleActor(defenderBefore),
    skill,
    hitChance,
    criticalChance,
    isCritical: false,
    damage: 0,
    messages: [
      `${attacker.name} used ${skill.name}, but ${defenderBefore.name} evaded it.`,
    ],
    feedbacks: [{ kind: "miss", targetActorId: defenderBefore.id }],
  };
}
