# Session and routing API (T04)

Autoload order is GameSession (`game/game_session.gd`) then SceneRouter (`game/scene_router.gd`).
Neither script declares a colliding class_name. Their Nodes survive resets and scene replacement.
GameSession explicitly owns the T03 DataRegistry and one SessionState; SceneRouter owns route locking and battle transport lifecycle.

## Definitions and mutable progress

GameSession initializes definitions once in _ready. `initialize() -> bool` does not reload on repeated calls; `retry_initialization() -> bool` is the explicit retry/reset operation.
`definitions_ready() -> bool`, `has_game() -> bool`, and `get_last_error() -> String` distinguish valid definitions from a live game.
`get_registry() -> DataRegistry` is for copied definition lookups; do not reload this owned registry outside GameSession.

SessionState is the scene-independent RefCounted class at `core/session/session_state.gd`.
Construct it with an already validated registry for pure checks.
`start_new_game(field_id = "FIELD_001") -> bool` initializes ordered integer HP/SP and only the starting field.
`reset_progress() -> bool` restores full party values, clears all field runtimes/selection/active field, and leaves no live game.
GameSession exposes these operations for explicit data reset, but normal navigation uses SceneRouter.

GameSession snapshot API:
- `get_session_snapshot() -> Dictionary`: hasGame, generation, lastConsumedToken, activeFieldId, ordered party, fields keyed by field ID.
- `get_party_snapshot() -> Array[Dictionary]`: playerId, integer currentHp/currentSp only.
- `get_current_field_id() -> String`.
- `get_field_snapshot(field_id = "") -> Dictionary`: fieldId, currentPanelId, optional selectedTargetPanelId, panelStates keyed by panel ID with revealState/cleared.
- `get_field_definition(field_id) -> Dictionary`: complete copied T03 definition.

Validated update API (all return bool):
`enter_field(field_id)`, `set_current_panel(field_id, panel_id)`, `set_selected_target(field_id, panel_id = "")`,
`set_panel_reveal(field_id, panel_id, reveal_state)`, `set_panel_cleared(field_id, panel_id, cleared)`, `update_party(updates)`.
A valid field is initialized lazily and reused on revisit. Reads never initialize/reset a field.
Panel setters check membership; adjacency, target ordering and reveal eligibility belong to T06/T07.
Empty selected target removes the optional key. HP/SP batches validate all entries before mutation and then clamp to definition maxima.
Finite integral numeric values (including integer-valued JSON floats) are required before conversion; fractional values, NaN/INF, wrong types, unknown/duplicate/nonparty IDs are rejected.
Persistent setters are blocked during a route or active battle; combat writes back through BattleExitResult.
All returned snapshots and lookup structures are deeply copied. Registry definitions never become runtime state.
There are no Actors, status effects, inventory/rewards or disk saves in the persistent party.

## Transport contracts

`core/battle/battle_entry_context.gd` declares BattleEntryContext extending RefCounted.
Fields: entry_token:int, session_generation:int, encounter_id:String, return_field_id:String, return_panel_id:String.
`get_party_snapshot() -> Array[Dictionary]`, `copy() -> BattleEntryContext`, and `to_dictionary() -> Dictionary` are defensive.
Entry validates a live active field/current panel, configured battle/boss encounter, existing registry references, generation/token and the ordered party snapshot.

`core/battle/battle_exit_result.gd` declares BattleExitResult extending RefCounted.
Construct with `BattleExitResult.new(outcome, entry, party_snapshot)`. Metadata links to the entry token/generation/encounter/return IDs.
Outcome is victory, defeat or escape. `get_party_snapshot()`, `copy()`, and `matches(entry)` are available.
Victory requires a complete ordered party snapshot; escape/defeat do not use changed battle HP/SP.
SessionState.apply_battle_result(entry, result) implements the pure policies and consumed-token/generation rejection.
The production router additionally requires its current active entry; arbitrary/stale/duplicate transport is never accepted as an active battle.

- victory: validate/write full ordered HP/SP, restore return field/panel, preserve earlier progress, reveal/clear the matching battle or boss panel.
- defeat: fresh party, empty field runtimes and no live field; Title. Later explicit new game creates the starting field.
- escape: preserve persistent HP/SP and all field progress/location/selection; Field. No writeback or escape roll.

## SceneRouter

Scene keys/paths are centralized in SCENE_PATHS. Public methods return request acceptance, not scene-ready completion:
`start_new_game()`, `to_title()`, `to_field()`, `open_assets()`,
`enter_battle(encounter_id, field_id, panel_id)`, `debug_open_battle()`,
`finish_battle(result)`, `escape_battle()`, `retry_pending_result()`.

`is_busy() -> bool`, `get_last_error() -> String`, `has_active_battle() -> bool`,
`get_battle_entry() -> BattleEntryContext or null`, `get_pending_result() -> BattleExitResult or null`.
Entry/result getters copy transport objects. Tokens increase monotonically and are never reused on new game.
`transition_finished(scene_key:String, success:bool)` reports only accepted requests; concurrent/rejected requests return false with a diagnostic.
Locking starts synchronously on acceptance and lasts through SceneTree.scene_changed after destination readiness.
Scene changes are deferred out of input callbacks. The existing scripts ignore echo and mark mapped input handled.

A short-lived SessionState candidate is validated through GameSession for gameplay-changing routes.
Only after the engine accepts replacement does GameSession accept that candidate; no second persistent progress owner is kept.
Entry is published before Battle _ready. An immediate replacement failure drops the candidate, restores the entry, retains a retryable pending result and unlocks.
After result completion/new game, active entry and pending result are invalidated. Autoload Nodes are never freed.
Going to Title/Preview preserves progress and cannot bypass an active battle result.
`get_transition_count()` counts completed replacements for focused diagnostics.

The B hook is debug-only: first uncleared battle/boss panel in source order with a valid encounter; explicitly prepare its location/reveal via validated state APIs, then enter Battle.
It is labeled in Field. No adjacency, movement, animation or automatic encounter entry is implemented.
If none is eligible, show the router diagnostic. There are no UI fake victory/defeat controls.

## T05 integration and verification

Field reads `GameSession.get_registry().require_field(field_id)` (or get_field_definition) plus `GameSession.get_field_snapshot(field_id)`.
Render from those copied structures. Never reset/new-game in Field or Battle _ready; do not cache a mutable State reference across routes.
Standalone Field/Battle starts show missing-session/context diagnostics and Escape safely returns to Title.
Title Enter/keypad Enter explicitly starts a new game; F2 opens the existing four-page preview without creating gameplay.
The debug CLI `-- --verify-assets` remains supported via SceneRouter.

Run imports, `res://dev/data_validation_smoke.gd`, then `res://dev/session_routing_smoke.gd` under the actual registered Autoloads.
The new harness includes pure state, isolated second-field fixtures, defensive snapshots, result replay/order/type checks, actual readiness-bound scene replacement, buffered synthetic inputs, concurrent requests, an isolated immediate-failure router subclass and standalone safety.
Do not use parser checks without the project's Autoload environment as proof of routing behavior.
GUI appearance/physical keys/resizing and packaged raw JSON/new code reading remain separate pending checks.
T04 does not export, run an old build, or implement real field movement, reveal animation or combat.
