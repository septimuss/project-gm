import type { BattleActor } from "./BattleActor";
import { deriveEffectiveBattleStats } from "./BattleEffects";

export interface CalculatePhysicalDamageInput {
  attacker: BattleActor;
  defender: BattleActor;
  skillPower: number;
  damageRoll: number;
  isCritical: boolean;
}

export function clampPercent(value: number): number {
  return Math.min(100, Math.max(0, value));
}

export function calculateHitChance(
  attacker: BattleActor,
  defender: BattleActor,
): number {
  const attackerStats = deriveEffectiveBattleStats(attacker);
  const defenderStats = deriveEffectiveBattleStats(defender);
  const hitChance = 90 - (defenderStats.dex - attackerStats.dex);

  return Math.min(100, Math.max(5, hitChance));
}

export function isHit(hitChance: number, roll: number): boolean {
  return roll <= hitChance;
}

export function calculateCriticalChance(attacker: BattleActor): number {
  return clampPercent(deriveEffectiveBattleStats(attacker).cri);
}

export function isCritical(criticalChance: number, roll: number): boolean {
  return roll <= criticalChance;
}

export function calculatePhysicalDamage(
  input: CalculatePhysicalDamageInput,
): number {
  const attackerStats = deriveEffectiveBattleStats(input.attacker);
  const defenderStats = deriveEffectiveBattleStats(input.defender);
  const minDamage = Math.floor(attackerStats.atk * 0.85);
  const maxDamage = attackerStats.atk;
  const damageRange = maxDamage - minDamage;
  const rolledDamage = Math.floor(
    minDamage + (damageRange * clampPercent(input.damageRoll)) / 100,
  );
  const poweredDamage = Math.floor((rolledDamage * input.skillPower) / 100);
  let damage = poweredDamage - Math.floor(defenderStats.def / 2);

  if (input.isCritical) {
    damage = Math.floor(damage * 1.5);
  }

  return Math.max(1, damage);
}

export function calculateTurnOrder(actors: BattleActor[]): BattleActor[] {
  return actors
    .map((actor, index) => ({ actor, index }))
    .sort((a, b) => {
      const dexDifference = b.actor.stats.dex - a.actor.stats.dex;

      return dexDifference === 0 ? a.index - b.index : dexDifference;
    })
    .map((entry) => entry.actor);
}
