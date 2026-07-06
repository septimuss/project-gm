import type { PlayerData } from "../data/types/PlayerData";
import type { PlayerId } from "../data/types/ids";

export interface PlayerRuntimeState {
  playerId: PlayerId;
  currentHp: number;
  currentSp: number;
}

let playerRuntimeState: PlayerRuntimeState | undefined;

export function getOrCreatePlayerRuntimeState(
  playerData: PlayerData,
): PlayerRuntimeState {
  if (playerRuntimeState) {
    return playerRuntimeState;
  }

  return resetPlayerRuntimeState(playerData);
}

export function resetPlayerRuntimeState(
  playerData: PlayerData,
): PlayerRuntimeState {
  playerRuntimeState = {
    playerId: playerData.id,
    currentHp: playerData.stats.maxHp,
    currentSp: playerData.stats.maxSp,
  };

  return playerRuntimeState;
}

export function clearPlayerRuntimeState(): void {
  playerRuntimeState = undefined;
}

export function updatePlayerRuntimeState(
  playerData: PlayerData,
  nextState: Partial<Pick<PlayerRuntimeState, "currentHp" | "currentSp">>,
): PlayerRuntimeState {
  const runtimeState = getOrCreatePlayerRuntimeState(playerData);

  playerRuntimeState = {
    ...runtimeState,
    currentHp: clamp(
      nextState.currentHp ?? runtimeState.currentHp,
      0,
      playerData.stats.maxHp,
    ),
    currentSp: clamp(
      nextState.currentSp ?? runtimeState.currentSp,
      0,
      playerData.stats.maxSp,
    ),
  };

  return playerRuntimeState;
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}
