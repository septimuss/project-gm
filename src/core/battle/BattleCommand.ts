export type BattleCommandId = "attack" | "skill" | "guard" | "escape";

export interface BattleCommandOption {
  id: BattleCommandId;
  label: string;
}

export const PLAYER_BATTLE_COMMANDS: BattleCommandOption[] = [
  { id: "attack", label: "Attack" },
  { id: "skill", label: "Skill" },
  { id: "guard", label: "Guard" },
  { id: "escape", label: "Escape" },
];
