# Field presentation, navigation and arrival (T05-T07)

Ownership remains GameSession (validated registry and persistent progress) and
SceneRouter (replacement, route locks and battle transport). No new Autoload exists.
FieldScene reads copied definitions/snapshots. It never starts/resets a game, loads
JSON directly, writes HP/SP/cleared, or reloads definitions.

## Entry, navigation and presentation

Field entry refreshes presentation in _ready and normalizes connected selection once
after a successful current Field transition_finished, with the router unlocked.
A live standalone Field normalizes directly. Failed/unrelated completion signals do
not normalize. Exit disconnects the listener. Entry and normalization never trigger
reveal or an encounter, including return to an uncleared Battle panel.

Pure `core/field/field_navigation.gd` remains unchanged:
- find_connected_targets(field, current_panel_id) -> Array[Dictionary], with
  panelId, direction, lineIndex; endpoints only, from branch first, opposite
  directions on reverse edges, N/NE/E/SE/S/SW/W/NW order, stable original-index ties.
- normalize_selected_target(field, snapshot) -> String; preserve connected selection
  or choose first / empty.
- cycle_target(field, snapshot, step) -> String; wrap; invalid selection chooses first
  without an additional cycle. Duplicates remain.
- movement_decision(field, snapshot) -> Dictionary; successful ok/error/destinationId/
  nextTargetId decision or ok:false/error rejection. No fallback movement.

FieldScene.normalize_selection(), cycle_selection(step), move_to_selected_target()
return bool. Navigation requires this current scene, ready definitions, a live game,
no reveal, no route and no active battle. Up/Left select previous; Down/Right select
next; Enter/keypad Enter moves to a freshly validated connected destination.
Echo is ignored and handled actions are consumed. B retains debug preparation;
it cannot race reveal. Escape uses the existing Title route and remains available
during reveal. There is no held-key repeat feature.

refresh_from_session() -> bool stays read-only. It updates native panel textures,
PC/cursor and sidebar from session snapshots and player definitions/maxima. Local
revealing status is displayed without adding a persistent reveal enum. Refresh never
normalizes selection, completes a reveal or requests Battle.

## Arrival and encounter lifecycle

Only a committed ordinary move calls _begin_panel_arrival(). Hidden movement commits
PC location and clears the optional target, then sets local is_revealing. It refreshes
the hidden cursor/sidebar and starts battle animation or instant non-battle reveal.
Previously revealed arrival does not replay.

A small local operation token plus session generation, field ID, panel ID and current
scene/route checks protects completion. _on_reveal_completed(token) ignores premature
player signals and stale/duplicate tokens. _complete_panel_arrival(token) consumes
completion before writing revealed through GameSession.set_panel_reveal, ends the
view mask, chooses the first outgoing candidate through FieldNavigation, refreshes,
then releases input protection into the existing router lock synchronously.
No await allows another movement between reveal completion and accepted Battle entry.

_try_enter_arrival_encounter(token) evaluates once per completed arrival. Eligibility
requires battle/boss, revealed, uncleared, a nonempty resolvable encounter ID, and the
same valid live field/panel with no pending route/battle. It calls only
SceneRouter.enter_battle(encounter_id, field_id, panel_id). Acceptance is distinct from
readiness; the router owns transport tokens/context and completed replacement.
Rejected/missing entry and immediate replacement failure leave revealed progress
intact and display diagnostics; refresh/callbacks do not retry. Moving away and back
to an eligible revealed panel can request a new entry.

Battle remains the existing placeholder. Escape consumes its actual escape result
and returns to Field without HP/SP writeback or automatic reentry. No Actors,
commands, damage, AI, rewards, saves or fake combat results were added.

## Native reveal player and transient visibility

`scenes/field/panel_reveal_player.gd` extends AnimatedSprite2D at
FieldRegion/World/RevealOverlay/Player. There is one reused scene-authored player:
- start(operation_token: int, panel_position: Vector2, registry: DataRegistry) -> bool
  validates all seven native 48x48 Texture2D frames before playback, builds/caches a
  local SpriteFrames, resets frame/progress, starts at 01, returns false with
  last_error for missing/invalid resources. Loader uses get_asset_path and
  ResourceLoader.exists/load with original case.
