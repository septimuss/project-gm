import type { MonsterDataId } from "./MonsterData";

export interface EncounterEnemyEntry {
  monsterId: MonsterDataId;
  count?: number;
}

export interface EncounterData {
  id: string;
  enemies: EncounterEnemyEntry[];
}
