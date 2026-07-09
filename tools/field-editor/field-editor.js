"use strict";

const FIELD_WIDTH = 10;
const FIELD_HEIGHT = 7;
const FIELD_TILE_SIZE = 48;

const PANEL_TYPES = ["start", "battle", "event", "town", "boss"];
const REVEAL_STATES = ["hidden", "revealed"];
const DIRECTIONS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
const LINE_ASSETS = [
  "field_line_n",
  "field_line_ne",
  "field_line_e",
  "field_line_se",
  "field_line_s",
  "field_line_sw",
  "field_line_w",
  "field_line_nw",
];
const REMOVE_LINE_TILE_VALUE = "__remove_line_tile__";
const MANUAL_LINE_ASSET_OPTIONS = [...LINE_ASSETS, REMOVE_LINE_TILE_VALUE];

const DIRECTION_TO_ASSET = {
  N: "field_line_n",
  NE: "field_line_ne",
  E: "field_line_e",
  SE: "field_line_se",
  S: "field_line_s",
  SW: "field_line_sw",
  W: "field_line_w",
  NW: "field_line_nw",
};

const DEFAULT_FIELD = {
  id: "FIELD_001",
  name: "Test Field 001",
  width: FIELD_WIDTH,
  height: FIELD_HEIGHT,
  tileSize: FIELD_TILE_SIZE,
  startPanelId: "P_START",
  tileLayers: [],
  panels: [
    {
      id: "P_START",
      gridX: 1,
      gridY: 3,
      type: "start",
      initialRevealState: "revealed",
    },
    {
      id: "P_BATTLE_01",
      gridX: 3,
      gridY: 3,
      type: "battle",
      initialRevealState: "hidden",
      encounterId: "ENC_001",
    },
    {
      id: "P_BATTLE_02",
      gridX: 5,
      gridY: 1,
      type: "battle",
      initialRevealState: "hidden",
      encounterId: "ENC_002",
    },
    {
      id: "P_BATTLE_03",
      gridX: 4,
      gridY: 5,
      type: "battle",
      initialRevealState: "hidden",
      encounterId: "ENC_001",
    },
    {
      id: "P_BOSS_01",
      gridX: 8,
      gridY: 3,
      type: "boss",
      initialRevealState: "hidden",
      encounterId: "ENC_BOSS_001",
    },
    {
      id: "P_BATTLE_04",
      gridX: 5,
      gridY: 4,
      type: "battle",
      initialRevealState: "hidden",
      encounterId: "ENC_002",
    },
  ],
  lines: [
    {
      id: "L_START_TO_BATTLE_01",
      fromPanelId: "P_START",
      toPanelId: "P_BATTLE_01",
      direction: "E",
      visualTiles: [{ gridX: 2, gridY: 3, lineAssetId: "field_line_e" }],
    },
    {
      id: "L_BATTLE_01_TO_BATTLE_02",
      fromPanelId: "P_BATTLE_01",
      toPanelId: "P_BATTLE_02",
      direction: "NE",
      visualTiles: [
        { gridX: 3, gridY: 2, lineAssetId: "field_line_n" },
        { gridX: 3, gridY: 1, lineAssetId: "field_line_ne" },
        { gridX: 4, gridY: 1, lineAssetId: "field_line_e" },
      ],
    },
    {
      id: "L_BATTLE_01_TO_BATTLLE_03",
      fromPanelId: "P_BATTLE_01",
      toPanelId: "P_BATTLE_03",
      direction: "E",
      visualTiles: [
        { gridX: 3, gridY: 4, lineAssetId: "field_line_s" },
        { gridX: 3, gridY: 5, lineAssetId: "field_line_se" },
      ],
    },
    {
      id: "L_BATTLE_04_TO_BATTLE_02",
      fromPanelId: "P_BATTLE_04",
      toPanelId: "P_BATTLE_02",
      direction: "E",
      visualTiles: [
        { gridX: 5, gridY: 3, lineAssetId: "field_line_n" },
        { gridX: 5, gridY: 2, lineAssetId: "field_line_n" },
      ],
    },
    {
      id: "L_BATTLE_03_TO_BATTLE_04",
      fromPanelId: "P_BATTLE_03",
      toPanelId: "P_BATTLE_04",
      direction: "E",
      visualTiles: [{ gridX: 5, gridY: 5, lineAssetId: "field_line_sw" }],
    },
    {
      id: "L_BATTLE_04_TO_BOSS_01",
      fromPanelId: "P_BATTLE_04",
      toPanelId: "P_BOSS_01",
      direction: "E",
      visualTiles: [
        { gridX: 6, gridY: 4, lineAssetId: "field_line_e" },
        { gridX: 7, gridY: 4, lineAssetId: "field_line_sw" },
        { gridX: 7, gridY: 3, lineAssetId: "field_line_ne" },
      ],
    },
  ],
};

