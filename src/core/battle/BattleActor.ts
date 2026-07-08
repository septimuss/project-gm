import type { BossId, MonsterId, SkillId } from "../../data/types/ids";
import type { BattleStats } from "./BattleStats";

export type BattleActorKind = "player" | "monster" | "boss" | "summon";

export interface BattleActor {
  id: string;
  kind: BattleActorKind;
  name: string;
  level: number;
  stats: BattleStats;
  currentHp: number;
  currentSp: number;
  isGuarding: boolean;
  skillIds: SkillId[];
  dataId?: MonsterId | BossId;
  battleSpriteKey?: string;
}
