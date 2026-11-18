# Battle presentation and committed field loop (T12)

BattleScene owns one local BattleState, one BattleRolls provider and a defensive
BattleEntryContext from the registered SceneRouter. GameSession continues to own
definitions and persistent progress. No core, transport, router or session rules
are replaced. Confirmed terminal outcomes now submit the finished ordered party
through the existing BattleExitResult/SceneRouter contract.

## Initialization and input

- _ready() builds the native presenter, reads the actual active entry and owned
  registry, then calls BattleActorFactory.create_from_entry(entry, registry).
- Missing context/definitions or failed assembly produces ERROR with Escape for
  the existing safe return policy. There is no default encounter.
- route_ready is false until the actual successful Battle transition_finished
  unlock. The idempotent _activate() also observes SceneTree.scene_changed for
  direct standalone scene safety; it checks current_scene and router.is_busy().
- No enemy action or command runs from _ready while the router is locked.
- Initialization happens once. Each scene disconnects its readiness listeners and
  scene-owned timer callbacks on exit.
- Up/Down use battle_select_previous/battle_select_next. Enter/keypad Enter reuse
  confirm; Escape reuses cancel. All prior Field/Title/Preview bindings survive.
- Mapped events are consumed once. Key echo, readiness/route locks, departed
  scenes, ENEMY_WAIT confirms and ACTION_FEEDBACK commands/cancel are ignored.

## Controller phases and core calls

COMMAND -> TARGET_SELECT (Attack), SKILL_SELECT (Skill), ACTION_FEEDBACK (Guard),
or an accepted escape route (Escape). Command order is Attack, Skill, Guard, Escape.

SKILL_SELECT follows the actor's original skill_ids, including S_00 as in the
source BattleScene.getActiveActorSkills(), followed by Back. S_00/S_01/S_02/S_04/
S_05 retain effect-free skills. S_03 Poison Sting, S_06 Focus and S_07 Armor Break
are enabled through capability checks using the caller's copied effect definitions. Missing definitions and insufficient SP have explicit reasons.
A disabled confirm cannot spend SP, draw rolls, mutate state or advance a turn.

_begin_skill() uses BattleTargeting.target_ids(). enemy_one/ally_one enter
TARGET_SELECT; enemy_all/ally_all/self execute the complete ordered core list
immediately. The self branch is covered with an isolated supported Heal fixture,
not a fake JSON definition. Target navigation wraps. The retained target identity
is revalidated on confirmation, so a removed/defeated target cannot silently
become another target. Cancel returns to the originating command/skill menu;
Skill Escape and Back return to COMMAND.

_execute_skill() calls BattleActionExecutor.execute_skill() once.
Guard calls execute_guard() once. _adopt_action() adopts only an executed result,
retains its ordered feedback/messages, and never completes/advances the turn again.
Failures retain local state and a usable menu/diagnostic. Core rules are not
duplicated in the controller. Effect-bearing actions pass effect_definitions to the executor. Before a new turn,
core result is checked and an
initially defeated current actor is explicitly skipped through bounded
BattleState.advance_turn(). Actor identities/order/dead slots remain intact.

## Timers and lifecycle

A living enemy/boss enters ENEMY_WAIT. The one-shot scene-owned EnemyTimer is
configured for 0.3 seconds. After existing lifecycle validation, _on_enemy_timeout()
calls BattleEnemyAi.choose() with local copied definition maps and the separate
_create_ai_roll_provider(). Exactly one weighted plan uses the same skill executor,
SP/target/feedback path. No-plan completes the actor once through complete_turn();
it enters bounded feedback with a diagnostic and caps repeated no-plan cycles.
Corrupt state/definitions/provider faults produce ERROR and stop scheduling.

Every executed action enters ACTION_FEEDBACK for the one-shot FeedbackTimer's
0.8 seconds. Feedback is presentation data; rendering does not reapply damage.
The executor completes duration/periodic processing once before adoption. The
next-turn callback only checks result/current actor and schedules; it never ticks.
RESULT retains the last action feedback and stops both timers.

At most one timeout connection belongs to each pending operation. Bound callbacks
carry the local operation number, entry token, session generation and current
actor ID. _timer_valid() additionally checks phase, readiness, current scene,
router lock, live game/generation and the full actual active entry. Timer stop,
disconnect and operation invalidation happen before accepted escape/scene exit.
An illegal enemy action produces ERROR instead of an automatic retry loop.

