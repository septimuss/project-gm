# Static definitions (T03)

Use `const Registry = preload("res://data/data_registry.gd")`, instantiate `Registry.new()`, then call `load_and_validate() -> bool`.
This RefCounted service has no scene-tree dependency or Autoload. T04 owns mutable party/field state and routing.

## Files and public API

- `chapter1/{players,party,monsters,skills,battle_effects,encounters}.json`: evaluated source definitions, preserving fields, values, omissions, nulls and array order.
- `monsters.json` includes normal monsters and bosses in source order: MON_01, MON_02, MON_03, BOSS_01.
- Party order: PLAYER_01, PLAYER_02, PLAYER_03.
- `asset_paths.json`: explicit source asset keys to case-correct `res://assets/` Texture2D resources. It is separate from the development asset catalog.
- `is_ready() -> bool`, `get_errors()/get_warnings() -> PackedStringArray`.
- `get_player/require_player`, `get_monster/require_monster`, `get_skill/require_skill`, `get_battle_effect/require_battle_effect`, `get_encounter/require_encounter`, `get_field/require_field`: accept a String ID and return a deeply copied Dictionary.
- Optional `get_*` returns {} for missing/not-ready data. `require_*` also appends an actionable diagnostic; it never fabricates data. A missing required lookup does not invalidate an otherwise valid dataset.
- `get_party_ids() -> Array[String]`; `get_definitions(category) -> Array[Dictionary]` preserves source order for players, monsters, skills, battle_effects, encounters and fields.
- `get_asset_path(key) -> String` returns an immutable path or empty string.
- `get_dataset_snapshot() -> Dictionary` returns a complete deep copy for tooling.
- `load_from_dataset(candidate: Dictionary) -> bool` validates an assembled in-memory copy. `load_and_validate(file_overrides: Dictionary[String, String] = {})` allows isolated file fixtures. Successful loads replace all indexes; failures leave no stale/partial dataset ready. Loading resets prior diagnostics.

## Field editor contract

`field/FIELD_001.definition.json` owns id, name, width, height, tileSize, startPanelId and evaluated tileLayers.
Its `layoutPath` is `res://data/field/fields/FIELD_001.layout.json`.
The layout alone owns fieldId, panels and lines; replace it with the browser field editor's export without changing its schema.
Load-time composition removes the transport-only layoutPath and assembles the complete source FieldDefinition.
The loader checks layout.fieldId against metadata.id. It does not duplicate panels/lines into metadata, infer directions, rewrite IDs or create runtime reveal/cleared state.
The 70 ground placements preserve source tile-pattern order and road bias. A new field size requires authoring matching static tileLayers; this task adds no procedural gameplay generation.

## Numeric and validation policy

JSON numbers retain their loaded numeric values; no blanket int conversion is performed.
Level, all raw stats, spCost, duration, dimensions, coordinates and explicit encounter count must be finite integral numbers before later integer consumption.
Percent modifiers remain finite fractional values in [-1,1]; periodic damage percent must be positive.
Skill power must be present and may be a finite number or explicit null for any source effect kind. Consumers later retain the source's defaults; null is never rewritten to zero.
Optional keys are not synthesized. Omitted encounter count means one via `enemy.get("count", 1)` after successful validation; explicit null/zero/fractional counts are invalid.
AI rates are finite numeric weights with total exactly 100 under the source validator. Nonpositive entries are authoring warnings because the source runtime ignores them; weighted fallback belongs to T11.
Category ID prefixes, required types, enums, duplicates, references, field bounds and exact resource filename case are checked. Explicit line direction is ordering metadata, not inferred geometry.
Semantic effectKey strings (attack, slime, etc.) are not image IDs and remain opaque. battleSpriteKey/iconTextureKey and field texture identifiers must resolve through asset_paths.
Drop item IDs/rates can be validated structurally, but no item or summon definitions exist in the current static source; do not invent catalogs for them.

## Verification and export

Run `--headless --path <project> --script res://dev/data_validation_smoke.gd`.
Optional user arguments `--source-baseline <external source snapshot> --snapshot <external output>` perform independent full-source parity and emit loaded definitions.
Negative cases use copies or temporary user:// JSON files that are removed; never alter authored JSON.
The Windows Desktop raw-data include filter includes `*.json` alongside existing filters. Reading the new JSON from a packaged build is not verified by T03; do not claim the prior T02 package includes these files.
