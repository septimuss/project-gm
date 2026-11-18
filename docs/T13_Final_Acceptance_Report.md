# T13 최종 acceptance·fresh Windows export·workflow 보고

최종 판정: **구현 및 자동/렌더/portable package 검증 PASS, 전체 acceptance는 부분 검증**이다. 물리/OS 키, 실제 held-key, 창 전체 외관과 사람의 game feel은 완료하지 못했으므로 전체를 PASS 또는 완전 종료로 표시하지 않는다. 계획된 T13의 구현·수정·export·자동 검증·문서화는 마쳤으며 새 기능이나 T14를 시작하지 않았다.

## 영역별 판정

| 영역 | 판정 | 구체적 증거 |
| --- | --- | --- |
| scoped source prototype 구현 | PASS | T01–T12 구조·데이터·필드·전투·결과·presentation 유지, 아래 scope matrix |
| source/자동 mechanics | PASS | 기존 regressions 통과, T11 독립 source 713+119=832건 일치 |
| 실제 rendered presentation | PASS(렌더 범위) | final release GPU 프레임19장, native4초/30fps 연속 AVI, sidebar 결함 수정 확인 |
| fresh release export/portable 실행 | PASS | r2 release exe/PCK만 복사, source --path/editor/외부 baseline 없이319개 검사와 정상 main 시작 |
| 일반 경로의 boss combat/clear | PASS(deterministic synthetic) | 원래80HP/6SP/9개 raw stats,23 executed actions로 victory/commit/cleared revisit. human play와 구분 |
| OS/물리 입력·normal UI 플레이 | BLOCKED/NOT_PERFORMED | Computer Use app approval timed out, state capture/input 전 차단 |
| 실제 held/OS repeat | NOT_PERFORMED | engine echo/repeated synthetic checks만 통과. OS key-down/hold/repeat로 대체하지 않음 |
| client resize/논리 scaling | PASS(engine API) |1280×720 scale2/origin0,1000×700 scale1/(180,170),640×360 scale1/origin0 |
| 창 전체 border/DPI/letterbox 외관 | BLOCKED/NOT_PERFORMED | logical Viewport capture만 존재. full-window screenshot을 제작/합성하지 않음 |
| continuous rendered motion | PASS(기술적 관찰) | native30fps120프레임에서 impact→neutral/floating/고정 UI를 확인 |
| 사람의 흔들림/game feel·source runtime motion parity | NOT_PERFORMED | authentic Phaser 실행 프레임/인간 평가 없음 |

실패가 남아 있는 core/package 항목은 발견하지 않았다. 남은 acceptance를 통과했다고 간주하지 않는다.

## 범위 감사와 보존

Source는 `D:\Projects\project-gm`, 실제 branch `master`, HEAD
`702e045aa251da95d72ed0e3d3991a042abf5598`이고 전후 `git status --porcelain`은 비어 있다.
T00 문서와 실제 source/target README·registry/controller/harness를 검토했다. T00의 별도 완성된 audit inventory 보고서는 현재 증거 폴더에서 발견되지 않아 문서의 분류와 실제 코드를 대조했다. source/planning를 혼합하여 전체 게임 완성으로 주장하지 않는다.

