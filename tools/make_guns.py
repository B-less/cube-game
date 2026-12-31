"""The four weapons, as the owner approved them on 31 December 2026.   python3 tools/make_guns.py
Writes assets/weapons/<name>.glb with two meshes: near, for the player who holds it, and far, for everyone else.
Axes: x left, y up, z where it points; the hand is at the origin. Vertex numbers as in make_breakfield.py,
only here uv2.y is how metallic it is, and layer 15 glows.
"""
import math, os, sys, random
import bpy, bmesh, numpy as np
from mathutils import Vector as V, Matrix, Euler, noise
from mathutils.bvhtree import BVHTree
import glb
POLY, CLOTH, RUST, STEEL, WOOD, GLOW = 9, 7, 6, 10, 11, 15
SC = {POLY: .035, CLOTH: .035, RUST: .16, STEEL: .30, WOOD: .16, GLOW: 1}
# surface: layer, tint, metal
BLUED, POLISH, BLACK, TAN, OLIVE, WALNUT = (STEEL, (.42, .43, .47), .8), (STEEL, (1.7, 1.7, 1.7), .9), (POLY, (.24, .24, .245), 0), (POLY, (1.02, .84, .60), 0), (POLY, (.52, .55, .38), 0), (WOOD, (1, 1, 1), 0)
RUBBER, BRASS, TAPE, GLASS, HOLE = (POLY, (.11, .11, .11), 0), (STEEL, (2, 1.45, .62), .9), (CLOTH, (.30, .29, .27), 0), (STEEL, (.10, .16, .24), 1.0), (POLY, (.03, .03, .03), 0)
R = random.Random(4); soup, done = [], {}


def add(bm, k, smooth=35, worn=(), edge=1.0, at=None):
    layer, tint, metal = k
    worn = set(worn)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mark = bm.faces.layers.int.new("w")
    for f in worn:
        if f.is_valid: f[mark] = 1
    bmesh.ops.triangulate(bm, faces=bm.faces); bm.normal_update()
    lim = math.cos(math.radians(smooth))
    for f in bm.faces:
        ax = max(range(3), key=lambda i: abs(f.normal[i])); t = tint; m = metal
        for l in f.loops:
            p = l.vert.co; s = V()
            for g in l.vert.link_faces:
                if g.normal.dot(f.normal) >= lim: s += g.normal * g.calc_area()
            n = s.normalized() if s.length > 1e-12 else f.normal
            if f[mark]: # paint is gone where hands and walls rub
                w = max(0, noise.noise(p * 55) + .25) * edge
                t = tuple(a * (1 - w) + b * w for a, b in zip(tint, (1.5, 1.45, 1.4))) if layer == STEEL else tuple(a * (1 + .5 * w) for a in tint)
            uv = [(p.y, p.z), (p.x, p.z), (p.x, p.y)][ax]
            soup.append((*p, *n, uv[0] / SC[layer], uv[1] / SC[layer], *t, layer, m))
    bm.free()


def bevel(bm, o, seg=1):
    if o and not (FAR and o < .003): return bmesh.ops.bevel(bm, geom=bm.edges[:], offset=o, segments=1 if FAR else seg, affect="EDGES", profile=.6, clamp_overlap=True)["faces"]
    return []


