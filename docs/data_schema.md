# Data Schema

This document defines the first TypeScript data model skeleton for project-gm.

The initial model is intentionally limited to typed IDs, battle actor state, battle stats, monster data, skill data, deterministic battle formulas, and one-action battle resolution. Scene behavior and UI are not part of this schema pass.

## ID Naming Rules

```txt
Monster ID: MON_01, MON_02, MON_03
Boss ID: BOSS_01
Player ID: PLAYER_01
Skill ID: S_00, S_01, S_02
Item ID: IT_00, IT_01
Weapon ID: W_00, W_01
Armor ID: D_00, D_01
Accessory ID: A_00, A_01
```

The ID aliases live in `src/data/types/ids.ts`:

```ts
type MonsterId = `MON_${string}`;
type BossId = `BOSS_${string}`;
type PlayerId = `PLAYER_${string}`;
type SkillId = `S_${string}`;
type ItemId = `IT_${string}`;
type WeaponId = `W_${string}`;
type ArmorId = `D_${string}`;
type AccessoryId = `A_${string}`;
```

## Battle Stats

`BattleStats` lives in `src/core/battle/BattleStats.ts`.

```ts
interface BattleStats {
  maxHp: number;
  maxSp: number;
  str: number;
  vit: number;
  dex: number;
  int: number;
  atk: number;
  def: number;
  cri: number;
}
```

These values are raw actor stats. They do not calculate damage or turn order by themselves.

## Battle Actor

`BattleActor` lives in `src/core/battle/BattleActor.ts`.

```ts
type BattleActorKind = "player" | "monster" | "boss" | "summon";

interface BattleActor {
  id: string;
  kind: BattleActorKind;
  name: string;
  level: number;
  stats: BattleStats;
  currentHp: number;
  currentSp: number;
  skillIds: SkillId[];
  dataId?: MonsterId | BossId;
}
```

This is runtime battle state for an actor. `dataId` can point back to monster or boss data when the actor is data-driven.

`src/core/battle/BattleActorFactory.ts` creates runtime `BattleActor` objects from static data and explicit actor input. It copies stats and skill IDs, initializes current HP/SP from max values, and assigns actor kind for monsters, bosses, players, and summons without applying battle formulas.

`src/core/battle/BattleFormula.ts` contains pure, deterministic battle formula helpers for hit chance, critical chance, physical damage, and turn order. Random rolls are passed in by callers; the formula helpers do not generate random numbers or update actor state.

`src/core/battle/BattleResolver.ts` resolves one deterministic battle action from an attacker, defender, skill, and caller-provided rolls. It returns before/after actor snapshots, hit and critical data, damage, and readable messages without mutating the input actors.

`src/dev/battleActionSmokeTest.ts` is a development-only console smoke test that validates Chapter 1 data, creates monster battle actors from registry data, and resolves two deterministic sample actions. `src/main.ts` runs it only when `import.meta.env.DEV` is true.

## Monster Data

`MonsterData` lives in `src/data/types/MonsterData.ts`.

```ts
type MonsterDataId = MonsterId | BossId;

interface MonsterDropEntry {
  itemId: ItemId;
  rate: number;
}

interface MonsterAiEntry {
  action: "attack" | "skill";
  skillId?: SkillId;
  rate: number;
}

interface MonsterData {
  id: MonsterDataId;
  name: string;
  level: number;
  stats: BattleStats;
  skillIds: SkillId[];
  drops: MonsterDropEntry[];
  aiPattern: MonsterAiEntry[];
  effectKey: string;
}
```

Monster and boss data share the same shape for the initial vertical slice.

Chapter 1 sample monster and boss data currently lives in `src/data/chapter1/monsters.ts` as a typed TypeScript module.

## Player Data

`PlayerData` lives in `src/data/types/PlayerData.ts`.

```ts
interface PlayerData {
  id: PlayerId;
  name: string;
  level: number;
  stats: BattleStats;
  skillIds: SkillId[];
}
```

Chapter 1 currently defines `PLAYER_01` as `Test Hero` in `src/data/chapter1/player.ts`. This initial player data is limited to battle stats and skill references; equipment, inventory, EXP, save data, and rewards are still excluded.

## Skill Data

`SkillData` lives in `src/data/types/SkillData.ts`.

```ts
type SkillTarget =
  | "enemy_one"
  | "enemy_all"
  | "ally_one"
  | "ally_all"
  | "self";

type SkillEffectKind = "damage" | "heal" | "buff" | "debuff" | "special";

interface SkillData {
  id: SkillId;
  name: string;
  spCost: number;
  target: SkillTarget;
  effectKind: SkillEffectKind;
  power: number | null;
  effectKey?: string;
}
```

`power` is data only. It does not imply a damage formula yet.

Chapter 1 sample skill data currently lives in `src/data/chapter1/skills.ts` as a typed TypeScript module.

## Data Access

Chapter 1 data is re-exported from `src/data/chapter1/index.ts`.

`src/data/DataRegistry.ts` exposes lookup helpers:

```ts
getSkillData(id);
requireSkillData(id);
getMonsterData(id);
requireMonsterData(id);
getPlayerData(id);
requirePlayerData(id);
```

The `get` helpers return `undefined` when data is missing. The `require` helpers throw a clear `Error` when required data is missing.

`src/data/validateData.ts` exposes `validateChapter1Data()`, which returns a list of validation errors. The current checks cover duplicate skill IDs, duplicate monster IDs, player skill references, monster skill references, monster AI skill references, and AI rate totals.

## Current Exclusions

- Battle formula scene integration
- Full battle resolution flow
- Save data
- Data loader
- Phaser scene integration