| source-prototype 영역 | migrated 상태 | 경계/근거 |
| --- | --- | --- |
| foundation/native scenes/assets | 구현·검증 | 고정 Godot4.7.2, Compatibility,640×360,Nearest,46개 copied catalog |
| static data/authoritative field layout | 구현·검증 | registry8파일+layout1=JSON9, IDs/순서/원본값,6 panels/6 lines/70 ground placements |
| session/routing/entry/result | 구현·검증 | GameSession owns registry/progress, SceneRouter owns lock/context/token/pending/candidate commit |
| field draw/navigation/reveal/encounters | 구현·검증 | 연결 패널·선택·이동, normal battle7×150ms reveal, boss instant reveal, matching encounter |
| damage/heal/guard/target/turn | 구현·source 검증 | pure core, 원래 formula/roll/DEX tie/SP/order 유지 |
| battle-only effects/weighted AI | 구현·source/package 검증 | Focus/Armor Break/Sting/poison refresh/expiration/periodic 및 fallback |
| victory/escape/defeat/progress | 구현·package 검증 | exact ordered HP/SP, matching panel, consecutive clears, escape discard, fresh Title reset/retry |
| battle presentation | 구현·render 검증 | native slots/sprites/atlas/menus/cursors/HP/icons/floating/world camera/fixed UI/result |
| asset preview | release에 유지·검증 | F2,4 pages,Left/Right/Escape,46/46 |
| Windows export | fresh r2 portable 검증 | x86_64 release, separate PCK, all_resources+raw JSON |
| 미래 design의 summon/persuasion/event/shop/inventory/rewards/save/chapter ending | 범위 밖 | 실제 이번 source prototype에서 구현을 입증하지 않음. T13에서 추가하지 않음 |
| Web/store/distribution/signing | 범위 밖 | Windows trial만 수행. publish/upload/credentials/signing 없음 |

Start/event/town texture나 boss cleared는 상점/이벤트/장 종료 시스템의 구현 증거가 아니다. boss clear 후 live Field 정책을 보존했다. closing/restarting process는 fresh in-memory session 정책이며 save 실패로 분류하지 않는다.

## 최종 candidate와 빌드

- Engine: `D:\Godot\Godot_v4.7.2-stable_win64_console.exe`, 출력 `4.7.2.stable.official.ed1daf0bf`.
- Main: `res://scenes/title/title_scene.tscn`.
- Preset: `Windows Desktop`, x86_64, `--export-release`, script_export_mode2, 별도 PCK.
- PE machine 실제 확인: `0x8664`(AMD64).
- renderer/display/input 설정: Compatibility,logical640×360,initial1280×720,viewport/keep/integer,Nearest,기존 resizable/input mappings. 변경 없음.
- export_filter=all_resources, include_filter=`*.json`, exclude_filter=`builds/*,exports/*`, 기존 `builds/.gdignore` 유지. console wrapper 옵션1(debug only)이므로 이번 release 출력에는 wrapper가 없고 exe+PCK 두 파일이 필수다.
- Candidate fingerprint: `4e3631258dd7c04454bec40f719ca51cde7e5946a7a108b72292463cf787e1c2`.
- [candidate manifest](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_candidate_manifest.json):189개 scripts/scenes/UID/JSON/assets/import/config/export 파일의 sorted relative path+SHA256+LF digest. target Git commit을 만들어 붙이지 않았다. documentation/build/cache는 runtime candidate 지문에서 제외했다.
- Canonical assembled dataset SHA256: `acf739122e7e6a84438552dfbde05be4952fc4535e27cad5c884d3c1d73664e7`.
- 최종 출력: `D:\Projects\project-gm-godot\builds\windows\t13-20261013-181411-r2`.
- portable 복사본: `C:\Users\septimus\.codex\visualizations\2026\10\12\01a12eee-8d13-74c1-87b3-79708a8ae91f\t13_portable\t13-20261013-181411-r2`. 내용은 같은 이름의 exe/PCK 두 파일뿐이다.
- r1 `t13-20261013-174507-r1` 및 기존 T02 build3파일/.gdignore는 해시까지 보존했다. r1은 sidebar 수정 전 후보이므로 최종 인계용이 아니다. 최신 fix는 r2에만 포함되어 있다고 구분한다.

| final 파일 | bytes | SHA256(export=portable copy) |
| --- | ---: | --- |
| project-gm.exe |109127680 |4A9EADED8955EF789AB02651ED9D2DDE80328FBB342BD2A6DB4DB33E86305668 |
| project-gm.pck |1607124 |D0BE1C274DDCCB3BF837FCFA995F5ADC3D90F473C128E3699F074B8681742EA0 |

