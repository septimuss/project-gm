import type { PlayerData } from "../data/types/PlayerData";
import type { PlayerId } from "../data/types/ids";

export interface PlayerRuntimeState {
  playerId: PlayerId;
  currentHp: number;
  currentSp: number;
}

const playerRuntimeStates = new Map<PlayerId, PlayerRuntimeState>();

export function getOrCreatePlayerRuntimeState(
  playerData: PlayerData,
): PlayerRuntimeState {
  const runtimeState = playerRuntimeStates.get(playerData.id);

  if (runtimeState) {
    return runtimeState;
  }

  return resetPlayerRuntimeState(playerData);
}

export function resetPlayerRuntimeState(
  playerData: PlayerData,
): PlayerRuntimeState {
  const runtimeState = {
    playerId: playerData.id,
    currentHp: playerData.stats.maxHp,
    currentSp: playerData.stats.maxSp,
  };

  playerRuntimeStates.set(playerData.id, runtimeState);

  return runtimeState;
}

export function clearPlayerRuntimeState(): void {
  playerRuntimeStates.clear();
}

export function updatePlayerRuntimeState(
  playerData: PlayerData,
  nextState: Partial<Pick<PlayerRuntimeState, "currentHp" | "currentSp">>,
): PlayerRuntimeState {
  const runtimeState = getOrCreatePlayerRuntimeState(playerData);

  const updatedRuntimeState = {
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

  playerRuntimeStates.set(playerData.id, updatedRuntimeState);

  return updatedRuntimeState;
}

export function getOrCreatePlayerRuntimeStates(
  playerDataList: PlayerData[],
): PlayerRuntimeState[] {
  return playerDataList.map((playerData) =>
    getOrCreatePlayerRuntimeState(playerData),
  );
}

export function resetPlayerRuntimeStates(
  playerDataList: PlayerData[],
): PlayerRuntimeState[] {
  return playerDataList.map((playerData) => resetPlayerRuntimeState(playerData));
}

export function updatePlayerRuntimeStates(
  playerDataList: PlayerData[],
  nextStates: PlayerRuntimeState[],
): PlayerRuntimeState[] {
  return playerDataList.map((playerData, index) =>
    updatePlayerRuntimeState(playerData, nextStates[index] ?? {}),
  );
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}
