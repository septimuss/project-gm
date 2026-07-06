import type { BattleActor } from "../core/battle/BattleActor";

export const BATTLE_PLAYER_POSITION = {
  x: 160,
  y: 210,
} as const;

export const BATTLE_ENEMY_POSITIONS = [
  { x: 460, y: 126 },
  { x: 500, y: 188 },
  { x: 460, y: 250 },
] as const;

export const BATTLE_ACTOR_PLACEHOLDER_WIDTH = 48;
export const BATTLE_ACTOR_PLACEHOLDER_HEIGHT = 56;

export const BATTLE_TARGET_CURSOR_OFFSET_Y = -42;
export const BATTLE_ACTIVE_MARKER_OFFSET_Y = -32;

export interface BattleActorPosition {
  x: number;
  y: number;
}

export function getBattleActorPosition(
  actor: BattleActor,
  enemyIndex: number,
): BattleActorPosition {
  if (actor.kind === "player" || actor.kind === "summon") {
    return BATTLE_PLAYER_POSITION;
  }

  return BATTLE_ENEMY_POSITIONS[
    Math.min(Math.max(enemyIndex, 0), BATTLE_ENEMY_POSITIONS.length - 1)
  ];
}
