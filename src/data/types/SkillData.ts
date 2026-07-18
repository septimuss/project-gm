import type { SkillId } from "./ids";
import type { BattleEffectId } from "./BattleEffectData";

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
  appliedEffectId?: BattleEffectId;
}
