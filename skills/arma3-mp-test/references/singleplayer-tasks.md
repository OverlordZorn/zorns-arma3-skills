# The same tasks in the singleplayer test mission

The framework needs no server and no second player. In `test.VR` it turns "start the game and look around" into a list of what to check, with an answer and a note for each point.

## Add it

1. Copy `framework\`, `functions\fn_preInit.sqf`, `fn_tests.sqf` and `fn_teleport.sqf` and `stringtable.xml` from the template mission into `test.VR`. Leave its `mission.sqm` alone.
2. From the template's `description.ext` take `mptest_logTag` and `class CfgFunctions`, without `scenario`, `scenarioClient` and `setFlag`. Without `runChecks` as well, unless you copy it.
3. `initServer.sqf`: `[] spawn mptest_fnc_taskServer;`, and create what the tests need. `initPlayerLocal.sqf`: `[] spawn mptest_fnc_taskClient;`. Both files also run in singleplayer and in the 3DEN preview.
4. Read the answers after the run: `.\tools\mptest-report.ps1 -Mission test.VR`.

## What belongs here

| Question | Where |
|---|---|
| Can a machine decide it? | Autotest, not here |
| Does one person have to see, hear or click it? | Here |
| Does it need a second player or a late joiner? | `mptest.<world>` |

Good tasks here: is the text readable on a bright background, does the model look right from close up, does the menu entry make sense, is the sound too loud.

- Set the scene up by script, so every task starts the same way. Add a link "set this up again" when a task changes something.
- One list for both missions: give a test that needs several players `["task", isMultiplayer]`. It then has no task in singleplayer.
- `reports` never asks for more answers than there are players, so a test with two answers also works alone. Check that the question still makes sense.
- Remove a task when its question is answered for good. The list is for what is open now.