const state = {
  field: cloneField(DEFAULT_FIELD),
  selectedPanelId: "P_START",
  selectedLineId: "",
  manualLineMode: false,
  manualLineAssetId: "field_line_e",
  validationNotes: [],
};

const elements = {};

document.addEventListener("DOMContentLoaded", init);

function init() {
  cacheElements();
  fillStaticSelects();
  bindEvents();
  renderAll();
}

function cacheElements() {
  for (const element of document.querySelectorAll("[id]")) {
    elements[element.id] = element;
  }
}

function fillStaticSelects() {
  setOptions(elements.panelTypeInput, PANEL_TYPES);
  setOptions(elements.panelRevealInput, REVEAL_STATES);
  setOptions(elements.lineDirectionInput, DIRECTIONS);
  setOptions(elements.manualLineAssetInput, MANUAL_LINE_ASSET_OPTIONS, manualLineAssetLabel);
  elements.manualLineAssetInput.value = state.manualLineAssetId;
}

function bindEvents() {
  elements.fieldIdInput.addEventListener("input", () => {
    state.field.id = elements.fieldIdInput.value;
    renderValidation();
  });
  elements.fieldNameInput.addEventListener("input", () => {
    state.field.name = elements.fieldNameInput.value;
  });
  elements.startPanelInput.addEventListener("input", () => {
    state.field.startPanelId = elements.startPanelInput.value;
    renderValidation();
  });
  elements.manualLineModeInput.addEventListener("change", () => {
    state.manualLineMode = elements.manualLineModeInput.checked;
    renderGrid();
  });
  elements.manualLineAssetInput.addEventListener("change", () => {
    state.manualLineAssetId = elements.manualLineAssetInput.value;
  });
  elements.resetDefaultButton.addEventListener("click", () => {
    state.field = cloneField(DEFAULT_FIELD);
    state.selectedPanelId = "P_START";
    state.selectedLineId = "";
    state.validationNotes = [];
    setStatus(elements.importStatus, "", "");
    renderAll();
  });

  elements.addPanelButton.addEventListener("click", addPanel);
  elements.deletePanelButton.addEventListener("click", deleteSelectedPanel);
  elements.panelIdInput.addEventListener("input", updateSelectedPanelId);
  elements.panelGridXInput.addEventListener("input", () => updateSelectedPanelNumber("gridX", elements.panelGridXInput.value));
  elements.panelGridYInput.addEventListener("input", () => updateSelectedPanelNumber("gridY", elements.panelGridYInput.value));
  elements.panelTypeInput.addEventListener("change", () => updateSelectedPanelValue("type", elements.panelTypeInput.value));
  elements.panelRevealInput.addEventListener("change", () => updateSelectedPanelValue("initialRevealState", elements.panelRevealInput.value));
  elements.panelEncounterInput.addEventListener("input", () => updateSelectedPanelValue("encounterId", elements.panelEncounterInput.value));

  elements.addLineButton.addEventListener("click", addLine);
  elements.deleteLineButton.addEventListener("click", deleteSelectedLine);
  elements.autoTilesButton.addEventListener("click", autoVisualTiles);
  elements.lineIdInput.addEventListener("input", updateSelectedLineId);
  elements.lineFromInput.addEventListener("change", () => updateSelectedLineValue("fromPanelId", elements.lineFromInput.value));
  elements.lineToInput.addEventListener("change", () => updateSelectedLineValue("toPanelId", elements.lineToInput.value));
  elements.lineDirectionInput.addEventListener("change", () => updateSelectedLineValue("direction", elements.lineDirectionInput.value));

  elements.copyPanelsButton.addEventListener("click", () => copyExport(formatPanelsTypeScript()));
  elements.copyLinesButton.addEventListener("click", () => copyExport(formatLinesTypeScript()));
  elements.copyBothButton.addEventListener("click", () => copyExport(`${formatPanelsTypeScript()},\n${formatLinesTypeScript()}`));
  elements.copyLayoutJsonButton.addEventListener("click", () => copyExport(JSON.stringify(sanitizedLayoutForExport(), null, 2)));
  elements.copyJsonButton.addEventListener("click", () => copyExport(JSON.stringify(sanitizedFieldForExport(), null, 2)));

  elements.loadJsonButton.addEventListener("click", loadJsonFromTextarea);
  elements.jsonFileInput.addEventListener("change", loadJsonFile);
}

