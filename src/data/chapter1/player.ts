import type { PlayerData } from "../types/PlayerData";

export const chapter1Player: PlayerData = {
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
  skillIds: ["S_00", "S_01", "S_02", "S_04", "S_05"],
};
