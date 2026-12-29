"""Comet, the courier: the second character. Builds her in Blender and packs her.
    python3 tools/make_comet.py            writes assets/characters/comet.glb
Pieces are named bone+bone~detail. Two bones bend smoothly into each other.
"""
import math, os, sys
import numpy as np
import bpy
from mathutils import Matrix, Vector, noise
import kit
import pack_character as pack

#           colour (linear)         glow rough metal lit
LOOK = {
    "lilac": ((0.36, 0.20, 0.74), 0, .48, 0, 0), "plum": ((0.085, 0.018, 0.150), 0, .55, 0, 0),
    "cream": ((0.90, 0.83, 0.70), 0, .45, 0, 0), "char": ((0.013, 0.012, 0.022), 0, .55, .1, 0),
    "rib": ((0.030, 0.012, 0.055), 0, .7, 0, 0), "berry": ((0.62, 0.030, 0.150), 0, .45, 0, 0),
    "gold": ((0.95, 0.42, 0.06), 0, .30, .6, 0), "skin": ((0.300, 0.105, 0.045), 0, .52, 0, 0),
    "lip": ((0.250, 0.035, 0.040), 0, .40, 0, 0), "hair": ((0.022, 0.010, 0.014), 0, .75, 0, 0),
    "tips": ((0.20, 0.022, 0.085), 0, .7, 0, 0), "glass": ((0.030, 0.004, 0.030), 0, .08, .6, 0),
    "glow": ((1.0, 0.16, 0.34), 2.0, .3, 0, 1), "spark": ((1.0, 0.62, 0.50), 2.2, .3, 0, 0)}
kit.start()
for old in list(bpy.data.materials):
    bpy.data.materials.remove(old)
for n in LOOK:
    kit.mat[n] = bpy.data.materials.new(n)
    kit.mat[n].diffuse_color = (*LOOK[n][0], 1)
B = {b: pack.rest(b)[:3, 3] for b in pack.BONES}
count = 0


def name(bones):
    global count
    count += 1
    return "%s~%d" % (bones, count)


def box(bones, m, c, s, rot=(0, 0, 0), bevel=.01, taper=None):
    kit.box(name(bones), m, c, s, rot, bevel, taper, 1)


