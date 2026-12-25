---
name: arma3-models
description: Create and change 3D models for an Arma 3 mod from code - unbinarized (MLOD) .p3d files with LODs, geometry, shadow, memory points and named selections, their model.cfg (skeleton, sections, animations), rvmat materials and PAA textures, without Object Builder. Contains a p3d reader/writer, a checker that finds what the game only reports in its log, and a starter that builds a crate with an opening lid. Use when a mod needs a new object, housing, item or prop model, when changing, turning, recolouring or adding memory points, selections or animations to a .p3d, when baking or painting its textures, or when a model is invisible, inside out, washed out, moves the wrong way, can't be hit or walked into, or the RPT says "Subskeleton index out of range", "Warnings in ... shadow" or "CfgModels/default.sections".
---

# Arma 3 models from code

A model is a **script in the mod's repo** (`tools/models/<subject>.py`) that writes everything into `addons/<addon>/data`: the `.p3d`, `model.cfg`, `.rvmat` and textures. Changing the model means changing the script and running it again; never edit the output by hand. This works well for man-made things (boxes, cabinets, machines, tools, lighters). For organic shapes, clothes, weapons and anything rigged to a body, use an existing model and only change it (`scripts/mlod.py`).

What is here:

| File | What for |
|---|---|
| `scripts/mlod.py` | reads and writes MLOD `.p3d` byte for byte: load, save, selections, turn; as a script: summary, `--faces`, `--rename` paths, `--roundtrip`. Needs only Python |
| `scripts/check_p3d.py` | checks models and their `model.cfg` before the game does. Run it after **every** build |
| `assets/crate/make_crate.py` | starter: a crate with a lid, all LODs, `model.cfg` and materials, plain Python, no Blender |
| `references/p3d.md` | axes, winding, which LODs, what each must hold |
| `references/model-cfg.md` | bones, animations, sections, the object's config, moving parts from SQF |
| `references/textures.md` | the maps, rvmat, baking in Blender, brightness, size |

Larger examples to copy from: ACRE Extended `tools/models/housings` (Blender bake, colours x wear, up to 48,000 triangles, dozens of bones) and Immersive Cigs `tools/models/vending.py` (own mesh builder, texture atlas), `lighters.py` (small items), `raven_zippo.py` (new look for an existing model).

## Before building: agree on the shape

Models cost far more time to redo than to discuss. In this order, each step with the user's yes:

1. **What it must do**: moving parts, what is shown or hidden, where players click, where cables, lights, sounds or attached objects go. This becomes the list of selections, animation sources and memory points. Scripts depend on these names: keep them stable from then on.
2. **Size**, from the real thing or from what has to fit in. Compare with a standing player: eyes 1.7 m up and 1.5 m away. A rim that hides half the panel only shows up from there.
3. **A look**: photos the user likes, then plain renders without textures (2 or 3 variants side by side). Only then details and textures.
4. **Licences**: only own work, CC0, or what the mod's licence allows; no pixels from photos or marketplaces. A model under another licence stays a separate `.p3d` with its credit, so its licence doesn't reach the rest. Ask before downloading anything.

## Workflow

1. Copy `mlod.py`, `check_p3d.py` and `make_crate.py` to the mod's `tools/models/`, rename the starter, set its sizes, build:
   ```powershell
   python tools/models/make_crate.py addons/props/data zrn\mymod\addons\props\data
   ```
2. Check. `--root` also tests that the mod's own textures and materials exist (it takes several):
   ```powershell
   python tools/models/check_p3d.py addons/props/data/*.p3d --root zrn\mymod=.
   ```
   No ERROR may be left. Look at every WARN; some are normal for simple items (no memory LOD, no fire geometry).
