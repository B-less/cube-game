"""The Shard that players fight.   python3 tools/make_shard.py     writes assets/weapons/shard.glb
Game axes: z is where it looks, y is up. The weapons are in make_guns.py.
"""
import sys, math, bpy, bmesh
import numpy as np
import pack_character as pack
import kit
from mathutils import Vector, Matrix
W = "shard"
kit.start()
GL = {"snap": (0.55, 1.0, 0.08), "scatter": (1.0, 0.17, 0.06), "needle": (0.05, 0.72, 1.0), "breaker": (1.0, 0.50, 0.04), "shard": (1.0, 0.10, 0.05)}[W]
LOOK = {}
def m(n, c, metal, rough, glow=0):
    LOOK[n] = (c, glow, rough, metal)
    x = bpy.data.materials.new(n); x.use_nodes = True; b = x.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Metallic"].default_value = metal; b.inputs["Roughness"].default_value = rough
    if glow: b.inputs["Emission Color"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = glow
    kit.mat[n] = x
m("shell", (.70, .69, .66), .05, .34); m("frame", (.020, .022, .034), .35, .42); m("grip", (.012, .012, .016), 0, .8)
m("metal", (.36, .37, .41), .95, .28); m("tint", {"snap": (.10, .16, .03), "scatter": (.50, .045, .03), "needle": (.02, .16, .24), "breaker": (.55, .22, .02), "shard": (.16, .02, .05)}[W], .2, .36)
m("lit", GL, 0, .3, 1.5); m("core", tuple(min(1, v * .85 + .12) for v in GL), 0, .3, 2.2)
N = [0]
def nm(): N[0] += 1; return "p%d" % N[0]
def box(c, s, k, rot=(0, 0, 0), bevel=.004, taper=None): kit.box(nm(), k, c, s, rot, bevel, taper, 1)
def plate(pts, wide, k, x=0, bevel=.005):
    """A side outline (z, y), pushed out sideways."""
    bm = bmesh.new()
    a = [bm.verts.new((x - wide / 2, y, z)) for z, y in pts]; b = [bm.verts.new((x + wide / 2, y, z)) for z, y in pts]
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(len(pts)): bm.faces.new((a[i], a[(i + 1) % len(pts)], b[(i + 1) % len(pts)], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=.6, clamp_overlap=True)
    kit._finish(nm(), k, bm)
def both(pts, wide, k, x, bevel=.004):
    for s in (1, -1): plate(pts, wide, k, s * x, bevel)
def turn(prof, c, k, axis="z", seg=16): kit.disc(nm(), k, prof, c, axis, seg)
def pipe(a, z0, z1, r, k): turn([(z0, r * .86), (z0 + .004, r), (z1 - .004, r), (z1, r * .86)], (a[0], a[1], 0), k)
def bore(a, z, r):
    turn([(z - .03, r * .6), (z + .0012, r * .6)], (a[0], a[1], 0), "frame"); kit.ring(nm(), "lit", (a[0], a[1], z), r * .74, r * .10, "z", 16, 5)
def cube(c, s): # the player's cube: a bright heart in a dark cage
    box(c, (s * .80,) * 3, "core", bevel=.004)
    h = s / 2; t = s * .15
    for a in (1, -1):
        for b in (1, -1):
            box((c[0] + a * h, c[1] + b * h, c[2]), (t, t, s + t), "frame", bevel=.002)
            box((c[0] + a * h, c[1], c[2] + b * h), (t, s + t, t), "frame", bevel=.002)
            box((c[0], c[1] + a * h, c[2] + b * h), (s + t, t, t), "frame", bevel=.002)
def grip(z, y, h=.115, lean=.03, w=.034):
    plate([(z - .024, y), (z + .026, y), (z + .020 - lean, y - h), (z - .034 - lean, y - h + .008)], w, "grip", bevel=.008)
    for i in range(4): box((0, y - .032 - i * .019, z - .002 - lean * (.28 + i * .165)), (w + .003, .006, .040), "frame", bevel=.001)
def trigger(z, y):
    kit.tube(nm(), "frame", [(0, y, z + .076), (0, y - .034, z + .070), (0, y - .040, z + .040), (0, y - .034, z + .018)], .0042, 6, 2)
    kit.tube(nm(), "metal", [(0, y, z + .050), (0, y - .014, z + .044), (0, y - .026, z + .050)], .0036, 6, 2)
def bolts(pts, x, r=.0045):
    for z, y in pts:
        for s in (1, -1): turn([(0, r), (s * .0025, r), (s * .003, r * .6)], (s * x, y, z), "metal", "x", 6)

# a Shard: a dark eye, with broken plates of a cube floating round it. About 1.3 m
for a in (0, 1): box((0, 0, 0), (.50, .50, .50), "frame", (a * .6, a * .785, a * .3), .05)
turn([(.20, .235), (.27, .225), (.30, .175), (.285, .150)], (0, 0, 0), "metal", seg=20); turn([(.27, .150), (.300, .125), (.315, .060), (.318, .002)], (0, 0, 0), "lit", seg=20)
turn([(.316, .050), (.330, .040), (.334, .002)], (0, 0, 0), "core", seg=14)
for x in (1, -1):
    for y in (1, -1):
        for z in (1, -1):
            c = Vector((x * .40, y * .40, z * .36 - .05))
            box(c, (.25, .25, .25), "tint", (z * .18, x * .22, y * .2), .03)
            box(c + Vector((x * .085, y * .085, z * .03)), (.20, .20, .27), "shell", (z * .18, x * .22, y * .2), .025)
            box(c * .72, (.07, .07, .07), "lit", (.6, .7, .2), .01)
for x in (1, -1): # two barrels under the eye
    pipe((x * .27, -.05), .10, .56, .036, "metal"); turn([(.50, .040), (.505, .052), (.585, .052), (.590, .040)], (x * .27, -.05, 0), "frame"); kit.ring(nm(), "lit", (x * .27, -.05, .592), .034, .010, "z", 14, 5)
for i in range(3): plate([(-.34 - i * .16, .05), (-.24 - i * .16, .16 - i * .04), (-.22 - i * .16, -.12 + i * .04)], .05, "shell" if i % 2 == 0 else "tint", 0, .01)

pieces = []
back = np.array(kit.TO_BLENDER.to_3x3().inverted())
for obs in kit.parts.values():
    for o in obs:
        me = o.data; me.calc_loop_triangles()
        nor = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get("vector", nor)
        L = np.array([t.loops[:] for t in me.loop_triangles]).reshape(-1)
        co = np.array([v.co[:] for v in me.vertices])[[me.loops[i].vertex_index for i in L]]
        n = me.materials[0].name
        c, glow, rough, metal = LOOK[n]
        pieces.append(([], co @ back.T, nor.reshape(-1, 3)[L] @ back.T, c, glow, rough, metal, n == "lit", 0.0))
pack.save(W, pieces, "weapons", False)