function renderAll() {
  renderFieldInputs();
  renderPanelSelects();
  renderLineSelects();
  renderLists();
  syncPanelEditor();
  syncLineEditor();
  renderGrid();
  renderValidation();
  elements.manualLineModeInput.checked = state.manualLineMode;
  elements.manualLineAssetInput.value = state.manualLineAssetId;
}

function renderFieldInputs() {
  elements.fieldIdInput.value = state.field.id;
  elements.fieldNameInput.value = state.field.name;
  elements.startPanelInput.value = state.field.startPanelId;
}

function renderPanelSelects() {
  const panelOptions = state.field.panels.map((panel) => panel.id);
  setOptions(elements.newLineFromInput, panelOptions);
  setOptions(elements.newLineToInput, panelOptions);
  setOptions(elements.lineFromInput, panelOptions);
  setOptions(elements.lineToInput, panelOptions);

  if (panelOptions.length > 0) {
    elements.newLineFromInput.value = panelOptions[0];
    elements.newLineToInput.value = panelOptions[1] || panelOptions[0];
  }
}

function renderLineSelects() {
  setOptions(elements.lineDirectionInput, DIRECTIONS);
}

function renderLists() {
  elements.panelList.replaceChildren(
    ...state.field.panels.map((panel) => {
      const button = document.createElement("button");
      button.type = "button";
      button.className = `list-item${panel.id === state.selectedPanelId ? " selected" : ""}`;
      button.innerHTML = `<strong>${escapeHtml(panel.id || "(empty id)")}</strong><span>${panel.type} at ${panel.gridX},${panel.gridY}</span>`;
      button.addEventListener("click", () => selectPanel(panel.id));
      return button;
    }),
  );

  elements.lineList.replaceChildren(
    ...state.field.lines.map((line) => {
      const button = document.createElement("button");
      button.type = "button";
      button.className = `list-item${line.id === state.selectedLineId ? " selected" : ""}`;
      button.innerHTML = `<strong>${escapeHtml(line.id || "(empty id)")}</strong><span>${line.fromPanelId} -> ${line.toPanelId} ${line.direction}</span>`;
      button.addEventListener("click", () => selectLine(line.id));
      return button;
    }),
  );
}

function renderGrid() {
  const cells = [];
  for (let y = 0; y < FIELD_HEIGHT; y += 1) {
    for (let x = 0; x < FIELD_WIDTH; x += 1) {
      const cell = document.createElement("button");
      cell.type = "button";
      cell.className = "grid-cell";
      cell.setAttribute("aria-label", `Grid cell ${x}, ${y}`);
      cell.addEventListener("click", () => handleGridCellClick(x, y));

      const coord = document.createElement("span");
      coord.className = "coord";
      coord.textContent = `${x},${y}`;
      cell.append(coord);

      for (const line of state.field.lines) {
        for (const tile of line.visualTiles || []) {
          if (tile.gridX === x && tile.gridY === y) {
            cell.append(createLineTile(line, tile));
          }
        }
      }

      for (const panel of state.field.panels) {
        if (panel.gridX === x && panel.gridY === y) {
          cell.append(createPanelMarker(panel));
        }
      }

      cells.push(cell);
    }
  }
  elements.fieldGrid.replaceChildren(...cells);
}

function createLineTile(line, tile) {
  const tileButton = document.createElement("button");
  const directionClass = assetDirection(tile.lineAssetId).toLowerCase();
  tileButton.type = "button";
  tileButton.className = `line-tile ${directionClass}${line.id === state.selectedLineId ? " selected" : ""}`;
  tileButton.textContent = assetDirection(tile.lineAssetId);
  tileButton.title = `${line.id}: ${tile.lineAssetId}`;
  tileButton.addEventListener("click", (event) => {
    event.stopPropagation();
    if (state.manualLineMode && selectedLine()) {
      applyManualLineTileEdit(tile.gridX, tile.gridY);
      return;
    }
    selectLine(line.id);
  });
  return tileButton;
}