3. Config entry (`references/model-cfg.md`), then `hemtt build`: "Binarized n files" and no warning. Binarizing needs Arma 3 Tools.
4. Look at it without the game: the user can open the `.p3d` with its textures in the HEMTT extension of VS Code. For own pictures, render the finished `.p3d` in Blender (read it with `mlod.py`, so the picture shows what the game gets). Look at the pictures yourself before showing them. For layout tweaks this is enough, no Arma run.
5. In the game, once per batch of changes: a `<subject>shots.VR` mission (skill `arma3-screenshots`) with front, sides, back, from standing height, 10 m away, every look, every moving part closed and open, at night if something glows, next to a vanilla object and a soldier. One look at a real map too: the VR ground is very bright.
6. In the RPT, search for the model's name, `Shadow polygon`, `Subskeleton`, `Warnings in`, `Cannot load texture`, `No entry`. Unbinarized (`hemtt launch`) and binarized models can differ in their messages: check a binarized run before a release (`hemtt launch -b`).
7. What can fail goes into the autotest (skill `arma3-autotest`): memory points exist (`selectionPosition` isn't `[0,0,0]`), animation sources move, `boundingBoxReal` has the planned size, the object stands on the ground.

Build one part at a time and run the checker after each. A model that is wrong in five places at once is hard to read from a picture.

## Rules that save a run in the game

- **Origin on the ground, `autocenter = 0`** in the first visual LOD and the geometry. Otherwise the game moves the origin to the middle, and every position in scripts and configs is off.
- **Winding points inwards.** `(b-a) x (c-a)` and the stored normal both point into the body, the opposite of Blender. Wrong: the face is invisible from outside.
- **Everything not looked at is made of closed, convex boxes** whose faces share their points, one `ComponentNN` selection each. A few boxes, not a copy of the visual model.
- **The shadow volume is made of triangles only.** The game leaves out every quad, and the object gets a hard dark shape on its sunny side. Models built from an older copy of the starter have this mistake: run the current checker on them, split the quads in `out()` as `make_crate.py` does, and build again.
- **The shadow volume is a little smaller than the model** and never cuts through a sloping face, or dark stripes appear on it.
- **Bones of the geometry and shadow come first in the skeleton**, and the memory LOD holds the same bones too. Else: "Subskeleton index out of range".
- **Every model has a `model.cfg` entry with its own skeleton**, even without bones. Without it the game uses the global `CfgModels >> Default`, which other mods break ("No entry ... default.sections").
- **Angles are the other way round than in Blender**, see `references/model-cfg.md`.
- **Paint about half as bright as it should look.** The game's daylight washes colours out: a grey that looks right in Blender is nearly white in the game.
- **A magazine or a weapon holder can't be retextured.** It shows the model as it is, so every look needs its own `.p3d` (`mlod.py --rename` changes the paths). Objects use `hiddenSelections`.

## Symptoms

| What you see | Cause | Fix |
|---|---|---|
| Invisible, or only the inside shows | winding | checker: "inside out", "winding"; turn the order of the points |
| Facets on round parts, or soft corners on boxes | points shared or not | round: neighbours share points and use the averaged normal. Hard edge: own points per face |
| Hard dark L or stripe on the sunny side, ground shadow starts away from the object; RPT: "Shadow polygon doesn't have 3 vertices" | quads in the shadow LOD | triangles only, see `out()` in `make_crate.py` |
| Dark stripes on the surface | shadow volume touches or cuts the model | smaller shadow boxes |
| "Warnings in ... shadow" | seen with thin separate boxes for a cabinet's legs, reason unknown. Not reliable: the same model gave it in one run and not in the next | look at the shadow in the game. If it is right, ignore the message; else leave the thin parts out of the shadow |
| Lid or door opens the wrong way | sign of `angle1` | change the sign |
| Nothing collides, players walk through | no closed convex components, no mass | checker |
| Bullets make no impact or go through | no fire geometry, or no surface in its material | `fire_*.rvmat` with `surfaceInfo` |
| Texture stays the default one after `setObjectTexture` | the selection isn't in `sections[]`, or not in `hiddenSelections[]` | both |
| Looks washed out, black is grey | colours too light, too much reflection | darker colour map first, then lower specular |
| Black by day, or metal burns out to white | normal map or specular map wrong, or shown in a 3D control | see `references/textures.md` |
| Floats or sinks | `autocenter`, or the lowest point isn't at y = 0 | see above |
| Zeus doesn't list it | `Static` has side 4 | `side = 3` |
| Moving part has no effect in 3DEN | nothing is simulated there | `animateSource [name, phase, true]` |
