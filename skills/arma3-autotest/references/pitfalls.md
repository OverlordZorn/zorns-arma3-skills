# Pitfalls seen in real runs

| Symptom | Cause | Fix |
|---|---|---|
| Game hangs at start, runner times out | A missing dependency shows a modal popup (e.g. RKSL for 3CB BAF) | Fix the launch profile's mod list. |
| A popup "Warning Message" mid-run, tests or screenshots missing | A config lookup failed in a modal way (e.g. `removeItems` on a CfgGlasses class -> No entry) | Fix the call; the popup blocks until clicked. |
| The mission starts 2-3 times in one session | hemtt opens it in the editor, and the autotest run is itself an Eden preview (`is3DENPreview` can't tell them apart) | Keep state in `uiNamespace`; report only the last finished pass. |
| The game sits on the debriefing for minutes | `endMission` waits for Continue | `debriefing = 0` in `description.ext` (template has it). |
| `Updating base class` lines fail the run | A class in the mod's config inherits from the wrong parent (often a preset for another mod) | Fix the inheritance; never filter the line out. |
| A test that "worked yesterday" now fails with old behaviour | The file-patching junction points at another worktree | See `shared-machine.md`. |
| False FAILED with errors you never wrote | Another game ran at the same time; the runner read its RPT | One game at a time, see `shared-machine.md`. |
| Two games started within seconds of each other, the verdict belongs to the other one | The RPT was picked by its time. The third line of every RPT is the game's command line with its checkout | Check that line before you trust the result. `watch-start.ps1` does it, the runner of 2026-12 doesn't yet. |
| The game hangs before the first test, popup "Script \z\ace\... not found" | A link `z\ace` in the Arma folder, left by an ACE3 test, points at another checkout | Remove the link, not its target. |
| The RPT ends after "starting the preview" | The game is paused on the loading screen: the launch profile has no `-noPause` | `parameters = ["-noPause", "-noPauseAudio"]`, or extend `base`. |
| "The tests did not finish (no DONE line)" although a custom mission ran | Its log lines have no `[ AUTOTEST ]` prefix | Log them as the framework does. |
| Very slow terrain init, timeouts | GPU shared with a local LLM or a second game | Wait for a free GPU, see `shared-machine.md`. |
| Objects are still counted right after `deleteVehicle` | They are gone in the next frame | `autotest_fnc_waitFor` with a short timeout before `count allMissionObjects ...`. |
| Informational counts vary between runs (e.g. "N units without items") | Randomised loadouts in some mods | Log them (`autotest_fnc_log`), don't check them. |
| `git status` shows `mission.sqm` and `script_version.hpp` changed after a run | The game re-saves `mission.sqm` (Category1 -> Category0); hemtt bumps BUILD | Discard the `mission.sqm` change. Handle BUILD as the shared rules say. |