function createPanelMarker(panel) {
  const panelButton = document.createElement("button");
  panelButton.type = "button";
  panelButton.className = `panel-marker panel-${panel.type}${panel.id === state.selectedPanelId ? " selected" : ""}`;
  panelButton.title = `${panel.id} (${panel.type}, ${panel.initialRevealState})`;
  panelButton.innerHTML = `
    <span class="panel-id">${escapeHtml(panel.id || "(empty)")}</span>
    <span class="panel-meta"><span>${escapeHtml(panel.type)}</span><span>${panel.initialRevealState === "revealed" ? "REV" : "HID"}</span></span>
  `;
  panelButton.addEventListener("click", (event) => {
    event.stopPropagation();
    selectPanel(panel.id);
  });
  return panelButton;
}

function syncPanelEditor() {
  const panel = selectedPanel();
  setDisabled(elements.panelEditor, !panel);
  elements.deletePanelButton.disabled = !panel;
  elements.panelIdInput.value = panel?.id || "";
  elements.panelGridXInput.value = panel ? String(panel.gridX) : "";
  elements.panelGridYInput.value = panel ? String(panel.gridY) : "";
  elements.panelTypeInput.value = panel?.type || PANEL_TYPES[0];
  elements.panelRevealInput.value = panel?.initialRevealState || REVEAL_STATES[0];
  elements.panelEncounterInput.value = panel?.encounterId || "";
}

function syncLineEditor() {
  const line = selectedLine();
  setDisabled(elements.lineEditor, !line);
  elements.deleteLineButton.disabled = !line;
  elements.autoTilesButton.disabled = !line;
  elements.lineIdInput.value = line?.id || "";
  elements.lineFromInput.value = line?.fromPanelId || "";
  elements.lineToInput.value = line?.toPanelId || "";
  elements.lineDirectionInput.value = line?.direction || DIRECTIONS[0];
  elements.lineTileCountInput.value = line ? String((line.visualTiles || []).length) : "";
}

function renderValidation() {
  const validation = validateField(state.field);
  const notes = [...state.validationNotes, ...validation.errors, ...validation.warnings];

  if (notes.length === 0) {
    const item = document.createElement("li");
    item.className = "ok";
    item.textContent = "No validation issues.";
    elements.validationList.replaceChildren(item);
    return;
  }

  elements.validationList.replaceChildren(
    ...notes.map((note) => {
      const item = document.createElement("li");
      item.className = note.kind;
      item.textContent = note.message;
      return item;
    }),
  );
}

function selectPanel(panelId) {
  state.selectedPanelId = panelId;
  state.selectedLineId = "";
  state.validationNotes = [];
  renderAll();
}

function selectLine(lineId) {
  state.selectedLineId = lineId;
  state.selectedPanelId = "";
  state.validationNotes = [];
  renderAll();
}

function handleGridCellClick(gridX, gridY) {
  if (state.manualLineMode && selectedLine()) {
    applyManualLineTileEdit(gridX, gridY);
    return;
  }

  const panel = selectedPanel();
  if (panel) {
    panel.gridX = gridX;
    panel.gridY = gridY;
    state.validationNotes = [];
    renderAll();
  }
}

function addPanel() {
  const point = firstEmptyCell();
  const panel = {
    id: nextUniqueId("P_NEW", state.field.panels.map((item) => item.id)),
    gridX: point.gridX,
    gridY: point.gridY,
    type: "battle",
    initialRevealState: "hidden",
  };
  state.field.panels.push(panel);
  state.selectedPanelId = panel.id;
  state.selectedLineId = "";
  state.validationNotes = [];
  renderAll();
}

function deleteSelectedPanel() {
  const panel = selectedPanel();
  if (!panel) {
    return;
  }
  state.field.panels = state.field.panels.filter((item) => item !== panel);
  state.selectedPanelId = state.field.panels[0]?.id || "";
  state.validationNotes = [];
  renderAll();
}

