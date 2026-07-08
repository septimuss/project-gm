import type { BattleActor } from "../core/battle/BattleActor";

export const BATTLE_ALLY_POSITIONS = [
  { x: 490, y: 126 },
  { x: 530, y: 188 },
  { x: 490, y: 250 },
  { x: 450, y: 188 },
] as const;

export const BATTLE_ENEMY_POSITIONS = [
  { x: 150, y: 126 },
  { x: 110, y: 188 },
  { x: 150, y: 250 },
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
  allyIndex: number,
  enemyIndex: number,
): BattleActorPosition {
  if (actor.kind === "player" || actor.kind === "summon") {
    return BATTLE_ALLY_POSITIONS[
      Math.min(Math.max(allyIndex, 0), BATTLE_ALLY_POSITIONS.length - 1)
    ];
  }

  return BATTLE_ENEMY_POSITIONS[
    Math.min(Math.max(enemyIndex, 0), BATTLE_ENEMY_POSITIONS.length - 1)
  ];
}
