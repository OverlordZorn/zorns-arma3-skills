---
name: arma3-mp-test
description: Test an Arma 3 mod in multiplayer - an unattended round on one PC with a local dedicated server and two game clients (locality, join in progress, remoteExec), and a round with real players whose checklist is in the game as map tasks. Explains the mission .hemtt\missions\mptest.<world> and the runners tools\mptest-local.ps1, mptest-pack.ps1 and mptest-report.ps1, which merge the RPTs of the server and all clients into one verdict. The same in-game task list also works in the singleplayer test mission. Use when a feature has to work on a dedicated server or for late joiners, when a singleplayer autotest can't show the bug, when preparing a test session with other players, when a singleplayer test mission needs a checklist of what to look at, when adding the setup to a mod, or when a client hangs while joining a local server.
---

# Arma 3 multiplayer test

Two rounds, one mission, one log format:

| Round | Who | Finds | Run |
|---|---|---|---|
| **Local** | nobody: one dedicated server and two clients on this PC | locality, late joiners, remoteExec, server without players, script errors per machine | `.\tools\mptest-local.ps1` |
| **Players** | you and others on a real server | what only people can judge (hear, see, feels right), real network | tasks on the map, `.\tools\mptest-report.ps1` on the collected RPTs |

Do the local round first. What a singleplayer run can show belongs into the autotest (skill `arma3-autotest`), it is faster.

## The pieces