[파일 manifest](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_build_files.json),[r1 manifest](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_build_r1_files.json),[r1 candidate](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_candidate_r1.json). 같은 engine exe가 사용되므로 r1/r2 exe hash는 같고, 최신 게임 코드/씬이 담긴 별도 PCK hash는 다르다. export 뒤 frozen candidate 파일의 drift는 없었다.

## 실제 명령과 검증

실제 옵션은 선택한 editor `--help`, 설치된 matching release template `--help`, 복사된 exported exe `--help`에서 확인했다. release는 extended `--script/--path/--main-loop` override를 제공하지 않았다. 미지원 옵션을 넘겨 main launch를 probe 성공으로 오인하지 않았다.

```powershell
$taskEngine = 'D:\Godot\Godot_v4.7.2-stable_win64_console.exe'
$taskProject = 'D:\Projects\project-gm-godot'
& $taskEngine --version
& $taskEngine --headless --path $taskProject --import
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/battle_presentation_smoke.gd'
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/battle_ui_smoke.gd'
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/battle_effects_ai_smoke.gd' -- --source-baseline '<evidence>/t11_effects_ai_baseline.json'
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/battle_core_smoke.gd' -- --source-baseline '<evidence>/t11_effectfree_baseline.json'
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/gameplay_loop_smoke.gd'
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/session_routing_smoke.gd'
& $taskEngine --headless --path $taskProject --max-fps 120 --script 'res://dev/field_reveal_smoke.gd'
& $taskEngine --headless --path $taskProject --quit-after 60
& $taskEngine --headless --path $taskProject --export-release 'Windows Desktop' 'D:\Projects\project-gm-godot\builds\windows\t13-20261013-181411-r2\project-gm.exe'

# Normal portable main: no probe argument and no source --path.
Set-Location 'C:\Users\septimus\.codex\visualizations\2026\10\12\01a12eee-8d13-74c1-87b3-79708a8ae91f\t13_portable\t13-20261013-181411-r2'
& '.\project-gm.exe' --headless --max-fps 120 --quit-after 60

# Explicit supported user-argument entry, wholly in the package.
& '.\project-gm.exe' --headless --max-fps 120 -- --packaged-acceptance --require-package
& '.\project-gm.exe' --max-fps 120 -- --packaged-acceptance --require-package --capture-dir '<external evidence directory>'
```

모든 package 작업은 복사된 폴더를 WorkingDirectory로 사용했고 실행한 task PID에만 bounded process wait/종료를 적용했다. 일반 main 실행은 probe와 별도이며 부모 editor executable이나 개발 source path를 쓰지 않았다. 종료 코드·로그를 수집했고 stray `project-gm` 프로세스는 남지 않았다.

| 최종 검증 | 결과 | exit |
| --- | --- | --- |
| import/normal main | 완료,main60frames |0 |
| presentation |689/0 |0 |
| UI(영향 retest 포함) |191/0 |0 |
| effects/AI |253/0 +119 source comparisons |0 |
| core |814/0,713 source comparisons 포함 |0 |
| gameplay loop(영향 retest 포함) |192/0 |0 |
| session(영향 retest 포함) |247/0,24 expected rejects |0 |
| reveal(영향 retest 포함) |178/0 |0 |
| field rendering |632/0 |0 |
| field navigation 최종 |204/0 |0 |
| editor standalone focused probe |314/0(초기 fix 전),manifest81/0 |0 |
| final portable normal main |probe 없음,60frames |0 |
| final portable complete probe |319/0,complete=true |0 |
| final portable GPU probe |363/0,complete=true,19 captures |0 |
| short native Movie Maker capture |4초,30fps,120frames,640×360 |0 |

