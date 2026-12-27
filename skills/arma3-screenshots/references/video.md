# A short video of a change

For what a still picture can't show: movement, timing, an effect that comes and goes. Two uses:

- **For the pull request:** 5 to 15 s that show the change. First used for ACE's visible breath and the explosives timer (2026-12-27).
- **To judge a test yourself:** you can't watch a video, but you can read a sheet of pictures at a fixed time step. It shows whether something moves, in which order and how fast. It doesn't show sound, and nothing shorter than the time step.

One still picture is enough? Then take a screenshot, it needs no focus.

## What it needs

- **The PC, for the whole run.** The recording takes the screen, so Arma has to be in front from the first scene to the last. Say so when you ask for the slot ("needs focus, PC not usable"), and tell the user right before the start. The other rules are those of every run: `references/shared-machine.md` of the skill `arma3-autotest`.
- `ffmpeg` on the path, a build with `ddagrab` (Windows). With an NVIDIA card its encoder does the work. Without one the script takes x264, which costs CPU time the game may need: look for dropped frames.

## 1. The mission

Copy the template `assets\subjectshots.VR\` as for pictures, with a launch profile and `parameters = ["-noPause"]`. Replace the pictures in `init.sqf` with scenes. This goes where the template has its camera and its `forEach`:

```sqf
showHUD false;
showChat false;
cutText ["", "BLACK FADED", 1000];
["ready"] call subjectshots_fnc_log;            // the script starts recording here
uiSleep 5;                                      // it needs a moment

{
    _x params ["_name", "_from", "_to"];
    // black: build the scene, move the camera, set the light
    [_cam, _from, _to] call subjectshots_fnc_aim;
    uiSleep 3;                                  // textures and light

    cutText ["", "PLAIN"];
    ["scene", _name] call subjectshots_fnc_log;
    uiSleep 0.5;
    // start the effect here
    uiSleep 6;
    cutText ["", "BLACK FADED", 1000];
    uiSleep 0.5;                                // the cut needs at least 0.2 s of black
} forEach _scenes;

["recorded"] call subjectshots_fnc_log;         // the script stops recording here
uiSleep 3;                                      // before the game closes, or the desktop gets into the video
```

- **The black pictures are the cut marks.** The script finds them in the recording, so no clocks have to be compared.
- **Several backgrounds in one run.** The background decides whether an effect can be seen at all (white breath needs something dark behind it). Record 2 or 3 and pick the best, a second run costs the PC again.
- Trigger the effect yourself, at a fixed time in the scene. Don't wait for chance.
- Keep each scene short, 5 to 10 s. A GIF of 14 s only just fits under GitHub's limit.

## 2. Record

In the background, from anywhere. `scripts\` is in this skill's folder:

```powershell
& '<skill>\scripts\record-mission.ps1' -Mission subjectshots -Root C:\repos\my-mod
```

It checks that no Arma runs and no Ollama model is loaded, launches `hemtt launch default subjectshots`, waits for the `ready` line, brings the game to the front, records until `recorded`, and waits for the game to quit. The result is in `.hemttout\video\<mission>\` of the checkout.

- The last line is `RECORDED` (exit code 0), `FAILED` with the reason (1) or `BUSY` (2, nothing started).
- If the game loses the focus, the recording stops and the run fails. The last line names the program that is in front instead. It happened in the first run of the explosives timer, the second one was fine.
- Options: `-Modset`, `-HemttArgs '-b -F'` (ACE needs binarize and no file patching), `-RemoveLink` (deletes the link in the Arma folder, only if it points to this checkout), `-Screen 1` (the game is on another screen), `-MaxSeconds` (default 120).

## 3. Cut

```powershell
& '<skill>\scripts\cut-video.ps1' -Raw C:\repos\my-mod\.hemttout\video\subjectshots\subjectshots-raw.mkv -Names wall,noon,evening
```

One `<name>.gif` and one `<name>-sheet.png` per scene. The number of names has to match the number of scenes. A night scene can be taken for black: lower `-Black`.

- **`-Crop 1300:1050:587:342`** (width:height:x:y in pixels of the recording) cuts away empty border, so the subject gets larger. It depends on the scene: cut once without it, look, then again with `-Only wall -Crop ...`.
- **The size:** GitHub takes a GIF up to 10 MB. The script starts with 720 px and 20 pictures per second. If the file gets too large, it takes fewer pictures, then a smaller size (`-MaxMB`, default 10). Ground with a lot of detail and long scenes cost the most: three scenes of 14 s came out at 9 to 10 MB with 12 to 17 pictures per second.
- **`-Format mp4`** or `both`: 720p, sharper and smaller (about 4 MB for 14 s), but it doesn't play by itself.

## 4. Look at it, always

Read every `<name>-sheet.png` with the Read tool. The pictures go from left to right, then down. The script prints the time between two of them. Check:

- **Only the game is in it.** A notification or another program's window on top of Arma gets recorded too, and the script can't see that. This is private data of the user: such a video is never handed on.
- The effect is visible, starts and ends in the scene, and nothing jumps.
- No black pictures, no HUD, no chat.

For a closer look at a moment, make a sheet of that second alone:

```powershell
ffmpeg -ss 2 -t 1 -i wall.gif -vf "fps=15,scale=480:-2,tile=5x3" -frames:v 1 detail.png
```

## 5. Hand it over

Send the best GIF with SendUserFile and say which scenes there are. Zorn prefers GIFs for pull requests: they play by themselves in the text. **The user drags the file into the text of the pull request**, on GitHub in the browser. Don't commit videos to the repository.

The raw recording is large, delete your own when the user has the video.

## What isn't tried yet

- The x264 way, for a PC without an NVIDIA card, in a real run.
- `gfxcapture`, a newer ffmpeg source that records one window instead of the screen. If it works with Arma, no other window could get into the video.
