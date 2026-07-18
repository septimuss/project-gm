import type { BattleActor } from "./BattleActor";
import type { BattleActionResult } from "./BattleResolver";
import { calculateTurnOrder } from "./BattleFormula";
import type { BattleActionFeedback } from "./BattleResolver";
import {
  clearBattleActorEffects,
  completeBattleActorEffectTurn,
  resolveStartOfTurnBattleEffects,
} from "./BattleEffects";
import { requireBattleEffectData } from "../../data/DataRegistry";

export type BattleResult = "in_progress" | "victory" | "defeat";

export interface BattleState {
  actors: BattleActor[];
  turnOrderActorIds: string[];
  turnIndex: number;
  messages: string[];
}

export interface CompleteBattleTurnResult {
  state: BattleState;
  feedbacks: BattleActionFeedback[];
}

export function createBattleState(actors: BattleActor[]): BattleState {
  const copiedActors = actors.map(cloneBattleActor);
  const turnOrderActorIds = calculateTurnOrder(copiedActors).map(
    (actor) => actor.id,
  );

  return {
    actors: copiedActors,
    turnOrderActorIds,
    turnIndex: 0,
    messages: [],
  };
}

export function getActiveActor(state: BattleState): BattleActor | undefined {
  const actorId = state.turnOrderActorIds[state.turnIndex];

  return actorId ? getActorById(state, actorId) : undefined;
}

export function getActorById(
  state: BattleState,
  actorId: string,
): BattleActor | undefined {
  const actor = state.actors.find((entry) => entry.id === actorId);

  return actor ? cloneBattleActor(actor) : undefined;
}

export function isActorDefeated(actor: BattleActor): boolean {
  return actor.currentHp <= 0;
}

export function getBattleResult(state: BattleState): BattleResult {
  const allies = getLivingAllies(state);
  const enemies = getLivingEnemies(state);
  const hasAllies = state.actors.some(isAlly);
  const hasEnemies = state.actors.some(isEnemy);

  if (hasEnemies && enemies.length === 0) {
    return "victory";
  }

  if (hasAllies && allies.length === 0) {
    return "defeat";
  }

  return "in_progress";
}

export function getLivingActors(state: BattleState): BattleActor[] {
  return state.actors
    .filter((actor) => !isActorDefeated(actor))
    .map(cloneBattleActor);
}

export function getLivingEnemies(state: BattleState): BattleActor[] {
  return state.actors
    .filter((actor) => isEnemy(actor) && !isActorDefeated(actor))
    .map(cloneBattleActor);
}

export function getLivingAllies(state: BattleState): BattleActor[] {
  return state.actors
    .filter((actor) => isAlly(actor) && !isActorDefeated(actor))
    .map(cloneBattleActor);
}

export function applyBattleActionResult(
  state: BattleState,
  result: BattleActionResult,
): BattleState {
  const updatedActorsById = new Map<string, BattleActor>();

  updatedActorsById.set(result.attackerAfter.id, result.attackerAfter);

  if (result.defenderAfter.id === result.attackerAfter.id) {
    updatedActorsById.set(result.defenderAfter.id, {
      ...result.defenderAfter,
      currentSp: result.attackerAfter.currentSp,
      isGuarding: result.attackerAfter.isGuarding,
    });
  } else {
    updatedActorsById.set(result.defenderAfter.id, result.defenderAfter);
  }

  return {
    ...state,
    actors: state.actors.map((actor) => {
      const updatedActor = updatedActorsById.get(actor.id);

      return cloneBattleActor(updatedActor ?? actor);
    }),
    messages: [...state.messages, ...result.messages],
  };
}

export function updateBattleActor(
  state: BattleState,
  updatedActor: BattleActor,
  messages: string[] = [],
): BattleState {
  return {
    ...state,
    actors: state.actors.map((actor) =>
      actor.id === updatedActor.id
        ? cloneBattleActor(updatedActor)
        : cloneBattleActor(actor),
    ),
    messages: [...state.messages, ...messages],
  };
}

export function advanceTurn(state: BattleState): BattleState {
  const battleResult = getBattleResult(state);
  const turnOrderLength = state.turnOrderActorIds.length;

  if (battleResult !== "in_progress" || turnOrderLength === 0) {
    return cloneBattleState(state);
  }

  for (let offset = 1; offset <= turnOrderLength; offset += 1) {
    const nextTurnIndex = (state.turnIndex + offset) % turnOrderLength;
    const actorId = state.turnOrderActorIds[nextTurnIndex];
    const actor = state.actors.find((entry) => entry.id === actorId);

    if (actor && !isActorDefeated(actor)) {
      return {
        ...state,
        actors: state.actors.map(cloneBattleActor),
        turnIndex: nextTurnIndex,
        messages: [...state.messages],
      };
    }
  }

  return cloneBattleState(state);
}

export function completeBattleTurn(
  state: BattleState,
): CompleteBattleTurnResult {
  if (getBattleResult(state) !== "in_progress") {
    return { state: clearAllBattleEffects(state), feedbacks: [] };
  }

  const completedActor = getActiveActor(state);
  let nextState = cloneBattleState(state);

  if (completedActor && !isActorDefeated(completedActor)) {
    const turnEnd = completeBattleActorEffectTurn(completedActor);
    const expirationMessages = turnEnd.expiredEffectIds.map((effectId) =>
      `${requireBattleEffectData(effectId).name} expired from ${completedActor.name}.`,
    );
    nextState = updateBattleActor(nextState, turnEnd.actor, expirationMessages);
  }

  nextState = advanceTurn(nextState);
  const feedbacks: BattleActionFeedback[] = [];
  const maximumTransitions = Math.max(1, nextState.turnOrderActorIds.length);

  for (
    let transitionCount = 0;
    transitionCount < maximumTransitions;
    transitionCount += 1
  ) {
    if (getBattleResult(nextState) !== "in_progress") {
      return { state: clearAllBattleEffects(nextState), feedbacks };
    }

    const activeActor = getActiveActor(nextState);

    if (!activeActor) {
      return { state: clearAllBattleEffects(nextState), feedbacks };
    }

    const startOfTurn = resolveStartOfTurnBattleEffects(activeActor);
    nextState = updateBattleActor(
      nextState,
      startOfTurn.actor,
      startOfTurn.messages,
    );
    feedbacks.push(...startOfTurn.feedbacks);

    if (getBattleResult(nextState) !== "in_progress") {
      return { state: clearAllBattleEffects(nextState), feedbacks };
    }

    if (!isActorDefeated(startOfTurn.actor)) {
      return { state: nextState, feedbacks };
    }

    nextState = advanceTurn(nextState);
  }

  return { state: clearAllBattleEffects(nextState), feedbacks };
}

export function clearAllBattleEffects(state: BattleState): BattleState {
  return {
    ...cloneBattleState(state),
    actors: state.actors.map(clearBattleActorEffects),
  };
}

function cloneBattleState(state: BattleState): BattleState {
  return {
    ...state,
    actors: state.actors.map(cloneBattleActor),
    turnOrderActorIds: [...state.turnOrderActorIds],
    messages: [...state.messages],
  };
}

function cloneBattleActor(actor: BattleActor): BattleActor {
  return {
    ...actor,
    stats: { ...actor.stats },
    skillIds: [...actor.skillIds],
    activeEffects: actor.activeEffects.map((effect) => ({ ...effect })),
  };
}

function isAlly(actor: BattleActor): boolean {
  return actor.kind === "player" || actor.kind === "summon";
}

function isEnemy(actor: BattleActor): boolean {
  return actor.kind === "monster" || actor.kind === "boss";
}
