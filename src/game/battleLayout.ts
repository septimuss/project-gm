import type { BattleActor } from "../core/battle/BattleActor";

export type BattleSide = "left" | "right";

export interface BattleSlotLayout {
  id: string;
  side: BattleSide;
  index: number;
  x: number;
  y: number;
  width: number;
  height: number;
}

export const BATTLE_SLOT_SIZE = 120;
export const BATTLE_SLOT_CENTER_X = 60;
export const BATTLE_SLOT_BOTTOM_Y = 120;
export const BATTLE_HP_BAR_OFFSET_Y_FROM_BOTTOM = 20;
export const BATTLE_TARGET_CURSOR_OFFSET_Y_FROM_BOTTOM = 100;
export const BATTLE_ACTOR_SPRITE_OFFSET_Y_FROM_BOTTOM = 24;
export const BATTLE_ACTOR_PLACEHOLDER_WIDTH = 48;
export const BATTLE_ACTOR_PLACEHOLDER_HEIGHT = 56;

export interface BattleActorPosition {
  x: number;
  y: number;
}

export const BATTLE_LEFT_SLOTS: BattleSlotLayout[] = [
  createBattleSlot("left", 0, 0, 0),
  createBattleSlot("left", 1, 120, 0),
  createBattleSlot("left", 2, 0, 120),
  createBattleSlot("left", 3, 120, 120),
  createBattleSlot("left", 4, 0, 240),
  createBattleSlot("left", 5, 120, 240),
];

export const BATTLE_RIGHT_SLOTS: BattleSlotLayout[] = [
  createBattleSlot("right", 0, 400, 0),
  createBattleSlot("right", 1, 520, 0),
  createBattleSlot("right", 2, 400, 120),
  createBattleSlot("right", 3, 520, 120),
  createBattleSlot("right", 4, 400, 240),
  createBattleSlot("right", 5, 520, 240),
];

const BATTLE_ALLY_SLOT_ORDER = [2, 3, 4, 5, 0, 1] as const;
const BATTLE_ENEMY_SLOT_ORDER = [2, 3, 4, 5, 0, 1] as const;

export function getBattleActorSlot(
  actor: BattleActor,
  allyIndex: number,
  enemyIndex: number,
): BattleSlotLayout {
  if (isAllyActor(actor)) {
    return getOrderedSlot(BATTLE_RIGHT_SLOTS, BATTLE_ALLY_SLOT_ORDER, allyIndex);
  }

  return getOrderedSlot(BATTLE_LEFT_SLOTS, BATTLE_ENEMY_SLOT_ORDER, enemyIndex);
}

export function getBattleSlotCenter(slot: BattleSlotLayout): BattleActorPosition {
  return {
    x: slot.x + BATTLE_SLOT_CENTER_X,
    y: slot.y + BATTLE_SLOT_SIZE / 2,
  };
}

export function getBattleSlotBottom(slot: BattleSlotLayout): BattleActorPosition {
  return {
    x: slot.x + BATTLE_SLOT_CENTER_X,
    y: slot.y + BATTLE_SLOT_BOTTOM_Y,
  };
}

export function getBattleActorPosition(
  actor: BattleActor,
  allyIndex: number,
  enemyIndex: number,
): BattleActorPosition {
  const slot = getBattleActorSlot(actor, allyIndex, enemyIndex);
  const bottom = getBattleSlotBottom(slot);

  return {
    x: bottom.x,
    y: bottom.y - BATTLE_ACTOR_SPRITE_OFFSET_Y_FROM_BOTTOM,
  };
}

export function getBattleHpBarPosition(
  slot: BattleSlotLayout,
): BattleActorPosition {
  const bottom = getBattleSlotBottom(slot);

  return {
    x: bottom.x,
    y: bottom.y - BATTLE_HP_BAR_OFFSET_Y_FROM_BOTTOM,
  };
}

export function getBattleTargetCursorPosition(
  slot: BattleSlotLayout,
): BattleActorPosition {
  const bottom = getBattleSlotBottom(slot);

  return {
    x: bottom.x,
    y: bottom.y - BATTLE_TARGET_CURSOR_OFFSET_Y_FROM_BOTTOM,
  };
}

function createBattleSlot(
  side: BattleSide,
  index: number,
  x: number,
  y: number,
): BattleSlotLayout {
  return {
    id: `${side}_${index}`,
    side,
    index,
    x,
    y,
    width: BATTLE_SLOT_SIZE,
    height: BATTLE_SLOT_SIZE,
  };
}

function getOrderedSlot(
  slots: BattleSlotLayout[],
  order: readonly number[],
  actorIndex: number,
): BattleSlotLayout {
  const clampedIndex = Math.min(Math.max(actorIndex, 0), order.length - 1);
  const slotIndex = order[clampedIndex];

  return slots[slotIndex];
}

function isAllyActor(actor: BattleActor): boolean {
  return actor.kind === "player" || actor.kind === "summon";
}
