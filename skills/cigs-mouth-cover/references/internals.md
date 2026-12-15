# How the face-shot tool works

Three files work together; change them together.

## Mission: `.hemtt\missions\headgear.VR\`

- `init3DEN.sqf`: starts the preview 3 s after the editor is up; after the preview ends with `uiNamespace headgear_done`, closes the editor and quits through the main menu (`BIS_fnc_shutdown`). Same chain as `autotest.VR` (see the `arma3-autotest` skill, `references/unattended-launch.md`). `uiNamespace setVariable ["headgear_keepOpen", true]` keeps the game open.
- `init.sqf`: strips the player (no weapon, headgear, goggles, NVG), face `WhiteHead_02`, noon, no fog, then `enableSimulation false` so pictures differ only at the headgear and the cigarette. Fixed camera 0.9 m in front of the face, FOV 0.2, aimed just above the mouth.
- Collects `CfgWeapons` classes with `scope >= 1` and `ItemInfo >> type == 605`, groups them by `ItemInfo >> uniformModel`; shoots the first class of each model.
- Per model: headgear on, wait 1.5 s, shot, cigarette (`addGoggles CIG_CLASS`) toggled, wait 0.3 s, shot. The cigarette alternates on/off, so each model needs one change. Every `screenshot` waits 2 frames after (`diag_frameNo`): the picture comes from the next frame drawn.
- `skip.txt` in the mission folder (written by `-Resume`) skips the first N models.

RPT lines, prefix `[cigs][headgear] `, fields joined by `|`:

| Line | Fields |
|---|---|
| `class` | class, parent, model, addon, mod, displayName |
| `nomodel` | class, parent, addon, mod, displayName (not shot, but in the inheritance tree) |
| `count` | classes, models |
| `skip` | models skipped |
| `model` | shot name (`hNNNN`), model, class shot, worn (`true`/`false`) |
| `ERROR` | `screenshot failed`, shot name |
| `done` | `true` / `false` |

`addon` = `configSourceAddonList select 0`, `mod` = `configSourceModList select 0` (the defining mod, not the last one to touch the class).

Pictures: `Screenshots\cigs_headgear\base_cig.png`, `base_nocig.png`, `hNNNN_cig.png`, `hNNNN_nocig.png`.

## Runner: `tools\headgear-faces.ps1`

- Refuses while `arma3_x64` runs. Clears old pictures from every profile's `Screenshots\cigs_headgear`, warns at 150 MB.
- `hemtt launch <profiles> headgear [-Q]`, then moves pictures to `<run>\shots` every 3 s until the game exits (timeout kills it).
- Takes this run's RPT (newest after the start), keeps the tagged lines in `log.txt`. On `-Resume`: the old log's class lines + the first N model lines + the new session's model/done/ERROR lines; the old baseline stays.
- Analysis (also `-Analyze`), C# helpers via `Add-Type` on System.Drawing:
  - Mouth square: bounding box of the pixels that differ between `base_cig` and `base_nocig` (480 px grid, channel-sum threshold 60), centre of it, side 1.6x the box (at least 6 % of the height).
  - `mouthChange` (`cover`): share of the 48x48 mouth square that differs between `hNNNN_cig` and `base_cig`. Status from it: `covered >= CoveredAbove`, `check >= CheckAbove` or not worn, else `free`.
  - `cigVisible` (`vis`): cig/no-cig difference with the headgear, divided by the same without headgear.
  - Thumbnails: full height, 3:2 cut around the mouth, 360 px, mouth square drawn in yellow.
- Writes `results.csv` (invariant culture numbers) and `index.html` = template with `/*DATA*/null` replaced by the JSON (`run`, `profiles`, thresholds, `noModel`, `tree` = class -> [parent, addon, mod], `cards`).

## Review page: `tools\headgear\review.html`

- Filters by status, search, per-run ticks in `localStorage` (key per run name); `covered` cards start ticked. Reset clears them.
- Config writer (`output()`): ticked classes = 1; any class in the tree that inherits from a ticked class and isn't ticked = 0. One block per mod (game folders such as `expansion`, `enoch`, `heli`, `orange` count as vanilla). Within a block, parents of the same mod are emitted first; other parents only declared (`class X;`). The comment line lists `requiredAddons` = addons of the emitted and declared classes.
- It writes `cigs_coversMouth`; the subaddon uses `PVAR(coversMouth)`.

## Open extension: facewear (`CfgGlasses`)

The flag and `isMouthCovered` already handle facewear; nothing is flagged and the tool shoots only headgear. The cigarette itself sits in the goggles slot, so a facewear item can't be worn with the cigarette on. A facewear pass would: collect `CfgGlasses` with `scope >= 1` (grouped by `model`), shoot each with `addGoggles` and no cigarette, compare against `base_nocig` inside the mouth square measured from the baseline, and write a `CfgGlasses` block. Gas masks and respirators are the main target. Plan it with the user before building it.
