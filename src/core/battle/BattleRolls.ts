export interface BattleRolls {
  hitRoll: number;
  criticalRoll: number;
  damageRoll: number;
}

export function rollPercent(): number {
  return Math.floor(Math.random() * 100) + 1;
}

export function createRandomBattleRolls(): BattleRolls {
  return {
    hitRoll: rollPercent(),
    criticalRoll: rollPercent(),
    damageRoll: rollPercent(),
  };
}
