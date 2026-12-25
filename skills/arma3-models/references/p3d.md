# The p3d file: axes, faces, LODs

HEMTT and the game read **MLOD** (unbinarized) files; HEMTT binarizes them for a release. `mlod.py` can't read binarized models (ODOL), and nobody should convert other people's back.

## Axes

Object Builder: **x = the object's right, y = up, z = forward**, metres. The front faces +z, like `vectorDir`. Someone who looks at the front has the object's +x on their left.

| From | To Object Builder `(x, y, z)` |
|---|---|
| Blender, front facing -y, viewer's right = +x, z up | `(-x, z, -y)` |
| SQF model space `[x, y, z]` (`modelToWorld`, `selectionPosition`) | `(x, z, y)` |

Both mirror the space. That is why faces that look right in Blender (counter-clockwise from outside) end up with Object Builder's inward winding after the conversion: convert the points and leave the order alone. Normals are converted the same way and then negated.

UV: v runs down, so `v = 1 - blender_v`.

## Faces

- Triangles and quads only, a longer polygon is cut into a fan (convex ones only). Quads must be flat.
- Each corner is `[point, normal, u, v]`. Shading comes from the stored normals: flat faces get their own points and one normal; smooth ones share points and the averaged normal of the neighbours they meet at less than about 40 degrees.
- Chamfer the edges players see close up (2 to 5 mm). A box without them looks like a placeholder. Drop the chamfers in the second LOD.
- Texture and material paths start at the game's root without a leading backslash: `zrn\mymod\addons\props\data\crate_co.paa`.

## LODs

| Number | LOD | Holds |
|---|---|---|
| 1, 2, 3 | what you see, near to far | the shape. Property `autocenter = 0` in the first |
| 1e4 | shadow volume | closed boxes **of triangles only**, `#SharpEdges#` on all edges, no `ComponentNN`, no texture |
| 1e13 | geometry | `Component01` ..., mass, properties `autocenter = 0`, `class = house`, `map = hide` |
| 1e15 | memory | points only, one named selection each |
| 6e15 | view geometry | as the geometry: what blocks the AI's view and the cursor |
| 7e15 | fire geometry | as the geometry, with a material that has a `surfaceInfo` |

Notes:

- **Triangles**: about 4,000 to 10,000 close up for something players stand in front of, roughly a quarter of it in LOD 2 and 200 to 1,000 in LOD 3. A small item: 50 to 300. Vanilla props of a similar size have about 2,000.
- LOD 2 and 3 are the same script with details left out: give every part the last LOD it shows up in. Keep small dark or bright things (handset, lamp) one LOD longer, their disappearing is what one notices.
- **Shadow: triangles only.** The game leaves out every face with four points (RPT: `Shadow polygon doesn't have 3 vertices - it has not been considered`). What is left isn't closed: a hard dark L or stripe lies on the side that faces the sun, and the shadow on the ground starts away from the object. All other LODs may have quads. Blender doesn't show the mistake, `check_p3d.py` does.
- **Mass** in kg, spread over the points of the geometry LOD. Without it nothing collides.
- **Memory points** for everything scripts need: hinges (two points each), action point, camera, lamp, sound, sockets, places where other objects are attached (origin, one point 10 cm ahead, one 10 cm above, that gives position and direction).
- A small item that is only held or lies on the ground needs the visual, shadow and geometry LOD. Don't give it animated parts: an item has no animation sources, and the game writes a line into its log for each animation.

## Changing an existing model

`mlod.load(path)` gives plain dicts, `mlod.save` writes them. Selections sit on the points and faces, so adding or removing some keeps the rest in step. Helpers: `add_selection`, `remove_points`, `sharp_edges`, `turn` (quarter turns of all LODs). Before the first change of a file: `python mlod.py --roundtrip file.p3d` must say "ok".