function updateSelectedPanelId() {
  const panel = selectedPanel();
  if (!panel) {
    return;
  }
  const oldId = panel.id;
  const newId = elements.panelIdInput.value;
  panel.id = newId;
  if (state.field.startPanelId === oldId) {
    state.field.startPanelId = newId;
  }
  state.selectedPanelId = newId;
  for (const line of state.field.lines) {
    if (line.fromPanelId === oldId) {
      line.fromPanelId = newId;
    }
    if (line.toPanelId === oldId) {
      line.toPanelId = newId;
    }
  }
  state.validationNotes = [];
  renderFieldInputs();
  renderPanelSelects();
  renderLists();
  renderGrid();
  renderValidation();
}

function updateSelectedPanelNumber(key, rawValue) {
  const panel = selectedPanel();
  if (!panel) {
    return;
  }
  panel[key] = rawValue === "" ? Number.NaN : Number(rawValue);
  state.validationNotes = [];
  renderLists();
  renderGrid();
  renderValidation();
}

function updateSelectedPanelValue(key, value) {
  const panel = selectedPanel();
  if (!panel) {
    return;
  }
  panel[key] = value;
  state.validationNotes = [];
  renderLists();
  renderGrid();
  renderValidation();
}

function addLine() {
  const fromPanelId = elements.newLineFromInput.value;
  const toPanelId = elements.newLineToInput.value;
  const line = {
    id: nextUniqueId("L_NEW", state.field.lines.map((item) => item.id)),
    fromPanelId,
    toPanelId,
    direction: inferDirection(fromPanelId, toPanelId) || "E",
    visualTiles: [],
  };
  state.field.lines.push(line);
  state.selectedLineId = line.id;
  state.selectedPanelId = "";
  state.validationNotes = [];
  renderAll();
}

function deleteSelectedLine() {
  const line = selectedLine();
  if (!line) {
    return;
  }
  state.field.lines = state.field.lines.filter((item) => item !== line);
  state.selectedLineId = state.field.lines[0]?.id || "";
  state.validationNotes = [];
  renderAll();
}

function updateSelectedLineId() {
  const line = selectedLine();
  if (!line) {
    return;
  }
  line.id = elements.lineIdInput.value;
  state.selectedLineId = line.id;
  state.validationNotes = [];
  renderLists();
  renderGrid();
  renderValidation();
}

function updateSelectedLineValue(key, value) {
  const line = selectedLine();
  if (!line) {
    return;
  }
  line[key] = value;
  state.validationNotes = [];
  renderLists();
  renderGrid();
  renderValidation();
}

function autoVisualTiles() {
  const line = selectedLine();
  if (!line) {
    return;
  }

  const fromPanel = findPanel(line.fromPanelId);
  const toPanel = findPanel(line.toPanelId);
  if (!fromPanel || !toPanel) {
    state.validationNotes = [
      { kind: "warning", message: `Cannot generate visual tiles for ${line.id}: endpoint panel is missing.` },
    ];
    renderValidation();
    return;
  }

  const deltaX = toPanel.gridX - fromPanel.gridX;
  const deltaY = toPanel.gridY - fromPanel.gridY;
  const absX = Math.abs(deltaX);
  const absY = Math.abs(deltaY);
  const isStraight = deltaX === 0 || deltaY === 0;
  const isDiagonal = absX === absY;

  if (!isStraight && !isDiagonal) {
    state.validationNotes = [
      {
        kind: "warning",
        message: `Cannot generate visual tiles for ${line.id}: endpoints are not horizontal, vertical, or 45-degree diagonal.`,
      },
    ];
    renderValidation();
    return;
  }

  const stepX = Math.sign(deltaX);
  const stepY = Math.sign(deltaY);
  const steps = Math.max(absX, absY);
  const assetId = DIRECTION_TO_ASSET[line.direction] || "field_line_e";
  line.visualTiles = [];

  for (let index = 1; index < steps; index += 1) {
    line.visualTiles.push({
      gridX: fromPanel.gridX + stepX * index,
      gridY: fromPanel.gridY + stepY * index,
      lineAssetId: assetId,
    });
  }

  state.validationNotes = [];
  renderAll();
}

function applyManualLineTileEdit(gridX, gridY) {
  const line = selectedLine();
  if (!line) {
    return;
  }
  const existing = line.visualTiles.find((tile) => tile.gridX === gridX && tile.gridY === gridY);

  if (state.manualLineAssetId === REMOVE_LINE_TILE_VALUE) {
    if (existing) {
      line.visualTiles = line.visualTiles.filter((tile) => tile !== existing);
    }
    state.validationNotes = [];
    renderAll();
    return;
  }

  if (existing) {
    existing.lineAssetId = state.manualLineAssetId;
  } else {
    line.visualTiles.push({ gridX, gridY, lineAssetId: state.manualLineAssetId });
  }
  state.validationNotes = [];
  renderAll();
}

