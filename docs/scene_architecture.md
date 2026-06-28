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

`BattleScene` currently acts as a minimal interactive turn test. It validates Chapter 1 data, creates Slime and Goblin battle actors from registry data, stores them in `BattleState`, resolves one deterministic action per SPACE press through `BattleResolver`, displays HP/current turn/recent messages with simple Phaser text, and returns to `FieldScene` on ESC. It does not implement command UI, target selection, random rolls, full battle loops, rewards, or status effects.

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