def loft(bones, m, axis, st, seg=18, power=2.2, n=4):
    n, seg = max(1, n // 2), round(seg * .8)
    kit.loft(name(bones), m, axis, kit.curve(st, n), seg, power)


def tube(bones, m, pts, r, seg=6, smooth=4):
    kit.tube(name(bones), m, pts, r, seg, smooth)


def hoop(bones, m, c, big, small, axis="y", seg=18, sides=6, wide=1.0, shape=None):
    sides = max(4, sides - 1)
    o = kit.ring(name(bones), m, c, big, small, axis, seg, sides, wide)
    if shape: # squash the circle about its centre, in game axes
        mid = kit.TO_BLENDER @ Vector(c)
        k = kit.TO_BLENDER.to_3x3() @ Matrix.Diagonal(shape) @ kit.TO_BLENDER.to_3x3().inverted()
        for v in o.data.vertices:
            v.co = mid + k @ (v.co - mid)


def turn(bones, m, prof, c, axis, seg=18):
    kit.disc(name(bones), m, prof, c, axis, seg)


def ball(bones, m, c, r, sub=2, rough=0.0, seed=0.0, squash=(1, 1, 1)):
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    for v in bm.verts:
        k = 1 + rough * noise.noise(v.co * 3.1 + Vector((seed, seed * 2, 5)))
        v.co = Vector((c[0] + v.co.x * r * k * squash[0], c[1] + v.co.y * r * k * squash[1], c[2] + v.co.z * r * k * squash[2]))
    kit._finish(name(bones), m, bm, 80)


BODY = "pelvis+spine_01+spine_02+spine_03"
SIDES = ((1, "l"), (-1, "r"))
# ------------------------------------------------------------------ legs: wide joggers, tight at the shin
for s, e in SIDES:
    x = .089 * s
    leg = "thigh_%s+calf_%s" % (e, e)
    loft(leg, "plum", "y", [(.990, x * .92, -.016, .080, .108), (.94, x * .98, -.014, .096, .117), (.87, x * 1.06, -.008, .100, .112), (.74, x * 1.12, .002, .094, .100),
        (.60, x * 1.10, .006, .088, .092), (.50, x * 1.10, .004, .090, .094), (.38, x * 1.12, -.012, .096, .102), (.30, x * 1.10, -.016, .088, .094), (.255, x * 1.04, -.020, .062, .068)], 18, 2.1)
    hoop("calf_" + e, "rib", (x, .250, -.020), .062, .013, "y", 16, 6, 1.5)
    # a stripe down the outside, and a pocket low on one side
    for y0, y1, bone, out in ((.90, .72, "thigh_", .100), (.70, .56, "thigh_", .092), (.47, .32, "calf_", .099)):
        box(bone + e, "cream", (x * 1.11 + s * (out - .001), (y0 + y1) / 2, 0 if bone == "thigh_" else -.012), (.012, y0 - y1, .042), (0, 0, 0), .005)
    box("thigh_" + e, "lilac", (x * 1.1 + s * .094, .735, .004), (.040, .135, .120), (0, 0, s * .04), .014)
    box("thigh_" + e, "char", (x * 1.1 + s * .098, .785, .004), (.044, .034, .126), (0, 0, s * .04), .010)
    box("thigh_" + e, "gold", (x * 1.1 + s * .122, .772, .004), (.006, .016, .026), (0, 0, 0), .002)
    # tall boots
    loft("calf_" + e, "char", "y", [(.255, x, -.022, .054, .060), (.20, x, -.026, .055, .062), (.13, x, -.030, .054, .066)], 16, 2.2, 3)
    foot = "foot_" + e
    loft(foot, "cream", "z", [(-.118, x * 1.04, .070, .034, .040), (-.095, x * 1.04, .082, .050, .062), (-.040, x * 1.04, .100, .056, .080), (.015, x * 1.05, .092, .056, .070),
        (.085, x * 1.08, .066, .060, .048), (.150, x * 1.10, .054, .056, .038), (.188, x * 1.10, .046, .036, .026)], 16, 2.3, 3)
    loft(foot, "char", "z", [(-.132, x * 1.04, .020, .040, .018), (-.11, x * 1.04, .021, .058, .021), (.02, x * 1.05, .021, .062, .021), (.12, x * 1.10, .021, .068, .021),
        (.180, x * 1.10, .024, .054, .021), (.208, x * 1.10, .028, .030, .018)], 16, 3.2, 3)
    loft(foot, "berry", "z", [(-.128, x * 1.04, .062, .036, .026), (-.100, x * 1.04, .066, .055, .040), (-.055, x * 1.04, .066, .0605, .036)], 16, 2.6, 3)
    box(foot, "glow", (x * 1.05 + s * .060, .046, -.01), (.012, .012, .130), (0, s * -.03, 0), .004)
    for i in range(3):
        box(foot, "berry", (x * 1.07, .118 - i * .018, .058 + i * .028), (.062, .008, .012), (.55, 0, 0), .003)
    hoop("calf_" + e, "glow", (x, .222, -.024), .058, .0055, "y", 16, 5)
    box("calf_" + e, "berry", (x, .185, .035), (.056, .070, .016), (-.06, 0, 0), .006)

# ------------------------------------------------------------------ body: short puffy jacket over a dark top
loft(BODY, "rib", "y", [(.960, 0, -.018, .120, .100), (1.00, 0, -.018, .148, .114), (1.08, 0, -.006, .118, .098), (1.16, 0, .002, .118, .096),
    (1.26, 0, .006, .135, .104), (1.36, 0, .004, .140, .100), (1.45, 0, -.010, .110, .075)], 22, 2.3)
loft("pelvis", "plum", "y", [(.850, 0, -.018, .070, .060), (.885, 0, -.018, .125, .098), (.93, 0, -.020, .160, .120), (.97, 0, -.021, .164, .127), (1.005, 0, -.020, .154, .121)], 22, 2.3, 3)
hoop("pelvis", "char", (0, 1.008, -.018), .150, .020, "y", 22, 6, 1.1, (1, 1, .82))
box("pelvis", "gold", (0, 1.008, .112), (.052, .032, .016), (0, 0, 0), .005)
box("pelvis", "glow", (0, 1.008, .121), (.026, .010, .006), (0, 0, 0), .002)
for x, d in ((.105, .062), (-.118, .052)):
    box("pelvis", "char", (x, .985, .085 if x > 0 else .080), (d, .072, .036), (0, x * 3.6, 0), .010)
    box("pelvis", "lilac", (x, 1.008, .094 if x > 0 else .088), (d + .006, .030, .034), (0, x * 3.6, 0), .008)
CHEST = "spine_02+spine_03"
puffs = [(1.150, .150, .128), (1.215, .176, .150), (1.290, .186, .158), (1.365, .188, .156), (1.435, .172, .138), (1.490, .118, .098)]
st = []
for (y, a, b), (y2, a2, b2) in zip(puffs, puffs[1:]): # quilted: it swells between the seams
    st += [(y, 0, -.004, a * .955, b * .945), ((y + y2) / 2, 0, -.002, (a + a2) / 2 * 1.03, (b + b2) / 2 * 1.03)]
loft(CHEST, "lilac", "y", st + [(1.490, 0, -.008, .108, .088)], 24, 2.35, 4)
hoop(CHEST, "rib", (0, 1.142, -.004), .142, .016, "y", 24, 6, 1.4, (1, 1, .84))
box("spine_03", "cream", (0, 1.300, .150), (.026, .250, .016), (.02, 0, 0), .005)
box("spine_03", "gold", (0, 1.395, .157), (.018, .040, .014), (.02, 0, 0), .004)
loft("spine_03", "berry", "y", [(1.415, 0, -.006, .180, .144), (1.455, 0, -.008, .168, .134), (1.498, 0, -.008, .116, .094), (1.505, 0, -.008, .100, .080)], 24, 2.35, 4)
box("spine_03", "cream", (.095, 1.340, .146), (.062, .034, .012), (0, .30, 0), .004)
box("spine_03", "glow", (.095, 1.340, .153), (.042, .008, .008), (0, .30, 0), .002)
# strap of the pack, across the chest
for a, b in (((-.150, 1.440, .105), (-.085, 1.350, .150)), ((-.085, 1.350, .150), (.030, 1.240, .157)), ((.030, 1.240, .157), (.130, 1.160, .110))):
    a, b = Vector(a), Vector(b)
    q = (b - a).to_track_quat("Y", "Z").to_matrix().to_euler("XYZ")
    box("spine_03", "char", (a + b) / 2, (.036, (b - a).length + .02, .014), (q.x, q.y, q.z), .004)
box("spine_03", "gold", (-.030, 1.297, .163), (.050, .030, .014), (0, 0, .75), .004)

# ------------------------------------------------------------------ scarf: wound round the neck, two long tails that flutter
hoop("spine_03+neck_01", "cream", (0, 1.500, -.002), .098, .034, "y", 22, 8, .95, (1, 1, .92))
hoop("spine_03+neck_01", "berry", (0, 1.535, .002), .082, .026, "y", 22, 8, .9, (1, 1, .95))
for s, long, lean in ((1, .74, .10), (-1, .60, .055)):
    n = 14
    bands = ["cream", "berry", "cream", "gold", "cream", "plum", "cream", "berry", "gold", "cream", "plum", "cream", "berry", "glow"]
    def at(t):
        return Vector((s * (.070 + .075 * min(1, t * 4) + lean * t), 1.500 - long * .80 * t + .02 * math.sin(t * 9), -.070 - .125 * min(1, t * 4) - long * .30 * t - .018 * math.sin(t * 7 + s)))
    for i in range(n):
        a, b = at(i / n), at((i + 1) / n)
        q = (a - b).to_track_quat("Y", "Z").to_matrix().to_euler("XYZ")
        box("spine_03", bands[i], (a + b) / 2, (.074 + .030 * i / n, (b - a).length + .006, .013), (q.x, q.y, q.z), .004)

# ------------------------------------------------------------------ the pack: a round reactor that carries a cube
turn("spine_03", "char", [(-.150, .112), (-.165, .128), (-.205, .128), (-.222, .112), (-.224, .070)], (0, 1.310, 0), "z", 26)
hoop("spine_03", "gold", (0, 1.310, -.212), .118, .009, "z", 26, 6)
hoop("spine_03", "glow", (0, 1.310, -.224), .090, .010, "z", 26, 6)
box("spine_03", "plum", (0, 1.310, -.225), (.078, .078, .050), (0, 0, math.pi / 4), .010)
box("spine_03", "spark", (0, 1.310, -.246), (.034, .034, .016), (0, 0, math.pi / 4), .004)
for s in (1, -1):
    turn("spine_03", "cream", [(-.045, .010), (-.040, .026), (.035, .026), (.045, .018)], (s * .125, 1.205, -.170), "y", 12)
    turn("spine_03", "glow", [(-.060, .016), (-.044, .020)], (s * .125, 1.205, -.170), "y", 12)

# ------------------------------------------------------------------ arms (straight out to the side)
for s, e in SIDES:
    up, low, hand = "upperarm_" + e, "lowerarm_" + e, "hand_" + e
    y, z = 1.441, -.066
    ring = []
    for i, x in enumerate((.150, .235, .320, .400, .475)): # quilted sleeves
        r = (.090, .088, .080, .073, .068)[i]
        ring += [(x, z, y, r * .93, r * .93)] + ([(x + .042, z, y, r * 1.04, r * 1.04)] if i < 4 else [])
    ring = [(.112, z, y, .070, .066)] + ring + [(.520, z, y, .062, .062), (.555, z, y, .050, .050)]
    loft("%s+%s" % (up, low), "lilac", "x", [(s * a, b, c, d, f) for a, b, c, d, f in ring], 16, 2.0, 3)
    hoop(up, "berry", (s * .235, y, z), .084, .011, "x", 18, 6, 1.5)
    if s > 0:
        hoop(up, "cream", (s * .320, y, z), .076, .010, "x", 18, 6, 1.4)
        # her glove: a gauntlet with a cube in its socket
        loft(low, "char", "x", [(.545, z, y, .050, .050), (.575, z, y, .058, .058), (.68, z, y, .054, .054), (.728, z, y, .046, .046)], 14, 2.6, 3)
        hoop(low, "gold", (.572, y, z), .058, .007, "x", 16, 5)
        hoop(low, "glow", (.712, y, z), .050, .006, "x", 16, 5)
        box(low, "cream", (.640, y + .056, z), (.092, .026, .070), (0, 0, 0), .009)
        box(low, "spark", (.640, y + .078, z), (.034, .034, .034), (0, .6, 0), .005)
        for q in (.612, .668):
            box(low, "gold", (q, y + .072, z), (.007, .020, .058), (0, 0, 0), .002)
    else:
        loft(low, "skin", "x", [(-.735, z, y, .031, .029), (-.66, z, y, .036, .035), (-.55, z, y, .041, .041)], 14, 2.1, 3)
        hoop(low, "rib", (-.553, y, z), .050, .012, "x", 16, 6, 1.4)
        for i, m in enumerate(("gold", "berry", "cream", "gold")): # bracelets
            hoop(low, m, (-(.665 + i * .017), y, z), .0385 - i * .001, .0062, "x", 14, 5)
    # hands, half closed
    m = "char" if s > 0 else "skin"
    loft(hand, m, "x", [(s * .725, z, y, .030, .026), (s * .765, z + .002, y - .002, .040, .024), (s * .805, z + .002, y - .006, .042, .023), (s * .828, z + .002, y - .012, .038, .020)], 12, 2.6, 2)
    for i in range(4):
        fz = z - .030 + i * .0212
        L = (.026, .032, .034, .028)[i]
        tube(hand, m, [(s * .818, y - .008, fz), (s * (.838 + L * .4), y - .020, fz), (s * (.842 + L * .35), y - .048, fz), (s * .826, y - .064, fz)], .0112, 6, 3)
    tube(hand, m, [(s * .752, y - .010, z + .034), (s * .782, y - .022, z + .056), (s * .812, y - .036, z + .054)], .0125, 6, 3)
    if s > 0:
        box(hand, "berry", (.795, y + .020, z), (.044, .012, .062), (0, 0, -.12), .005)

# ------------------------------------------------------------------ head
loft("neck_01", "skin", "y", [(1.44, 0, -.018, .050, .050), (1.53, 0, -.006, .045, .047), (1.61, 0, .004, .046, .052)], 14, 2.0, 3)
loft("Head", "skin", "y", [(1.562, 0, .062, .018, .024), (1.572, 0, .052, .038, .044), (1.592, 0, .036, .060, .066), (1.622, 0, .022, .077, .084), (1.660, 0, .012, .086, .096), (1.710, 0, .006, .090, .102),
    (1.755, 0, .000, .086, .098), (1.795, 0, -.006, .066, .076), (1.815, 0, -.010, .034, .040)], 22, 2.15, 4)
loft("Head", "skin", "y", [(1.632, 0, .110, .019, .012), (1.640, 0, .113, .020, .018), (1.655, 0, .110, .013, .016), (1.685, 0, .100, .009, .012)], 12, 2.0, 3) # nose
tube("Head", "lip", [(-.026, 1.612, .092), (-.010, 1.610, .1035), (0, 1.6085, .105), (.010, 1.610, .1035), (.026, 1.612, .092)], .0052, 6, 3)
tube("Head", "lip", [(-.024, 1.609, .092), (0, 1.5975, .1035), (.024, 1.609, .092)], .0062, 6, 4)
for s in (1, -1):
    ball("Head", "skin", (s * .090, 1.655, -.004), .020, 1, 0, 0, (.45, 1.15, .8))
    hoop("Head", "gold", (s * .097, 1.625, -.002), .017, .0036, "x", 14, 5)
    # round goggles
    turn("Head", "char", [(.066, .042), (.112, .041), (.120, .036)], (s * .041, 1.688, 0), "z", 20)
    turn("Head", "glass", [(.108, .034), (.119, .028), (.124, .012), (.1245, .001)], (s * .041, 1.688, 0), "z", 20)
    hoop("Head", "glow", (s * .041, 1.688, .118), .0345, .0048, "z", 20, 6)
    box("Head", "spark", (s * .041 - .010, 1.700, .1225), (.020, .005, .004), (0, 0, .5), .001)
    box("Head", "char", (s * .086, 1.688, .030), (.012, .030, .110), (0, s * .10, 0), .004)
box("Head", "gold", (0, 1.690, .114), (.018, .010, .012), (0, 0, 0), .003)
hoop("Head", "char", (0, 1.690, -.004), .094, .012, "y", 22, 6, 1.3, (1, 1, 1.06))
# hair: pulled back, then two big puffs
loft("Head", "hair", "y", [(1.640, 0, -.050, .072, .058), (1.690, 0, -.026, .092, .086), (1.728, 0, -.016, .0950, .103), (1.752, 0, -.006, .0945, .1075), (1.785, 0, -.008, .082, .096), (1.818, 0, -.014, .050, .058), (1.832, 0, -.018, .016, .018)], 26, 2.1, 4)
for s in (1, -1):
    c = Vector((s * .105, 1.828, -.045))
    hoop("Head", "glow", (s * .070, 1.796, -.030), .030, .009, "x", 14, 6)
    ball("Head", "hair", c, .078, 2, .05, s)
    k = 20
    for i in range(k): # curls
        h = 1 - 2 * (i + .5) / k
        a = i * 2.39996
        d = Vector((math.sqrt(1 - h * h) * math.cos(a), h, math.sqrt(1 - h * h) * math.sin(a)))
        if d.dot(Vector((-s * .8, -.6, .2)).normalized()) > .72:
            continue
        ball("Head", "tips" if d.y > .35 and i % 2 else "hair", c + d * .069, .031, 1, .12, i + s)

pieces = []
for n, obs in kit.parts.items():
    for o in obs:
        me = o.data
        me.calc_loop_triangles()
        nor = np.empty(len(me.loops) * 3)
        me.corner_normals.foreach_get("vector", nor)
        nor = nor.reshape(-1, 3)
        L = np.array([t.loops[:] for t in me.loop_triangles]).reshape(-1)
        co = np.array([v.co[:] for v in me.vertices])[[me.loops[i].vertex_index for i in L]]
        back = np.array(kit.TO_BLENDER.to_3x3().inverted())
        p, q = co @ back.T, nor[L] @ back.T
        colour, glow, rough, metal, lit = LOOK[me.materials[0].name]
        bones = n.split("~")[0].split("+")
        sway = 0.0
        if bones == ["spine_03"]: # only the scarf hangs this far behind
            sway = np.clip((-.24 - p[:, 2]) / .22, 0, 1) if p[:, 2].min() < -.252 else 0.0
        pieces.append((bones, p, q, colour, glow, rough, metal, lit, sway))
pack.save("comet", pieces)
if "--look" in sys.argv:
    s = bpy.context.scene
    for n, m in kit.mat.items():
        if n in LOOK:
            m.use_nodes = True
            b = m.node_tree.nodes["Principled BSDF"]
            c, glow, rough, metal, _ = LOOK[n]
            b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
            b.inputs["Emission Color"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = glow
    s.render.engine = "CYCLES"; s.cycles.samples = 16; s.cycles.use_denoising = True
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.35, .36, .42, 1)
    bpy.ops.object.light_add(type="SUN", rotation=(.8, .2, .5)); bpy.context.object.data.energy = 3
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c")); s.collection.objects.link(c); s.camera = c
    for i, (frm, to, lens, res) in enumerate([((.8, -4.2, 1.2), (0, 0, .95), 62, (760, 840)), ((-1.2, 4.2, 1.4), (0, 0, .95), 62, (760, 840)), ((.35, -1.5, 1.72), (0, 0, 1.66), 75, (640, 840))]):
        c.location = frm; c.data.lens = lens; c.rotation_euler = (Vector(to) - c.location).to_track_quat("-Z", "Y").to_euler()
        s.render.resolution_x, s.render.resolution_y = res; s.render.filepath = "/tmp/chpy/c%d.png" % i; bpy.ops.render.render(write_still=True)
