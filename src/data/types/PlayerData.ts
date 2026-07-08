import type { BattleStats } from "../../core/battle/BattleStats";
import type { PlayerId, SkillId } from "./ids";

export interface PlayerData {
  id: PlayerId;
  name: string;
  level: number;
  stats: BattleStats;
  skillIds: SkillId[];
  battleSpriteKey?: string;
}
