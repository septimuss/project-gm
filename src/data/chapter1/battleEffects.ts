import type { BattleEffectData } from "../types/BattleEffectData";

export const chapter1BattleEffects: BattleEffectData[] = [
  {
    id: "attack_up",
    name: "Attack Up",
    description: "Increases effective ATK by 20%.",
    category: "buff",
    defaultDurationTurns: 3,
    stackPolicy: "refresh",
    statModifiers: { atkPercent: 0.2 },
  },
  {
    id: "defense_down",
    name: "Defense Down",
    description: "Decreases effective DEF by 20%.",
    category: "debuff",
    defaultDurationTurns: 3,
    stackPolicy: "refresh",
    statModifiers: { defPercent: -0.2 },
  },
  {
    id: "poison",
    name: "Poison",
    description: "Deals 5% of maximum HP as damage at turn start.",
    category: "status",
    defaultDurationTurns: 3,
    stackPolicy: "refresh",
    startOfTurn: {
      kind: "max_hp_percent_damage",
      percent: 0.05,
    },
  },
];
