# project-gm Development Rules

## Stack
- TypeScript
- Phaser 3
- Vite
- Single-player web RPG
- Do not use Phaser 4 APIs unless explicitly requested.
- Do not add React, Vue, Svelte, or other UI frameworks unless explicitly requested.

## Project Direction
- The first milestone is Chapter 1 vertical slice.
- The current scenario, title, and concept may change during development.
- Use `project-gm` as the development project name.
- Network battle, PvP, ranking, betting, channels, and multiplayer systems are completely excluded.

## Architecture
- Phaser Scenes handle rendering, input, scene transitions, and presentation.
- Game rules must be implemented in `src/core`.
- Data must be loaded from JSON files or typed data modules.
- Do not hardcode monster, skill, item, equipment, or map data inside Phaser scenes.
- Keep battle, field, summon, inventory, and save logic independent from Phaser whenever possible.
- Prefer pure TypeScript functions for rules that can be tested without rendering.

## Folder Rules
- `src/scenes`: Phaser scene classes.
- `src/game`: game config, constants, scene keys, global settings.
- `src/core`: game systems and rules.
- `src/data`: JSON data and data schemas.
- `src/ui`: reusable Phaser UI components.
- `public/assets`: images, audio, fonts, and other runtime assets.
- `docs`: design notes and implementation plans.

## Naming Rules
- Monster IDs use `MON_01` format.
- Boss IDs use `BOSS_01` format.
- Skill IDs use `S_00` format.
- Item IDs use `IT_00` format.
- Weapon IDs use `W_00` format.
- Armor IDs use `D_00` format.
- Accessory IDs use `A_00` format.
- Scene keys must be defined in `src/game/SceneKeys.ts`.

## Codex Rules
- Prefer small, reviewable changes.
- Do not modify unrelated files.
- Do not refactor architecture unless explicitly requested.
- List changed files after every task.
- Include a short test procedure after code changes.
- Preserve existing project structure.
