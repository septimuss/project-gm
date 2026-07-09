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
- Full field JSON can be imported and exported for round-tripping editor data.

## Current Limitations

- Tile layer painting is not implemented.
- The default sample keeps `tileLayers` empty because this tool focuses on
  `panels` and `lines`.
- The tool does not modify TypeScript source files automatically.
- Clipboard access can be limited by some browsers when opened from `file://`.
  If copying is blocked, the export textarea is selected so the text can be
  copied manually.

## Copying Back to Source

1. Edit the grid, panels, and lines in the browser.
2. Use `Copy Panels TypeScript`, `Copy Lines TypeScript`, or
   `Copy Panels And Lines TypeScript`.
3. Paste the exported object members into `src/data/field/testFields.ts`,
   replacing the existing `panels` and/or `lines` members for `testField001`.
4. Keep the surrounding field metadata and tile layer code in
   `src/data/field/testFields.ts` unless you intentionally need to change it.

Exports omit empty `encounterId` values and do not include runtime-only state
such as `cleared` or `revealState`.
