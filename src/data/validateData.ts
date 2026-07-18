import {
  chapter1Encounters,
  chapter1BattleEffects,
  chapter1Monsters,
  chapter1Players,
  chapter1Skills,
} from "./chapter1";
import { fieldLineAssets, fieldTileAssets, testFields } from "./field";
import type { EncounterData } from "./types/EncounterData";
import type {
  BattleEffectData,
  BattleEffectId,
} from "./types/BattleEffectData";
import type { FieldDefinition } from "./types/FieldData";
import type { MonsterData } from "./types/MonsterData";
import type { PlayerData } from "./types/PlayerData";
import type { SkillData } from "./types/SkillData";
import type { SkillId } from "./types/ids";

export function validateChapter1Data(): string[] {
  const errors: string[] = [];
  const skillIds = collectUniqueSkillIds(chapter1Skills, errors);
  const battleEffectIds = collectUniqueBattleEffectIds(
    chapter1BattleEffects,
    errors,
  );
  const monsterIds = collectUniqueMonsterIds(chapter1Monsters, errors);

  validatePlayerSkillReferences(chapter1Players, skillIds, errors);
  validateSkillBattleEffectReferences(chapter1Skills, battleEffectIds, errors);
  validateMonsterSkillReferences(chapter1Monsters, skillIds, errors);
  validateMonsterAiPatterns(chapter1Monsters, skillIds, errors);
  validateEncounters(chapter1Encounters, monsterIds, errors);
  validateFields(testFields, errors);

  return errors;
}

function collectUniqueBattleEffectIds(
  effects: BattleEffectData[],
  errors: string[],
): Set<BattleEffectId> {
  const effectIds = new Set<BattleEffectId>();

  for (const effect of effects) {
    if (effectIds.has(effect.id)) {
      errors.push(`Duplicate battle effect id: ${effect.id}`);
      continue;
    }

    effectIds.add(effect.id);

    if (
      !Number.isInteger(effect.defaultDurationTurns) ||
      effect.defaultDurationTurns <= 0
    ) {
      errors.push(
        `${effect.id} has invalid duration: ${effect.defaultDurationTurns}`,
      );
    }

    if (effect.stackPolicy !== "refresh") {
      errors.push(`${effect.id} has unsupported stack policy: ${effect.stackPolicy}`);
    }

    validatePercent(effect, "atkPercent", effect.statModifiers?.atkPercent, errors);
    validatePercent(effect, "defPercent", effect.statModifiers?.defPercent, errors);
    validatePercent(
      effect,
      "startOfTurn.percent",
      effect.startOfTurn?.percent,
      errors,
      true,
    );
  }

  return effectIds;
}

function validatePercent(
  effect: BattleEffectData,
  field: string,
  value: number | undefined,
  errors: string[],
  mustBePositive = false,
): void {
  if (
    value !== undefined &&
    (!Number.isFinite(value) ||
      value < -1 ||
      value > 1 ||
      (mustBePositive && value <= 0))
  ) {
    errors.push(`${effect.id} has invalid ${field}: ${value}`);
  }
}

function validateSkillBattleEffectReferences(
  skills: SkillData[],
  effectIds: Set<BattleEffectId>,
  errors: string[],
): void {
  for (const skill of skills) {
    if (skill.appliedEffectId && !effectIds.has(skill.appliedEffectId)) {
      errors.push(
        `${skill.id} references missing battle effect id: ${skill.appliedEffectId}`,
      );
    }
  }
}

function collectUniqueSkillIds(
  skills: SkillData[],
  errors: string[],
): Set<SkillId> {
  const skillIds = new Set<SkillId>();

  for (const skill of skills) {
    if (skillIds.has(skill.id)) {
      errors.push(`Duplicate skill id: ${skill.id}`);
      continue;
    }

    skillIds.add(skill.id);
  }

  return skillIds;
}

function collectUniqueMonsterIds(
  monsters: MonsterData[],
  errors: string[],
): Set<string> {
  const monsterIds = new Set<string>();

  for (const monster of monsters) {
    if (monsterIds.has(monster.id)) {
      errors.push(`Duplicate monster id: ${monster.id}`);
      continue;
    }

    monsterIds.add(monster.id);
  }

  return monsterIds;
}

function validateEncounters(
  encounters: EncounterData[],
  monsterIds: Set<string>,
  errors: string[],
): void {
  const encounterIds = new Set<string>();

  for (const encounter of encounters) {
    if (encounterIds.has(encounter.id)) {
      errors.push(`Duplicate encounter id: ${encounter.id}`);
      continue;
    }

    encounterIds.add(encounter.id);

    if (encounter.enemies.length === 0) {
      errors.push(`${encounter.id} must contain at least one enemy entry`);
    }

    for (const enemy of encounter.enemies) {
      if (!monsterIds.has(enemy.monsterId)) {
        errors.push(
          `${encounter.id} references missing monster id: ${enemy.monsterId}`,
        );
      }

      if (
        enemy.count !== undefined &&
        (!Number.isInteger(enemy.count) || enemy.count <= 0)
      ) {
        errors.push(
          `${encounter.id} has invalid enemy count for ${enemy.monsterId}: ${enemy.count}`,
        );
      }
    }
  }
}

