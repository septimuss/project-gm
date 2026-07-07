import { requirePlayerData } from "../data/DataRegistry";
import { chapter1PartyPlayerIds } from "../data/chapter1";
import { clearFieldRuntimeStates } from "./FieldRuntimeStore";
import { resetPlayerRuntimeStates } from "./PlayerRuntimeStore";

export function resetVerticalSliceRuntime(): void {
  const playerDataList = chapter1PartyPlayerIds.map((playerId) =>
    requirePlayerData(playerId),
  );

  clearFieldRuntimeStates();
  resetPlayerRuntimeStates(playerDataList);
}