[최종 검사 기록](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_verification_logs.json),[최종 export](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_export_r2.engine.log),[portable probe](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_portable_probe_r2.engine.log),[GPU probe](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_portable_display_r2.engine.log),[normal main](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_portable_main_r2.engine.log).

초기 후보 suite는 한 번 실행했고 sidebar/Title test-entry 변경 후 영향 범위(UI/session/loop/reveal/field render/navigation/package/main)만 재검증했다. core/data는 바꾸지 않아 source baseline을 재생성하지 않고 보관된713+119건을 옵션으로 재사용했다. standalone/package 기본 검사는 artifact나 baseline 파일 없이 동작한다. T12 UI 검사는 actor/HP/icon/cursor/floating/result 실제 객체를 읽으면서 cancel/SP/phase gating/효과/commit/retry를 보존하고 있음을 감사했다.

결손 리소스/24 state reject/field mask·route 실패/fractional result/pending retry는 기존의 의도된 fixture다. 별도 초기 native bounds 실패와 obsolete navigation assumption은 아래처럼 기록하고 수정했다. 최종 r2 export/package/관련 retest 로그에는 SCRIPT ERROR/ERROR/WARNING/FAIL이 없다.

## portable data/resource/gameplay 증거

focused probe는 실제 DataRegistry.DATA_FILES8경로와 metadata.layoutPath를 사용한다. JSON9개를 각각 parse/원본 SHA256 비교했고 완성 dataset의 canonical fingerprint가 개발 후보와 같았다. 모두 PCK의 `res://`에서 읽혔다. 모든46 catalog resource,41 registry asset keys, exact `battle_skill_panel.PNG`,96×39/6×13 atlas/leading space와 Silver, T11 effects/AI 및 T12 actor/pixel/presenter Script remap이 로딩됐다. export PNG가 loose source 파일로 존재한다고 가정하지 않았다.

release 환경은 editorFeature=false/debugBuild=false이고 executable path가 portable 복사본으로 기록됐다. `ProjectSettings.globalize_path("res://")`는 exported VFS에서 빈 문자열을 반환했지만 모든 raw JSON hashes/imported resources/실제 씬 실행이 통과했다. 이 값을 development filesystem path라고 오인하지 않았다.

기존 Autoloads/controller/core와 scoped provider만 사용했다. combat bundle=hit1/critical100/damage100, weighted AI unit0.99. 원본 생산 stats/skill/AI pattern/HP/SP를 변경하지 않았다. 일반 입력·adjacency·reveal 경로로 다음을 플레이했다:

| matching panel | executed actions | 실제 commit 후 ordered Hero / Cleric / Guard HP·SP |
| --- | ---: | --- |
| P_BATTLE_01(ENC_001) |5 |28/8,30/14,44/6 |
| P_BATTLE_03(같은 ENC_001) |7 |30/8,30/11,44/6 |
| P_BATTLE_04(ENC_002) |10 |30/8,30/8,44/6 |
| P_BOSS_01(ENC_BOSS_001) |23 |0/6,19/2,44/6 |

각 entry는 직전 persistent party를 정확히 받았고 transient effects/guard는 fresh였다. Focus/Armor Break/Sting/Heal, 실제 poison tick과 expiration, Hornet SP exhaustion 및 weighted Guard Break가 관찰됐다. 마지막 보스는80HP/6SP,9개 raw stat의 동일값을 검증한 뒤23 actions로 core victory에 도달했다. HP0 Hero를 임의 revival하지 않았고 남은 party로 정상 victory를 commit했다. boss cleared 이후 이동 away/back이 encounter를 다시 열지 않았으며 chapter cutscene을 추가하지 않고 live Field를 유지했다. 이는 deterministic synthetic play이며 사람이 OS 입력으로 플레이한 기록은 아니다.

