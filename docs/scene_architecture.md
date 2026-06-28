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

`BattleScene` currently acts as a minimal visible integration test. It validates Chapter 1 data, creates battle actors from registry data, resolves two deterministic actions through `BattleResolver`, displays the results with simple Phaser text, and returns to `FieldScene` on ESC. It does not implement command UI, target selection, random rolls, battle loops, rewards, or status effects.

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
