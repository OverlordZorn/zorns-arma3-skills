# Pitfalls of the local round

From the first rounds with ACRE Extended, 2026-12. "Assumed" means concluded or from the documentation, not seen in a run.

## Server and clients

| Symptom | Cause | Fix |
|---|---|---|
| Client hangs at the start screen, the server sees nobody | `-ip=127.0.0.1` on the server: server and client both use UDP port + 2 | No `-ip`. `loopback = 1` keeps others out |
| The second client is kicked or the first one drops | Both use the same Steam account | `kickDuplicate = 0`, `BattlEye = 0` in `server.cfg` |
| Client 1 never joins, its RPT says `SteamAPI initialization failed` | The runner was started from Claude's own tools (runs of 2026-12-22 and 25) | Start it from the app's Terminal panel |
| The round hangs before client 1, the server's RPT repeats `You cannot play/edit this mission` | An addon that the mission needs isn't in the build: wrong branch or an old build (30 min on 2026-12-17) | Build the branch the mission belongs to. `watch-start.ps1 -Multiplayer` stops it when the line comes the third time. Once is normal, good rounds have it too |
| The mission starts only with the first player | No `persistent` and `-autoInit` | Both are set by the runner. Needed to test an empty server |
| Mission parameters have only their defaults | `-autoInit` skips the lobby (assumed) | Switch test modes on with a file in the PBO: `fileExists "scenario.txt"` |
| Clients run at a few fps | Windows without focus are throttled | `-noPause`, small windows, low settings in their own `-cfg` |
| Your own Arma profile changed | Clients without their own `-profiles` and `-cfg` | One folder per process, the runner does that |

The `server.cfg` values were always used together. Which of them are strictly needed wasn't tried one by one.

## Locality and timing

| Symptom | Cause | Fix |
|---|---|---|
| Something never reaches a joining player | Their unit is local to the server for the first frames, the client is ready about a second later | The client reports itself (`mptest_clientUp`), or the server retries |
| A late joiner sees the old state | The command has a local effect, `remoteExec` without a JIP id | A JIP id, or a public variable the client reads on joining. The flag in the template shows it |
| One client appears twice in the report | The Steam UID is empty in preInit | Don't keep a machine id before the UID is there (`fn_machineId.sqf`) |
| A value is old after a teleport | Caches of the mod or its dependencies | Wait for a new value, not for a time |
| A change is undone seconds later, only on the server | The client that created the thing sends its first state late (ACRE2: a new radio, up to 5 s) and overwrites the change | In the mod, wait until that first state is there. In the test, one case right after creating it, all others some seconds later |
| A static object stands in another place on each machine | `setPosASL` after creating it was only seen on the machine the object is local to, the others kept the place of creation | `createVehicle` with `"CAN_COLLIDE"` at the final place. Compare `getPosASL` and `local` on every machine |
| `selectionPosition [name, 1, "BoundingBox"]` gives zeros | A dedicated server has no visual LODs (assumed), and a client right after joining hasn't loaded the model yet | Measure the point once on a client and use fixed values |
| The scenario loses a player after a respawn | It is a new unit, looked up by a value from the join | `EntityRespawned`, then the player's name |

## The test itself

| Symptom | Cause | Fix |
|---|---|---|
| PASS although nothing was tested | The test condition wasn't true in the first place | Measure the condition first and log it |
| FAIL on every machine with the same value | The test's reference is wrong, not the mod: `getPosASL` of a model can be beside what you see of it | Before blaming the mod, compare the raw values of all machines and work out the expected one a second way |
| The corrected check fails again | The correction was tried on one kind of machine only | Check where each value comes from on the server, a client and a late joiner |
| A script error in a helper that worked before | Helpers are looked up at call time: a called file with its own `private _fnc_x` replaces the caller's `_fnc_x` for everything it calls | Own names in every file. Compare the `_fnc_` names before a round |
| Script errors that only the test causes | A function made for unscheduled code is called from the scheduled scenario | `isNil { ... }` around the call, as the mod does it |
| An object set up by the test measures a metre off | On a slope a static object without a direction is tilted, tall ones most. VR doesn't show it | `setVectorUp [0, 0, 1]` if players place it upright |
| The test players die while they are moved | Speed and falls after `setPos` (assumed) | `allowDamage false` and no velocity during the move; an unplanned death is a FAIL of its own |
| FAIL although the mod works | The step was shorter than the calculation it waits for | Log the course over time, wait for a change |
| The runner stops after a successful build | PowerShell 5.1: `*>&1` with `$ErrorActionPreference = 'Stop'` turns a line on stderr into an error | Redirect only `6>&1` |
| The player's current task jumps back to the first open one | `setTaskState "CREATED"` takes the current task away, and `setCurrentTask` does nothing for the task the game had last | Don't set `CREATED` on the current task, and set `taskNull` before every `setCurrentTask` (`fn_taskClient.sqf` does both) |
| A question counts as passed although nobody answered | The player did all steps, and the report took that for the result | Steps only prove that the task was done; the report says OPEN |
| `hemtt` reports an invalid checksum for the mission PBO | Files not sorted by name | The packer sorts them, also `scenario.txt` |

## Radio mods (ACRE2)

- TeamSpeak has to be closed: its plugin connects to one of the two games. The runner checks that when ACRE2 is in `-Workshop`.
- Speech can be simulated: give each client a made-up speaker ID and raise the events the plugin would raise. That shows the signal quality ACRE2 calculates, not what anyone hears.
- ACRE2 calculates one signal at a time per client. Ask for one path, wait for the answer, then the next.
- Terrain between two points is not enough for "no contact": points 1.7 km and 2.8 km apart still had contact. Measure the direct path first.

## What this setup can't show

- Hearing anything, TeamSpeak and its delay.
- Real network: ping, lost packets, desync.
- Different Steam accounts: both clients have the same UID, so nothing that depends on it (bans, whitelists, saved progress).
- BattlEye, signature checks, server mods that filter `remoteExec`.
- Interfaces that need a person: Zeus, arsenal, dialogs.
- More than two players.
