"""The player's own arms, in heavy gloves and cloth sleeves.   python3 tools/make_arms.py
One model for each way to hold something. Axes: x left, y up, z forward; the origin is the top of
the grip (trigger, grip), the underside (cradle) or the middle of the shaft (fist). Vertices carry the same
numbers as the ruins: see tools/make_breakfield.py. A left arm is a right arm in the mirror.
"""
import math, os
import bpy, bmesh, numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree
import glb
V = Vector
GRAIN, CLOTH, PLATE = 9, 7, 0 # layers of the photo sheet
GLOVE, PALM, PAD, SLEEVE, STRAP = (.80, .74, .64), (1.05, .84, .60), (.34, .34, .34), (.95, .98, .74), (.40, .39, .36)
done = {}


def sweep(bm, pts, radii, steps=5, sides=12, flat=1.0, side=V((0, 1, 0))):
    """A round limb through the points, with round ends."""
    P, Q = [], []
    n = len(pts) - 1
    for i in range(n * steps + 1): # a smooth curve through every joint
        t = i / steps; k = min(int(t), n - 1); f = t - k
        a, b, c, d = (V(pts[max(0, min(n, k + o))]) for o in (-1, 0, 1, 2))
        P.append(.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
        Q.append(radii[k] * (1 - f) + radii[k + 1] * f)
    for end, sgn in ((0, -1), (-1, 1)):
        d = (P[-1] - P[-2] if sgn > 0 else P[0] - P[1]).normalized(); r = Q[end]; e = P[end]
        extra = [(e + d * r * math.sin(a), r * math.cos(a)) for a in (.5, 1.0, 1.4)]
        if sgn > 0: P += [x[0] for x in extra]; Q += [x[1] for x in extra]
        else: P = [x[0] for x in extra[::-1]] + P; Q = [x[1] for x in extra[::-1]] + Q
    rings = []
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        a = side.cross(d).normalized() if abs(side.dot(d)) < .95 else d.orthogonal().normalized(); b = d.cross(a)
        rings.append([bm.verts.new(p + (a * math.cos(k * math.tau / sides) + b * math.sin(k * math.tau / sides) * flat) * Q[i]) for k in range(sides)])
    for A, B in zip(rings, rings[1:]):
        for k in range(sides): bm.faces.new((A[k], A[(k + 1) % sides], B[(k + 1) % sides], B[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])


def arm(name, wrist, elbow, fingers, thumb, back, mirror=False):
    """fingers: four lists knuckle, middle, end, tip. back: points away from the palm."""
    wrist, elbow, back = V(wrist), V(elbow), V(back).normalized()
    fr = [(.0118, .0108, .0098, .0086), (.0122, .0112, .0102, .0088), (.0118, .0108, .0098, .0086), (.0106, .0096, .0088, .0078)]
    bm = bmesh.new()
    for f, r in zip(fingers, fr):
        sweep(bm, f, r)
        sweep(bm, [wrist + (V(f[0]) - wrist) * .12, wrist.lerp(V(f[0]), .6) + back * .004, f[0]], (.019, .0165, .0128))
    sweep(bm, thumb, (.0165, .0138, .0122, .0100)); sweep(bm, [wrist, V(thumb[0])], (.021, .0175))
    mid = sum((V(f[0]) for f in fingers), V()) / 4
    sweep(bm, [wrist, wrist.lerp(mid, .75)], (.024, .021))
    sweep(bm, [wrist, wrist.lerp(elbow, .3)], (.0265, .030))
    me = bpy.data.meshes.new("a"); bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("a", me); bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = .0022
    s = ob.modifiers.new("s", "SMOOTH"); s.factor = .5; s.iterations = 5
    d = ob.modifiers.new("d", "DECIMATE"); d.ratio = .10
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new(); bm.from_mesh(ev.to_mesh()); bpy.data.objects.remove(ob)
    bm.normal_update()
    # wrinkles where the glove bends
    joints = [V(p) for f in fingers for p in f[1:3]] + [V(thumb[1]), V(thumb[2])]
    move = {}
    for v in bm.verts:
        k = min((v.co - j).length for j in joints)
        w = math.sin((v.co.x * .8 + v.co.y + v.co.z) * 1700) * .00035 * max(0, 1 - k / .014) + noise.noise(v.co * 130) * .0007
        move[v] = v.normal * w
    for v, w in move.items(): v.co += w
    soup = []
    grab = lambda p: V((0, 0, 0))

    def add(bm, paint, smooth=60, scale=.07):
        bmesh.ops.triangulate(bm, faces=bm.faces); bm.normal_update()
        lim = math.cos(math.radians(smooth))
        for f in bm.faces:
            ax = max(range(3), key=lambda i: abs(f.normal[i]))
            mc = f.calc_center_median()
            tint, layer, sc = paint(mc, f.normal)
            for l in f.loops:
                p = l.vert.co; s_ = V()
                for g in l.vert.link_faces:
                    if g.normal.dot(f.normal) >= lim: s_ += g.normal * g.calc_area()
                nn = s_.normalized() if s_.length > 1e-12 else f.normal
                uv = [(p.z, p.y), (p.x, p.z), (p.x, p.y)][ax]
                soup.append((*p, *nn, uv[0] / sc, uv[1] / sc, *tint, layer, 0))
        bm.free()

    knuck = [V(f[0]) for f in fingers]
    def skin(p, n):
        inner = n.dot(back) < -.25 and (p - wrist).length < .13
        near = min((p - (k + back * .010)).length for k in knuck)
        tips = min((p - V(f[3])).length for f in fingers + [thumb])
        seam = abs(((p - wrist).dot((mid - wrist).normalized())) - .030) < .0016
        if seam: return (.2, .19, .17), GRAIN, .05
        if inner or tips < .013: return PALM, GRAIN, .045
        return GLOVE, CLOTH, .055
    add(bm, skin)
    # hard pads: over the knuckles, on the back of the hand, and one on each finger
    def pad(c, along, up, size):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.bevel(bm, geom=bm.edges[:] , offset=.28, segments=2, affect="EDGES", profile=.6)
        a = along.normalized(); u = (up - a * up.dot(a)).normalized(); w = a.cross(u)
        for v in bm.verts: v.co = c + w * v.co.x * size[0] + u * v.co.y * size[1] + a * v.co.z * size[2]
        add(bm, lambda p, n: (PAD, GRAIN, .06), 50)
    for f, r in zip(fingers, fr):
        a, b, c = V(f[0]), V(f[1]), V(f[2])
        out = lambda p, q, k: ((p + q) / 2 - sum((V(x) for x in f), V()) / 4).normalized() if k else back
        pad(a + back * (r[0] + .0010), b - wrist, back, (.0185, .0085, .021))
        u = ((a + b) / 2 - c); d = (b - a); u = (u - d.normalized() * u.dot(d.normalized())).normalized()
        pad((a * .45 + b * .55) + u * (r[1] + .0002), d, u, (.0145, .0055, .016))
    c = wrist.lerp(mid, .52) + back * .0205
    pad(c, mid - wrist, back, (.040, .007, .030))
    # the strap and the sleeve with its folds
    ax = (elbow - wrist).normalized(); u = ax.orthogonal().normalized(); w = ax.cross(u)
    def cuff(t0, t1, r, n, sides, paint, fold=0.0, inward=.0):
        bm = bmesh.new(); L = (elbow - wrist).length; R = []
        for i in range(n + 1):
            t = t0 + (t1 - t0) * i / n; ring = []
            for k in range(sides):
                an = k * math.tau / sides
                q = V((math.cos(an), math.sin(an), t * L * 9))
                f = noise.noise(V((q.x * .9, q.y * .9, t * L * 34))) + .6 * noise.noise(V((q.x * 1.8 + 7, q.y * 1.8, t * L * 60 + q.x * 1.2)))
                rr = r(t) + fold * f
                ring.append(bm.verts.new(wrist + ax * t * L + (u * math.cos(an) * 1.08 + w * math.sin(an) * .95) * rr))
            R.append(ring)
        inner = [bm.verts.new(v.co + (wrist + ax * t0 * L - v.co) * .3 + ax * .012) for v in R[0]]
        R.insert(0, inner)
        for A, B in zip(R, R[1:]):
            for k in range(sides): bm.faces.new((A[k], A[(k + 1) % sides], B[(k + 1) % sides], B[k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if sum(f.normal.dot(f.calc_center_median() - (wrist + ax * ((f.calc_center_median() - wrist).dot(ax)))) for f in bm.faces) < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
        add(bm, paint, 75)
    cuff(.02, .16, lambda t: .0305 + .002 * math.sin(t * 40), 5, 22, lambda p, n: (GLOVE, CLOTH, .055), .0012)
    cuff(.060, .115, lambda t: .0335, 2, 22, lambda p, n: (STRAP, CLOTH, .03))
    cuff(.145, .165, lambda t: .0375, 1, 26, lambda p, n: (STRAP, CLOTH, .04))
    cuff(.155, 1.0, lambda t: .0365 + .020 * min(1, (t - .15) * 1.5), 26, 26, lambda p, n: (SLEEVE, CLOTH, .075), .0052)
    a = np.array(soup)
    pos, nor = a[:, :3].copy(), a[:, 3:6].copy()
    tree = BVHTree.FromPolygons([V(p) for p in pos], [(i, i + 1, i + 2) for i in range(0, len(a), 3)])
    k = np.arange(24) + .5; z = np.sqrt(1 - k / 24); fa = k * 2.39996; rr = np.sqrt(1 - z * z)
    ao, seen = np.ones(len(a)), {}
    for i, (p, n) in enumerate(zip(pos, nor)):
        key = (*p.round(4), *n.round(1))
        if key not in seen:
            N = V(n).normalized(); T = N.orthogonal().normalized(); B = N.cross(T); s_ = 0
            for x, y, h in zip(rr * np.cos(fa), rr * np.sin(fa), z):
                hit = tree.ray_cast(V(p) + N * .0012, T * x + B * y + N * h, .05)
                s_ += 1 if hit[0] is None else (hit[3] / .05) ** .7
            seen[key] = s_ / 24
        ao[i] = seen[key]
    if mirror:
        pos[:, 0] *= -1; nor[:, 0] *= -1
        order = np.arange(len(a)).reshape(-1, 3)[:, ::-1].reshape(-1)
        pos, nor, a, ao = pos[order], nor[order], a[order], ao[order]
    done[name] = (pos, nor, a[:, 6:8], np.stack([np.clip(.22 + .78 * ao, 0, 1), a[:, 12]], 1), np.hstack([a[:, 8:11] / 2, (a[:, 11:12] + .5) / 16]))


def wrap(y, back=0.0): # a finger round a pistol grip, y below its top
    l = .30 * y
    return [(-.036, y, .004 + l), (-.024, y - .001, .043 + l), (.012, y - .003, .044 + l), (.027, y - .003, .018 + l)]
thumb = [(-.012, -.018, -.044), (.014, .001, -.036), (.0285, .001, -.010), (.0285, -.003, .018)]
bpy.ops.wm.read_factory_settings(use_empty=True)
arm("trigger", (-.040, -.062, -.092), (-.135, -.215, -.330), [[(-.034, .000, .008), (-.031, .000, .045), (-.022, -.010, .064), (-.005, -.018, .061)], wrap(-.024), wrap(-.047), wrap(-.068)], thumb, (-.80, .10, -.35))
arm("grip", (-.040, -.066, -.088), (-.190, -.255, -.300), [wrap(-.004), wrap(-.026), wrap(-.048), wrap(-.068)], thumb, (-.80, .10, -.35), True)
def under(z, k=1.0): # over the edge of a fore-end from below
    return [(.010, -.0165, z), (.044, -.009, z + .008), (.0535, .017, z + .012), (.0485, .037, z + .010)]
arm("cradle", (-.030, -.052, -.085), (-.180, -.235, -.310), [under(.040), under(.017), under(-.006), under(-.028)], [(-.030, -.020, -.022), (-.0500, .000, .000), (-.0525, .019, .020), (-.0500, .033, .038)], (.05, -1, -.15), True)
def round_(z): # round a shaft that runs along z
    return [(-.030, .021, z), (.004, .040, z + .002), (.036, .013, z + .003), (.024, -.024, z + .002)]
fist = ([round_(.034), round_(.011), round_(-.012), round_(-.034)], [(-.034, -.012, .018), (-.018, -.034, .030), (.006, -.0375, .040), (.026, -.026, .044)], (-.75, .8, 0))
arm("fist_r", (-.078, -.022, -.030), (-.250, -.200, -.200), *fist)
arm("fist_l", (-.078, -.022, -.030), (-.270, -.230, -.170), *fist, True)
glb.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "battle", "arms.glb"), done)
