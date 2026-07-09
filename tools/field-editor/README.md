# project-gm Field Data Editor

This is a development-only browser tool for visually editing field `panels` and
`lines` data for `project-gm`. It is designed around the current `FIELD_001`
shape in `src/data/field/testFields.ts`.

## How to Open

Open `tools/field-editor/index.html` directly in a browser. The page uses plain
HTML, CSS, and JavaScript, so it does not require the Vite dev server.

## What It Edits

- Field panels: ID, grid position, type, reveal state, and optional encounter ID.
- Field lines: ID, endpoint panel IDs, direction, and visual line tiles.
- Manual line tile mode overwrites existing visual tiles for the selected line.
- Selecting `remove line` in the manual line asset dropdown deletes the selected
  line's tile at the clicked coordinate.
- Layout JSON can be imported and exported for the runtime field layout source.
- Full field JSON can be imported and exported for round-tripping editor data.

## Current Limitations

- Tile layer painting is not implemented.
- The default sample keeps `tileLayers` empty because this tool focuses on
  `panels` and `lines`.
- The tool does not modify TypeScript source files automatically.
- Final data must be pasted or saved manually.
- Clipboard access can be limited by some browsers when opened from `file://`.
  If copying is blocked, the export textarea is selected so the text can be
  copied manually.

## Copying Back to Source

1. Edit the grid, panels, and lines in the browser.
2. Click `Copy Layout JSON`.
3. Paste the result into `src/data/field/fields/FIELD_001.layout.json`.
4. Run `npm run build`.
5. Run the game and verify field movement.

`FIELD_001.layout.json` is now the source for panels and lines. The
`src/data/field/testFields.ts` file still owns generated ground tiles and the
final `FieldDefinition` assembly.

Exports omit empty `encounterId` values and do not include runtime-only state
such as `cleared` or `revealState`.
