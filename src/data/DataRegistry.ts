import { chapter1Monsters, chapter1Player, chapter1Skills } from "./chapter1";
import type { MonsterData, MonsterDataId } from "./types/MonsterData";
import type { PlayerData } from "./types/PlayerData";
import type { SkillData } from "./types/SkillData";
import type { PlayerId, SkillId } from "./types/ids";

const skillDataById = new Map<SkillId, SkillData>(
  chapter1Skills.map((skill) => [skill.id, skill]),
);

const monsterDataById = new Map<MonsterDataId, MonsterData>(
  chapter1Monsters.map((monster) => [monster.id, monster]),
);

const playerDataById = new Map<PlayerId, PlayerData>([
  [chapter1Player.id, chapter1Player],
]);

export function getSkillData(id: SkillId): SkillData | undefined {
  return skillDataById.get(id);
}

export function requireSkillData(id: SkillId): SkillData {
  const skill = getSkillData(id);

  if (!skill) {
    throw new Error(`Missing skill data for id: ${id}`);
  }

  return skill;
}

export function getMonsterData(id: MonsterDataId): MonsterData | undefined {
  return monsterDataById.get(id);
}

export function requireMonsterData(id: MonsterDataId): MonsterData {
  const monster = getMonsterData(id);

  if (!monster) {
    throw new Error(`Missing monster data for id: ${id}`);
  }

  return monster;
}

export function getPlayerData(id: PlayerId): PlayerData | undefined {
  return playerDataById.get(id);
}

export function requirePlayerData(id: PlayerId): PlayerData {
  const player = getPlayerData(id);

  if (!player) {
    throw new Error(`Missing player data for id: ${id}`);
  }

  return player;
}
