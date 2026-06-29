# Scene Architecture

## Current Scene Flow

```txt
BootScene
→ PreloadScene
→ TitleScene
→ FieldScene
```

This is the current temporary flow for the first vertical slice setup.

## Planned Scene Flow

```txt
BootScene
→ PreloadScene
→ TitleScene
   ├─ New Game → OpeningScene → FieldScene
   ├─ Continue → SaveSelectScene → FieldScene
   ├─ Options → OptionsScene
   └─ Help → HelpScene
```

This is the planned full title flow.
The current direct TitleScene → FieldScene transition is only for early development.

## Runtime Gameplay Flow

```txt
FieldScene
→ BattleScene
→ FieldScene

FieldScene
→ MenuScene
→ FieldScene

FieldScene
→ Dialogue / Event
→ FieldScene
```

Gameplay scenes should return to FieldScene after their task is finished.

`BattleScene` currently acts as a minimal interactive turn test. It validates Chapter 1 data, creates Test Hero and Goblin battle actors from registry data, stores them in `BattleState`, creates live battle rolls through `BattleRolls`, and routes player input through `BattleUiPhase` states for command, temporary skill selection, future target selection, messages, and battle end. Player turns show a temporary Attack/Skill/Escape command menu, Skill opens a placeholder Guard Break/Back menu, enemy turns resolve with SPACE through deterministic `BattleResolver` logic, defeated actors are skipped, and ESC returns to `FieldScene`. It does not implement target selection, full skill lists, item commands, persuade, summon, full battle loops, rewards, SP costs, healing, or status effects.

## Rule

Scenes should not own game rules.

Good:
- BattleScene displays battle state.
- BattleResolver calculates battle results.
- FieldScene displays the panel map.
- PanelResolver decides what happens when entering a panel.

Bad:
- BattleScene directly calculates damage, drops, persuasion, or level-up.
- FieldScene directly hardcodes chapter event logic.
