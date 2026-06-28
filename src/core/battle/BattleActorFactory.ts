import type { MonsterData } from "../../data/types/MonsterData";
import type { SkillId } from "../../data/types/ids";
import type { BattleActor } from "./BattleActor";
import type { BattleStats } from "./BattleStats";

export interface CreateBattleActorInput {
  id: string;
  name: string;
  level: number;
  stats: BattleStats;
  skillIds: SkillId[];
}

export function createMonsterBattleActor(monsterData: MonsterData): BattleActor {
  return {
    id: monsterData.id,
    dataId: monsterData.id,
    kind: monsterData.id.startsWith("BOSS_") ? "boss" : "monster",
    name: monsterData.name,
    level: monsterData.level,
    stats: { ...monsterData.stats },
    currentHp: monsterData.stats.maxHp,
    currentSp: monsterData.stats.maxSp,
    skillIds: [...monsterData.skillIds],
  };
}

export function createPlayerBattleActor(input: CreateBattleActorInput): BattleActor {
  return {
    id: input.id,
    kind: "player",
    name: input.name,
    level: input.level,
    stats: { ...input.stats },
    currentHp: input.stats.maxHp,
    currentSp: input.stats.maxSp,
    skillIds: [...input.skillIds],
  };
}

export function createSummonBattleActor(input: CreateBattleActorInput): BattleActor {
  return {
    id: input.id,
    kind: "summon",
    name: input.name,
    level: input.level,
    stats: { ...input.stats },
    currentHp: input.stats.maxHp,
    currentSp: input.stats.maxSp,
    skillIds: [...input.skillIds],
  };
}