- completed(operation_token: int) emits once only after native non-looping completion.
- is_active() -> bool and cancel() -> void expose playback state/cleanup.
- cancel/exit stop playback, hide the player, invalidate its token and disconnect its
  bound native completion callback. No timer or autoplay exists.

Only hidden battle panels animate. Keys are field_panel_reveal_battle_01 through
field_panel_reveal_battle_07, explicitly ordered. Source FieldScene.ts declares
REVEAL_FRAME_DURATION_MS = 150. SpriteFrames speed is 1/0.15 FPS, each relative frame
duration 1.0, speed_scale 1.0, loop false. Nominal duration is 1.05 seconds; frame 07
is held before completion. No texture resizing/sheet generation/speed override occurs.

Boss/start/event/town reveal instantly. Missing required battle frames report the
exact key/path in last_reveal_diagnostic and logs, then use instant fallback before
eligibility evaluation. Partial playback and substitute artwork are not used.

Renderer.begin_reveal(panel_id) -> bool masks only the destination normal panel;
get_panel_position(panel_id) -> Vector2 returns its existing native position.
refresh_snapshot updates textures while preserving this local mask.
Renderer.end_reveal() restores visibility; current-session refresh restores texture.
The PC remains visible. The overlay inherits z=6 above panel/PC/cursor and below
SideUI. No persistent session value stores this view mask.

cancel_reveal(refresh_view = true) invalidates local arrival/playback, restores the
view and optionally refreshes without committing revealed. Accepted Escape-to-Title
cancels immediately; rejected navigation leaves playback valid. Scene exit cancels
and disconnects player/controller signals. Incomplete reveal preserves committed
location, hidden state, party and unrelated progress. New generation/current-panel/
replacement-scene checks prevent old callbacks from mutating new state.

## Preserved source geometry and verification

All placement is (48*gridX,12+48*gridY), top-left centered=false, unit scale, integer
coordinates, panel offset zero. PC stays native 40x40 at the same panel top-left with
no inset; panels/cursor/reveal frames are 48x48. Background, tile definition order,
line visual order, panels, marker, cursor, overlay and sidebar order remains.
FieldRegion clips (0,0,480,360); SideUI is (480,0,160,360). Hidden has texture priority,
cleared battle uses battle_cleared, cleared boss retains boss. Source typo
L_BATTLE_01_TO_BATTLLE_03 and authored directions are unchanged.
There are 90 persistent Sprite2D nodes plus one separately typed AnimatedSprite2D
player; refresh/repeated reveal retain identities and do not accumulate nodes.

Run import and dev/field_reveal_smoke.gd with --max-fps 120 for real game-time playback,
then dev/field_navigation_smoke.gd, dev/field_rendering_smoke.gd and
dev/session_routing_smoke.gd. No production animation speed is overridden.
The T07 harness checks real frames/timing, last hold, masked refresh, ordered entry,
echo/input guards, cleared/instant arrivals, expected scoped missing-frame/view/
route-failure fixtures, cancellation and stale completion.
T06/T05 movement/rendering-only cases use already revealed/cleared encounter fixtures;
pure connectivity/read-only rendering and result policies remain intact. T04 is unchanged.

GUI/physical keys/timing perception/resize/new packaged validation are NOT_PERFORMED.
Manual check: Title Enter, initial cursor, Enter onto hidden battle (01-07),
arrows/Enter/B locked during playback, Escape cancel and resume/new game, normal
Battle entry and Escape without a loop, revealed uncleared revisit, and B debug
entry. Inspect layer visibility/readability and 1280x720/1000x700 scaling.

## T08 handoff

Use the existing BattleEntryContext from SceneRouter.get_battle_entry() in Battle:
encounter_id, return_field_id/return_panel_id, entry_token, session_generation and
defensive ordered party playerId/currentHp/currentSp snapshot. Registry definitions
are owned by GameSession and returned as copied lookups. Battle rules/Actors should
remain independent of presentation; later combat exits use existing BattleExitResult
and SceneRouter.finish_battle, preserving generation/result/HP-SP policies.
T07 stops at validated entry to the unchanged Battle placeholder; no combat result
generation or T08 implementation is included.

References:
- https://docs.godotengine.org/en/stable/classes/class_animatedsprite2d.html
- https://docs.godotengine.org/en/stable/classes/class_spriteframes.html

