export type BattleEffectId = string;

export type BattleEffectCategory = "buff" | "debuff" | "status";

export type BattleEffectStackPolicy = "refresh";

export interface BattleEffectStatModifiers {
  atkPercent?: number;
  defPercent?: number;
}

export interface BattleEffectPeriodicBehavior {
  kind: "max_hp_percent_damage";
  percent: number;
}

export interface BattleEffectData {
  id: BattleEffectId;
  name: string;
  description: string;
  category: BattleEffectCategory;
  defaultDurationTurns: number;
  stackPolicy: BattleEffectStackPolicy;
  iconTextureKey?: string;
  statModifiers?: BattleEffectStatModifiers;
  startOfTurn?: BattleEffectPeriodicBehavior;
}

export interface ActiveBattleEffect {
  effectId: BattleEffectId;
  sourceActorId: string;
  remainingTurns: number;
}
