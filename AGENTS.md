# project-gm Godot Development Rules

## Environment and scope
- Project: `D:\Projects\project-gm-migration`.
- Engine: Godot 4.7.2 stable, typed GDScript.
- Executable: `D:\Godot\Godot_v4.7.2-stable_win64_console.exe`.
- Renderer: Compatibility. Logical viewport: 640 x 360.
- This is a single-player RPG. Multiplayer, PvP, rankings, betting, and channels are excluded.
- Preserve the Phaser reference at `D:\Projects\project-gm`; do not modify it during migration.
- Do not install tools or export templates, change PATH, or substitute the engine.

## Architecture
- Native scenes and their scripts live in `scenes/<screen>/`; scenes own rendering, input, and presentation.
- Future game rules belong in `core/` and must remain independent of UI nodes.
- Future static definitions belong in `data/`; keep them separate from mutable gameplay state.
- Add `assets/`, `data/`, and `core/` only when their migration tasks begin.
- Preserve source definition IDs, including MON_01, BOSS_01, S_00, IT_00, W_00, D_00, and A_00.
- Session-state ownership and full scene routing belong to T04. Do not introduce competing globals or Autoloads before then.
- T01 uses direct scene changes with explicit scene-path constants and local transition guards.
- Use semantic Input Map actions, ignore key echo, and handle accepted input.
- Prefer scene-authored layouts, small typed scripts, and no additional frameworks.

## Workflow
- Use English identifiers, paths, comments, runtime strings, and documentation, saved as UTF-8.
- Make small, reviewable changes. Preserve unrelated work and existing structure.
- Report results in Korean, listing authored changes and a short test procedure.
- Validate engine version and flags; import first, then run each affected scene.
- Inspect logs as well as exit codes. Fix introduced parser/runtime errors and review warnings.
- Distinguish headless checks from GUI, physical keyboard, held-key, and resize checks.
- Preserve .gd.uid sidecars; do not track .godot caches.
- Do not initialize, relocate, or delete a Git repository.
- Do not stage, commit, tag, or push. Do not run git add, git commit, git tag, or git push.
- Do not spawn additional agents for T01.
- Stop after T01; gameplay and asset migration require a later task.