Escape는 먼저 실제 Guard Break로 local SP를 사용한 후 기존 nonterminal return을 확인했다. persistent party와 uncleared panel은 유지됐고 이동 away/back 후에만 reentry했다. defeat/reset는 **명시적 local zero-HP snapshot fixture**로 분리했다. 실제 결과 확인/keypad Enter/Title fresh reset/새 게임/preview route를 거쳤지만 정상 통계로 패배한 playthrough라고 주장하지 않는다.

## 실제 렌더와 제한

[최종 release 캡처 manifest](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/manifest.json)은 실제 GPU logical root Viewport 프레임19장과 client sizes/transform/time을 기록한다.

- [Field fresh](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/field_fresh.png),[consecutive clear](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/P_BATTLE_03_field.png): 수정된 sidebar의 party/HP/키 안내가 분리되고 release B 안내가 없다.
- [원래 boss entry](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/P_BOSS_01_entry.png),[실제 boss victory](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/P_BOSS_01_victory.png),[commit 후 Field](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/P_BOSS_01_field.png): fixture HP 축소/transport outcome 대체 없이 플레이한 캡처다.
- [Preview](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/preview.png): release46/46 resources와 원래 페이지.
- [1280×720](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/resize_1280x720.png),[1000×700](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/resize_1000x700.png),[640×360](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_package_r2_captures/resize_640x360.png): 저장 이미지 자체는640×360 logical texture이며 실제 client size/transform은 manifest에 있다. 검은 여백을 덧붙이지 않았다.

[연속 렌더 AVI](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_motion.avi)는 release의 지원되는 Movie Maker가 기록한 MJPEG640×360/30fps/120frames/4초/8018582bytes다. 이미 설치된 `C:\ffmpeg\bin\ffmpeg.exe`/ffprobe로 metadata와 추출 프레임을 검토했고 설치하지 않았다. 녹화는 `--quit-after120`에 의해 초기 reveal/첫 battle actions만 캡처한 별도 작업이며 complete probe를 대체하지 않는다.0 exit를 전체 loop 완료로 세지 않았다. [movie log](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_motion.engine.log),[실제 추출 frames](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_motion_frames/frame_013.png).

impact에서 월드가 확대/흔들리고 turn/hint는 고정이며 neutral 복귀 후 floating의 rise/fade와800ms gate/1100ms life 차이를 관찰했다. T12의 separate marker, compact NO SP, Silver16/14, menu overlap 시 hint 이동, deterministic sin/cos shake 편차를 유지한다. six-slot y=-24 crop과 transient1.25 world-edge crop은 그대로 평가했고 임의로 layout/scale을 바꾸지 않았다. 원본 Phaser authentic matching-state frame/motion 캡처는 없어 exact parity는 unverified다.

Windows [computer-use SKILL.md](C:/Users/septimus/.codex/plugins/cache/openai-bundled/computer-use/26.1007.21434/skills/computer-use/SKILL.md) 및 관련 API/confirmation 문서를 읽었다. `@oai/sky`로 copied release의 실제 returned window를 선택했지만 앱 접근 승인에서 **"Computer Use app approval timed out"**가 반환되어 get-window/state/input 단계가 완료되지 않았다. OS 키 입력·whole-window capture는 PASS가 아니다. skill은 “Use node_repl JavaScript for all Computer Use actions.”로 한정하며 별도 Win32/PowerShell UI automation이나 permission prompt 우회로 대체하지 않았다. 이 인용은 도구 사용 제약이며, skill이 local export에 새 승인을 요구한 것으로 해석하지 않는다. task-started visible/hidden game processes는 정리했다.

## 수정, 파일 목록과 scope 보존

입증된 defect와 대응:

