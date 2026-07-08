import type { BattleStats } from "../../core/battle/BattleStats";
import type { BossId, ItemId, MonsterId, SkillId } from "./ids";

export type MonsterDataId = MonsterId | BossId;

export interface MonsterDropEntry {
  itemId: ItemId;
  rate: number;
}

export interface MonsterAiEntry {
  action: "attack" | "skill";
  skillId?: SkillId;
  rate: number;
}

export interface MonsterData {
  id: MonsterDataId;
  name: string;
  level: number;
  stats: BattleStats;
  skillIds: SkillId[];
  drops: MonsterDropEntry[];
  aiPattern: MonsterAiEntry[];
  effectKey: string;
  battleSpriteKey?: string;
}
