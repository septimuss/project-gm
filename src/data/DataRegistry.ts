import {
  chapter1Encounters,
  chapter1BattleEffects,
  chapter1Monsters,
  chapter1Players,
  chapter1Skills,
} from "./chapter1";
import { testFields } from "./field";
import type { EncounterData } from "./types/EncounterData";
import type {
  BattleEffectData,
  BattleEffectId,
} from "./types/BattleEffectData";
import type { FieldDefinition, FieldId } from "./types/FieldData";
import type { MonsterData, MonsterDataId } from "./types/MonsterData";
import type { PlayerData } from "./types/PlayerData";
import type { SkillData } from "./types/SkillData";
import type { PlayerId, SkillId } from "./types/ids";

const skillDataById = new Map<SkillId, SkillData>(
  chapter1Skills.map((skill) => [skill.id, skill]),
);

const battleEffectDataById = new Map<BattleEffectId, BattleEffectData>(
  chapter1BattleEffects.map((effect) => [effect.id, effect]),
);

export function getBattleEffectData(
  id: BattleEffectId,
): BattleEffectData | undefined {
  return battleEffectDataById.get(id);
}

export function requireBattleEffectData(id: BattleEffectId): BattleEffectData {
  const effect = getBattleEffectData(id);

  if (!effect) {
    throw new Error(`Missing battle effect data for id: ${id}`);
  }

  return effect;
}

const monsterDataById = new Map<MonsterDataId, MonsterData>(
  chapter1Monsters.map((monster) => [monster.id, monster]),
);

const playerDataById = new Map<PlayerId, PlayerData>(
  chapter1Players.map((player) => [player.id, player]),
);

const encounterDataById = new Map<string, EncounterData>(
  chapter1Encounters.map((encounter) => [encounter.id, encounter]),
);

const fieldDataById = new Map<FieldId, FieldDefinition>(
  testFields.map((field) => [field.id, field]),
);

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

export function getEncounterData(id: string): EncounterData | undefined {
  return encounterDataById.get(id);
}

export function requireEncounterData(id: string): EncounterData {
  const encounter = getEncounterData(id);

  if (!encounter) {
    throw new Error(`Missing encounter data for id: ${id}`);
  }

  return encounter;
}

export function getFieldData(id: FieldId): FieldDefinition | undefined {
  return fieldDataById.get(id);
}

export function requireFieldData(id: FieldId): FieldDefinition {
  const field = getFieldData(id);

  if (!field) {
    throw new Error(`Missing field data for id: ${id}`);
  }

  return field;
}