1. **release B 안내 불일치**: release renderer에 B: debug encounter가 보이나 SceneRouter.debug_open_battle은 OS.is_debug_build=false에서 거부한다. Field _ready의 안내만 build capability에 맞췄다. InputMap/route 정책은 유지.
2. **native sidebar overlap**: initial PartyInfo min/actual height116, top116→end232, NavigationHints top226으로6px 겹침. Hints도 min65→end291이 SelectionDiagnostic282와 겹쳤다. PartyInfo/NavigationHints line_spacing0만 추가. final Party min98/rect108→end224, Hints debug min56→end282, release3행은 자체 bounds 안에 있다. renderer/package captures와 native assertions로 확인.
3. **obsolete T06 harness**: B 후 Enter가 현재 TARGET_SELECT를 열었는데 test는 Escape 한 번으로 Field를 기대했다. Target→Command 취소/상태 무변경/0 actions를 명시 검사하고 command Escape 후 원래 Field assertions를 계속 실행하도록 수정. 실제 게임 정책을 바꾸지 않았다.
4. **release probe 실행 경계**: 실제 release help에 --script가 없어 Title의 명시적 `--packaged-acceptance` user flag만으로 이미 초기화된 실제 SceneTree에 in-package probe script를 설치했다. normal args/input은 영향을 받지 않고 meta guard로 재귀/중복 실행을 막았다. 이는 검사 연결이며 새로운 플레이 기능이 아니다.

수정4파일:

- [title_scene.gd](D:/Projects/project-gm-godot/scenes/title/title_scene.gd): 명시적 test CLI entry.
- [field_scene.gd](D:/Projects/project-gm-godot/scenes/field/field_scene.gd): build-dependent debug hint.
- [field_scene.tscn](D:/Projects/project-gm-godot/scenes/field/field_scene.tscn): 두 Label의 line_spacing0.
- [field_navigation_smoke.gd](D:/Projects/project-gm-godot/dev/field_navigation_smoke.gd): 실제 Target-cancel/command Escape 검사.

추가4파일:

- [packaged_acceptance_smoke.gd](D:/Projects/project-gm-godot/dev/packaged_acceptance_smoke.gd),[UID](D:/Projects/project-gm-godot/dev/packaged_acceptance_smoke.gd.uid).
- [T13_Run_And_Acceptance.md](D:/Projects/project-gm-godot/docs/T13_Run_And_Acceptance.md).
- 이 [T13_Final_Acceptance_Report.md](D:/Projects/project-gm-godot/docs/T13_Final_Acceptance_Report.md).

빌드 output 추가4파일(exe/PCK×r1/r2)은 별도다. 큰 로그/captures/baselines는 프로젝트 밖 기존 evidence 경로에 유지했다. [scope/hash review](C:/Users/septimus/.codex/visualizations/2026/10/12/01a12eee-8d13-74c1-87b3-79708a8ae91f/t13_scope_review.json)을 마지막에 생성했다. core/data/session/router/battle presentation/assets/fonts/import settings/project.godot/export_presets/기존 UID/이전 builds는 그대로다. source는 clean이고 Git init/stage/commit/tag/push, template install/download, signing, publish/upload, extra agents는 없다.

## Godot + Codex workflow 관찰

코드·JSON·리소스·entry/result/callback lifecycle을 독립적으로 읽고, headless actual scenes와 stored source comparisons, GPU captures, fresh export/portable copy를 통해 검증할 수 있었다. 데이터를 순수 core/registry에 두고 persistent session/route와 presentation을 나눈 경계가 local deterministic probe와 commit 검증을 재사용하게 했다.

import 성공만으로 runtime/dynamic resource 포함을 입증할 수 없었다. JSON raw include filter와 exported resource remap을 실제 release에서 각각 읽어야 했으며, main Title만 실행하면 T11/T12와 boss는 확인되지 않는다. 기존 preset의 include/exclude 설정은 이미 올바라 변경할 필요가 없었다. [Godot export 문서](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html)는 raw non-resource include filter와 CLI export를 설명하며, 실제 후보에서는 해당 설정과 portable reads로 확인했다.

