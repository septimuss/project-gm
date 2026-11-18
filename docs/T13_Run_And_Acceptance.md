# T13 run and acceptance

Final Windows release: D:\Projects\project-gm-godot\builds\windows\t13-20261013-181411-r2\project-gm.exe.
Keep project-gm.pck beside the executable with the same basename. This preset
does not emit a console wrapper for release. No editor, npm, TypeScript, source
assets, external baseline or Codex artifact is required to play.

## Normal startup

```powershell
# Development project, using the selected Godot editor binary.
& 'D:\Godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\Projects\project-gm-godot'

# Standalone release; use this output directory as the working directory.
Set-Location 'D:\Projects\project-gm-godot\builds\windows\t13-20261013-181411-r2'
& '.\project-gm.exe'
```

The main scene is res://scenes/title/title_scene.tscn. Enter/keypad Enter explicitly
starts a fresh session. Closing/restarting the process starts fresh; disk saves,
rewards, inventory and chapter ending are outside this migration trial.
F2 retains the four-page asset preview. B is a debug-only Field hook; the release
does not advertise it. Normal gameplay has no test controls.

## Explicit in-package acceptance

Official release templates disable extended --script/--path overrides. The
existing Title only installs dev/packaged_acceptance_smoke.gd on the already
initialized real SceneTree when the explicit user argument
--packaged-acceptance is present. A SceneTree metadata guard prevents recursive
startup. No new Autoload, input action or replacement combat engine exists.

```powershell
& '.\project-gm.exe' --headless --max-fps 120 -- --packaged-acceptance --require-package
```

The focused probe uses production JSON/Autoloads/core/controllers, existing loop
utilities, local combat bundles 1/100/100 and weighted AI unit0.99. It never lowers
boss HP, changes stats/AI patterns, adds SP, writes persistent screenshot fixtures
or loads production files from source disk. It runs normal connected progression
P_START -> P_BATTLE_01 -> P_BATTLE_03 -> P_BATTLE_04 -> P_BOSS_01, supported
attacks/heal/Focus/Armor Break/Sting, actual RESULT commits, cleared revisit,
escape/reentry, explicit local zero-HP defeat/reset and preview/keypad paths.

Nine actual registry JSON paths are parsed and byte-fingerprinted; canonical
assembled dataset digest is acf739122e7e6a84438552dfbde05be4952fc4535e27cad5c884d3c1d73664e7.
All 46 imported catalog resources, case-correct keys, atlas frames/Silver and
T11/T12 scripts are checked. No external baseline is required.

Optional --capture-dir <external-directory> requires a display renderer and writes
actual 640x360 logical frames plus native1280x720/1000x700/640x360 client transforms.
These do not capture Windows borders or letterbox pixels. Use a 60-second external
process watchdog and inspect exit/logs, not merely whether the process launched.
--manifest-only and --field-layout-only are narrow preparation/diagnostic modes;
they do not replace a complete acceptance run.

## Verified and remaining

Final portable r2: 319 headless assertions, 363 display assertions with 19 frames.
Core 814 including713 stored source comparisons; effects/AI 253 including119
comparisons; presentation689; UI191; loop192; session247; reveal178; rendering632;
navigation204. All final runs exited0. Full 4-second native 30fps Movie Maker AVI
also recorded impact/neutral/floating/fixed-UI transitions.

A release Field hint falsely advertised debug-only B, and native party-label
minimum height116px overlapped hints by6px. T13 only hides B outside debug and
sets PartyInfo/NavigationHints line_spacing0. Party rectangle ends224; hint starts
226. The old navigation harness now explicitly cancels TARGET_SELECT to COMMAND
before command Escape returns to Field, preserving all subsequent behavior checks.

Human/OS key holds, physical keypad, full-window screenshots/DPI/letterbox appearance,
normal input without probe, subjective motion/game feel and source-runtime frame
comparison remain unverified. Computer Use app approval timed out before game
state capture/input; no held-key or whole-window PASS is claimed.

See docs/T13_Final_Acceptance_Report.md for exact hashes, portable evidence paths,
scope/limitations and the manual protocol. T13 implementation/export/automated
verification is finished; full human acceptance remains partial. Do not start T14.
