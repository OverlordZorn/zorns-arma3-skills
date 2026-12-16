# Which tests to run, and when

Arma is one slot for everybody, so a run should only contain what can still tell something new. Decided 2026-12, after a day with 49 runs.

| When | Run |
|---|---|
| Working on a feature, after a fix | Only what failed or expired, on the default modset |
| **Final run before the merge** | Every **related** suite and multiplayer part, also those that passed before |
| **Every few merges, and before every release** | **Everything**, on `main`: all suites without `-Suite`, all parts of the multiplayer round |
| Asset-only change (textures, models, stringtable) | Nothing: `hemtt check` + CI |

The full run is the safety net for what the final run leaves out. Without it the final run would have to contain everything.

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

Keep a table in the mod's docs: addon, the addons it needs, its suites, its multiplayer parts. If a suite has no clear addon, it is always related.

## The final run

1. Merge `main` in, commit everything, `hemtt check` clean.
2. Confirm the single fixes first, with the smallest part that shows them. The final run comes **after** the last change, also after the fixes from a multiplayer round. Otherwise it is outdated before the merge.
3. Singleplayer: `-Suite <all related suites>`. Multiplayer: every related part, without the words that shorten it.
4. The PR names the suites and parts that ran, and the commit. The runners of 2026-12 still print "run all suites before a PR" next to a partial verdict: this page is newer.

If it fails:
- **The mod changes:** confirm the fix with the failed suite, then repeat the final run.
- **Only a test file changes:** repeat only that suite or part. The mod is the same, so the other results count. Say so in the PR.

A PR that touches presets, mod compats or class inheritance still needs all suites on the big modset: there everything is related.

## Full runs on main

Whoever merges looks when the last full run was (`git log --merges --oneline <its commit>..main`) and asks for the next one after a few merges, at a time that suits the user. No release without a full run on the released commit. If it fails, the merges since the last one are the suspects.

## Before you ask for the slot

On that day about half of the repeats came from the tests, not from the mod. Check without the game:

- **Every test has a check.** One without counts as failed. Measurements belong into a mission of their own.
- **Lists are sorted before they are compared**, and limits come from a measured value, not from a guess.
- **Helpers:** no script errors (`hemtt check`, `lint_sqf`). A script error fails the test that was running, even if its checks passed.
- **Multiplayer mission:** playable slots, `isPlayable=1` in `mission.sqm`.
- **The exact command works:** lists don't survive `powershell.exe -File`, `-Workshop 1,2` arrives as one string. Use `-Command "& '<script>' -Workshop 1,2"`.
- **Multiplayer starts from the app's Terminal panel.** Started from Claude's own tools, the clients may not reach Steam.
- **Settings of this PC win over the mission.** CBA settings in the user's profile can beat the mission's `cba_settings.sqf`. Known on Zorn's PC: ACE weather and ACE's wind simulation are off. The test switches on what it needs by itself, or checks it first and stops.
- **Known bugs of a dependency** that the mod works around: the test objects need the workaround too.
- **Enough logging** that a failure explains itself. Several fixes in one run are fine if each has its own check.

## Stop a run that can't work

Five runs of that day never got as far as a test and took 37 minutes. The signs come early:

| Sign | Normal | Stop |
|---|---|---|
| Singleplayer: `INIT` line in the RPT | 20 to 30 s after the start | after 2 min, big modsets later |
| Multiplayer: server hears from client 1 | 22 to 35 s after `START client1` | after 3 min |
| `SteamAPI initialization failed` in a client's RPT | never | at once |

`scripts\watch-start.ps1` of this skill does that. Start it in the background right after the runner, with the same checkout:

```powershell
& '<this skill>\scripts\watch-start.ps1' -Root <checkout>                 # autotest
& '<this skill>\scripts\watch-start.ps1' -Root <checkout> -Multiplayer    # mptest-local
& '<this skill>\scripts\watch-start.ps1' -Root <checkout> -Minutes 30     # big modset
```

It closes only the game of that checkout; the runner then ends by itself with FAILED. It doesn't know missions without an `INIT` line (shots, measurements): give those their own limit. Never repeat a stopped run before the cause is found.