function selectedPanel() {
  return findPanel(state.selectedPanelId);
}

function selectedLine() {
  return state.field.lines.find((line) => line.id === state.selectedLineId);
}

function findPanel(panelId) {
  return state.field.panels.find((panel) => panel.id === panelId);
}

function firstEmptyCell() {
  for (let y = 0; y < FIELD_HEIGHT; y += 1) {
    for (let x = 0; x < FIELD_WIDTH; x += 1) {
      const occupied = state.field.panels.some((panel) => panel.gridX === x && panel.gridY === y);
      if (!occupied) {
        return { gridX: x, gridY: y };
      }
    }
  }
  return { gridX: 0, gridY: 0 };
}

function inferDirection(fromPanelId, toPanelId) {
  const fromPanel = findPanel(fromPanelId);
  const toPanel = findPanel(toPanelId);
  if (!fromPanel || !toPanel) {
    return "";
  }
  const dx = Math.sign(toPanel.gridX - fromPanel.gridX);
  const dy = Math.sign(toPanel.gridY - fromPanel.gridY);
  const key = `${dx},${dy}`;
  return {
    "0,-1": "N",
    "1,-1": "NE",
    "1,0": "E",
    "1,1": "SE",
    "0,1": "S",
    "-1,1": "SW",
    "-1,0": "W",
    "-1,-1": "NW",
  }[key];
}

function validateField(field) {
  const errors = [];
  const warnings = [];
  const panelIds = new Map();
  const lineIds = new Map();
  const panelCells = new Map();

  for (const panel of field.panels) {
    addCount(panelIds, panel.id);
    const cellKey = `${panel.gridX},${panel.gridY}`;
    if (!panelCells.has(cellKey)) {
      panelCells.set(cellKey, []);
    }
    panelCells.get(cellKey).push(panel.id || "(empty id)");

    if (!isInBounds(panel.gridX, panel.gridY)) {
      errors.push({ kind: "error", message: `Panel ${panel.id || "(empty id)"} is outside 0 <= gridX <= 9 and 0 <= gridY <= 6.` });
    }
    if (!PANEL_TYPES.includes(panel.type)) {
      errors.push({ kind: "error", message: `Panel ${panel.id || "(empty id)"} has invalid type "${panel.type}".` });
    }
    if (!REVEAL_STATES.includes(panel.initialRevealState)) {
      errors.push({ kind: "error", message: `Panel ${panel.id || "(empty id)"} has invalid initialRevealState "${panel.initialRevealState}".` });
    }
    if ((panel.type === "battle" || panel.type === "boss") && !trimValue(panel.encounterId)) {
      warnings.push({ kind: "warning", message: `Panel ${panel.id || "(empty id)"} is ${panel.type} but has no encounterId.` });
    }
  }

  for (const [id, count] of panelIds) {
    if (count > 1) {
      errors.push({ kind: "error", message: `Duplicate panel ID "${id}".` });
    }
  }

  for (const [cellKey, ids] of panelCells) {
    if (ids.length > 1) {
      warnings.push({ kind: "warning", message: `Panels share grid cell ${cellKey}: ${ids.join(", ")}.` });
    }
  }

  if (!field.panels.some((panel) => panel.id === field.startPanelId)) {
    errors.push({ kind: "error", message: `startPanelId "${field.startPanelId}" does not point to an existing panel.` });
  }

  for (const line of field.lines) {
    addCount(lineIds, line.id);
    const fromPanel = field.panels.some((panel) => panel.id === line.fromPanelId);
    const toPanel = field.panels.some((panel) => panel.id === line.toPanelId);
    if (!fromPanel || !toPanel) {
      errors.push({ kind: "error", message: `Line ${line.id || "(empty id)"} has a missing endpoint panel ID.` });
    }
    if (line.fromPanelId === line.toPanelId) {
      errors.push({ kind: "error", message: `Line ${line.id || "(empty id)"} has the same fromPanelId and toPanelId.` });
    }
    if (!DIRECTIONS.includes(line.direction)) {
      errors.push({ kind: "error", message: `Line ${line.id || "(empty id)"} has invalid direction "${line.direction}".` });
    }
    for (const tile of line.visualTiles || []) {
      if (!isInBounds(tile.gridX, tile.gridY)) {
        errors.push({ kind: "error", message: `Line ${line.id || "(empty id)"} has a visual tile outside field bounds at ${tile.gridX},${tile.gridY}.` });
      }
      if (!LINE_ASSETS.includes(tile.lineAssetId)) {
        errors.push({ kind: "error", message: `Line ${line.id || "(empty id)"} has invalid lineAssetId "${tile.lineAssetId}".` });
      }
    }
  }

  for (const [id, count] of lineIds) {
    if (count > 1) {
      errors.push({ kind: "error", message: `Duplicate line ID "${id}".` });
    }
  }

  return { errors, warnings };
}

