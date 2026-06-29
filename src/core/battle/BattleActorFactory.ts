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

export interface CreateMonsterBattleActorOptions {
  id?: string;
  name?: string;
}

export function createMonsterBattleActor(
  monsterData: MonsterData,
  options: CreateMonsterBattleActorOptions = {},
): BattleActor {
  return {
    id: options.id ?? monsterData.id,
    dataId: monsterData.id,
    kind: monsterData.id.startsWith("BOSS_") ? "boss" : "monster",
    name: options.name ?? monsterData.name,
    level: monsterData.level,
    stats: { ...monsterData.stats },
    currentHp: monsterData.stats.maxHp,
    currentSp: monsterData.stats.maxSp,
    isGuarding: false,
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
    isGuarding: false,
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
    isGuarding: false,
    skillIds: [...input.skillIds],
  };
}
