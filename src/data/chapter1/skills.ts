import type { SkillData } from "../types/SkillData";

export const chapter1Skills: SkillData[] = [
  {
    id: "S_00",
    name: "Attack",
    effectKind: "damage",
    spCost: 0,
    target: "enemy_one",
    power: 100,
    effectKey: "attack",
  },
  {
    id: "S_01",
    name: "Guard Break",
    effectKind: "damage",
    spCost: 2,
    target: "enemy_one",
    power: 130,
    effectKey: "guard_break",
  },
  {
    id: "S_02",
    name: "Heal",
    effectKind: "heal",
    spCost: 3,
    target: "ally_one",
    power: 30,
    effectKey: "heal",
  },
  {
    id: "S_03",
    name: "Poison Sting",
    effectKind: "special",
    spCost: 2,
    target: "enemy_one",
    power: 80,
    effectKey: "poison",
  },
];
