import { requirePlayerData } from "../data/DataRegistry";
import { clearFieldRuntimeStates } from "./FieldRuntimeStore";
import { resetPlayerRuntimeState } from "./PlayerRuntimeStore";

export function resetVerticalSliceRuntime(): void {
  const playerData = requirePlayerData("PLAYER_01");

  clearFieldRuntimeStates();
  resetPlayerRuntimeState(playerData);
}
