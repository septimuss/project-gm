import type { EncounterData } from "../types/EncounterData";

export const chapter1Encounters: EncounterData[] = [
  {
    id: "ENC_001",
    enemies: [{ monsterId: "MON_02", count: 3 }],
  },
  {
    id: "ENC_002",
    enemies: [
      { monsterId: "MON_01", count: 2 },
      { monsterId: "MON_03", count: 1 },
    ],
  },
  {
    id: "ENC_BOSS_001",
    enemies: [{ monsterId: "BOSS_01", count: 1 }],
  },
];