function loadJsonFromTextarea() {
  applyImportedJson(elements.importTextarea.value);
}

function loadJsonFile() {
  const file = elements.jsonFileInput.files?.[0];
  if (!file) {
    return;
  }
  const reader = new FileReader();
  reader.addEventListener("load", () => {
    applyImportedJson(String(reader.result || ""));
  });
  reader.addEventListener("error", () => {
    setStatus(elements.importStatus, "Could not read selected file.", "error");
  });
  reader.readAsText(file);
}

function applyImportedJson(rawJson) {
  try {
    const parsed = JSON.parse(rawJson);
    if (!isImportableField(parsed)) {
      setStatus(elements.importStatus, "JSON must contain panels and lines arrays.", "error");
      return;
    }
    state.field = normalizeImportedField(parsed);
    state.selectedPanelId = state.field.panels[0]?.id || "";
    state.selectedLineId = "";
    state.validationNotes = [];
    setStatus(elements.importStatus, "JSON loaded into editor.", "ok");
    renderAll();
  } catch (error) {
    setStatus(elements.importStatus, `Invalid JSON: ${error.message}`, "error");
  }
}

function isImportableField(value) {
  return Boolean(value && typeof value === "object" && Array.isArray(value.panels) && Array.isArray(value.lines));
}

function normalizeImportedField(value) {
  const currentField = state.field;
  return {
    id: String(value.fieldId || value.id || currentField.id),
    name: String(value.name || currentField.name),
    width: Number(value.width) || currentField.width,
    height: Number(value.height) || currentField.height,
    tileSize: Number(value.tileSize) || currentField.tileSize,
    startPanelId: String(value.startPanelId || currentField.startPanelId),
    tileLayers: Array.isArray(value.tileLayers) ? value.tileLayers : currentField.tileLayers,
    panels: value.panels.map((panel) => ({
      id: String(panel.id || ""),
      gridX: Number(panel.gridX),
      gridY: Number(panel.gridY),
      type: String(panel.type || ""),
      initialRevealState: String(panel.initialRevealState || ""),
      ...(trimValue(panel.encounterId) ? { encounterId: String(panel.encounterId) } : {}),
    })),
    lines: value.lines.map((line) => ({
      id: String(line.id || ""),
      fromPanelId: String(line.fromPanelId || ""),
      toPanelId: String(line.toPanelId || ""),
      direction: String(line.direction || ""),
      visualTiles: Array.isArray(line.visualTiles)
        ? line.visualTiles.map((tile) => ({
            gridX: Number(tile.gridX),
            gridY: Number(tile.gridY),
            lineAssetId: String(tile.lineAssetId || ""),
          }))
        : [],
    })),
  };
}

function sanitizedLayoutForExport() {
  return {
    fieldId: state.field.id,
    panels: sanitizePanels(state.field.panels),
    lines: sanitizeLines(state.field.lines),
  };
}

function sanitizedFieldForExport() {
  return {
    id: state.field.id,
    name: state.field.name,
    width: state.field.width,
    height: state.field.height,
    tileSize: state.field.tileSize,
    startPanelId: state.field.startPanelId,
    tileLayers: state.field.tileLayers || [],
    panels: sanitizePanels(state.field.panels),
    lines: sanitizeLines(state.field.lines),
  };
}

function sanitizePanels(panels) {
  return panels.map((panel) => ({
    id: panel.id,
    gridX: panel.gridX,
    gridY: panel.gridY,
    type: panel.type,
    initialRevealState: panel.initialRevealState,
    ...(trimValue(panel.encounterId) ? { encounterId: trimValue(panel.encounterId) } : {}),
  }));
}

