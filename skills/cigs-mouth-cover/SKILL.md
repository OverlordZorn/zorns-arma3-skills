---
name: cigs-mouth-cover
description: Find the headgear that covers the mouth, so cigarettes, cigars and lollipops can't poke through helmets, masks, visors, balaclavas or shemags, and ship it as a compat subaddon in Immersive Cigs (immersive-cigs-rewrite). Covers the cigs_coversMouth flag, the headgear addon with one subaddon per mod or CDLC, the headgear.VR face-shot mission, tools\headgear-faces.ps1 (screenshots, scores, -Resume, -Analyze), the review page that writes the CfgWeapons config, the mouthCovered autotest suite and the per-mod PR. Use when adding mouth-cover compat for a new mod or CDLC, re-checking a mod after an update, re-sorting a run with other thresholds, extending the tool (e.g. facewear / CfgGlasses), or when a cigarette clips through a helmet or mask.
---

# Mouth-cover compat (Immersive Cigs)

A cigarette, cigar or lollipop must not go into the mouth under headgear that covers it. Which headgear does is decided from in-game pictures, never from class names or guesses. Origin: issue #429, PR #431 (flag, addon, tool), then one PR per mod (#432-#442).

## The pieces

| Piece | Where | What it does |
|---|---|---|
| Flag | `cigs_coversMouth = 1` on `CfgWeapons` (headgear) or `CfgGlasses` (facewear) | Inherited. `= 0` on a child whose own model leaves the mouth free. |
| Check | `[_unit] call cigs_core_fnc_isMouthCovered` | Used by `canStartSmoking`, `canStartSucking`, take-from-pack (goes to inventory), the loop (stops smoking when a helmet goes on), AI dynamic smoking. |
| Addon | `addons\headgear\<mod>\` | One subaddon per mod or CDLC (ACE-style), `skipWhenMissingDependencies = 1`. Existing: vanilla, 3cb, rhs_afrf, rhs_usaf, rhs_saf, csla, ef, gm, rf, sog, spe, ws. |
| Mission | `.hemtt\missions\headgear.VR\` | Close-up of a frozen face for every headgear **model** (one class per model), with and without a cigarette, then quits. |
| Profile | `.hemtt\launch.toml` `[headgear]` | Only `mission = "headgear.VR"`; chained last after a modset. |
| Runner | `tools\headgear-faces.ps1` | Builds, launches, moves pictures out while the game runs, scores the mouth area, writes the run folder and review page. |
| Review page | `tools\headgear\review.html` (template) -> `tools\headgear\<date>_<profiles>\index.html` | Cards per model, tick what covers, writes the config per mod. Run folders are gitignored. |
| Tests | autotest suite `mouthCovered` | Vanilla flags, player/AI blocked, helmet-on stops smoking, **every flagged class is a real headgear item** (catches typos). The runner also fails on "Updating base class" (wrong parent). |
| Docs | `tools\headgear\README.md`, `docs\modders.md` (flag), `docs\api.md` | The README is the user-facing manual for the tool. |

## Workflow: a new mod or CDLC

1. **Is it already done?** `ls addons\headgear`. A mod whose helmets inherit from another mod's (3CB from RHS) can still need its own subaddon: the flag is per class.
2. **Modset.** The mod must be in a launch profile in `.hemtt\launch.toml` (`extends` a base; ACE stays in, Contact never). Big profiles: `all` = 3cb + RHS + the faction CDLCs + Antistasi.
3. **Before launching** - the shared-machine rules from the `arma3-autotest` skill (`references/shared-machine.md`): one Arma at a time, wait until `ollama ps` is empty, no other session's game. The game can run in the background (own camera, no input), but say that Arma is about to start. Settings the screenshots need: HDR quality 16 (medium) or higher, no `-profiles` start parameter.
4. **Run**, in the background, and wait for it to finish (don't poll):
   ```powershell
   .\tools\headgear-faces.ps1 <profile>      # e.g. default, rhs, 3cb, all
   ```
   About 3 s per model plus loading (the 3CB/`all` modsets take 15-27 min to load and have several hundred models). `-Quick` skips the build - not when other worktrees may have launched. `-TimeoutMinutes` (default 60) - raise it for big modsets.
5. **Over ~590 models** the game stops saving screenshots (about 10 GB per session); the run ends with "screenshot failed" and prints the resume line:
   ```powershell
   .\tools\headgear-faces.ps1 <profile> -Resume tools\headgear\<run>
   ```
6. **Review.** The script opens `index.html` in the default browser (`-NoOpen` stops that). It needs a real browser - the Claude app's or an editor's file preview runs no scripts and shows no cards. Ticks live in that browser's localStorage per run, so Claude can't read them: the user reviews, clicks **Copy config** and pastes the result. Claude can help first: read `results.csv` (class, parent, addon, mod, model, status, mouthChange, cigVisible) and look at `thumbs\<shot>.jpg` of the `check` cards to propose ticks. Look at **every** picture; the score only sorts.
7. **Subaddon** `addons\headgear\<mod>\`, copied from `addons\headgear\3cb\`:
   - `script_component.hpp`: `SUBCOMPONENT <folder>`, `SUBCOMPONENT_BEAUTIFIED <Mod name>`.
   - `config.cpp`: `requiredAddons[]` = the page's comment line for that mod (`cigs_main` + the addons of the classes and their parents, other mods' included); keep `skipWhenMissingDependencies = 1`.
   - `CfgWeapons.hpp`: the page's block for that mod, with `cigs_coversMouth` written as `PVAR(coversMouth)`, under the standard header comment (see below). Grouping comments per helmet family are welcome (vanilla does it).
   - Keep every class under the parent the page wrote: a wrong parent makes the engine rebase the class.
8. **Check:** `hemtt check`, then `.\tools\autotest.ps1 <profile> -Suite mouthCovered` while working; before the PR the full run with the modset that loads the mod (`all` for mod/CDLC compats). Expected: PASSED, no script errors, no "Updating base class".
9. **PR** - one per mod (clean changelog). Branch `feat/headgear-<mod>`, title `Headgear - New: <Mod name> headgear that covers the mouth`, label `pr/new`. Body: what is flagged (count + kinds), that the subaddon is skipped without the mod, "How the classes were picked" (the run and that every picture was looked at), Tests (the autotest line). PR #432 is the model. Follow the shared PR rules (signed commits, no BUILD bump in the branch).

Header of every `CfgWeapons.hpp`:
```cpp
// <Mod name> headgear that covers the mouth (#429), from tools\headgear-faces.ps1 (run <date>, <profile> modset) and a
// look at every picture. Each class sits under its own parent: a wrong parent makes the engine rebase the class.
// = 0: inherits from a flagged class, but its own model leaves the mouth free.
```

## What counts as covering (decisions so far)

- **Covered:** masks, full-face and racing helmets, visors down (pilot, heli crew, Viper, stealth/TI), balaclavas, face wraps and shemags over the mouth, a boom mic right in front of the mouth (NATO/CSAT crew helmet).
- **Free:** caps, hats, open helmets, chin straps, a mic beside the mouth (AAF crew helmet `H_HelmetCrew_I` -> `= 0` under its flagged parent).
- First vanilla run, mouth change: covering 0.39-0.74, crew mic 0.33, chin straps 0.15-0.29, free <= 0.09. Hence the thresholds `covered >= 0.35`, `check >= 0.12`.
- `check` also means the headgear did not go on (`worn` false) - look at the picture.
- `cig visible` is only a hint: the cigarette draws through most masks and visors.

## Sorting a run again

No game start, same pictures, other thresholds:
```powershell
.\tools\headgear-faces.ps1 -Analyze tools\headgear\<run> -CoveredAbove 0.35 -CheckAbove 0.12
```
Ticks already made in the browser for that run stay (same run name).

## Pitfalls

- **No pictures**: HDR quality below 16, or the game started with `-profiles`. The script stops with that hint.
- **Screenshots folder over 250 MB**: the game stops saving. The script moves pictures out while the game runs and warns above 150 MB; `maxScreenShotFolderSizeMB` in the `.Arma3Profile` raises the limit.
- **"The cigarette does not show in the baseline"**: the cigarette class (`CIG_CLASS` in `init.sqf`, `cigs_apollo_cig0`) changed or failed to load.
- **The mod's name in the config is wrong (ACE for vanilla)**: the mission logs `configSourceModList select 0` (the mod that defines the class), not `configSourceMod` (the last one that changed it). The page maps the game's own folders (expansion, enoch, ...) to vanilla.
- **A dragged cigarette still goes in** (inventory/arsenal by hand): known, out of scope - it can't be lit and stops at once.
- After any run, discard the game's re-save of `mission.sqm`; BUILD bumps go on `main` (shared rules).

## Changing the tool

Read `references/internals.md` before changing the mission, the runner or the review page (log line format, mouth square, scores, the page's config writer, facewear as the open extension).
