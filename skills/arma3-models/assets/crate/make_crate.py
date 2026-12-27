#!/usr/bin/env python3
"""
Starter: builds a small crate with a lid that opens - crate.p3d, model.cfg and the materials. Plain Python, no Blender, no textures
to paint (the colour is a procedural texture). Copy it to tools/models/ of the mod and change the shape, step by step.

    python tools/models/make_crate.py <data dir> <path of the data dir in the game>
    python tools/models/make_crate.py addons/props/data zrn\\mymod\\addons\\props\\data

Model space (Object Builder): x = the model's right (the viewer's left when looking at the front), y = up, z = forward: the front
faces +z, like vectorDir. Metres. The origin is on the ground, so setPosATL puts the crate on the ground.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for p in (HERE, os.path.join(HERE, "..", "..", "scripts")):     # next to this file in a mod, or in the skill's folder
    sys.path.insert(0, p)
import mlod  # noqa: E402

W, H, D = 0.80, 0.40, 0.50      # the body: width, height, depth
LID = 0.05
OPEN = 110                      # degrees
MASS = 15.0                     # kg

# LOD numbers
VIEW_1, VIEW_2 = 1.0, 2.0
SHADOW, GEOMETRY, MEMORY, VIEW_GEOMETRY, FIRE_GEOMETRY = 1e4, 1e13, 1e15, 6e15, 7e15


class Lod:
    def __init__(self):
        self.points, self.psel, self.normals, self.faces = [], [], [], []

    def point(self, p, sels=()):
        self.points.append([float(c) for c in p])
        self.psel.append(set(sels))
        return len(self.points) - 1

    def face(self, ids, outward, uvs, tex, mat, sels):
        """Three or four points of the LOD. Object Builder's rule: (b - a) x (c - a) and the stored normal both point INTO the body."""
        a, b, c = (self.points[i] for i in ids[:3])
        u, v = [b[k] - a[k] for k in range(3)], [c[k] - a[k] for k in range(3)]
        cross = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]
        if sum(x * y for x, y in zip(cross, outward)) > 0:
            ids, uvs = ids[::-1], uvs[::-1]
        self.normals.append([-float(x) for x in outward])
        n = len(self.normals) - 1
        self.faces.append(dict(verts=[[i, n, float(s), float(t)] for i, (s, t) in zip(ids, uvs)],
                               spare=[[0, 0, 0.0, 0.0]] * (4 - len(ids)), flags=0, tex=tex, mat=mat, sel={s: 1 for s in sels}, uv2=None))

    def box(self, lo, hi, sels, tex="", mat="", welded=False):
        """lo, hi: two opposite corners. welded: the faces share their corners, so the box is closed - for every LOD that is not
        looked at. Not welded: flat faces with hard edges."""
        corner = {}

        def pt(c):
            p = [(lo, hi)[c[k]][k] for k in range(3)]
            if not welded:
                return self.point(p, sels)
            if c not in corner:
                corner[c] = self.point(p, sels)
            return corner[c]

        for ax in range(3):
            a1, a2 = [k for k in range(3) if k != ax]
            for side in (0, 1):
                cs = []
                for c1, c2 in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    c = [0, 0, 0]
                    c[ax], c[a1], c[a2] = side, c1, c2
                    cs.append(tuple(c))
                n = [0, 0, 0]
                n[ax] = 2 * side - 1
                self.face([pt(c) for c in cs], n, [(0, 1), (1, 1), (1, 0), (0, 0)], tex, mat, sels)

    def out(self, res, props=(), mass=None, sharp=False, uv=True):
        if res == SHADOW:       # triangles only, the game leaves out every other face: "Shadow polygon doesn't have 3 vertices"
            self.faces = [dict(f, verts=[f["verts"][0], f["verts"][i], f["verts"][i + 1]], spare=[[0, 0, 0.0, 0.0]])
                          for f in self.faces for i in range(1, len(f["verts"]) - 1)]
        names = sorted({n for s in self.psel for n in s} | {n for f in self.faces for n in f["sel"]})
        pts = [dict(pos=p, flag=0, sel={n: 1 for n in s}, mass=mass / len(self.points) if mass else None) for p, s in zip(self.points, self.psel)]
        tags = []
        if sharp:
            edges = {tuple(sorted((f["verts"][k - 1][0], f["verts"][k][0]))) for f in self.faces for k in range(len(f["verts"]))}
            tags.append((1, "#SharpEdges#", "edges", b"".join(mlod.struct.pack("<2i", *e) for e in sorted(edges))))
        tags += [(1, n, "sel", b"") for n in names]
        tags += [(1, "#Property#", "raw", k.encode().ljust(64, b"\0") + v.encode().ljust(64, b"\0")) for k, v in props]
        if mass:
            tags.append((1, "#Mass#", "mass", b""))
        if uv:
            tags.append((1, "#UVSet#", "uvset", b"\0\0\0\0"))
        tags.append((1, "#EndOfFile#", "eof", b""))
        return dict(res=float(res), version=(28, 256), flags=0, points=pts, normals=self.normals or [[0.0, 1.0, 0.0]], faces=self.faces, tags=tags)


