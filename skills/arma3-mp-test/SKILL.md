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
4. Run the local round **before** changing the example. The flag example has to be green on your machine first: then a later failure is yours.
5. Replace the flag: `fn_tests.sqf`, `stringtable.xml`, `fn_scenario.sqf`, `fn_scenarioClient.sqf`. Search for `CHANGE`.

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
- RPTs and the report are in `.hemttout\mptest-local\<time>\`. Read the report, then the RPT at the failed line.
- The runner closes only what it started, and removes its mission from `MPMissions`.

## Write a scenario

Order matters: **empty server → client 1 → change something → client 2 joins late → both**. Most multiplayer bugs show in the third step.

- The server leads. `[_unit, "action", [arguments]] call _fnc_ask` runs one step on a client and waits, always with a time limit.
- Wait for the client's own signal (`mptest_clientUp`), never for a fixed time after the join.
- Compare what **each** client sees with what the server thinks.
- **Check the test conditions first.** If the test is "they only reach each other with the feature", measure without it before. Otherwise a PASS says nothing.
- Log raw values and their course over time, not only PASS or FAIL. A bare FAIL costs another whole round.
- For every bug you fix, keep one fixed case, switched on with `-Options` if it is slow.

Pitfalls from real rounds, and what this setup can't show: `references/pitfalls.md`.

## Round with real players

How to write the tasks, prepare the session and read the result: `references/player-round.md`.

## The tasks in singleplayer

The same task list works in the normal test mission (`test.VR`), for everything one person has to see, hear or click: `references/singleplayer-tasks.md`.

## After a round

Tell the user, in this order: verdict, which tests failed and on which machine, what was **not** tested (always name hearing, real network and real accounts after a local round), where the report is. A green local round means "works on a local dedicated server with two clients", not "works in multiplayer".
