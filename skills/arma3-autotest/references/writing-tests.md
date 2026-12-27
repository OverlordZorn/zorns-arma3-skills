# Writing tests

Patterns that proved themselves in ZEIC (self test, 24 suites) and CIGS (autotest, 5 suites).

## What to test
- **Config and loading:** CfgPatches exist, `requiredAddons[]` right, every function compiled (iterate `CfgFunctions` >> tag and check `missionNamespace getVariable [...]` is code). Cheap and catches broken builds.
- **The real chain, not just the function:** spawn a unit/building and let the mod's event handlers, queues and PFHs do their work (CIGS liveFactions: EntityCreated -> queue -> items). Then check the end state.
- **UI:** open the dialog by its function, drive its controls (`lbSetCurSel`, set slider), confirm, check that it closed and acted (ZEIC T14). Closing a display can take a frame: wait for `isNull findDisplay <idd>` with a timeout.
- **Every loaded modset:** iterate config (`configClasses` over CfgVehicles with the mod's property) instead of hardcoding classes, so the same suite covers RHS, 3CB, CDLCs when those profiles are loaded (CIGS officers).
- **Regressions:** a fixed bug gets a check named after its issue (`fill is queued, not done in the same frame (#22)`).

## Rules
- **One test per behaviour, several checks per test.** A test is what shows up as BEGIN/END with a result; its checks are the lines in between. ZEIC's old `T8.1`-`T8.10` (one feature, ten checks) become one test with ten checks.
- **Ids come from the order** (`T<suite>.<test>`). Add new tests at the end of their suite, new suites at the end of the list; removing or inserting shifts the ids after it.
- **Share setup through `_ctx`**, the suite's hashmap - not through globals. Tests of a suite run in order, so a later test can use what an earlier one set up; check that it is there (`_ctx getOrDefault ["houses", []]`) and skip if not.
- **Script errors:** SQF logs most runtime errors and carries on, so the test may still report PASSED. The runner puts every `Error in expression` on the test that was running and counts that test as failed.
- **Detail on failure:** pass the value you looked at (`check`'s 3rd argument) or use `checkEqual`. "FAIL T2.2" alone sends the reader into the code.
- **Timeouts everywhere:** `autotest_fnc_waitFor` instead of bare `waitUntil`. A test is ended after its own timeout (default 120 s, 3rd entry of the test) and fails; give long tests a fitting one.
- **`uiSleep`, not `sleep`,** where the game may be paused or there is no mission time.
- **Wait in real time, measure in mission time.** `uiSleep`, `diag_tickTime` and the limit of `waitFor` run on while the game is slow or paused, sounds and effects don't. A length is a difference of `time`. On 2026-12-22 that was one of two causes why a check of the thunder's length failed in eight runs, sounds that belonged to the map were the other.
- **Expected values from the config** where the mod defines them. A list that is written down on purpose, as a second opinion, changes in the same commit as the presets. Outdated lists failed three runs in December 2026.
- **Count only your own objects.** The terrain and the game have some too (20 sound objects 2 to 3 km away on Altis). Remember what was there before, or limit the distance:

```sqf
private _before = allMissionObjects "#soundonvehicle";
[_position] call myMod_fnc_strike;
private _start = time;
private _mine = (allMissionObjects "#soundonvehicle") - _before;
private _gone = [{ (_this select { !isNull _x }) isEqualTo [] }, 20, _mine] call autotest_fnc_waitFor;
["the sound ends", _gone] call autotest_fnc_check;
["it lasts 5 s", abs (time - _start - 5) < 0.5, time - _start] call autotest_fnc_check;
```

- **Frame-exact checks unscheduled:** to check "queued, not done in the same frame", start it inside `isNil { ... }` so nothing runs in between (ZEIC T8.1).
- **Skip, don't fail,** when the environment lacks what a test needs (mod, DLC, terrain): `["ZEN not loaded"] call autotest_fnc_skip` and `exitWith`.
- **Messages** for context that isn't a check: `["spawned 5 houses at " + str _pos] call autotest_fnc_log` - shown indented under the test.
- **Clean up:** delete spawned objects and groups, restore changed CBA settings (`CBA_settings_fnc_set` writes to the profile and persists), restore the player's gear, set the suite's globals to `nil`, end its sounds and particle sources, remove its event handlers and per-frame handlers. What stays behind fails the suites **after** it: on 2026-12-22 one leftover variable and one leftover sound cost two full runs. Settings count too: a wind simulation that the weather suite switched on changed the eye test of another suite, seen only in the full run. Exception: a suite meant for inspection may leave objects - say so in its header.
- **Test area:** spawn fixtures on a grid away from the player, e.g. a helper `[_class, _index]` that places spot `_index` at `_origin vectorAdd [150 * (_index mod 8), 150 * floor (_index / 8), 0]`. Helpers go into `helpers\` under their own tag (`class autotest_helper` in `description.ext`, ZEIC's `autotest_helper_fnc_spawn`) - inside `autotest_suite` they would run as suites.
- **Server and player:** suites run in SP preview, so both `isServer` and `hasInterface` are true. Don't guard a suite away by locality unless it really needs a dedicated server.

## Macros in the mission
Mission scripts don't get the mod's `script_component.hpp` automatically. Include it by its PBO path (the addon's `$PBOPREFIX$`) at the top of a suite, and `PFUNC`, `PVAR`, `QPVAR` and the addon's own defines work as in the mod: `#include "\zrn\ZEIC\addons\core\script_component.hpp"` (verified in game with ZEIC's dev build, 2026-11-27). Without it, use the global names (`ZEIC_fnc_interiorFill_start`, `ZEIC_queue`).

## Mod-specific mission setup
`init.sqf` and `init3DEN.sqf` are the template's - don't edit them per mod. Setup a mod's tests need before they run goes into the mission's **`initServer.sqf`**, which runs before `init.sqf` starts the suites:
- CBA settings the tests rely on (CIGS: AI cigs chance 1, delay 5, all sides) - `CBA_settings_fnc_set` with the "server" source;
- the test area origin for a spawn helper (ZEIC: `ZEIC_dev_origin`);
- putting the player on the ground on a real terrain (mission.sqm can't know the terrain height).

Mission config a suite reads (`missionConfigFile`) goes into the autotest mission's `description.ext`, e.g. ZEIC's `CfgZEIC` templates and `CfgZEIC_Modifiers` - a test that passed in the old test mission may have read them from there.

## Which terrain
VR is the template's default: loads fastest, nothing in the way. A mod may run its autotest on a real terrain instead - rename the mission (`autotest.Altis`), point the `[autotest]` profile at it and keep everything else the same. ZEIC does: its collision check (a unit placed on a box) passes on Altis and fails on VR every time, and its old self test ran on Altis.
VR is flat: what slides, tilts or lies on the ground needs a slope on a real terrain too.

## More than one mission
For a second environment (e.g. Altis for stress tests on real buildings, ZEIC):
1. Copy `autotest.VR` to `autotest.Altis` (keep `autotest\` identical; `tests\` and the suite list may differ) and place the player in `mission.sqm`.
2. Add a profile: `[autotest_altis]` with `mission = "autotest.Altis"`.
3. Run it: `.\tools\autotest.ps1 default -Mission autotest_altis`.
- Flat, empty test area on Altis: the salt lake near Almyra (ZEIC uses `[23500, 18200, 0]`). Check flatness in a setup step (`surfaceNormal` at each spot) and skip if it isn't.
- VR stays the default: loads fastest and has nothing in the way.

## When the user has to act

The user often has several games and sessions on the screen and must see at a glance: is this for me, or can I ignore it? So every test, mission or script that waits for a person shows a sign on the HUD: big, white on red, at the top centre, with one sentence on what to do.

```sqf
["Open the phone (Home key)"] call autotest_fnc_yourTurn;
private _opened = [{ !isNull (uiNamespace getVariable ["mymod_phone", displayNull]) }, 60] call autotest_fnc_waitFor;
[] call autotest_fnc_yourTurn;                       // done: take it away at once
["opened within 60 s", _opened] call autotest_fnc_check;
```

- **Only while input is needed.** A sign that stands during automatic parts is soon ignored. The framework takes it away when the test ends, also after a timeout or a script error.
- **Also for "hands off":** `["Don't touch the mouse for 20 s"]`, if a test needs the real mouse or the focus.
- **Always with a time limit**, and a clear result when nobody was there.
- `test.VR` and `mptest.VR` show it by themselves as long as a task waits for this player. The type `wait` marks a task the game decides alone.
- A sign inside the game can't be seen when its window is covered. Tell the user in the chat too, before the start.
- The mod's framework has no `yourTurn` yet: copy `fn_yourTurn.sqf` from ZRN-Mod-Template and add it to `CfgFunctions`. Own missions and runners without the framework do the same.
