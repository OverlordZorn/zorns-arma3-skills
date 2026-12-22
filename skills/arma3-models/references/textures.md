# Textures and materials

For the first version use procedural textures, e.g. `#(argb,8,8,3)color(0.10,0.11,0.07,1.0,CO)`. Paint once the shape is approved.

## The maps

| Ending | What | Content |
|---|---|---|
| `_co` | colour, sRGB | `_ca` if it has transparency |
| `_nohq` | normal map | tangent space, **green points down** (DirectX style). In Blender's bake: `POS_X, NEG_Y, POS_Z` |
| `_smdi` | gloss | red = 1, green = strength of the highlight, blue = its sharpness |
| `_as` | ambient shadow | red = 1, green = baked ambient occlusion, blue = 1 |

- The ending decides how `ImageToPAA` compresses the file. Sizes are powers of two. Convert: `ImageToPAA.exe in.png out.paa` (from Arma 3 Tools). Delete the old file first and check that a new one exists: it can fail without an error.
- Gloss and shadow maps at half the size of the colour map are enough.
- Rvmat: shader `Super` with 7 stages (normal, detail, macro, ambient shadow, gloss, fresnel, environment); the starter writes one with neutral procedural stages, replace them one by one. `emmisive[]` really is spelled like that.
- A lamp: material with a strong `emmisive[]` (about `{18,28,5,1}` for a small green one, `{1,1,1,1}` is hardly visible at night), swapped with `setObjectMaterial`. It glows but lights nothing around it; that needs a light source.
- Fire geometry: a material of the mod with `surfaceInfo = "a3\data_f\penetration\metal_plate.bisurf";` (`plastic_plate`, `wood` ...). An own file, as HEMTT can't read the game's materials when it binarizes.

## Brightness

The game's light is not Blender's. In linear values that looked right in the game: mid grey 0.05, olive 0.03, black 0.008, sand 0.2, white print 0.4. Compare with a vanilla object in the same picture. Bare metal: weak specular (0.3 of full strength), or it turns white, above all in a dialog's 3D control.

## Baking with Blender, without opening it

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 --python build.py -- <data dir> <work dir>
```

What worked well (complete in ACRE Extended, `tools/models/housings/build.py` and `textures.py`):

1. Build the parts as separate **items** next to each other. An item used several times (screw, handle) is unwrapped and baked once.
2. Unwrap: `smart_project` (60 degrees), `average_islands_scale`, then scale the UVs by an importance per item (large plain body 1, parts seen close up 1.3 to 1.5, small lettering 3), `pack_islands` with a margin of 3 pixels.
3. Bake with Cycles on the CPU: ambient occlusion, normals through a **Bevel node** (round edges on flat geometry), and helper maps: distance to an edge, cavities, noise in object space (no seams), which way a face looks, height above the ground, material number. Lettering is baked from text objects.
4. Paint with numpy from these maps: base colour per material, chips and rubbed paint on edges and where hands touch, dirt in corners and near the ground, dust on top, rust that runs down. Fixed random seeds, so all colours of a wear level have the same scratches.
5. Texture density: 400 pixels per metre for large things (as vanilla), about 1,200 for panels with lettering.

The UV layout follows the shape: after **every** change of a shape bake again. A bake takes about two minutes; allow the script to redo a single atlas or only the textures.

## Size

Colours x wear levels multiply the largest files. One 2048 `_co` is about 1 MB, a 2048 `_nohq` 3 to 4 MB, 4096 four times that. So: one normal map for all looks, gloss per wear level, colour per look. Tell the user the size of the PBO before they choose the number of looks: 3 atlases x 4 colours x 3 wear levels made 119 MB, at half the texture size 35 MB with hardly a difference except in small lettering.
