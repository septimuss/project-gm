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
  currentHp?: number;
  currentSp?: number;
  battleSpriteKey?: string;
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
    activeEffects: [],
    skillIds: [...monsterData.skillIds],
    battleSpriteKey: monsterData.battleSpriteKey,
  };
}

export function createPlayerBattleActor(input: CreateBattleActorInput): BattleActor {
  return {
    id: input.id,
    kind: "player",
    name: input.name,
    level: input.level,
    stats: { ...input.stats },
    currentHp: clamp(input.currentHp ?? input.stats.maxHp, 0, input.stats.maxHp),
    currentSp: clamp(input.currentSp ?? input.stats.maxSp, 0, input.stats.maxSp),
    isGuarding: false,
    activeEffects: [],
    skillIds: [...input.skillIds],
    battleSpriteKey: input.battleSpriteKey,
  };
}

export function createSummonBattleActor(input: CreateBattleActorInput): BattleActor {
  return {
    id: input.id,
    kind: "summon",
    name: input.name,
    level: input.level,
    stats: { ...input.stats },
    currentHp: clamp(input.currentHp ?? input.stats.maxHp, 0, input.stats.maxHp),
    currentSp: clamp(input.currentSp ?? input.stats.maxSp, 0, input.stats.maxSp),
    isGuarding: false,
    activeEffects: [],
    skillIds: [...input.skillIds],
    battleSpriteKey: input.battleSpriteKey,
  };
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}