| Piece | Where | Change per mod? |
|---|---|---|
| Framework | `mptest.VR\framework\` | No. Log, player tasks, answers, checklist. Uses only commands of the game, no CBA |
| Tests | `mptest.VR\functions\fn_tests.sqf` + `stringtable.xml` | Yes. One list for the tasks, the checklist and the report |
| Scenario | `fn_scenario.sqf` (server leads), `fn_scenarioClient.sqf` (one step on a client) | Yes |
| Checks at the start | `fn_runChecks.sqf` | Yes: versions of your mod and what it needs |
| Runners | `tools\mptest-*.ps1` | Only the default of `-Workshop` in `mptest-local.ps1` |

Nothing of it ships in the mod.

The template ([ZRN-Mod-Template](https://github.com/OverlordZorn/ZRN-Mod-Template)) carries all of it; this skill only explains it. Change the framework and the runners there, not in a mod.

## Add it to a mod

A mod made from the template has it. Otherwise:

1. From the template, copy `.hemtt\missions\mptest.VR\`, `tools\mptest-*.ps1` and the `[mptest]` profile of `.hemtt\launch.toml`. For the singleplayer tasks also everything in `test.VR` except `mission.sqm`. Another map: rename the folder (`mptest.Altis`) and place the units again in 3DEN. Only one `mptest.*` folder per mod.
2. Names and `mptest_logTag` in both `description.ext` (the template's placeholder is `~PREFIX~`). The report reads the tag from there.
3. In `mptest-local.ps1`: the Workshop IDs of the mods yours needs (`-Workshop`). They have to be installed.
4. If CI checks the stringtables (`.github\workflows\validate_stringtable.yml`): leave out the missions, `exclude: |` with the line `.hemtt/missions/*`. Their keys start with `STR_mptest_`, not with the mod's prefix, and every one would be an error. The addons stay checked.
5. Run the local round **before** changing the example. The flag example has to be green on your machine first: then a later failure is yours.
6. Replace the flag: `fn_tests.sqf`, `stringtable.xml`, `fn_scenario.sqf`, `fn_scenarioClient.sqf`. Search for `CHANGE`.

## Run the local round

Read `references/shared-machine.md` of the skill `arma3-autotest` first: one Arma at a time. This round takes the slot for three processes. Run it in the background and wait for the end.

```powershell
.\tools\mptest-local.ps1
.\tools\mptest-local.ps1 -NoBuild                   # the last build again
.\tools\mptest-local.ps1 -StopAt 'EMPTY checked'    # short: ends at this line of the scenario
.\tools\mptest-local.ps1 -Options slow              # words for the mission (mptest_options)
.\tools\mptest-local.ps1 -KeepOpen                  # look around, Enter closes everything
```

- The verdict is the last line, exit code 0 or 1. Script errors count.
- **Start it from the app's Terminal panel.** Started from Claude's own tools, the clients have no Steam and nobody joins (seen again on 2026-12-22 and 25).
- RPTs and the report are in `.hemttout\mptest-local\<time>\`. Read the report, then the RPT at the failed line.
- The runner closes only what it started, and removes its mission from `MPMissions`.
- **Watch the start:** run `scripts\watch-start.ps1 -Root <checkout> -Multiplayer` of the skill `arma3-autotest` in the background next to the runner. It ends the round at once when client 1 has no Steam or the server can't load the mission, and after 3 minutes when client 1 isn't in it.

### Which parts

The rules are in `references/which-tests.md` of the skill `arma3-autotest`, with a checklist to go through before asking for the slot. For rounds:

- A round can't start at the failed step, each step needs the ones before it. Leave out whole parts instead (`-Options`, the mod's own switches, `-StopAt`).
- To confirm a fix, run the smallest part that has the failed check. If the fix touches an addon that others need, run the parts of those too.
- The final round before the merge has every related part, without the words that shorten it. All parts run every few merges and before every release.
- **A shortened round isn't marked as partial.** It says PASSED, and the parts left out are only counted as open. Name the options with every verdict.

## Write a scenario

Order matters: **empty server → client 1 → change something → client 2 joins late → both**. Most multiplayer bugs show in the third step.

- The server leads. `[_unit, "action", [arguments]] call _fnc_ask` runs one step on a client and waits, always with a time limit.
- Wait for the client's own signal (`mptest_clientUp`), never for a fixed time after the join.
- Compare what **each** client sees with what the server thinks.
- A player who leaves: `"STOP client2" call _fnc_runner`. The runner closes that client and doesn't count it as a crash. Then wait until the server has one player less, and send that client nothing more.
- **Check the test conditions first.** If the test is "they only reach each other with the feature", measure without it before. Otherwise a PASS says nothing.
- Log raw values and their course over time, not only PASS or FAIL. A bare FAIL costs another whole round.
- **Give every check its own name**: the details up to the first ` | `. The report takes two checks with the same name on one machine for one that was repeated. In a player round the later PASS then wins over the FAIL, and older runners do that in the local round too.
- For every bug you fix, keep one fixed case, switched on with `-Options` if it is slow.

### A round for one feature

A big feature gets its own round instead of making every round longer:

1. Its steps go into a file of their own, e.g. `fn_scenarioFeature.sqf`, declared in `description.ext`. It takes `"before"` (before client 2 joins: build up what the late joiner has to see) or `"after"`.
2. `fn_scenario.sqf` calls it behind a word from `-Options`:

```sqf
private _feature = "feature" in mptest_options;
if ( _feature ) then { "before" call mptest_fnc_scenarioFeature };
// ... "START client2", client 2 is ready ...
if ( _feature ) exitWith {
    "after" call mptest_fnc_scenarioFeature;
    "DONE" call _fnc_runner;
};
```

3. Run it with `.\tools\mptest-local.ps1 -Options feature`. A second word picks a part of it: `-Options feature, short`. The runner stays the template's; list the words in the mod's docs.

- What changed last comes first, and the round ends there if that fails. The rest would have to run again anyway.
- The file is called from `fn_scenario.sqf`, so it can use its helpers (`_fnc_ask`, `_fnc_check`, `_player1`). It must not reuse their names for its own, see the pitfalls.
- After a change to the test itself, a green round from before no longer counts for that check. Say so in the PR.

Pitfalls from real rounds, and what this setup can't show: `references/pitfalls.md`.

## Round with real players

How to write the tasks, prepare the session and read the result: `references/player-round.md`.

## The tasks in singleplayer

The same task list works in the normal test mission (`test.VR`), for everything one person has to see, hear or click: `references/singleplayer-tasks.md`.

## After a round

Tell the user, in this order: verdict, which tests failed and on which machine, what was **not** tested (always name hearing, real network and real accounts after a local round), where the report is. A green local round means "works on a local dedicated server with two clients", not "works in multiplayer".
