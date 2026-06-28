import type { BattleActor } from "./BattleActor";
import type { BattleActionResult } from "./BattleResolver";
import { calculateTurnOrder } from "./BattleFormula";

export interface BattleState {
  actors: BattleActor[];
  turnOrderActorIds: string[];
  turnIndex: number;
  messages: string[];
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
  return state.actors.find((actor) => actor.id === actorId);
}

export function applyBattleActionResult(
  state: BattleState,
  result: BattleActionResult,
): BattleState {
  return {
    ...state,
    actors: state.actors.map((actor) =>
      actor.id === result.defenderAfter.id
        ? cloneBattleActor(result.defenderAfter)
        : cloneBattleActor(actor),
    ),
    messages: [...state.messages, ...result.messages],
  };
}

export function advanceTurn(state: BattleState): BattleState {
  if (state.turnOrderActorIds.length === 0) {
    return {
      ...state,
      actors: state.actors.map(cloneBattleActor),
      messages: [...state.messages],
    };
  }

  return {
    ...state,
    actors: state.actors.map(cloneBattleActor),
    turnIndex: (state.turnIndex + 1) % state.turnOrderActorIds.length,
    messages: [...state.messages],
  };
}

function cloneBattleActor(actor: BattleActor): BattleActor {
  return {
    ...actor,
    stats: { ...actor.stats },
    skillIds: [...actor.skillIds],
  };
}