# what the crate is made of: (corner, corner, bone or None)
BODY = ((-W / 2, 0, -D / 2), (W / 2, H, D / 2), None)
TOP = ((-W / 2, H, -D / 2), (W / 2, H + LID, D / 2), "lid")
HANDLE = ((-0.08, H * 0.6, D / 2), (0.08, H * 0.6 + 0.03, D / 2 + 0.02), None)      # only close up
POINTS = {
    "lid_axis": (-W / 2, H, -D / 2), "lid_axis_end": (W / 2, H, -D / 2),        # the hinge
    "action": (0, H, D / 2),                                                    # where the ACE action sits
}


def model(prefix):
    tex, mat = "#(argb,8,8,3)color(0.10,0.11,0.07,1.0,CO)", prefix + "crate.rvmat"
    auto = (("autocenter", "0"),)
    lods = []
    for res, parts in ((VIEW_1, (BODY, TOP, HANDLE)), (VIEW_2, (BODY, TOP))):
        lod = Lod()
        for lo, hi, bone in parts:
            lod.box(lo, hi, {"camo"} | ({bone} if bone else set()), tex, mat)
        lods.append(lod.out(res, auto if res == VIEW_1 else ()))

    def solid(material="", component=True, shrink=0.0):
        lod = Lod()
        for k, (lo, hi, bone) in enumerate((BODY, TOP), 1):
            lo, hi = [c + shrink for c in lo], [c - shrink for c in hi]
            lod.box(lo, hi, ({f"Component{k:02d}"} if component else set()) | ({bone} if bone else set()), "", material, welded=True)
        return lod

    lods.append(solid(component=False, shrink=0.004).out(SHADOW, sharp=True))       # a little smaller, or it draws stripes on the model
    lods.append(solid().out(GEOMETRY, auto + (("class", "house"), ("map", "hide")), MASS, True))
    lod = Lod()
    for name, p in POINTS.items():
        # every bone of the geometry in the memory LOD too: here the lid's action point would do as well
        lod.point(p, {name} | ({"lid"} if name.startswith("lid_") else set()))
    lods.append(lod.out(MEMORY, uv=False))
    lods.append(solid().out(VIEW_GEOMETRY, sharp=True))
    lods.append(solid(prefix + "fire_plastic.rvmat").out(FIRE_GEOMETRY, sharp=True))
    return dict(version=257, lods=lods)


MODEL_CFG = """// generated by make_crate.py
class CfgSkeletons {
    class Default {
        isDiscrete = 1;
        skeletonInherit = "";
        skeletonBones[] = {};
    };
    class mymod_crate_skeleton: Default {
        skeletonBones[] = {"lid", ""};          // pairs: bone, its parent
    };
};

class CfgModels {
    class Default {
        sectionsInherit = "";
        sections[] = {};
        skeletonName = "";
    };
    class crate: Default {                      // the name of the file
        skeletonName = "mymod_crate_skeleton";
        sections[] = {"camo"};                  // everything in hiddenSelections[]
        class Animations {
            class lid {
                type = "rotation";
                source = "lid";                 // CfgVehicles >> ... >> AnimationSources
                selection = "lid";
                begin = "lid_axis";
                end = "lid_axis_end";
                memory = 1;
                minValue = 0;
                maxValue = 1;
                angle0 = 0;
                angle1 = %.4f;
            };
        };
    };
};
"""

RVMAT = """// generated by make_crate.py
ambient[] = {1,1,1,1};
diffuse[] = {1,1,1,1};
forcedDiffuse[] = {0,0,0,0};
emmisive[] = {0,0,0,1};
specular[] = {%s,1};
specularPower = %d;
PixelShaderID = "%s";
VertexShaderID = "%s";
"""
STAGES = ("#(argb,8,8,3)color(0.5,0.5,1,1,NOHQ)", "#(argb,8,8,3)color(0.5,0.5,0.5,0.5,DT)", "#(argb,8,8,3)color(0,0,0,0,MC)",
          "#(argb,8,8,3)color(1,1,1,1,AS)", "#(argb,8,8,3)color(1,0.15,0.4,1,SMDI)", "#(ai,64,64,1)fresnel(1.4,0.5)", "a3\\data_f\\env_land_co.paa")
STAGE = """class Stage%d {
    texture = "%s";
    uvSource = "tex";
    class uvTransform {
        aside[] = {1,0,0};
        up[] = {0,1,0};
        dir[] = {0,0,0};
        pos[] = {0,0,0};
    };
};
"""


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    data, prefix = sys.argv[1], sys.argv[2].rstrip("\\") + "\\"
    os.makedirs(data, exist_ok=True)

    def text(name, s):
        with open(os.path.join(data, name), "w", newline="\r\n") as fh:
            fh.write(s)

    path = os.path.join(data, "crate.p3d")
    mlod.save(model(prefix), path)
    mlod.load(path)                                                 # reads it back: a broken file stops here
    text("model.cfg", MODEL_CFG % -math.radians(OPEN))              # negative: see references/model-cfg.md
    text("crate.rvmat", RVMAT % ("0.3,0.3,0.3", 60, "Super", "Super") + "".join(STAGE % (i, t) for i, t in enumerate(STAGES, 1)))
    text("fire_plastic.rvmat", RVMAT % ("0,0,0", 0, "Normal", "Basic") + 'surfaceInfo = "a3\\data_f\\penetration\\plastic_plate.bisurf";\n')
    print("wrote", path)


if __name__ == "__main__":
    main()
