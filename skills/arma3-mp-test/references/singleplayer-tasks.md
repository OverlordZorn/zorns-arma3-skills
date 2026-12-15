# The same tasks in the singleplayer test mission

The framework needs no server and no second player. In `test.VR` it turns "start the game and look around" into a list of what to check, with an answer and a note for each point.

## Use it

`hemtt launch test`, start the preview, Map > Tasks. Afterwards: `.\tools\mptest-report.ps1 -Mission test.VR`.

| File in `test.VR` | Change per mod? |
|---|---|
| `functions\fn_tests.sqf`, `stringtable.xml` | Yes: the tasks and their texts |
| `functions\fn_setup.sqf` | Yes: builds the scene of a task, also again |
| `functions\fn_teleport.sqf` | Yes: where a task's link takes you |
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

- Set the scene up by script, so every task starts the same way. Give a task that changes something the link `_fnc_again`.
- One list for both missions: give a test that needs several players `["task", isMultiplayer]`. It then has no task in singleplayer.
- `reports` never asks for more answers than there are players, so a test with two answers also works alone. Check that the question still makes sense.
- Remove a task when its question is answered for good. The list is for what is open now.