function sanitizeLines(lines) {
  return lines.map((line) => ({
    id: line.id,
    fromPanelId: line.fromPanelId,
    toPanelId: line.toPanelId,
    direction: line.direction,
    visualTiles: (line.visualTiles || []).map((tile) => ({
      gridX: tile.gridX,
      gridY: tile.gridY,
      lineAssetId: tile.lineAssetId,
    })),
  }));
}

function formatPanelsTypeScript() {
  const lines = ["panels: ["];
  for (const panel of sanitizePanels(state.field.panels)) {
    lines.push("  {");
    lines.push(`    id: ${quote(panel.id)},`);
    lines.push(`    gridX: ${numberLiteral(panel.gridX)},`);
    lines.push(`    gridY: ${numberLiteral(panel.gridY)},`);
    lines.push(`    type: ${quote(panel.type)},`);
    lines.push(`    initialRevealState: ${quote(panel.initialRevealState)},`);
    if (trimValue(panel.encounterId)) {
      lines.push(`    encounterId: ${quote(panel.encounterId)},`);
    }
    lines.push("  },");
  }
  lines.push("]");
  return lines.join("\n");
}

function formatLinesTypeScript() {
  const lines = ["lines: ["];
  for (const line of sanitizeLines(state.field.lines)) {
    lines.push("  {");
    lines.push(`    id: ${quote(line.id)},`);
    lines.push(`    fromPanelId: ${quote(line.fromPanelId)},`);
    lines.push(`    toPanelId: ${quote(line.toPanelId)},`);
    lines.push(`    direction: ${quote(line.direction)},`);
    lines.push("    visualTiles: [");
    for (const tile of line.visualTiles) {
      lines.push(`      { gridX: ${numberLiteral(tile.gridX)}, gridY: ${numberLiteral(tile.gridY)}, lineAssetId: ${quote(tile.lineAssetId)} },`);
    }
    lines.push("    ],");
    lines.push("  },");
  }
  lines.push("]");
  return lines.join("\n");
}

async function copyExport(text) {
  elements.exportOutput.value = text;
  elements.exportOutput.focus();
  elements.exportOutput.select();

  try {
    if (navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text);
    } else {
      document.execCommand("copy");
    }
    setStatus(elements.exportStatus, "Export copied to clipboard.", "ok");
  } catch {
    document.execCommand("copy");
    setStatus(elements.exportStatus, "Export selected. Use Ctrl+C if the browser blocked clipboard access.", "ok");
  }
}

function setOptions(select, values, getLabel = (value) => value) {
  const currentValue = select.value;
  select.replaceChildren(
    ...values.map((value) => {
      const option = document.createElement("option");
      option.value = value;
      option.textContent = getLabel(value);
      return option;
    }),
  );
  if (values.includes(currentValue)) {
    select.value = currentValue;
  }
}

function manualLineAssetLabel(value) {
  return value === REMOVE_LINE_TILE_VALUE ? "remove line" : value;
}

function setDisabled(container, isDisabled) {
  for (const control of container.querySelectorAll("input, select, textarea, button")) {
    control.disabled = isDisabled;
  }
}

function addCount(map, key) {
  map.set(key, (map.get(key) || 0) + 1);
}

function isInBounds(gridX, gridY) {
  return Number.isInteger(gridX) && Number.isInteger(gridY) && gridX >= 0 && gridX < FIELD_WIDTH && gridY >= 0 && gridY < FIELD_HEIGHT;
}

function nextUniqueId(prefix, existingIds) {
  let index = 1;
  let candidate = prefix;
  while (existingIds.includes(candidate)) {
    index += 1;
    candidate = `${prefix}_${String(index).padStart(2, "0")}`;
  }
  return candidate;
}

function assetDirection(assetId) {
  return String(assetId || "").replace("field_line_", "").toUpperCase() || "?";
}

function trimValue(value) {
  return String(value || "").trim();
}

function quote(value) {
  return JSON.stringify(String(value));
}

function numberLiteral(value) {
  return Number.isFinite(value) ? String(value) : "NaN";
}

function cloneField(field) {
  return JSON.parse(JSON.stringify(field));
}

function escapeHtml(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function setStatus(element, message, kind) {
  element.textContent = message;
  element.className = `status ${kind || ""}`.trim();
}
