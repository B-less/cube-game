"""The ruins on the Breakfield.   python3 tools/make_breakfield.py
Game axes: x, y up, z, in metres. Everything goes 1.6 m into the ground, because the ground is not flat.
Each corner carries: uv in repeats of its surface, colour * 2 as a tint, alpha = (layer + .5) / 16
(layers are those of make_surfaces.py), uv2.x = how open it is to the sky, uv2.y = soot.
A name that ends in _far is the cheap one, for far away and for Low.
"""
import math, os, random
import bpy, bmesh, numpy as np
from mathutils import Vector, Matrix, Euler, noise
from mathutils.bvhtree import BVHTree
import glb

DIRT, MUD, GRAVEL, ROCK, CONC, BRICK, RUST, SACK, STEEL, ROAD = range(10)
TILE = {DIRT: 3, MUD: 2.5, GRAVEL: 1.6, ROCK: 3, CONC: 3.4, BRICK: 2.6, RUST: 1.8, SACK: .5, STEEL: 2.6, ROAD: 2.5}
R = random.Random(7)
soup, done = [], {}


def rnd(a, b): return R.uniform(a, b)


def put(bm, layer, tint=(1, 1, 1), at=(0, 0, 0), rot=(0, 0, 0), soot=0.0, smooth=0, uvs=None):
    """Adds a piece. Its surface is projected from the sides before it is moved."""
    m = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4()
    r3 = m.to_3x3()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    off = (R.random(), R.random())
    lim = math.cos(math.radians(smooth)) if smooth else 2
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            p = l.vert.co
            uv = [(p.z, p.y), (p.x, p.z), (p.x, p.y)][ax]
            if uvs: uv = uvs(p, n)
            nn = n
            if smooth:
                s = Vector()
                for g in l.vert.link_faces:
                    if g.normal.dot(n) >= lim: s += g.normal * g.calc_area()
                nn = s.normalized() if s.length > 1e-9 else n
            soup.append((*(m @ p), *(r3 @ nn), uv[0] / TILE[layer] + off[0], uv[1] / TILE[layer] + off[1], *tint, layer, soot))
    bm.free()


def shake(c, k): j = rnd(-k, k); return tuple(min(1.9, max(0, v * (1 + j))) for v in c)


