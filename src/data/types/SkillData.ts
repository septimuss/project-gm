import type { SkillId } from "./ids";

export type SkillTarget =
  | "enemy_one"
  | "enemy_all"
  | "ally_one"
  | "ally_all"
  | "self";

export type SkillEffectKind = "damage" | "heal" | "buff" | "debuff" | "special";

export interface SkillData {
  id: SkillId;
  name: string;
  spCost: number;
  target: SkillTarget;
  effectKind: SkillEffectKind;
  power: number | null;
  effectKey?: string;
}