## Native presentation (T12)

battle_presenter.gd owns a Node2D World/Camera2D and a layer-10 CanvasLayer
FixedUI/UI. Native forest (640x360), bodies (120x120), HP/effects/cursors/floating
text use the world camera; menus/turn/hints/errors/result remain fixed.
Textures resolve through DataRegistry and imported res:// paths, with local caches.
Exact battle_skill_panel.PNG case is preserved. Native cursor is 32x32, turn plate
64x32, result panel 320x240; source command 64x72 and skill 128x96 images stretch
to the requested bounds. Missing resources diagnose each key/path once and use
source body/background/cursor/panel shapes. No asset or import bytes changed.

battle_layout.gd ports six 120x120 slots per side in [2,3,4,5,0,1] actor-array order.
battle_actor_view.gd keeps body bottom-center (60,96), HP center (60,90), HP text
(60,80), effects (60,100), cursor (60,0), relative to slot. Allies flip horizontally.
Depth=100+slot.y and original insertion order preserve ties. Defeated actors stay,
with one container alpha 0.45; border alpha 0.65 before container modulation.
The HP bar is 48x5, left-edge green fill/clamped ratio, empty/normal/active source
colors and 1/2px border. Integral HP/cost text has no .0; fractional HP remains exact.
More than six actors per side produce explicit capacity diagnostics and inspectable
retained actor/state entries; no invented slot layout or gameplay truncation.

Five reusable effect slots read BattleEffects.indicators category/ID order.
8x8 icons/gap2 use optional imported iconTextureKey or source color/symbol fallback.
Overflow draws first four plus grey ellipsis; metadata retains every effect ID.
No duration digits, permanent name/SP roster, target-name list, or rolling debug
labels are drawn. Actor IDs/names/phase/ordered recent messages remain inspectable
through actual actor views and view_snapshot; EntryDiagnostic is inspector-only.

battle_pixel_text.gd slices the 96x39 atlas into shared 6x13 AtlasTextures, row-major,
zero margin/spacing, exact leading-space character sequence. _draw reuses frame
indices, uppercases, maps unknown to ?, and supports source widths/alignment,
integer scale, tint and four cardinal black outline offsets. Shorter text resizes
storage rather than leaving stale glyphs. Result titles use scale 2.
The source omits > from its atlas: separate triangle markers reserve the same
two-character prefix (12px), without adding artwork/glyphs or showing ?.

Command bounds are source 104x100 (four rows); skill bounds width160, row22,
padding6, gap4, active-slot center-facing placement/fallback/clamp. Hero's SP header,
seven original skills and Back occupy nine rows/210px. Source long NO SP lines
use a compact ! only when necessary; costs remain visible and full reason appears
in the selected fixed hint. Exceptional fixture names alone can abbreviate.
TARGET_SELECT shows one native cursor; multi-skill preview and multi-action feedback
keep complete ordered intended targets. Periodic poison targets never create extra
cursors. RESULT hides all cursors. Single actions clear feedback target previews.

Actual Godot rendering made Silver 9/10px hint/prompt text too small, so hints and
prompt use 16px, diagnostic text14px (same font). A nine-row/bottom-slot panel can
overlap the source (16,328) hint band; only then the fixed hint moves to (16,40).
Panel/row/world geometry stays unchanged. These are documented presentation fits,
not claims of identical nominal typography. Errors/retry appear below native
result artwork at y303; the title/prompt remain local (0,-21)/(0,24).

### One-time events and visual lifecycle

Controller _record_visual_event copies feedback, previous/next turn indices,
in-progress status, executed effectKind, intended multi-target IDs and entry
token/generation into a monotonically numbered local event. _adopt_action and
initial defeated-cursor recovery are the only producers. Render deduplicates
event IDs and rejects stale token/generation or cancelled visuals. Display TURN
increments once only for in-progress lower-index adoption; it is not core state.

Source damage/critical/heal/miss/guard strings/colors stack above each actor's
cursor anchor at 18px intervals, outline1, rise18/fade1100ms/Sine ease-out.
No state.messages replay, no_effect text, or invented buff/expiration/Guard-start
numbers are emitted. Guard mitigation feedback comes from the actual executor.
Temporary nodes/tweens clean on completion, support concurrent events and cancel
on accepted exit/shutdown. Their lifetime remains independent of the native 800ms
gameplay gate; they never tick effects, spend SP, roll RNG, route or submit results.