def box(c, s, k, b=.0015, rot=(0, 0, 0)):
    if FAR and max(s) < .014 and k[0] != GLOW: return
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    m = Euler(rot).to_matrix()
    for v in bm.verts: v.co = V((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
    f = bevel(bm, b)
    for v in bm.verts: v.co = m @ v.co + V(c)
    add(bm, k, worn=f)


def plate(pts, w, k, x=0, b=.003, top=None):
    """An outline in (z, y), w wide. top: how much narrower it gets towards the top and bottom."""
    bm = bmesh.new()
    A = [bm.verts.new((x - w / 2, y, z)) for z, y in pts]; B = [bm.verts.new((x + w / 2, y, z)) for z, y in pts]
    bm.faces.new(A); bm.faces.new(B[::-1])
    for i in range(len(pts)): bm.faces.new((A[i], A[(i + 1) % len(pts)], B[(i + 1) % len(pts)], B[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    f = bevel(bm, b, 2)
    add(bm, k, 40, f)


def lathe(prof, c, k, axis="z", seg=20, smooth=40, edge=1.0, turn=0):
    if FAR and seg != 8: seg = max(6, seg // 2)
    bm = bmesh.new(); rings = []
    for z, r in prof: rings.append([bm.verts.new((r * math.cos(i * math.tau / seg + turn), r * math.sin(i * math.tau / seg + turn), z)) for i in range(seg)])
    worn = []
    for q, (A, B) in enumerate(zip(rings, rings[1:])):
        for i in range(seg):
            f = bm.faces.new((A[i], A[(i + 1) % seg], B[(i + 1) % seg], B[i]))
            if abs(prof[q][0] - prof[q + 1][0]) < .003 and abs(prof[q][1] - prof[q + 1][1]) < .003: worn.append(f)
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    for v in bm.verts:
        x, y, z = v.co
        v.co = V(c) + V({"z": (x, y, z), "x": (z, x, y), "y": (y, z, x)}[axis])
    add(bm, k, smooth, worn, edge)


def pipe(y, z0, z1, r, k, x=0, seg=20): lathe([(z0, r - .001), (z0 + .001, r), (z1 - .001, r), (z1, r - .001)], (x, y, 0), k, seg=seg)
def bore(y, z, r, x=0): lathe([(z - .02, r), (z + .0006, r)], (x, y, 0), HOLE, seg=16)


def wire(pts, r, k, sides=8, steps=4):
    bm = bmesh.new(); P = []; n = len(pts) - 1; rings = []
    for i in range(n * steps + 1):
        t = i / steps; a_ = min(int(t), n - 1); f = t - a_
        a, b, c, d = (V(pts[max(0, min(n, a_ + o))]) for o in (-1, 0, 1, 2))
        P.append(.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); u = V((1, 0, 0)); u = (u - d * u.dot(d)).normalized() if abs(d.x) < .9 else d.orthogonal().normalized(); w = d.cross(u)
        rings.append([bm.verts.new(p + (u * math.cos(j * math.tau / sides) + w * math.sin(j * math.tau / sides)) * r) for j in range(sides)])
    for A, B in zip(rings, rings[1:]):
        for j in range(sides): bm.faces.new((A[j], A[(j + 1) % sides], B[(j + 1) % sides], B[j]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1]); add(bm, k, 70)


def screw(z, y, x, r=.0032, k=BLUED):
    if FAR: return
    s = 1 if x > 0 else -1
    lathe([(0, r), (.0012, r), (.0018, r * .8)] if s > 0 else [(-.0018, r * .8), (-.0012, r), (0, r)], (x, y, z), k, "x", 12)
    box((x + s * .0019, y, z), (.0006, .0009, r * 1.3), HOLE, 0, (R.random() * 3, 0, 0))


def rail(z0, z1, y, k=BLUED, w=.0208):
    box((0, y - .002, (z0 + z1) / 2), (w * .75, .005, z1 - z0), k, .0008)
    n = round((z1 - z0) / .010)
    for i in range(n): box((0, y + .0022, z0 + (i + .5) * (z1 - z0) / n), (w, .0046, .0056), k, .0009)


def grip(z, y, k):
    plate([(z - .026, y + .004), (z + .026, y + .004), (z + .021, y - .030), (z + .010, y - .062), (z + .001, y - .102), (z - .036, y - .100), (z - .040, y - .090), (z - .029, y - .045), (z - .033, y - .012)], .030, k, b=.0075)
    for s in (1, -1):
        for i in range(9): box((s * .0148, y - .024 - i * .0078, z - .006 - i * .0024), (.0022, .0028, .030), k, .0007, (-.28, 0, 0))


def trigger(z, y):
    wire([(0, y + .003, z + .024), (0, y - .022, z + .031), (0, y - .034, z + .045), (0, y - .033, z + .066), (0, y - .016, z + .080), (0, y + .004, z + .083)], .0032, BLUED)
    wire([(0, y + .002, z + .049), (0, y - .010, z + .046), (0, y - .019, z + .050), (0, y - .025, z + .057)], .0032, POLISH, 6)


def cell(c, s, colour): # the player's cube, small, in its steel frame
    box(c, (s * .74,) * 3, (GLOW, colour, 0), .001)
    h = s / 2
    for a in (1, -1):
        for b in (1, -1):
            for d in ((0, 1, 2), (1, 0, 2), (2, 0, 1)):
                p = [0, 0, 0]; z = [s * .17] * 3; p[d[1]] = a * h * .86; p[d[2]] = b * h * .86; z[d[0]] = s
                box(V(c) + V(p), z, BLUED, .0008)


def finish(name):
    global soup
    a = np.array(soup); soup = []
    pos, nor = a[:, :3], a[:, 3:6]
    tree = BVHTree.FromPolygons([V(p) for p in pos], [(i, i + 1, i + 2) for i in range(0, len(a), 3)])
    k = np.arange(20) + .5; z = np.sqrt(1 - k / 20); fa = k * 2.39996; rr = np.sqrt(1 - z * z); ao, seen = np.ones(len(a)), {}
    for i, (p, n) in enumerate(zip(pos, nor)):
        key = (*p.round(4), *n.round(1))
        if key not in seen:
            N = V(n).normalized(); T = N.orthogonal().normalized(); B = N.cross(T); s = 0
            for x, y, h in zip(rr * np.cos(fa), rr * np.sin(fa), z):
                hit = tree.ray_cast(V(p) + N * .0007, T * x + B * y + N * h, .035); s += 1 if hit[0] is None else (hit[3] / .035) ** .6
            seen[key] = s / 20
        ao[i] = seen[key]
    done[name] = (pos, nor, a[:, 6:8], np.stack([np.clip(.15 + .85 * ao, 0, 1), a[:, 12]], 1), np.hstack([a[:, 8:11] / 2, (a[:, 11:12] + .5) / 16]))


FAR = False


def snap(): # a short carbine that feeds from behind the grip
    plate([(-.258, -.030), (-.262, .070), (-.245, .084), (-.10, .084), (.085, .084), (.098, .070), (.098, .040), (.050, .025), (-.028, .021), (-.108, .017), (-.150, -.006), (-.205, -.034)], .036, TAN, b=.0055)
    plate([(-.150, .080), (-.150, .098), (.095, .098), (.100, .092), (.100, .080)], .030, BLUED, b=.003)
    plate([(-.264, -.034), (-.274, -.026), (-.277, .066), (-.264, .080), (-.256, .080), (-.256, -.034)], .038, RUBBER, b=.004)
    for i in range(6): box((0, -.016 + i * .015, -.2765), (.030, .004, .004), RUBBER, .001)
    for s in (1, -1):
        plate([(-.235, .000), (-.235, .058), (-.175, .058), (-.150, .030), (-.175, .000)], .002, TAN, x=s * .0185, b=.0008)
        plate([(-.020, .034), (-.020, .070), (.080, .070), (.080, .050), (.050, .036)], .002, TAN, x=s * .0185, b=.0008)
        for z, y in ((-.135, .070), (.088, .076), (-.030, .028), (.040, .034), (-.244, -.018)): screw(z, y, s * .018)
    box((-.0185, .067, -.094), (.003, .024, .056), BLUED, .001); box((-.0190, .067, -.094), (.0032, .017, .048), HOLE, .0005); box((-.0195, .070, -.086), (.0035, .010, .030), POLISH, .002) # the port and the bolt in it
    box((-.021, .092, -.02), (.014, .006, .016), BLUED, .002); box((.0205, .040, .000), (.005, .004, .014), BLUED, .001, (.5, 0, 0))
    # magazine with a window: the cube is the ammunition
    plate([(-.104, .024), (-.052, .024), (-.046, -.040), (-.040, -.082), (-.092, -.088), (-.100, -.040)], .022, BLUED, b=.0025)
    for i in range(4): plate([(-.099 + i * .0012, -.004 - i * .018), (-.050 + i * .0012, -.004 - i * .018), (-.049 + i * .0012, -.010 - i * .018), (-.098 + i * .0012, -.010 - i * .018)], .0245, BLUED, b=.0008)
    plate([(-.096, -.084), (-.036, -.078), (-.034, -.092), (-.096, -.098)], .027, RUBBER, b=.003)
    for s in (1, -1): box((s * .0119, -.030, -.072), (.0012, .050, .005), (GLOW, (.38, .72, .10), 0), .0003, (.08, 0, 0))
    grip(.022, .024, BLACK); trigger(.022, .026)
    # fore-end: eight sides, open to the air
    lathe([(.094, .0245), (.097, .0265), (.236, .0255), (.240, .0235)], (0, .068, 0), BLUED, seg=8, smooth=20, turn=math.pi / 8)
    for a in range(8):
        if a in (2, 6): continue
        an = a * math.pi / 4
        for i in range(4): box((math.cos(an) * .0238, .068 + math.sin(an) * .0238, .118 + i * .032), (.0022, .0085, .020), HOLE, .0008, (0, 0, an))
    rail(-.145, .235, .100)
    plate([(.120, .046), (.170, .046), (.166, .030), (.163, -.045), (.156, -.054), (.132, -.054), (.126, -.045), (.124, .030)], .030, BLACK, b=.007)
    for i in range(7): box((0, .014 - i * .0085, .145), (.0312, .0028, .034), BLACK, .001)
    pipe(.074, .235, .318, .0085, BLUED); box((0, .082, .262), (.016, .026, .020), BLUED, .003)
    lathe([(.312, .0095), (.314, .0125), (.346, .0125), (.350, .0112)], (0, .074, 0), BLUED)
    for s in (1, -1):
        for i in range(3): box((s * .0122, .074, .3215 + i * .0085), (.004, .013, .0040), HOLE, .0008)
    bore(.074, .350, .0052)
    # a small open sight with a red dot, and sights to fold up behind and before it
    box((0, .1085, -.020), (.026, .009, .052), BLACK, .002)
    for s in (1, -1): plate([(-.040, .110), (-.036, .1430), (-.030, .1500), (-.004, .1500), (.004, .1430), (.006, .110)], .0030, BLACK, x=s * .0165, b=.0009)
    box((0, .1500, -.017), (.036, .0032, .028), BLACK, .0012); box((0, .1120, .002), (.020, .004, .008), BLACK, .001); box((0, .1130, -.038), (.030, .005, .004), BLACK, .001)
    lathe([(-.0215, .0040), (-.0185, .0046), (-.0165, .0046)], (0, .122, -.020), BLUED, "x", 12)
    for z in (-.125, .215): box((0, .1085, z), (.017, .008, .022), BLUED, .0015)


def scatter(): # a pump gun with a walnut stock
    plate([(-.112, .024), (-.118, .080), (-.098, .100), (.102, .102), (.106, .096), (.106, .030), (.035, .022)], .036, BLUED, b=.005)
    box((-.0185, .078, .020), (.003, .024, .074), HOLE, .001); box((-.0195, .078, .012), (.004, .017, .050), POLISH, .003)
    for z, y in ((-.095, .036), (-.040, .034), (.070, .040)):
        for s in (1, -1): screw(z, y, s * .018)
    pipe(.082, .100, .412, .0125, BLUED); bore(.082, .412, .0098); pipe(.053, .100, .372, .0130, BLUED); lathe([(.366, .0135), (.369, .0150), (.386, .0150), (.392, .0110)], (0, .053, 0), BLUED)
    for i in range(6): box((0, .053, .3705 + i * .0028), (.0306, .003, .0013), BLUED, 0, (0, 0, i * .5))
    box((0, .068, .350), (.020, .044, .015), BLUED, .005)
    box((0, .1010, .255), (.0085, .0025, .305), BLUED, .0005) # vented rib
    for i in range(12): box((0, .0965, .115 + i * .0258), (.006, .009, .007), BLUED, .0008)
    lathe([(-.003, .0028), (0, .0034), (.003, .0028)], (0, .1050, .400), BRASS, seg=10)
    plate([(.132, .066), (.128, .040), (.136, .004), (.150, -.008), (.300, -.008), (.314, .004), (.322, .040), (.318, .066)], .066, WALNUT, b=.013)
    for i in range(11):
        for s in (1, -1): box((s * .0325, .026, .160 + i * .013), (.0030, .040, .0045), (WOOD, (.32, .30, .28), 0), .0012)
        box((0, -.0072, .160 + i * .013), (.044, .0030, .0045), (WOOD, (.32, .30, .28), 0), .0012)
    box((0, .053, .126), (.034, .030, .006), BLUED, .002); box((0, .053, .324), (.034, .030, .006), BLUED, .002)
    plate([(-.106, .078), (-.108, .022), (-.150, .004), (-.215, -.012), (-.340, -.064), (-.352, -.058), (-.360, .046), (-.350, .056), (-.200, .056), (-.150, .068)], .038, WALNUT, b=.012)
    plate([(-.350, -.064), (-.366, -.056), (-.374, .046), (-.362, .058), (-.352, .056), (-.344, -.062)], .036, RUBBER, b=.005)
    grip(-.072, .016, BLACK); trigger(-.072, .018)
    plate([(-.070, .034), (-.070, .092), (.066, .092), (.066, .034)], .004, BLACK, x=.0205, b=.001)
    for i in range(5): # shells within reach
        z = -.052 + i * .026
        lathe([(.040, .0100), (.0415, .0104), (.088, .0104), (.092, .0092), (.093, .006)], (.0335, 0, z), (POLY, (1.15, .16, .10), 0), "y", 16); lathe([(.026, .0112), (.0275, .0112), (.0285, .0102), (.041, .0104)], (.0335, 0, z), BRASS, "y", 16)
        box((.0335, .062, z), (.0240, .016, .0235), BLACK, .006)
    cell((-.0205, .050, -.062), .015, (1.1, .26, .10))


def needle(): # a long bolt-action rifle on a metal chassis
    plate([(-.170, .026), (-.170, .062), (.112, .062), (.118, .050), (.112, .020), (.060, .014), (-.060, .014)], .042, OLIVE, b=.005)
    plate([(.108, .062), (.108, .034), (.122, .0265), (.318, .0265), (.334, .036), (.336, .062)], .062, OLIVE, b=.006)
    for s in (1, -1):
        for i in range(5): box((s * .0308, .045, .145 + i * .036), (.0030, .0085, .024), HOLE, .001)
        for z, y in ((-.150, .050), (-.080, .028), (.090, .030), (.095, .054)): screw(z, y, s * .0205, .0038)
    pipe(.070, -.150, .140, .0172, BLUED); box((-.0155, .076, .030), (.008, .020, .078), HOLE, .001); box((-.0140, .073, .026), (.010, .015, .068), POLISH, .004)
    pipe(.070, -.186, -.146, .0125, POLISH); lathe([(-.196, .010), (-.194, .0138), (-.180, .0138), (-.178, .012)], (0, .070, 0), BLUED)
    wire([(-.012, .072, -.128), (-.032, .066, -.130), (-.050, .050, -.136), (-.058, .034, -.142)], .0046, POLISH); lathe([(-.011, .004), (-.008, .0088), (0, .0110), (.008, .0088), (.011, .004)], (-.060, .028, -.144), BLACK, seg=14)
    lathe([(.138, .0165), (.150, .0150), (.330, .0132), (.795, .0102), (.798, .0098)], (0, .072, 0), BLUED)
    for a in range(6): # flutes
        an = a * math.pi / 3 + .5; box((math.cos(an) * .0118, .072 + math.sin(an) * .0118, .540), (.0016, .0044, .360), HOLE, .0003, (0, 0, an))
    lathe([(.790, .0110), (.793, .0160), (.852, .0160), (.856, .0140)], (0, .072, 0), BLUED)
    for s in (1, -1):
        for i in range(3): box((s * .0150, .072, .806 + i * .0165), (.0050, .016, .0085), HOLE, .001, (0, s * .35, 0))
    bore(.072, .856, .0062)
    plate([(.050, .018), (.106, .018), (.110, -.036), (.054, -.040)], .024, BLUED, b=.0025); plate([(.050, -.036), (.114, -.032), (.114, -.043), (.050, -.047)], .028, RUBBER, b=.003); box((.0124, -.012, .080), (.0010, .032, .005), (GLOW, (.08, .42, .80), 0), .0002); box((-.0124, -.012, .080), (.0010, .032, .005), (GLOW, (.08, .42, .80), 0), .0002)
    rail(-.140, .130, .092)
    for z in (-.055, .075): # rings
        box((0, .106, z), (.024, .022, .018), BLUED, .003); lathe([(-.009, .0190), (-.008, .0200), (.008, .0200), (.009, .0190)], (0, .1300, z), BLUED)
        for s in (1, -1): box((s * .0195, .130, z), (.008, .012, .014), BLUED, .002); screw(z, .130, s * .0235, .0025)
    lathe([(-.158, .0180), (-.155, .0215), (-.118, .0215), (-.098, .0150), (.118, .0150), (.150, .0262), (.214, .0270), (.218, .0252)], (0, .130, 0), BLUED, seg=28)
    lathe([(-.150, .0205), (-.148, .0226), (-.128, .0226), (-.126, .0205)], (0, .130, 0), RUBBER, seg=28)
    lathe([(.2165, .0236), (.2188, .0236)], (0, .130, 0), GLASS, seg=28); lathe([(-.1588, .0168), (-.1565, .0168)], (0, .130, 0), GLASS, seg=28)
    lathe([(.142, .0118), (.145, .0125), (.160, .0125), (.162, .0115)], (0, 0, .010), BLUED, "y", 18); lathe([(-.0290, .0112), (-.0275, .0120), (-.0140, .0120)], (0, .130, .010), BLUED, "x", 18)
    for i in range(12): an = i * math.tau / 12; box((math.cos(an) * .0124, .1525, .010 + math.sin(an) * .0124), (.0016, .012, .0016), BLUED, 0)
    grip(-.008, .020, BLACK); trigger(-.008, .022)
    plate([(-.168, .030), (-.168, .056), (-.395, .046), (-.395, .024)], .024, BLUED, b=.003); plate([(-.165, .034), (-.160, .022), (-.385, -.046), (-.392, -.032)], .020, BLUED, b=.003)
    plate([(-.235, .062), (-.225, .088), (-.215, .094), (-.350, .092), (-.362, .084), (-.362, .060)], .034, OLIVE, b=.007)
    for z in (-.255, -.335): pipe_ = lathe([(.040, .0050), (.066, .0050)], (0, 0, z), POLISH, "y", 10)
    plate([(-.384, .072), (-.402, .080), (-.418, .070), (-.424, -.052), (-.410, -.066), (-.384, -.056)], .036, OLIVE, b=.005); plate([(-.416, .074), (-.432, .064), (-.437, -.046), (-.420, -.064), (-.410, -.062), (-.406, .074)], .038, RUBBER, b=.004)
    for s in (1, -1): # folded legs under the barrel
        wire([(s * .012, .040, .330), (s * .022, .034, .420), (s * .026, .033, .520)], .0048, BLUED, 8, 2); lathe([(.505, .0055), (.508, .0072), (.545, .0072), (.548, .0060)], (s * .0265, .033, 0), RUBBER, seg=10)
    box((0, .040, .330), (.040, .016, .018), BLUED, .003)


def breaker(): # a sledgehammer with a cast head
    lathe([(-.655, .0165), (-.650, .0210), (-.625, .0215), (-.600, .0175), (-.350, .0160), (-.050, .0165), (.250, .0180), (.390, .0190), (.560, .0180)], (0, 0, 0), (WOOD, (.92, .88, .82), 0), seg=18, smooth=60)
    def tape(z0, z1): # cloth tape, wound at an angle
        n = round((z1 - z0) / .0125)
        for i in range(n):
            z = z0 + i * (z1 - z0) / n; bm = bmesh.new(); seg = 18; A, B, C = [], [], []
            for j in range(seg):
                a = j * math.tau / seg; t = .0022 * math.sin(a + i * .3)
                for L, dz, r in ((A, 0, .0178), (B, .001, .0196 + .0004 * R.random()), (C, .0150, .0186)): L.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z + dz + t)))
            for P, Q in ((A, B), (B, C)):
                for j in range(seg): bm.faces.new((P[j], P[(j + 1) % seg], Q[(j + 1) % seg], Q[j]))
            add(bm, TAPE, 70)
    tape(-.600, -.345); tape(-.105, .105)
    for i in range(9): lathe([(.392 + i * .0042, .0190), (.3935 + i * .0042, .0212), (.3955 + i * .0042, .0190)], (0, 0, 0), BLUED, seg=14) # wire round the neck
    Z = .470; H = (STEEL, (.62, .60, .58), .75)
    def head(prof, k, worn=1.0): # eight-sided, along y
        bm = bmesh.new(); L = []
        for y, r, c in prof:
            q = [(r, r - c), (r - c, r), (-r + c, r), (-r, r - c), (-r, -r + c), (-r + c, -r), (r - c, -r), (r, -r + c)]
            L.append([bm.verts.new((a, y, Z + b)) for a, b in q])
        for A, B in zip(L, L[1:]):
            for j in range(8): bm.faces.new((A[j], A[(j + 1) % 8], B[(j + 1) % 8], B[j]))
        bm.faces.new(L[0][::-1]); bm.faces.new(L[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        f = bevel(bm, .0035, 2); bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > .05], cuts=3, use_grid_fill=True)
        for v in bm.verts: v.co += noise.noise_vector(v.co * 26) * .0022 # hammered and dented
        add(bm, k, 32, [x for x in bm.faces if x.is_valid and x.calc_area() < .00025], worn)
    head([(-.050, .062, .020), (.050, .062, .020)], (RUST, (.80, .74, .70), .5))
    for s in (1, -1):
        pr = [(.046, .058, .020), (.062, .076, .024), (.118, .078, .026), (.140, .071, .028)]
        head([(s * y, r, c) for y, r, c in pr], H)
        pr = [(.139, .066, .026), (.150, .074, .030), (.162, .072, .032), (.166, .064, .034)]
        head([(s * y, r, c) for y, r, c in pr], (STEEL, (1.55, 1.5, 1.45), .9))
        for a in (1, -1): box((a * .064, s * .054, Z), (.012, .030, .084), BLUED, .003); screw(Z + .028, s * .054, a * .0705, .0060); screw(Z - .028, s * .054, a * .0705, .0060)
    lathe([(.531, .0300), (.536, .0320), (.546, .0320), (.550, .0270)], (0, 0, 0), BLUED, seg=8); box((0, 0, .562), (.026, .0045, .010), POLISH, .001)
    for a in (1, -1): box((a * .063, 0, Z), (.006, .050, .050), BLUED, .003); cell((a * .066, 0, Z), .026, (1.0, .42, .07))


for make in (snap, scatter, needle, breaker):
    for FAR in (False, True):
        R.seed(4)
        make()
        finish("far" if FAR else "near")
    print(make.__name__)
    glb.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "weapons", make.__name__ + ".glb"), done)
