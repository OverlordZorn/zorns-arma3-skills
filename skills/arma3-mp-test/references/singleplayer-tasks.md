# The same tasks in the singleplayer test mission

The framework needs no server and no second player. In `test.VR` it turns "start the game and look around" into a list of what to check, with an answer and a note for each point.

## Use it

`hemtt launch test`, start the preview, Map > Tasks. Afterwards: `.\tools\mptest-report.ps1 -Mission test.VR`.

| File in `test.VR` | Change per mod? |
|---|---|
| `functions\fn_tests.sqf`, `stringtable.xml` | Yes: the tasks and their texts |
| `functions\fn_scene.sqf` | Yes: builds the scene of a task |
| `functions\fn_clean.sqf` | Only when a scene leaves more behind than objects (settings, hints, menu entries) |
| `functions\fn_setup.sqf`, `fn_back.sqf` | No: the two links of every task |
| `framework\` | No, the same as in `mptest.<world>` (`mptest-pack.ps1` warns when they differ) |
| `mission.sqm` | Leave it alone, the tasks place what they need by script |

A mod with an older `test.VR` gets everything but `mission.sqm` from the template.

## What belongs here

| Question | Where |
|---|---|
| Can a machine decide it? | Autotest, not here |
| Does one person have to see, hear or click it? | Here |
| Does it need a second player or a late joiner? | `mptest.<world>` |

Good tasks here: is the text readable on a bright background, does the model look right from close up, does the menu entry make sense, is the sound too loud.

- Every task has one link, "Set up and take me there": it clears the last scene, builds the new one, resets the steps and the answer, and takes the player there. The same link repeats the task.
- A scene puts everything it creates into `mptest_sceneObjects`. Watch for what the game adds by itself: a ruin (`BuildingChanged`) or a crater stays otherwise.
- Let the scene report whether it is complete. The report then shows a broken scene as FAIL and not as the player's problem.
- One list for both missions: give a test that needs several players `["task", isMultiplayer]`. It then has no task in singleplayer.
- `reports` never asks for more answers than there are players, so a test with two answers also works alone. Check that the question still makes sense.
- Remove a task when its question is answered for good. The list is for what is open now.
