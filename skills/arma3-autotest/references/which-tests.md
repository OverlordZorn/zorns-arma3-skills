# Which tests to run, and when

Arma is one slot for everybody, so a run should only contain what can still tell something new. Decided 2026-12, after a day with 49 runs.

| When | Run |
|---|---|
| Asset-only change (icon, texture, model, stringtable) | Nothing: `hemtt check` + CI |
| Small change in code: which symbol is shown, order of a list, position, colour | The one suite that checks it. None does: nothing |
| Working on a feature, after a fix | Only what failed or expired, on the default modset |
| **Final run, once, right before the pull request is created** | Every **related** suite and multiplayer part, also those that passed before |
| **Every few merges, and before every release** | **Everything**, on `main`: all suites without `-Suite`, all parts of the multiplayer round |

The full run is the safety net for what the final run leaves out. Without it the final run would have to contain everything.

## Small changes

On 2026-12-26 the ACE phone got new symbols, one wish of the user after the other. Four of them meant a run with all three suites each time (runs 239, 252, 253, 254, about 5 min each), and before one of them only three image files and the loop test had changed. The reason each time: a picture was needed, and the autotest takes it.

- **"The whole addon is related" counts for the final run only.** In a mod or feature with one addon every suite is related to every change. While working, take the one suite that checks what you changed.
- **Pictures come from a shots mission** (skill `arma3-screenshots`), not from the autotest. Until there is one, put the pictures into a suite of their own and run only that.
- **Collect small wishes.** Build them, `hemtt check`, show the image file itself, and go on. One run when the user has no more of them.
- **Name the news in the slot request:** what changed since the last pass, and what this run can show that the last one didn't. "Repeat of run 252" is not a reason. No answer: no run.
- **Loop and measuring suites** leave the suite list when their question is answered, or every later run waits for them and fails on them.

## While working

- **The expensive suite comes last.** Run the new or changed suite alone first. A suite that goes through everything (STORM: `stormPresets`, about 13 min) only once that one is green, and again in the final run. On 2026-12-23 four STORM features took 14 to 21 min per run with it, and 1 to 3 without. A leftover of the new suite makes every one of its tests wait and fail.
- **Two failures, then a diagnosis.** If the same check fails a second time, the next run logs the raw values and changes nothing else: what was counted, where, how far away, by which clock. On 2026-12-22 one check failed in eight runs (70 min). The run that logged every sound with its distance found the cause in 8 min, and it was in the test.

## A pass expires

A pass belongs to a suite, not to a single test: tests of a suite often build on each other. It is valid until one of these changes:

1. the addon the suite tests,
2. an addon that one needs - `requiredAddons[]` in its `config.cpp`, followed all the way down,
3. the suite's file, its helpers, the mission's settings or the framework,
4. the modset or the version of a mod in it.

Example (ACRE Extended): a check of the relay case passed at 15:51 and failed at 18:40. In between, a fix changed the addon `housings`, which the relay case needs. The short round in the middle had left that check out.

Write down with every pass: suite, commit, modset, RPT. Commit before the run, or nobody can tell later what was tested. Then plain Git answers whether it still counts, here for a suite of `fx_weather`, which needs `core` and `main`:

```powershell
git diff --name-only <commit> -- addons/main addons/core addons/fx_weather include .hemtt/missions/autotest.VR ':(exclude)addons/main/script_version.hpp'
```

- Nothing listed: the pass counts, leave the suite out. Uncommitted changes are listed too, but new files only once they are added.
- Only files of *other* suites listed (`tests\fn_other.sqf`, their helpers): the pass counts too.
- `script_version.hpp` is left out because every `hemtt launch` changes the build number in it.
- In doubt it has expired.

## What is related

The suites of every addon the branch changes (`git diff --name-only main...HEAD -- addons`), **and of every addon that needs one of those**. The second half is what finds the surprises. A change to the base addon of a mod therefore means all suites.

`scripts\related-suites.ps1` of this skill works that out from the code and prints the command with the reason for each suite. It only reads:

```powershell
& '<this skill>\scripts\related-suites.ps1' -Root <checkout>
& '<this skill>\scripts\related-suites.ps1' -Root <checkout> -Files addons/core/XEH_preInit.sqf   # what would this change need?
```

It knows an addon's needs from `requiredAddons[]` and from the functions and variables its code uses, and a suite's addons from the names in it. In doubt a suite is related. If it is wrong for a mod, write the table: `-WriteTable` prints a draft, corrected and saved as `docs\addon-suites.md` in the mod it wins over the guess. A suite that isn't in the table is always related.

It knows only the singleplayer suites. Multiplayer parts are in the last column of the table.

## The final run

Once, when the work is done and right before the pull request is created. Not after each step on the way there.