Executed damage/special (including miss) triggers world shake100ms, zoom1.25 over
80ms, reset scheduled90ms and neutral return120ms/Sine ease-out. Shake amplitude
is Godot logical screen (640,360)*0.006 = (3.84,2.16) with local deterministic
sin/cos oscillation, independent of every RNG. This is a documented cross-engine
interpretation, not frame-identical Phaser shake. Camera center stays (320,180).
Fixed CanvasLayer is unaffected. RESULT preparation resets camera; accepted route
requests cancel all visual work. Failed accepted result routes rebind the retained
context for usable RESULT/retry without reemitting events or restarting gameplay.

## Committed result confirmation (T10)

_confirm_result() is the single terminal result-confirmation boundary. It requires
the current live scene, route_ready, RESULT phase, a valid actual retained entry,
a terminal state.get_result() matching _displayed_result, and no in-flight route.
It extracts state.party_runtime() in original player order including zero HP,
constructs BattleExitResult.new(outcome, entry, party), then calls
SceneRouter.finish_battle(). Guard/effects/summons/enemies are not persisted.
Battle never calls GameSession party/clear/reset setters or applies results in Field.

- Victory Enter: Return to Field. The router validates and commits exact integral
  HP/SP, restores the matching field/panel, reveals/clears only that panel and
  preserves previous progress. No healing, revival or SP replenishment is added.
- Defeat Enter: Return to Title. The existing reset restores fresh party and
  empty field runtimes/current field/selection, with no live game. Explicit
  Title Enter starts a new field; ordinary Title/Preview navigation preserves it.
- Ordinary COMMAND/ENEMY_WAIT Escape retains the existing escape policy, discards
  local battle damage/SP and leaves the encounter uncleared. Menu cancellation,
  ACTION_FEEDBACK cancel and RESULT Escape policies are unchanged.

Displaying RESULT, finishing feedback and refreshing controls never commit.
result_in_flight and _leaving are set only on accepted requests. Native callbacks
are invalidated, while local state/entry remain available until scene replacement.
Success and context/pending cleanup belong to the existing router lifecycle.
On immediate rejection no flags or progress are changed; a retry diagnostic is
displayed. On accepted route failure transition_finished clears submission flags
while preserving RESULT/state/context and the retained pending result.

If get_pending_result() is present, the controller verifies its original metadata,
outcome and party against the current local terminal state, then calls the existing
retry_pending_result(). It does not construct another transport/token on that path.
Without pending transport, a corrected still-valid local terminal state can submit
freshly. An incompatible retained pending result is rejected explicitly. Fractional
HP/SP and incomplete/reordered/duplicate snapshots remain session validation errors;
there is no rounding, filtering, token rewriting or silent escape fallback.

## Cleanup and T13 handoff

All terminal effects are cleared by complete_turn() and idempotently again by the
controller terminal branch; final HP/SP/messages/feedback are preserved. Accepted
Escape/scene shutdown also clears local effects and invalidates callbacks. Rejected
Escape/result does not discard recoverable local state. T10 finish/pending retry,
fractional validation and exact matching-panel writeback remain unchanged.

T12 presentation implementation is complete. Core/session/router/data/settings were
unchanged. Export/raw JSON/new script packaging remains T13 work. Selected binary
main scene is res://scenes/title/title_scene.tscn. Launch with --path
D:\\Projects\\project-gm-godot. The existing development B opens a real validated
encounter from Field; normal Enter/movement/reveal entry remains covered.

Real NVIDIA Compatibility frames were captured with the actual view/controller
harness, 640x360 logical texture, no mock image composition or persistent-state
screenshot staging. Geometry, atlas, alpha, menu/cursors, effects, actual action
feedback, boss asset placement and result/rejection were inspected. 1280x720
uses scale2/origin0; 1000x700 uses scale1/origin(180,170), stationary logical UI.
These are logical captures and native screen transforms, not whole-window
screenshots of bars/chrome or physical drag/held-key verification.