release template의 extended CLI가 빠져 있는 점은 editor와 같은 --script 명령을 그대로 쓸 수 없게 했다. 지원되는 user arguments와 package 내부의 고정 probe path를 사용했고 외부 스크립트/프로젝트를 mount하지 않았다. [CLI 문서](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html)의 build별 옵션 구분을 참고했으며 실제 바이너리 help를 우선했다.

GDScript schema 키(defaultDurationTurns)와 JSON float/Actor int dictionary 전체 equality를 잘못 가정한 초기 probe 오류는 실제 schema/per-stat 비교로 고쳤다. section completion assertion으로 runtime 중단이0 failures처럼 보이지 않도록 했다. semantic cancellation을 모르는 과거 test의 실패도 무조건 skip하지 않고 현 controller 경로를 검사했다. native Label 최소 크기가 authored offsets보다 늘어나는 문제는 실제 렌더+get_rect/get_minimum_size로 발견했고 좁게 수정했다.

GUI launch, GPU render와 OS automation permission은 각각 별도 capability다. access approval timeout이 사람 키/whole-window 검증을 막았지만 export/package 업무는 끝낼 수 있었다. 물리 held keys·DPI·체감/의도 평가는 사람의 acceptance가 필요하다. 이 prototype에서 실제 확인한 관찰만 기술하며 일반 engine ranking, 시간 절감량, token 비용·success rate를 만들지 않았다.

## 남은 acceptance와 실행 인계

일반 빌드 실행(검사 args 없음):

```powershell
Set-Location 'D:\Projects\project-gm-godot\builds\windows\t13-20261013-181411-r2'
& '.\project-gm.exe'
```

필수 파일은 exe+같은 basename의 PCK다. 그대로 별도 폴더로 복사하면 editor/source/Codex 없이 실행된다. 개발 project 실행은 위의 Godot `--path` 명령으로 구분한다.

실제 남은 항목만 다음 protocol로 확인한다:

1. **OS/physical/keypad/held**: normal release Title Enter/KP Enter→Field, F2→Preview Left/Right/Escape, field arrows/Enter7-frame reveal, Battle Up/Down wrap/full7Hero skills+Back/disabled reason/self/single/all/cancel. Enter/arrows/Escape를 눌러 유지하며 reveal/800ms feedback/result/route에서도 double move/action/commit/새 게임이 없는지 관찰. evidence: 사용한 키·scene·횟수와 영상/문제 재현. Engine echo PASS로 대체하지 않음.
2. **whole-window/DPI**: client1280×720/1000×700/640×360을 만들고 실제 border/letterboxing까지 캡처.1000×700의 content는640×360/1배율/offset180,170;1280×720은2배율. OS border/DPI와 client 크기를 구분.8px icons/font·stationary UI·sidebar readability 확인. 현재 논리 frames에 margin을 합성해 증거로 사용하지 않음.
3. **human normal loop/boss/game feel**: normal args/production RNG로 P_START→P_BATTLE_01→P_BATTLE_03→P_BATTLE_04→P_BOSS_01, Heal/Focus/Armor Break/Sting을 사용하며 연속 party/clears/escape/reentry/victory/defeat를 확인. boss clear 후 Field 유지/no-reentry. 감각적으로 shake/zoom/reset와 떠오르는 text를 관찰하고 문서화된 transient crop 이상의 불편을 기록. deterministic package boss gap은 이미 닫혔으나 human play라고 주장하지 않음.
4. **source runtime parity(비교 환경이 있다면)**: source를 수정/설치하지 않고 authentic neutral matching-state 화면/동영상을 확보하여 source constants/asset bytes/의도된 typography·marker·shake 보정과 비교. 현재 exact frame/motion parity는 unverified.

현재 product/core/package blocker는 없다. 위 manual acceptance가 남아 있어 전체 trial의 full acceptance 종료는 보류한다. T13의 authorized 구현·검증·빌드·보고는 여기서 멈추며 T14나 새로운 gameplay를 자동 진행하지 않는다.