1. Merge `main` in, commit everything, `hemtt check` clean.
2. Confirm the single fixes first, with the smallest part that shows them. The final run comes **after** the last change, also after the fixes from a multiplayer round. Otherwise it is outdated before the merge.
3. Singleplayer: `-Suite <all related suites>`. Multiplayer: every related part, without the words that shorten it.
4. The PR names the suites and parts that ran, and the commit. The runners of 2026-12 still print "run all suites before a PR" next to a partial verdict: this page is newer.

If it fails, or something changes after it:
- **The mod changes:** confirm the fix with the failed suite, then repeat the final run.
- **Only assets change** (icon, texture, model, text): nothing to repeat.
- **Only a test file changes:** repeat only that suite or part. The mod is the same, so the other results count. Say so in the PR.

A PR that touches presets, mod compats or class inheritance still needs all suites on the big modset: there everything is related.

## Full runs on main

Whoever merges looks when the last full run was (`git log --merges --oneline <its commit>..main`) and asks for the next one after a few merges, at a time that suits the user. No release without a full run on the released commit. If it fails, the merges since the last one are the suspects.

## Before you ask for the slot

Most repeats come from the tests, not from the mod: 30 of 50 failed runs from 2026-12-22 to 25. Check without the game. `scripts\preflight.ps1 -Root <checkout> -Launch default,<profile>` of this skill looks for the points marked with (p):

- **Every test has a check.** One without counts as failed. Measurements belong into a mission of their own.
- **Lists are sorted before they are compared**, and limits come from a measured value, not from a guess.
- **Helpers:** no script errors (`hemtt check`, `lint_sqf`). A script error fails the test that was running, even if its checks passed.
- **Multiplayer mission** (p): playable slots, `isPlayable=1` in `mission.sqm`.
- **The exact command works:** lists don't survive `powershell.exe -File`, `-Workshop 1,2` arrives as one string. Use `-Command "& '<script>' -Workshop 1,2"`.
- **Multiplayer starts from the app's Terminal panel.** Started from Claude's own tools, the clients may not reach Steam.
- **Settings of this PC win over the mission.** CBA settings in the user's profile can beat the mission's `cba_settings.sqf`. Known on Zorn's PC: ACE weather and ACE's wind simulation are off. The test switches on what it needs by itself, or checks it first and stops.
- **Known bugs of a dependency** that the mod works around: the test objects need the workaround too.
- **Enough logging** that a failure explains itself. Several fixes in one run are fine if each has its own check.
- **Nothing left behind.** A suite ends without its global variables, sounds, particle sources, helpers and event handlers. The suites after it fail on them, not the one that forgot them.
- **The right clock**, and values that fit the branch: `writing-tests.md`.
- **The game can't pause** (p). `-noPause` and `-noPauseAudio` in the launch profile, also for a shots mission whose profile doesn't extend `base`. They don't help against Esc: ask the user not to click into the window.
- **No foreign link in the Arma folder** (p). A leftover `<Arma 3 dir>\z\ace` that points at a checkout makes every mod load that ACE, and the game hangs on a popup (three runs, 78 min on 2026-12-17). Whoever sets such a link removes it right after the run.
- **Room for the pictures** (p). At the limit of the Screenshots folder the game stops saving, see `arma3-screenshots`.

## Stop a run that can't work

Five runs of 2026-12-16 never got as far as a test and took 37 minutes, four of the next night 108. The signs come early:

| Sign | Normal | Stop |
|---|---|---|
| Singleplayer: the mission's first line in the RPT | 25 to 32 s after the start, 101 s on a busy PC | after 3 min, big modsets later |
| Multiplayer: the server asks for client 1 (`START client1`) | 20 to 80 s after its start | after 5 min |
| Multiplayer: the server hears from client 1 | 22 to 35 s after `START client1` | after 3 min |
| `SteamAPI initialization failed` in a client's RPT | never | at once |

`scripts\watch-start.ps1` of this skill does that. Start it in the background right after the runner, with the same checkout. It works for shots missions too:

```powershell
& '<this skill>\scripts\watch-start.ps1' -Root <checkout>                 # autotest, shots mission
& '<this skill>\scripts\watch-start.ps1' -Root <checkout> -Multiplayer    # mptest-local
& '<this skill>\scripts\watch-start.ps1' -Root <checkout> -Minutes 30     # big modset
& '<this skill>\scripts\watch-start.ps1' -Root <checkout> -Games 2        # the runner starts two games in a row
& '<this skill>\scripts\watch-start.ps1' -Root <checkout> -Pattern 'MYTAG ready'   # a mission with its own log lines
```

`You cannot play/edit this mission` in the server's RPT is **not** a sign: 39 of 39 good rounds have that line once. Until 2026-12-26 the script stopped healthy servers because of it.

It closes only the game of that checkout, and reads only an RPT whose header names it. The runner then ends by itself with FAILED. Without `-Pattern` it looks for the `INIT` line of an autotest or the first `[<mission>] ...` line, as the shots template writes it. "starting the preview" doesn't count, a paused game has that line too. Never repeat a stopped run before the cause is found.
