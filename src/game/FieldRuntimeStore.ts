import type {
  FieldDefinition,
  FieldId,
  FieldRuntimeState,
} from "../data/types/FieldData";

const fieldRuntimeStates = new Map<FieldId, FieldRuntimeState>();

export function getOrCreateFieldRuntimeState(
  field: FieldDefinition,
): FieldRuntimeState {
  const existingState = fieldRuntimeStates.get(field.id);

  if (existingState) {
    return existingState;
  }

  return resetFieldRuntimeState(field);
}

export function resetFieldRuntimeState(
  field: FieldDefinition,
): FieldRuntimeState {
  const runtimeState = createInitialFieldRuntimeState(field);

  fieldRuntimeStates.set(field.id, runtimeState);

  return runtimeState;
}

export function clearFieldRuntimeStates(): void {
  fieldRuntimeStates.clear();
}

function createInitialFieldRuntimeState(
  field: FieldDefinition,
): FieldRuntimeState {
  return {
    fieldId: field.id,
    currentPanelId: field.startPanelId,
    selectedTargetPanelId: undefined,
    panelStates: Object.fromEntries(
      field.panels.map((panel) => [
        panel.id,
        {
          revealState: panel.initialRevealState,
          cleared: false,
        },
      ]),
    ),
  };
}
