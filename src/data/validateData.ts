import { chapter1Monsters, chapter1Player, chapter1Skills } from "./chapter1";
import type { MonsterData } from "./types/MonsterData";
import type { PlayerData } from "./types/PlayerData";
import type { SkillData } from "./types/SkillData";
import type { SkillId } from "./types/ids";

export function validateChapter1Data(): string[] {
  const errors: string[] = [];
  const skillIds = collectUniqueSkillIds(chapter1Skills, errors);

  collectUniqueMonsterIds(chapter1Monsters, errors);
  validatePlayerSkillReferences(chapter1Player, skillIds, errors);
  validateMonsterSkillReferences(chapter1Monsters, skillIds, errors);
  validateMonsterAiPatterns(chapter1Monsters, skillIds, errors);

  return errors;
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
): void {
  const monsterIds = new Set<string>();

  for (const monster of monsters) {
    if (monsterIds.has(monster.id)) {
      errors.push(`Duplicate monster id: ${monster.id}`);
      continue;
    }

    monsterIds.add(monster.id);
  }
}

function validatePlayerSkillReferences(
  player: PlayerData,
  skillIds: Set<SkillId>,
  errors: string[],
): void {
  for (const skillId of player.skillIds) {
    if (!skillIds.has(skillId)) {
      errors.push(`${player.id} references missing skill id: ${skillId}`);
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
