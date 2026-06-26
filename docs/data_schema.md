# Data Schema

This document defines the first TypeScript data model skeleton for project-gm.

The initial model is intentionally limited to typed IDs, battle actor state, battle stats, monster data, and skill data. Battle formulas, damage calculation, scene behavior, and UI are not part of this schema pass.

## ID Naming Rules

```txt
Monster ID: MON_01, MON_02, MON_03
Boss ID: BOSS_01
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

## Current Exclusions

- Damage calculation
- Turn order calculation
- Battle resolution
- Save data
- Data loader
- Phaser scene integration
