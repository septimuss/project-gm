# Chapter 1 Vertical Slice Scope

## Purpose
The Chapter 1 vertical slice should prove the core gameplay loop of project-gm.

The goal is not to implement the full game.
The goal is to make a small but playable slice that includes field movement, battle, persuasion, summon acquisition, events, and chapter completion.

## Included Flow
- Title screen
- New game start
- Chapter 1 field panel map
- Turn counter
- Battle panel encounter
- Battle scene
- Basic attack
- Basic skill support
- Monster persuasion
- Summon acquisition
- Chest event
- Chapter 1 boss battle
- Chapter clear transition
- Local save/load

## Chapter 1 Monsters
- `MON_01` Slime
- `MON_02` Goblin
- `MON_03` Hornet

## Chapter 1 Boss
- `BOSS_01` Goblin King

## Included Systems
- Player stats
- Monster stats
- Battle actor model
- Turn order by DEX
- Hit/evasion calculation
- Physical damage formula
- Critical hit
- EXP and GOLD reward
- Item drop
- Persuasion success/failure
- Summon registration
- Simple inventory
- Save data structure

## Excluded for Chapter 1
- Network battle
- PvP
- Ranking
- Betting
- Channel system
- Full summon fusion
- Full shop event chain
- Full equipment list
- All chapters after Chapter 1
- Advanced animation polish
- Final UI polish
