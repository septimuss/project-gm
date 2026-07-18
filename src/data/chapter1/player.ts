import type { PlayerData } from "../types/PlayerData";

export const chapter1Players: PlayerData[] = [
  {
    id: "PLAYER_01",
    name: "Test Hero",
    level: 1,
    stats: {
      maxHp: 36,
      maxSp: 8,
      str: 8,
      vit: 7,
      dex: 6,
      int: 5,
      atk: 10,
      def: 5,
      cri: 5,
    },
    skillIds: ["S_00", "S_01", "S_03", "S_04", "S_05", "S_06", "S_07"],
    battleSpriteKey: "battle_actor_player_01",
  },
  {
    id: "PLAYER_02",
    name: "Test Cleric",
    level: 1,
    stats: {
      maxHp: 30,
      maxSp: 14,
      str: 5,
      vit: 6,
      dex: 5,
      int: 8,
      atk: 7,
      def: 4,
      cri: 4,
    },
    skillIds: ["S_00", "S_02", "S_05"],
    battleSpriteKey: "battle_actor_player_02",
  },
  {
    id: "PLAYER_03",
    name: "Test Guard",
    level: 1,
    stats: {
      maxHp: 44,
      maxSp: 6,
      str: 7,
      vit: 10,
      dex: 4,
      int: 4,
      atk: 8,
      def: 8,
      cri: 3,
    },
    skillIds: ["S_00", "S_01"],
    battleSpriteKey: "battle_actor_player_03",
  },
];

export const chapter1Player: PlayerData = chapter1Players[0];
