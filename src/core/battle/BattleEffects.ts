import { requireBattleEffectData } from "../../data/DataRegistry";
import type {
  ActiveBattleEffect,
  BattleEffectData,
  BattleEffectId,
} from "../../data/types/BattleEffectData";
import type { BattleActor } from "./BattleActor";
import type { BattleStats } from "./BattleStats";

export interface BattleEffectTurnEndResult {
  actor: BattleActor;
  expiredEffectIds: BattleEffectId[];
}

export interface BattleEffectPeriodicFeedback {
  kind: "damage";
  targetActorId: string;
  value: number;
}

export interface BattleEffectStartOfTurnResult {
  actor: BattleActor;
  messages: string[];
  feedbacks: BattleEffectPeriodicFeedback[];
}

export function getActiveBattleEffects(
  actor: BattleActor,
): ActiveBattleEffect[] {
  return actor.activeEffects.map((effect) => ({ ...effect }));
}

export function applyBattleEffect(
  actor: BattleActor,
  definition: BattleEffectData,
  sourceActorId: string,
): BattleActor {
  const refreshedEffect: ActiveBattleEffect = {
    effectId: definition.id,
    sourceActorId,
    remainingTurns: definition.defaultDurationTurns,
  };
  const existingIndex = actor.activeEffects.findIndex(
    (effect) => effect.effectId === definition.id,
  );
  const activeEffects = getActiveBattleEffects(actor);

  if (existingIndex >= 0) {
    activeEffects[existingIndex] = refreshedEffect;
  } else {
    activeEffects.push(refreshedEffect);
  }

  return cloneActorWithEffects(actor, activeEffects);
}

export function removeBattleEffect(
  actor: BattleActor,
  effectId: BattleEffectId,
): BattleActor {
  return cloneActorWithEffects(
    actor,
    actor.activeEffects
      .filter((effect) => effect.effectId !== effectId)
      .map((effect) => ({ ...effect })),
  );
}

export function clearBattleActorEffects(actor: BattleActor): BattleActor {
  return cloneActorWithEffects(actor, []);
}

export function completeBattleActorEffectTurn(
  actor: BattleActor,
): BattleEffectTurnEndResult {
  const expiredEffectIds: BattleEffectId[] = [];
  const activeEffects = actor.activeEffects.flatMap((effect) => {
    const remainingTurns = effect.remainingTurns - 1;

    if (remainingTurns <= 0) {
      expiredEffectIds.push(effect.effectId);
      return [];
    }

    return [{ ...effect, remainingTurns }];
  });

  return {
    actor: cloneActorWithEffects(actor, activeEffects),
    expiredEffectIds,
  };
}

export function resolveStartOfTurnBattleEffects(
  actor: BattleActor,
): BattleEffectStartOfTurnResult {
  let currentHp = actor.currentHp;
  const messages: string[] = [];
  const feedbacks: BattleEffectPeriodicFeedback[] = [];

  for (const activeEffect of getOrderedActiveEffects(actor)) {
    if (currentHp <= 0) {
      break;
    }

    const definition = requireBattleEffectData(activeEffect.effectId);
    const periodic = definition.startOfTurn;

    if (!periodic || periodic.kind !== "max_hp_percent_damage") {
      continue;
    }

    const damage = Math.max(
      1,
      Math.floor(actor.stats.maxHp * periodic.percent),
    );
    const appliedDamage = Math.min(currentHp, damage);
    currentHp = Math.max(0, currentHp - damage);
    messages.push(
      `${actor.name} took ${appliedDamage} damage from ${definition.name}.`,
    );
    feedbacks.push({
      kind: "damage",
      targetActorId: actor.id,
      value: appliedDamage,
    });
  }

  return {
    actor: { ...cloneActorWithEffects(actor, actor.activeEffects), currentHp },
    messages,
    feedbacks,
  };
}

export function deriveEffectiveBattleStats(actor: BattleActor): BattleStats {
  const stats: BattleStats = { ...actor.stats };

  for (const activeEffect of getOrderedActiveEffects(actor)) {
    const modifiers =
      requireBattleEffectData(activeEffect.effectId).statModifiers;

    if (modifiers?.atkPercent !== undefined) {
      stats.atk = Math.floor(stats.atk * (1 + modifiers.atkPercent));
    }

    if (modifiers?.defPercent !== undefined) {
      stats.def = Math.floor(stats.def * (1 + modifiers.defPercent));
    }
  }

  for (const key of Object.keys(stats) as (keyof BattleStats)[]) {
    stats[key] = Math.max(0, stats[key]);
  }

  return stats;
}

function getOrderedActiveEffects(actor: BattleActor): ActiveBattleEffect[] {
  return getActiveBattleEffects(actor).sort((a, b) =>
    a.effectId.localeCompare(b.effectId),
  );
}

function cloneActorWithEffects(
  actor: BattleActor,
  activeEffects: ActiveBattleEffect[],
): BattleActor {
  return {
    ...actor,
    stats: { ...actor.stats },
    skillIds: [...actor.skillIds],
    activeEffects: activeEffects.map((effect) => ({ ...effect })),
  };
}