function validateFields(fields: FieldDefinition[], errors: string[]): void {
  const fieldIds = new Set<string>();
  const tileAssetIds = new Set(fieldTileAssets.map((asset) => asset.id));
  const lineAssetIds = new Set(fieldLineAssets.map((asset) => asset.id));

  for (const field of fields) {
    if (fieldIds.has(field.id)) {
      errors.push(`Duplicate field id: ${field.id}`);
      continue;
    }

    fieldIds.add(field.id);
    validateField(field, tileAssetIds, lineAssetIds, errors);
  }
}

function validateField(
  field: FieldDefinition,
  tileAssetIds: Set<string>,
  lineAssetIds: Set<string>,
  errors: string[],
): void {
  const panelIds = new Set<string>();
  const panelCoordinates = new Set<string>();

  for (const panel of field.panels) {
    if (panelIds.has(panel.id)) {
      errors.push(`${field.id} has duplicate panel id: ${panel.id}`);
      continue;
    }

    panelIds.add(panel.id);

    if (!isWithinFieldGrid(panel.gridX, panel.gridY, field)) {
      errors.push(`${field.id} panel ${panel.id} is outside the field grid`);
    }

    const coordinateKey = `${panel.gridX},${panel.gridY}`;
    if (panelCoordinates.has(coordinateKey)) {
      errors.push(`${field.id} has multiple panels at ${coordinateKey}`);
    }

    panelCoordinates.add(coordinateKey);

    if (
      (panel.type === "battle" || panel.type === "boss") &&
      !panel.encounterId
    ) {
      errors.push(`${field.id} panel ${panel.id} is missing encounterId`);
    }
  }

  if (!panelIds.has(field.startPanelId)) {
    errors.push(`${field.id} startPanelId does not exist: ${field.startPanelId}`);
  }

  for (const layer of field.tileLayers) {
    for (const tile of layer.tiles) {
      if (!isWithinFieldGrid(tile.gridX, tile.gridY, field)) {
        errors.push(`${field.id} tile layer ${layer.id} has tile outside grid`);
      }

      if (!tileAssetIds.has(tile.tileAssetId)) {
        errors.push(
          `${field.id} tile layer ${layer.id} references missing tile asset: ${tile.tileAssetId}`,
        );
      }
    }
  }

  const lineIds = new Set<string>();

  for (const line of field.lines) {
    if (lineIds.has(line.id)) {
      errors.push(`${field.id} has duplicate line id: ${line.id}`);
      continue;
    }

    lineIds.add(line.id);

    if (!panelIds.has(line.fromPanelId)) {
      errors.push(`${field.id} line ${line.id} has missing fromPanelId`);
    }

    if (!panelIds.has(line.toPanelId)) {
      errors.push(`${field.id} line ${line.id} has missing toPanelId`);
    }

    for (const tile of line.visualTiles) {
      if (!isWithinFieldGrid(tile.gridX, tile.gridY, field)) {
        errors.push(`${field.id} line ${line.id} has visual tile outside grid`);
      }

      if (!lineAssetIds.has(tile.lineAssetId)) {
        errors.push(
          `${field.id} line ${line.id} references missing line asset: ${tile.lineAssetId}`,
        );
      }
    }
  }
}

function isWithinFieldGrid(
  gridX: number,
  gridY: number,
  field: FieldDefinition,
): boolean {
  return (
    gridX >= 0 &&
    gridX < field.width &&
    gridY >= 0 &&
    gridY < field.height
  );
}

function validatePlayerSkillReferences(
  players: PlayerData[],
  skillIds: Set<SkillId>,
  errors: string[],
): void {
  for (const player of players) {
    for (const skillId of player.skillIds) {
      if (!skillIds.has(skillId)) {
        errors.push(`${player.id} references missing skill id: ${skillId}`);
      }
    }
  }
}

function validateMonsterSkillReferences(
  monsters: MonsterData[],
  skillIds: Set<SkillId>,
  errors: string[],
): void {
  for (const monster of monsters) {
    for (const skillId of monster.skillIds) {
      if (!skillIds.has(skillId)) {
        errors.push(`${monster.id} references missing skill id: ${skillId}`);
      }
    }
  }
}

function validateMonsterAiPatterns(
  monsters: MonsterData[],
  skillIds: Set<SkillId>,
  errors: string[],
): void {
  for (const monster of monsters) {
    const rateTotal = monster.aiPattern.reduce(
      (total, entry) => total + entry.rate,
      0,
    );

    if (rateTotal !== 100) {
      errors.push(
        `${monster.id} aiPattern rate total is ${rateTotal}, expected 100`,
      );
    }

    for (const entry of monster.aiPattern) {
      if (entry.action === "skill" && !entry.skillId) {
        errors.push(`${monster.id} aiPattern skill action is missing skillId`);
        continue;
      }

      if (entry.action === "attack" && entry.skillId) {
        errors.push(
          `${monster.id} aiPattern attack action should not have skillId: ${entry.skillId}`,
        );
      }

      if (entry.skillId && !skillIds.has(entry.skillId)) {
        errors.push(
          `${monster.id} aiPattern references missing skill id: ${entry.skillId}`,
        );
      }
    }
  }
}