def chunk(s, cuts=4, bite=.16, rough=.03, fine=0, keep=None):
    """A piece of concrete or brick with broken corners and edges."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts: v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
    for _ in range(cuts):
        d = Vector((R.choice((-1, 1)) * rnd(.3, 1), R.choice((-1, 1)) * rnd(.1, 1), R.choice((-1, 1)) * rnd(.3, 1)))
        if keep: d = Vector([a * b for a, b in zip(d, keep)])
        d.normalize()
        reach = max(v.co.dot(d) for v in bm.verts)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=d * (reach - rnd(.3, 1) * min(bite, reach * .4)), plane_no=d, clear_outer=True)
        e = [e for e in bm.edges if len(e.link_faces) == 1]
        if e: bmesh.ops.holes_fill(bm, edges=e, sides=0)
    if fine: bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > min(s) * 1.2], cuts=fine, use_grid_fill=True)
    if rough:
        q = R.random() * 90
        for v in bm.verts: v.co += noise.noise_vector(v.co * 1.9 + Vector((q, q, 0))) * rough
    return bm


def ragged(w, h, d, holes=(), step=.55, top=None, bottom=0.0):
    """A thin wall in x and y with a torn top and open windows. top(x) is how high it still stands."""
    nx, ny = max(2, round(w / step)), max(2, round(h / step))
    X = np.linspace(-w / 2, w / 2, nx + 1); Y = np.linspace(bottom, h, ny + 1)
    full = [[False] * ny for _ in range(nx)]
    for i in range(nx):
        for j in range(ny):
            x, y = (X[i] + X[i + 1]) / 2, (Y[j] + Y[j + 1]) / 2
            full[i][j] = (top is None or y < top(x)) and not any(a < x < b and c < y < e for a, b, c, e in holes)
    bm = bmesh.new()
    P = {}
    q = R.random() * 60

    def v(i, j, s):
        if (i, j, s) not in P:
            edge = 0 < i < nx and j > 0
            k = noise.noise_vector(Vector((X[i] * 1.7, Y[j] * 1.7, q))) * step if edge else Vector()
            k *= .62 if top and Y[j] > top(X[i]) - step * 1.1 else .10 # torn at the top, straight round the windows
            P[i, j, s] = bm.verts.new((X[i] + k.x, Y[j] + k.y, s * d / 2 + k.z * .1))
        return P[i, j, s]

    F = lambda a, b: 0 <= a < nx and 0 <= b < ny and full[a][b]
    for i in range(nx):
        for j in range(ny):
            if not full[i][j]: continue
            for s in (-1, 1): bm.faces.new([v(i, j, s), v(i + 1, j, s), v(i + 1, j + 1, s), v(i, j + 1, s)])
            for (a, b), (p, r) in {(i - 1, j): ((i, j), (i, j + 1)), (i + 1, j): ((i + 1, j), (i + 1, j + 1)), (i, j - 1): ((i, j), (i + 1, j)), (i, j + 1): ((i, j + 1), (i + 1, j + 1))}.items():
                if not F(a, b): bm.faces.new([v(*p, -1), v(*r, -1), v(*r, 1), v(*p, 1)])
    return bm


def tube(pts, r, layer=RUST, tint=(.7, .6, .55), sides=4, soot=0):
    bm = bmesh.new(); rings = []
    pts = [Vector(p) for p in pts]
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.orthogonal().normalized(); b = d.cross(a)
        rr = r if not callable(r) else r(i / (len(pts) - 1))
        rings.append([bm.verts.new(p + (a * math.cos(k * math.tau / sides) + b * math.sin(k * math.tau / sides)) * rr) for k in range(sides)])
    for A, B in zip(rings, rings[1:]):
        for k in range(sides): bm.faces.new((A[k], A[(k + 1) % sides], B[(k + 1) % sides], B[k]))
    bm.faces.new(rings[-1]); bm.faces.new(rings[0][::-1])
    put(bm, layer, tint, smooth=70, soot=soot)


def rebar(p, way, long=.8, n=3, spread=.25):
    for _ in range(n):
        a = Vector(p) + Vector((rnd(-1, 1), rnd(-1, 1) * .3, rnd(-1, 1))) * spread
        d = Vector(way) + Vector((rnd(-.4, .4), rnd(-.25, .25), rnd(-.4, .4)))
        k = Vector((rnd(-.6, .6), rnd(-.7, .1), rnd(-.6, .6)))
        L = long * rnd(.5, 1.1)
        tube([a, a + d * L * .4, a + d * L * .75 + k * L * .15, a + d * L + k * L * .45], .014)


def lump(size, tint, layer, seg=2, rough=.25, at=(0, 0, 0), rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=seg, radius=.5)
    q = R.random() * 99
    for v in bm.verts:
        k = 1 + noise.noise(v.co * 2.1 + Vector((q, 0, 0))) * rough * 2
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) * k
    put(bm, layer, tint, at, rot, smooth=50 if seg > 1 else 0)


def heap(w, h, d, layer=GRAVEL, tint=(.95, .92, .88), nx=10, nz=6, bottom=-1.6, power=.55):
    """A pile, higher in the middle, with a skirt into the ground."""
    bm = bmesh.new(); q = R.random() * 50
    V = []
    for i in range(nx + 1):
        V.append([])
        for j in range(nz + 1):
            x, z = i / nx * 2 - 1, j / nz * 2 - 1
            r = max(0, 1 - (abs(x) ** 3 + abs(z) ** 3)) ** power
            y = h * r * (.8 + .4 * noise.noise(Vector((x * 2.3 + q, z * 2.3, 0)))) - .12
            if i in (0, nx) or j in (0, nz): y = bottom
            V[i].append(bm.verts.new((x * w / 2 * (1 + .05 * rnd(-1, 1)), y, z * d / 2 * (1 + .05 * rnd(-1, 1)))))
    for i in range(nx):
        for j in range(nz): bm.faces.new((V[i][j], V[i + 1][j], V[i + 1][j + 1], V[i][j + 1]))
    put(bm, layer, tint, smooth=80, uvs=lambda p, n: (p.x, p.z + p.y * .6))


def finish(name, sky=True, rays=28, dark=.30):
    global soup
    a = np.array(soup); soup = []
    pos, nor = a[:, :3], a[:, 3:6]
    tri = [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(a) // 3)]
    tree = BVHTree.FromPolygons([Vector(p) for p in pos], tri)
    # light from the whole sky, blocked by the piece itself and the ground
    k = np.arange(rays) + .5
    z = np.sqrt(1 - k / rays); f = k * 2.39996; rr = np.sqrt(1 - z * z)
    dirs = np.stack([rr * np.cos(f), rr * np.sin(f), z], 1)
    seen, out = {}, np.ones(len(a))
    for i, (p, n) in enumerate(zip(pos, nor)):
        key = (*p.round(2), *n.round(1))
        if key not in seen:
            N = Vector(n); T = N.orthogonal().normalized(); B = N.cross(T); s = 0
            P = Vector(p) + N * .03
            for d in dirs:
                w = T * d[0] + B * d[1] + N * d[2]
                hit = tree.ray_cast(P, w, 4.0)
                if hit[0] is not None: s += min(1, hit[3] / 4.0) ** 1.5
                elif w.y < -.02 and P.y > 0: s += .45 + .4 * min(1, P.y / -w.y / 4)
                elif P.y <= 0: s += .35
                else: s += 1
            seen[key] = s / rays
        out[i] = seen[key]
    out = np.clip(dark + (1 - dark) * out, 0, 1)
    rgba = np.hstack([a[:, 8:11] / 2, (a[:, 11:12] + .5) / 16])
    done[name] = (pos, nor, a[:, 6:8], np.stack([out, a[:, 12]], 1), rgba)


GREY, PALE, DARK = (1, 1, 1), (1.12, 1.09, 1.03), (.62, .6, .58)
BRK = (1.05, 1, .98)

# ------------------------------------------------------------ cover: about 5 m wide, 2.3 m deep
def bags(rows, cols, far=False):
    """A wall of sandbags, two deep. Each row is one long skin with a bulge for each bag."""
    H = .245
    for j in range(rows):
        y = j * H + H / 2 - .02
        lean = 1 - .30 * j / max(rows, 1)
        for s in (-1, 1):
            shift = (j % 2) * .5 + rnd(-.1, .1)
            bm = bmesh.new(); ring = []
            seg = 4 if not far else 3
            n = cols * seg
            top = max(2.2, 4.75 - j * .12)
            for i in range(n + 1):
                x = (i / n - .5) * top
                t = (i / seg + shift) % 1
                b = max(.0, math.sin(math.pi * t)) ** .55
                if i in (0, n): b = min(b, .45)
                sag = noise.noise(Vector((x * 1.3, j * 3.1, s))) * .05
                z0 = s * (.52 * lean + .16)
                hh = H * (.22 + .36 * b); dd = .20 + .27 * b
                prof = [(-dd, 0), (-dd * .62, hh), (dd * .62, hh), (dd, 0), (dd * .6, -hh), (-dd * .6, -hh)] if not far else [(-dd, 0), (0, hh), (dd, 0), (0, -hh)]
                ring.append([bm.verts.new((x, y + sag + b_, z0 + a_)) for a_, b_ in prof])
            m = len(ring[0])
            for A, B in zip(ring, ring[1:]):
                for k in range(m): bm.faces.new((A[k], A[(k + 1) % m], B[(k + 1) % m], B[k]))
            bm.faces.new(ring[0]); bm.faces.new(ring[-1][::-1])
            put(bm, SACK, shake((1.45, 1.36, 1.2), .12), smooth=62)

def fill(h, d=1.5, w=4.4):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts: v.co = Vector((v.co.x * w, (v.co.y + .5) * (h + 1.6) - 1.6, v.co.z * d))
    return bm

for far in (0, 1):
    R.seed(3); bags(7, 7, far); put(fill(1.40, .8, 4.0), SACK, DARK)
    if not far:
        lump((1.3, .5, .7), (.9, .85, .8), DIRT, at=(1.9, .02, 1.0)); lump((1.5, .4, .8), (.9, .85, .8), DIRT, at=(-1.2, .0, -1.0))
    finish("Bags" + "_far" * far)

for far in (0, 1): # heavy concrete blocks, shot to pieces
    R.seed(11); x = -2.45
    for i, w in enumerate((1.62, 1.50, 1.72)):
        h = (1.74, 1.42, 1.70)[i]
        put(chunk((w - .06, h + 1.6, 1.72), 3 if far else 9, .34, .03, 0 if far else 1, keep=(1, .8 if i != 1 else 1.1, 1)), CONC, shake(GREY, .1), (x + w / 2, (h - 1.6) / 2, rnd(-.12, .12)), (rnd(-.03, .03), rnd(-.07, .07), rnd(-.03, .03)), smooth=28)
        x += w
    if not far:
        rebar((-.1, 1.2, .2), (.1, 1, .1), .75, 5, .45); rebar((-2.3, 1.1, .4), (-.6, .7, .2), .5, 3, .2)
        for _ in range(12): put(chunk((rnd(.2, .55), rnd(.14, .3), rnd(.2, .5)), 3, .12, .02), CONC, shake(PALE, .15), (rnd(-2.4, 2.4), rnd(0, .1), R.choice((-1, 1)) * rnd(.95, 1.25)), (rnd(-.5, .5), rnd(0, 6), rnd(-.5, .5)))
    finish("Blocks" + "_far" * far)

for far in (0, 1): # what is left of a brick house: 2.6 m high
    R.seed(21); st = 1.1 if far else .42
    line = lambda x: 2.55 - .5 * abs(math.sin(x * 1.3 + .6)) - (.75 if x > 1.5 else 0)
    put(ragged(4.9, 2.7, .42, [(-1.0, .3, .75, 1.9)], st, line, -1.6), BRICK, BRK, (0, 0, .78), smooth=20)
    put(ragged(4.7, 2.5, .40, [(.6, 1.6, .7, 1.7)], st, lambda x: line(-x) - .35, -1.6), BRICK, shake(BRK, .1), (0, 0, -.80), smooth=20)
    put(fill(.95, 1.4, 4.5), GRAVEL, DARK)
    for s in (-1, 1): put(ragged(1.7, 1.9, .4, (), st, lambda x: 1.75 - .3 * x * s, -1.6), BRICK, BRK, (s * 2.24, 0, 0), (0, math.pi / 2, 0), smooth=20)
    if not far:
        put(chunk((1.6, .22, .5), 3, .1, .01), CONC, PALE, (-.35, 2.0, .78), (0, 0, .03))
        for _ in range(46): put(chunk((.24, .075, .115), 0, 0, .008), BRICK, shake((1.25, 1.0, .9), .25), (rnd(-2.2, 2.2), rnd(.95, 1.06) if R.random() < .5 else rnd(-.02, .06), 0), (rnd(-.5, .5), rnd(0, 6), rnd(-.4, .4))) if R.random() < .5 else put(chunk((.24, .075, .115), 0, 0, .008), BRICK, shake((1.25, 1.0, .9), .25), (rnd(-2.4, 2.4), rnd(0, .05), R.choice((-1, 1)) * rnd(1.05, 1.3)), (rnd(-.3, .3), rnd(0, 6), rnd(-.3, .3)))
    finish("House" + "_far" * far)

for name, seed in (("RubbleA", 31), ("RubbleB", 47)):
    for far in (0, 1):
        R.seed(seed)
        heap(5.0, 1.25, 2.35, nx=5 if far else 11, nz=3 if far else 6)
        n = 7 if far else 26
        for i in range(n):
            big = i < 7
            s = (rnd(1.1, 2.0), rnd(.18, .30), rnd(.8, 1.3)) if big else (rnd(.25, .8), rnd(.14, .4), rnd(.25, .6))
            x, z = (rnd(-1.6, 1.6), rnd(-.45, .45)) if big else (rnd(-2.3, 2.3), rnd(-1.05, 1.05))
            y = 1.28 * max(0, 1 - (abs(x) / 2.5) ** 3 - (abs(z) / 1.2) ** 3) ** .5
            k = R.random()
            put(chunk(s, 2 if far else 6, .22, .02, 0 if far or not big else 1), BRICK if (k < .28 and not big) else CONC, shake(PALE, .16), (x, y + (rnd(-.05, .28) if big else rnd(-.05, .1)), z), (rnd(-.75, .75) if big else rnd(-.8, .8), rnd(0, 6.28), rnd(-.6, .6) if big else rnd(-.8, .8)), smooth=20)
        if not far:
            rebar((rnd(-1, 1), 1.25, 0), (.3, .8, .2), .9, 5, .5); rebar((rnd(-1.6, 1.6), .9, .5), (-.5, .7, .5), .8, 4, .4)
            if seed == 31: tube([(-1.9, .7, -.9), (0, 1.55, -.2), (1.9, 1.2, .8)], .07, STEEL, (.5, .48, .46), 7)
        finish(name + "_far" * far)

def car(far): # burnt out: a shell of rust, no glass, on its rims
    R.seed(5); seg = 2 if far else 4
    def hull(points, half, layer=RUST, tint=(1.1, .95, .85), soot=.35):
        bm = bmesh.new()
        L = []
        for x, y0, y1, w0, w1 in points: L.append([bm.verts.new(v) for v in ((x, y0, -w0), (x, (y0 + y1) / 2, -max(w0, w1) - .04), (x, y1, -w1), (x, y1 + .02, 0), (x, y1, w1), (x, (y0 + y1) / 2, max(w0, w1) + .04), (x, y0, w0))])
        for A, B in zip(L, L[1:]):
            for k in range(6): bm.faces.new((A[k], A[k + 1], B[k + 1], B[k]))
            bm.faces.new((A[6], A[0], B[0], B[6]))
        bm.faces.new(L[0][::-1]); bm.faces.new(L[-1])
        if not far: bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=1, use_grid_fill=True)
        for v in bm.verts: v.co += noise.noise_vector(v.co * 2.3) * (.0 if far else .045)
        put(bm, layer, tint, smooth=42, soot=soot)
    hull([(-2.42, .32, .72, .72, .76), (-2.30, .22, .92, .88, .84), (-1.35, .20, 1.0, .93, .88), (-1.2, .2, 1.0, .93, .86), (.75, .2, 1.0, .93, .86), (.95, .2, .98, .93, .86), (2.15, .24, .84, .90, .80), (2.42, .32, .66, .74, .70)], 1)
    # roof on bent pillars, one side pushed in
    bm = chunk((1.62, .07, 1.36), 0, 0, .05, 0 if far else 2); put(bm, RUST, (1.2, 1.0, .9), (-.32, 1.52, .02), (.05, 0, -.03), .25, 60)
    for s in (-1, 1):
        for a, b in (((.92, .98), (.45, 1.52)), ((-.30, .98), (-.34, 1.52)), ((-1.35, .98), (-1.08, 1.50))): tube([(a[0], a[1], s * .84), (b[0], b[1], s * .66)], .045, RUST, (1, .85, .75), 4, .3)
        put(chunk((1.5, .06, .5), 0, 0, .02), SACK, (.25, .24, .23), (-.45, .95, s * .4), (0, 0, .1)) if not far else None
        for x in (-1.5, 1.45):
            pts = 6 if far else 12
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=pts, radius1=.31, radius2=.31, depth=.22); put(bm, RUST, (.8, .62, .5), (x, .24, s * .82), smooth=40, soot=.3)
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=pts, radius1=.2, radius2=.13, depth=.05); put(bm, STEEL, (.35, .32, .3), (x, .24, s * .945), (0 if s > 0 else math.pi, 0, 0), smooth=30)
    if not far:
        put(chunk((1.0, .05, 1.5), 1, .1, .06, 2), RUST, (1.25, 1.05, .95), (1.62, 1.12, .1), (.02, .1, .42), .2, 60)
        put(chunk((.7, .35, .7), 2, .1, .04, 1), STEEL, (.3, .28, .27), (1.6, .78, 0), smooth=30)
        for _ in range(8): lump((rnd(.2, .5), .14, rnd(.2, .5)), (.35, .33, .32), GRAVEL, 1, at=(rnd(-2, 2), .02, rnd(-1.1, 1.1)))
    put(fill(.25, 1.5, 4.0), MUD, (.3, .3, .3), soot=.8)
    finish("Car" + "_far" * far)
car(0); car(1)

# ------------------------------------------------------------ the shelled tower: 10.8 m square, 30 m
def tower(far):
    R.seed(77); st = 1.8 if far else .85
    FL = 3.4
    # each floor: is there still a bay (x, z)? The top has lost a corner
    alive = lambda f, i, j: f < 5 or (i + (2 - j)) < (9 - f) * 1.0
    for f in range(9):
        y = f * FL
        for i in range(3):
            for j in range(3):
                if not alive(f + 1, i, j): continue
                if f == 8: continue
                cx, cz = (i - 1) * 3.45, (j - 1) * 3.45
                rim = not alive(f + 2, i, j)
                put(chunk((3.47, .28, 3.47), (1 if far else 4) if rim else 0, .5, .02, 0 if far else int(rim)), CONC, shake(GREY, .1), (cx, y + FL - .14 - (.25 if rim else 0), cz), (rnd(-.10, .10), 0, rnd(-.12, .06)) if rim else (0, 0, 0), smooth=15)
                if rim and not far: rebar((cx + rnd(-1, 1), y + FL, cz + 1.6), (.2, .1, 1), 1.5, 5, 1.0)
        for i in range(4):
            for j in range(4):
                a, b = min(i, 2), min(j, 2)
                if f and not (alive(f, a, b) or alive(f, max(i - 1, 0), max(j - 1, 0))): continue
                last = not (alive(f + 1, a, b) or alive(f + 1, max(i - 1, 0), max(j - 1, 0)))
                if f >= 8: continue
                h = FL * (rnd(.25, .8) if last else 1)
                low = -1.6 if f == 0 else 0
                p = ((i - 1.5) * 3.33, y + (h + low) / 2, (j - 1.5) * 3.33)
                put(chunk((.55, h - low, .55), (3 if last else 1) if not far else 0, .2, .012), CONC, shake(DARK if not i % 3 and not j % 3 else GREY, .12), p, (rnd(-.03, .03), 0, rnd(-.03, .03)) if last else (0, 0, 0), smooth=15)
                if last and not far: rebar((p[0], y + h - .1, p[2]), (0, 1, 0), 1.3, 5, .2)
        # brick between the columns, much of it blown out
        for side in range(4):
            for b in range(3):
                i, j = [(b, 0), (2, b), (b, 2), (0, b)][side]
                if f >= 7 or not alive(f + 1, i, j): continue
                k = R.random()
                if k < .26 + f * .05: continue
                torn = (lambda x, q=R.random() * 9, m=rnd(.7, 2.6): m + 1.1 * noise.noise(Vector((x * .9, q, 0)))) if k < .72 else None
                w = [(-.75, .75, .95, 2.35)] if f else [(-.7, .7, 0, 2.3)] if b == 1 else [(-.75, .75, 1.1, 2.3)]
                put(ragged(2.8, FL - .28, .24, w, st * .62, torn, -1.5 if f == 0 else 0), BRICK if (f + side) % 3 else CONC, shake(BRK, .14), ((b - 1) * 3.33 if side % 2 == 0 else (5.0 if side == 1 else -5.0), y, (b - 1) * 3.33 if side % 2 else (-5.0 if side == 0 else 5.0)), (0, math.pi / 2 if side % 2 else 0, 0), smooth=20)
    if not far:
        for _ in range(9): # floors that hang by their steel
            f = R.randrange(4, 8)
            put(chunk((rnd(1.2, 2.4), .24, rnd(1.0, 1.8)), 5, .3, .02), CONC, shake(PALE, .1), (rnd(-3.6, 1.5), f * 3.4 + rnd(.3, 2), rnd(1, 4.6)), (rnd(-1.0, 1.0), rnd(0, 3), rnd(-.8, .8)), smooth=15)
        for a in range(40): # what fell off lies round its foot
            t = rnd(0, math.tau); r = rnd(4.8, 5.4)
            put(chunk((rnd(.3, 1.2), rnd(.2, .5), rnd(.3, .9)), 3, .2, .02), R.choice((CONC, CONC, BRICK)), shake(PALE, .15), (max(-5.3, min(5.3, math.cos(t) * r * 1.3)), rnd(0, .35), max(-5.3, min(5.3, math.sin(t) * r * 1.3))), (rnd(-.7, .7), rnd(0, 6), rnd(-.7, .7)), smooth=15)
        for s in range(3): tube([(-5.2, 3 + s * 6, 1.2), (-5.25, 9 + s * 6, 1.25)], .07, RUST, (.9, .8, .7), 6)
    finish("Tower" + "_far" * far, rays=16)
tower(0); tower(1)

# ------------------------------------------------------------ the bombed hall: 15.7 x 13.6 x 16.8, and two low wings
def hall(far):
    R.seed(101); st = 2.2 if far else .8
    W, H, D = 15.3, 12.6, 16.4
    fall = lambda x: H - 1.2 * abs(noise.noise(Vector((x * .5, 1, 0)))) - (7.5 * max(0, 1 - abs(x - 4.5) / 4.2) ** .7)
    win = [(a - 1.0, a + 1.0, b, b + 2.6) for a in (-6, -3, 0, 3, 6) for b in (1.6, 6.4)]
    # front and back (z), then the sides (x)
    put(ragged(W, H, .6, win[2:] + [(-7, -4.4, -1, 3.4)], st, fall, -1.6), CONC, GREY, (0, 0, D / 2 - .3), smooth=20)
    put(ragged(W, H, .6, win, st, lambda x: H - .8 * abs(noise.noise(Vector((x * .8, 5, 0)))) - (4 if x < -5 else 0), -1.6), CONC, shake(GREY, .1), (0, 0, -D / 2 + .3), smooth=20)
    for s in (-1, 1): put(ragged(D - 1, H, .6, win, st, (lambda x: H - 1.4 * abs(noise.noise(Vector((x * .6, 3, 0)))) - (6 * max(0, 1 - abs(x + 5) / 4) ** .6)) if s < 0 else (lambda x: H - 1.0 * abs(noise.noise(Vector((x * .7, 8, 0))))), -1.6), CONC, shake(GREY, .1), (s * (W / 2 - .3), 0, 0), (0, math.pi / 2, 0), smooth=20)
    for i in range(5): # roof trusses, two of them down
        z = -6.4 + i * 3.2; dy = -4.5 if i in (3,) else 0; t = .32 if i == 3 else .0
        a, b = Vector((-7.2, 11.9, z)), Vector((7.2, 11.9 + dy, z + rnd(-.3, .3)))
        tube([a, b], .11, RUST, (.95, .8, .7), 4)
        if not far:
            m = (a + b) / 2 + Vector((0, 1.5, 0)); tube([a, m, b], .10, RUST, (.95, .8, .7), 4)
            for k in range(1, 6): p = a.lerp(b, k / 6); tube([p, p + Vector((0, 1.5 * (1 - abs(k - 3) / 3) + .02, 0))], .05, RUST, (.9, .75, .65), 4)
    for i in range(6 if far else 9): # sheets of roof that are still there
        bm = chunk((3.0, .05, 3.1), 2, .7, .10, 0 if far else 3)
        put(bm, STEEL, shake((.75, .70, .66), .2), (rnd(-6, 2), 12.5 + rnd(-.1, .5), -6.4 + (i % 5) * 3.1), (rnd(-.15, .15), 0, rnd(-.05, .28)), .15, 50)
    put(chunk((14.6, .35, 15.6), 0, 0, 0), CONC, DARK, (0, 5.3, 0)) if far else None
    if not far:
        for i in range(4):
            for j in range(4):
                if (i, j) in ((3, 3), (2, 3), (3, 2)): continue
                put(chunk((3.7, .35, 3.9), 2, .5, .03, 1), CONC, shake(DARK, .1), ((i - 1.5) * 3.7, 5.3, (j - 1.5) * 3.9), (rnd(-.03, .03), 0, rnd(-.03, .03)), smooth=20)
        for i in range(3):
            for j in range(3): put(chunk((.6, 14, .6), 1, .1, .01), CONC, GREY, ((i - 1) * 4.6, 5.2, (j - 1) * 5), smooth=15)
    heap(7.0, 3.2, 4.6, nx=5 if far else 14, nz=4 if far else 9); shift(len_before[0], (4.3, 0, 5.4))
    for i in range(5 if far else 40):
        x, z = rnd(1, 7), rnd(3.2, 7.9); big = i < 6
        put(chunk((rnd(1.2, 2.6), rnd(.25, .4), rnd(1, 2)) if big else (rnd(.3, .9), rnd(.2, .5), rnd(.3, .8)), 4, .3, .03, int(big and not far)), R.choice((CONC, CONC, BRICK)), shake(PALE, .15), (x, 3.0 * max(0, 1 - abs(x - 4.3) / 4.2) + rnd(0, .5), z), (rnd(-.8, .8), rnd(0, 6), rnd(-.8, .8)), smooth=15)
    if not far: rebar((2.5, 6, 7.9), (.6, -.2, .3), 1.6, 8, .8); rebar((6.4, 6.5, 7.9), (-.5, .2, .3), 1.6, 8, .8)
    for s in (-1, 1): # wings
        put(chunk((9.8, 7.0 + 1.6 - .9, 3.6), 3 if far else 6, 1.1, .05, 1 if far else 3, keep=(1, .9, 1)), CONC, shake(GREY, .08), (1, 2.25, s * 9.75), smooth=25)
        if not far:
            for k in range(3): put(chunk((1.6, 1.3, .1), 0, 0, 0), RUST, (.45, .4, .38), (-2 + k * 3, 3.2, s * 11.58), soot=.6); put(chunk((1.9, .14, .3), 1, .05, .01), CONC, PALE, (-2 + k * 3, 2.48, s * 11.6))
            put(chunk((10.0, .25, 3.8), 4, .5, .02, 2), CONC, PALE, (1, 6.35, s * 9.75), (0, 0, rnd(-.02, .02)), smooth=20)
            for _ in range(10): put(chunk((rnd(.3, .9), rnd(.2, .4), rnd(.3, .8)), 3, .15, .02), CONC, shake(PALE, .15), (rnd(-3.5, 5.5), rnd(0, .2), s * rnd(11.3, 11.6)), (rnd(-.6, .6), rnd(0, 6), rnd(-.6, .6)))
    finish("Hall" + "_far" * far, rays=16)
len_before = [0]
_heap = heap
def heap(*a, **k): len_before[0] = len(soup); _heap(*a, **k)
def shift(start, by):
    for i in range(start, len(soup)): t = soup[i]; soup[i] = (t[0] + by[0], t[1] + by[1], t[2] + by[2], *t[3:])
hall(0); hall(1)

# ------------------------------------------------------------ five shipping containers: 8 wide, 12 long (z), 5.4 high
def boxes(far):
    R.seed(9)
    paint = [(.52, .25, .17), (.20, .30, .40), (.55, .56, .52), (.62, .42, .16), (.24, .36, .28)]
    for i, (x, y, z, t) in enumerate(((-2.62, 0, 0, .02), (0, 0, .15, -.01), (2.62, 0, -.1, .015), (-1.5, 2.66, .1, -.04), (1.35, 2.66, -.3, .07))):
        L, H, W = 11.7, 2.59, 2.44; low = -1.6 if y == 0 else 0
        a = lambda p, r=(0, 0, 0): (tuple(Vector((x, y, z)) + Euler((0, t, 0)).to_matrix() @ Vector(p)), (r[0], r[1] + t, r[2]))
        c = shake(paint[i], .1); c2 = tuple(v * 1.9 for v in c)
        if far:
            put(chunk((W, H - low, L), 0, 0, 0), STEEL, c2, *a((0, (H + low) / 2, 0))); continue
        n = 40
        for s in (-1, 1): # real folds in the steel
            bm = bmesh.new(); V = []
            for k in range(n + 1):
                q = (k // 1) % 4; o = .035 if q in (1, 2) else -.0
                zz = -L / 2 + .12 + (L - .24) * k / n
                dent = -.16 * math.exp(-((zz - 2.2 * (i - 2)) / 1.1) ** 2)
                V.append([bm.verts.new((s * (W / 2 - .05 + o + dent * w), yy, zz)) for yy, w in ((.12, 0), (H * .5, 1), (H - .1, 0))])
            for A, B in zip(V, V[1:]):
                for k in range(2): bm.faces.new((A[k], B[k], B[k + 1], A[k + 1]))
            put(bm, RUST if False else STEEL, c2, *a((0, 0, 0)), uvs=lambda p, nn: (.02 * p.z, p.y * .9), smooth=12)
            for yy in (.09, H - .06): put(chunk((.12, .14, L), 0, 0, 0), RUST, c2, *a((s * (W / 2 - .02), yy, 0)))
            for e in (-1, 1): put(chunk((.16, H - low, .16), 0, 0, 0), RUST, c2, *a((s * (W / 2 - .05), (H + low) / 2, e * (L / 2 - .06))))
        put(chunk((W - .1, .05, L - .1), 0, 0, .03, 3), RUST, c2, *a((0, H - .06, 0)), smooth=30)
        for e in (-1, 1):
            for d in (-1, 1):
                op = d == 1 and e == 1 and i in (1, 4)
                put(chunk((W / 2 - .06, H - .3, .06), 0, 0, 0), STEEL, c2, *a((d * W / 4 + (.62 if op else 0), H / 2, e * (L / 2 - .05) + (.55 if op else 0)), (0, -1.9 if op else 0, 0)))
                for b in (.3, .75): tube([a((d * W / 2 * b, .15, e * (L / 2 + .02)))[0], a((d * W / 2 * b, H - .12, e * (L / 2 + .02)))[0]], .022, RUST, (1, .9, .8), 4) if not op else None
        put(chunk((W - .2, .1, L - .2), 0, 0, 0), RUST, DARK, *a((0, .1, 0)))
        if y == 0: put(chunk((W - .4, 1.5, L - .4), 0, 0, 0), RUST, DARK, *a((0, -.8, 0)))
    finish("Boxes" + "_far" * far, rays=14)
boxes(0); boxes(1)

# ------------------------------------------------------------ one 13 m bay of the bridge; the deck is at zero
R.seed(55)
put(chunk((13, .9, 14), 0, 0, 0), CONC, GREY, (0, -.55, 0)); put(chunk((13, .12, 12.7), 0, 0, 0), ROAD, GREY, (0, -.062, 0))
for s in (-1, 1):
    bm = bmesh.new(); prof = [(.30, 0), (.30, .10), (.15, .34), (.09, 1.02), (-.09, 1.02), (-.15, .34), (-.30, .10), (-.30, 0)]
    A = [bm.verts.new((-6.47, y, z)) for z, y in prof]; B = [bm.verts.new((6.47, y, z)) for z, y in prof]
    for k in range(7): bm.faces.new((A[k], A[k + 1], B[k + 1], B[k]))
    bm.faces.new(A); bm.faces.new(B[::-1]); put(bm, CONC, PALE, (0, 0, 6.68 * s), smooth=20)
    put(chunk((13, .8, .7), 0, 0, 0), CONC, DARK, (0, -1.35, 4.6 * s)); put(chunk((1.6, 7, 1.9), 2, .2, .02), CONC, shake(GREY, .1), (0, -4.6, 4.6 * s))
    put(chunk((13, .015, .14), 0, 0, 0), CONC, (1.55, 1.5, 1.35), (0, .004, 5.7 * s))
    tube([(3, 1.0, 6.7 * s), (3, 5.2, 6.75 * s), (3, 6.0, 6.2 * s), (3, 6.1, 5.2 * s)], .06, STEEL, (.6, .58, .55), 6)
for x in (-4.5, 0, 4.5): put(chunk((2.4, .015, .14), 0, 0, 0), CONC, (1.55, 1.5, 1.35), (x, .004, 0))
finish("Span")
for s in (-1, 1): put(chunk((1.1, .02, 5.2), 0, 0, 0), CONC, (1.5, 1.15, .45), (0, .05, 2.4 * s), (0, -s * .5, 0))
finish("Chevron")

# ------------------------------------------------------------ small things that nobody bumps into, and trees that burnt
R.seed(66)
for i, (n, layer) in enumerate((("StoneA", ROCK), ("StoneB", ROCK), ("StoneC", CONC))):
    if layer == ROCK: lump((1.0, .62, .8), (1.05, 1.02, 1.0), ROCK, 1, .35)
    else: put(chunk((1.0, .4, .8), 4, .3, .03), CONC, PALE)
    finish(n, rays=10, dark=.55)
def tree(far):
    R.seed(8)
    def limb(p, d, L, r, depth):
        n = 3 if depth else 6
        pts = [Vector(p)]; v = Vector(d).normalized()
        for _ in range(n): v = (v + Vector((rnd(-.24, .24), rnd(-.06, .16), rnd(-.24, .24)))).normalized(); pts.append(pts[-1] + v * L / n)
        tube(pts, lambda t: r * (1 - .72 * t), ROCK, (.30, .27, .25), (3 if far or depth > 1 else 6), .5)
        if depth < (1 if far else 2):
            for _ in range(5 if depth == 0 else 3):
                k = R.randrange(1 if depth else 3, n + 1); q = pts[k]
                limb(q, v + Vector((rnd(-1.2, 1.2), rnd(-.1, .7), rnd(-1.2, 1.2))), L * rnd(.28, .45), r * .42, depth + 1)
    limb((0, -1.0, 0), (.06, 1, .03), 8.2, .24, 0)
    finish("Tree" + "_far" * far, rays=6, dark=.6)
tree(0); tree(1)
R.seed(14) # a leaning power pole with loose wires
tube([(0, -1.4, 0), (.25, 4, .05), (.55, 8.2, .1)], lambda t: .15 - .05 * t, RUST, (.55, .52, .5), 7)
tube([(.5, 7.5, -1.2), (.5, 7.62, 1.3)], .07, RUST, (.6, .55, .5), 4)
for z in (-1.1, 0, 1.15): tube([(.5, 7.7, z), (1.2, 5.2, z * 1.1 + .2), (1.7, 2.2, z * 1.3), (2.6, .15, z * 1.6), (4.2, .04, z * 1.9)], .016, RUST, (.18, .18, .18), 3)
finish("Pole", rays=6, dark=.6)
glb.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "battle", "ruins.glb"), done)