Manual T13 acceptance still needs physical keyboard/held-key feel, complete boss
combat/field route in packaged code, whole-window letterbox appearance and motion
comparison against authentic Phaser frames. Transient zoom deliberately crops
world edges, including far-left feedback; neutral frames are not cropped.
Static 1x/2x captures do not prove subjective shake/animation parity.
Keep the font-size/hint fit, missing/capacity diagnostics and exact retry/progress
behavior visible in that review. Stop after T12; no export or installation here.

## Verification

dev/battle_effects_ai_smoke.gd checks pure mechanics and independent source parity,
normal Focus/Armor Break/Sting victory/commit, Hornet Sting and SP fallback, reused
effect badges, rejection/escape preservation, and isolated periodic lethal skips
with zero RNG draws and actual party poison damage writeback.

dev/gameplay_loop_smoke.gd additionally checks two normally entered real-action
victories sharing ENC_001, exact pre/post party values, regular/boss cleared
revisits, preserved zero-HP members, escape after SP use, defeat/new game,
stale/invalid/fractional results and failed replacement/pending retry.
The first two victories override rolls only and use real definitions/stats/actions.
Dead-member/defeat current-HP fixtures and an isolated boss transport fixture are
explicitly identified separately. The failure router is an extra isolated Node;
the registered Autoloads are not replaced. Its exact retained transport is copied
to the original router's scoped test pending slot to check successful real retry.
No persistent session setter/write-protection bypass is used during Battle.

dev/battle_ui_smoke.gd runs with real registered Autoloads and real scene entry,
synthetic buffered key events, native controls/core/timers and game-time bounds.
Only a controller subclass overrides local initial state/rolls/skill lookups;
optional missing-texture presentation is isolated. JSON/registry definitions and
persistent write protection remain intact. A narrowly scoped existing router
lock tests rejected result return; no Autoload replacement or session bypass.

dev/battle_presentation_smoke.gd extends the existing UI fixture utilities and
tests actual new views/resources, all 1..6 slots, capacity diagnostics, native
dimensions/flip/draw order/HP/effect/overflow/reuse, exact glyph mapping/scale,
all six party menu anchors, nine Hero rows/NO SP fit, cursors/Heal/self, event
dedup/stale tokens/concurrent cleanup, native timer/camera samples and result/
Escape lifecycle. Section completion assertions make aborted checks fail.
--capture-dir <external directory> enables actual display frame_post_draw captures
and 1280x720/1000x700 resize transforms; do not request captures with --headless.
All fixtures use local defensive snapshots/copies and real registered Autoloads.

T12 updates only obsolete UI-shape assertions in battle_ui_smoke.gd and
battle_effects_ai_smoke.gd to actual actor views, atlas HP, effect metadata, native
cursors, emitted floating text and result titles. Existing behavioral checks remain.
Final counts: presentation headless689/display734 (20 captures); UI191;
effects/AI253 +119 source cases; core814 including713 source cases; loop192;
session247 (24 expected rejections); reveal178. Every final run exited0 with no
script/runtime errors or warnings. Independent 832-case baselines were reused,
not regenerated. Main Title ran 60 headless frames successfully.

Run selected binary with --headless --path D:\Projects\project-gm-godot:
--import
--max-fps 120 --script res://dev/battle_presentation_smoke.gd
--max-fps 120 --script res://dev/battle_effects_ai_smoke.gd
--max-fps 120 --script res://dev/gameplay_loop_smoke.gd
--max-fps 120 --script res://dev/battle_ui_smoke.gd
--max-fps 120 --script res://dev/battle_core_smoke.gd
--max-fps 120 --script res://dev/field_reveal_smoke.gd
--max-fps 120 --script res://dev/session_routing_smoke.gd
--quit-after 60

The earlier T08/T04 harness changes only remove obsolete placeholder expectations:
T08 still checks encounter/isolation/escape; T04 checks actual local PLAYER_01 HP
instead of the old entry text. All original reveal/token/return tests are retained.
T10 updates only T09's obsolete temporary-result expectations and the dependent
fixture setup after defeat/next-panel selection. Escape-no-writeback, input,
core and reveal checks remain intact. T11 only changes former effect-disabled
expectations, absent/malformed definition diagnostics and scoped deterministic
weighted providers. Production weighted AI remains active. No export, installation, source edit or
Git action is performed.

Timer reference: https://docs.godotengine.org/en/stable/classes/class_timer.html
Native one-shot Timer nodes are used; measured completion can vary by one frame.
