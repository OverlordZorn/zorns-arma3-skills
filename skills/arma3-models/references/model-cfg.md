# model.cfg, moving parts and the object's config

`model.cfg` is in the same folder as the `.p3d`. The class in `CfgModels` has the name of the file. Generate it from the same script as the model, so the names can't drift apart.

## Skeleton

```cpp
class mymod_crate_skeleton: Default {
    skeletonBones[] = {"lid", "", "handset", "lid"};    // pairs: bone, its parent ("" = none)
};
```

- A bone is a named selection that moves or can be hidden. Every point of the part has to be in the selection, in **every** LOD the part is in, geometry included. Otherwise players walk into a door that is open.
- Give skeletons a prefix of their own. Names are global.

### Order of the bones: "Subskeleton index out of range"

A LOD that holds few bones may only hold ones with low numbers: with 3 bones in the geometry, these have to be among the first 3 of the skeleton. The game counts a parent's children right after it. So:

1. First the bones the geometry and shadow LODs have, then those a far visual LOD has, then the rest (mounts, small parts, everything that is only hidden close up).
2. Bones without a parent before a parent with many children.
3. The shadow, view and fire geometry hold the same bones as the geometry.
4. The memory LOD too: put one memory point per bone into its selection.

`check_p3d.py` checks this ("holds n bones, but one is number m").

## Sections

`sections[]` lists every selection that `hiddenSelections[]` uses. A selection must not share faces with another one of them. Fewer sections are faster to draw: one selection per texture atlas, not one per part.

## Animations

```cpp
class lid {
    type = "rotation"; source = "lid"; selection = "lid";
    begin = "lid_axis"; end = "lid_axis_end"; memory = 1;     // two points of the memory LOD
    minValue = 0; maxValue = 1; angle0 = 0; angle1 = -1.92;   // radians
};
class mount_1_empty {                                         // 0 = shown, 1 = hidden
    type = "hide"; source = "mount_1_empty"; selection = "mount_1_empty";
    minValue = 0; maxValue = 1; hideValue = 0.5;
};
class lift {                                                  // by the way from begin to end
    type = "translation"; source = "lift"; selection = "lift";
    begin = "lift_axis"; end = "lift_axis_end"; memory = 1;
    minValue = 0; maxValue = 1; offset0 = 0; offset1 = 1;
};
```

- **Sign of the angle**: the axis from `begin` to `end`, turned by +a degrees in Blender (right-handed), is **-a** in `model.cfg`. Two models had it wrong at first; in a picture of the open lid it is obvious.
- One source can drive several animations, a part can have two (turn and hide).
- **A model can't bend anything.** A cable between a case and its moving lid was made of 9 fixed shapes, of which one is shown depending on the lid's phase. Swapping them by `hide` or by moving the unused ones out of sight both work.
- One model with variants (sizes, mountings, radios) that are shown and hidden is easier for mission makers than several objects, but every variant costs triangles and bones. The largest one so far has more than 50 bones and works.

## Object config

```cpp
class mymod_crate: Static {
    scope = 2; scopeCurator = 2;
    side = 3;                      // Static has side 4, and Zeus only lists empty objects with side 3
    displayName = "Crate";
    model = "zrn\mymod\addons\props\data\crate.p3d";
    simulation = "house";          // needed for user animation sources
    destrType = "DestructNo";
    hiddenSelections[] = {"camo"};
    hiddenSelectionsTextures[] = {"zrn\mymod\addons\props\data\crate_olive_co.paa"};
    hiddenSelectionsMaterials[] = {"zrn\mymod\addons\props\data\crate_light.rvmat"};
    editorPreview = "zrn\mymod\addons\props\data\preview_crate.jpg";
    class AnimationSources {
        class lid { source = "user"; animPeriod = 1; initPhase = 0; };             // moves in 1 s
        class mount_1_empty { source = "user"; animPeriod = 0; initPhase = 1; };   // at once
    };
};
```

## Moving parts from SQF

- `_crate animateSource ["lid", 1]` moves it, `["lid", 1, true]` at once. The effect is global: call it on one machine only.
- In 3DEN nothing is simulated, only the instant form does something.
- A player far away (seen from about 4 km) still has the old phase and gets the new one when coming near: don't read `animationSourcePhase` there to decide something, keep the state in a variable.
- A memory point only moves along with a part if it is in that bone's selection. Slots that stay behind need the offset added in the script.
- `setObjectTexture` and `setObjectMaterial` only work on the machine that runs them; `...Global` is for everyone, also for players who join later, but not from an init field. In multiplayer the expressions of 3DEN attributes run **on the server only**: a look set there with the local commands is seen by nobody else. Test looks with a second client and a late joiner (skill `arma3-mp-test`).
- Attaching another model: work out position, direction and up from the slot's three memory points, then `attachTo` and `setVectorDirAndUp`. In 3DEN, `attachTo` doesn't hold: set the world position.
