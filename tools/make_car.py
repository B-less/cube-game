"""Builds the car in Blender as separate parts for the forming animation.

    python3 tools/make_car.py        (needs the bpy module, Blender 5.x)

Writes assets/car/car.glb and assets/car/parked.glb. Part names start with their
forming group: frame_, wheel_, body_, glass_ or light_. The design is our own.
In here: x is left, y is up, z is forward, in metres. put() turns that into Blender's axes.
"""
import math, os
import bpy, bmesh
import numpy as np
from mathutils import Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "car")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

MATS = {
    "paint": ((0.60, 0.05, 0.03), 0.45, 0.24), "dark": ((0.018, 0.020, 0.022), 0.2, 0.55),
    "glass": ((0.015, 0.022, 0.026), 0.4, 0.05), "steel": ((0.45, 0.46, 0.48), 0.9, 0.32),
    "rubber": ((0.02, 0.02, 0.021), 0.0, 0.85), "seat": ((0.11, 0.06, 0.04), 0.0, 0.75),
    "white": ((1.0, 0.95, 0.85), 0.0, 0.3), "red": ((1.0, 0.05, 0.02), 0.0, 0.3), "lime": ((0.62, 0.95, 0.08), 0.0, 0.4),
}
mat = {}
for n, (c, me, ro) in MATS.items():
    m = bpy.data.materials.new(n)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Metallic"].default_value = me
    b.inputs["Roughness"].default_value = ro
    if n in ("white", "red", "lime"):
        b.inputs["Emission Color"].default_value = (*c, 1)
        b.inputs["Emission Strength"].default_value = 3.0 if n != "lime" else 1.2
    mat[n] = m


def put(v):
    return Vector((v[0], -v[2], v[1]))


parts = {}


def add(name, me, m, smooth=True, angle=35):
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if not me.materials:
        me.materials.append(mat[m])
    for p in me.polygons:
        p.use_smooth = smooth
    if smooth:
        me.set_sharp_from_angle(angle=math.radians(angle))
    parts.setdefault(name, []).append(ob)
    return ob


def modify(ob, kind, **k):
    md = ob.modifiers.new(kind, kind)
    for a, v in k.items():
        setattr(md, a, v)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = me
    return ob


# ------------------------------------------------------------------ body surface
# z, half width, belt y, shoulder y, roof half width, top y
L = np.array([
    [-2.30, .80, .66, .88, .62, .92], [-2.10, .90, .69, .93, .66, .985], [-1.80, .965, .72, .965, .66, 1.02],
    [-1.40, .985, .74, .97, .62, 1.075], [-1.00, .97, .72, .945, .585, 1.155], [-.60, .945, .68, .915, .575, 1.205],
    [-.20, .93, .65, .885, .575, 1.205], [.15, .925, .64, .865, .59, 1.13], [.50, .93, .635, .845, .625, .985],
    [.85, .945, .635, .825, .66, .865], [1.10, .955, .64, .81, .655, .825], [1.45, .96, .64, .785, .61, .775],
    [1.80, .935, .60, .715, .55, .705], [2.08, .885, .52, .615, .50, .615], [2.28, .80, .44, .50, .44, .505]])
SILL = 0.20


def ring(z):
    v = []
    i = int(np.clip(np.searchsorted(L[:, 0], z) - 1, 0, len(L) - 2))
    t = (z - L[i, 0]) / (L[i + 1, 0] - L[i, 0])
    for c in range(1, 6):  # smooth curve through the stations
        p0, p1, p2, p3 = (L[int(np.clip(k, 0, len(L) - 1)), c] for k in (i - 1, i, i + 1, i + 2))
        z0, z1, z2, z3 = (L[int(np.clip(k, 0, len(L) - 1)), 0] for k in (i - 1, i, i + 1, i + 2))
        h = z2 - z1
        m1 = (p2 - p0) / max(z2 - z0, 1e-6) * h
        m2 = (p3 - p1) / max(z3 - z1, 1e-6) * h
        v.append((2 * t**3 - 3 * t * t + 1) * p1 + (t**3 - 2 * t * t + t) * m1 + (-2 * t**3 + 3 * t * t) * p2 + (t**3 - t * t) * m2)
    w, by, sy, rw, ty = v
    return [(w * .93, SILL), (w, by), (w * .945, sy), (rw, ty - .035), (0.0, ty + .012)]


def surf(z, s):
    """s: 0 sill, 1 belt line, 2 shoulder, 3 roof edge, 4 centre line."""
    p = ring(z)
    k = min(3, int(s))
    t = s - k
    a, b = p[k], p[k + 1]
    x = a[0] + (b[0] - a[0]) * t
    y = a[1] + (b[1] - a[1]) * t
    bulge = (.030, .018, .022, .028)[k] * 4 * t * (1 - t)
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dy) or 1
    return (x + dy / n * bulge, y - dx / n * bulge if k < 3 else y + bulge * .6, z)


GAP = .006


def patch(name, m, z0, z1, s0, s1, side, nz=10, ns=6, thick=.02, arches=(), both=False, fn=None):
    """One panel cut from the body surface, a little smaller than its hole."""
    bm = bmesh.new()
    zs = np.linspace(z0 + GAP, z1 - GAP, nz + 1)
    ss = np.linspace(s0 + (.012 if s0 > 0 else 0), s1 - (.012 if s1 < 4 else 0), ns + 1)
    rows = []
    if both:  # runs across the centre line
        cols = [(1, s) for s in ss] + [(-1, s) for s in ss[::-1][1:]]
    else:
        cols = [(side, s) for s in ss]
    for z in zs:
        row = []
        for sg, s in cols:
            x, y, zz = surf(z, s) if fn is None else fn(z, s)
            row.append(bm.verts.new(put((x * sg, y, zz))))
        rows.append(row)
    for i in range(nz):
        for j in range(len(cols) - 1):
            q = (rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j])
            bm.faces.new(q)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # normals must point out of the car
    c = Vector((0, 0, .5))
    f = max(bm.faces, key=lambda f: f.calc_area())
    if (f.calc_center_median() - Vector((0, f.calc_center_median().y, .45))).dot(f.normal) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    ob = add(name, me, m)
    modify(ob, "SOLIDIFY", thickness=thick, offset=-1)
    for az in arches:
        bpy.ops.mesh.primitive_cylinder_add(vertices=56, radius=.445, depth=3, location=put((0, .385, az)), rotation=(0, math.pi / 2, 0))
        cut = bpy.context.object
        modify(ob, "BOOLEAN", operation="DIFFERENCE", object=cut, solver="EXACT")
        bpy.data.objects.remove(cut)
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.set_sharp_from_angle(angle=math.radians(35))
    return ob


FW, RW = 1.44, -1.38
for side, tag in ((1, "L"), (-1, "R")):
    patch(f"body_fender{tag}", "paint", .86, 2.02, 0, 2, side, 14, 8, arches=(FW,))
    patch(f"body_door{tag}", "paint", -.52, .86, .16, 2, side, 14, 8)
    patch(f"body_quarter{tag}", "paint", -2.02, -.52, 0, 2, side, 16, 8, arches=(RW,))
    patch(f"glass_door{tag}", "glass", -.60, .52, 2, 3, side, 10, 4, .012)
    patch(f"body_pillar{tag}", "paint", -1.62, -.60, 2, 3, side, 8, 4)
    patch(f"body_cowl{tag}", "paint", .52, 2.02, 2, 3, side, 12, 3)
    patch(f"body_haunch{tag}", "paint", -2.02, -1.62, 2, 3, side, 4, 3)
    patch(f"body_sill{tag}", "dark", -.92, .98, 0, .16, side, 8, 2, .05)
patch("body_hood", "paint", .90, 2.02, 3, 4, 0, 12, 6, both=True)
patch("glass_front", "glass", .02, .90, 3, 4, 0, 10, 6, .012, both=True)
patch("body_roof", "paint", -.74, .02, 3, 4, 0, 8, 6, both=True)
patch("glass_rear", "glass", -1.30, -.74, 3, 4, 0, 6, 6, .012, both=True)
patch("body_engine", "paint", -2.02, -1.30, 3, 4, 0, 8, 6, both=True)


def cap(name, m, zc, out, s0, s1, ns=6, thick=.02):
    """Nose or tail: wraps from one side round to the other."""
    bm = bmesh.new()
    rows = []
    for s in np.linspace(s0, s1, ns + 1):
        row = []
        for u in np.linspace(-1, 1, 29):
            a = abs(u)
            wrap = max(0, (a - .72) / .28)                 # last part runs back along the side
            z = zc + out * (.26 - .26 * wrap ** 1.4 + .05 * (1 - min(a / .72, 1) ** 2))
            zs = float(np.clip(z, -2.30, 2.28))
            x, y, _ = surf(zs, s)
            edge = min(1, a / .72)
            tuck = .10 * (1 - min(1, s / 1.2)) ** 2 * (1 - wrap)
            row.append(bm.verts.new(put((math.copysign(x * (edge if a < .72 else 1), u), y, z - out * tuck))))
        rows.append(row)
    for i in range(ns):
        for j in range(28):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    f = min(bm.faces, key=lambda f: abs(f.calc_center_median().x))
    if f.normal.y * -out < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    ob = add(name, me, m)
    modify(ob, "SOLIDIFY", thickness=thick, offset=-1)
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.set_sharp_from_angle(angle=math.radians(35))
    return ob


cap("body_grille", "dark", 2.03, 1, .10, .98)
cap("body_nose", "paint", 2.03, 1, .99, 3.998, 9)
cap("body_diffuser", "dark", -2.03, -1, .05, .95)
cap("body_tail", "paint", -2.03, -1, .97, 3.998, 9)


# ------------------------------------------------------------------ simple shapes
def box(name, m, c, s, rx=0.0, rz=0.0, ry=0.0, bevel=.012):
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.object
    ob.name = name
    ob.scale = (s[0], s[2], s[1])
    ob.rotation_euler = (-rx * 1.0, rz, ry)
    ob.location = put(c)
    bpy.ops.object.transform_apply(location=False)
    loc = ob.location.copy()
    ob.data.transform(__import__("mathutils").Matrix.Translation(loc))
    ob.location = (0, 0, 0)
    if bevel:
        modify(ob, "BEVEL", width=min(bevel, min(s) * .4), segments=2)
    me = ob.data
    bpy.data.objects.remove(ob)
    me.materials.clear()
    return add(name, me, m)


def tube(name, m, pts, r, seg=8):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = max(1, seg // 4)
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for q, p in zip(sp.points, pts):
        q.co = (*put(p), 1)
    ob = bpy.data.objects.new("t", cu)
    scene.collection.objects.link(ob)
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob)
    me.materials.clear()
    return add(name, me, m)


def lathe(name, m, prof, x, c, side, seg=36):
    """prof: (distance along the axle, radius), turned about the axle at c."""
    bm = bmesh.new()
    rings = []
    for d, r in prof:
        rings.append([bm.verts.new(put((c[0] + side * d + x, c[1] + math.sin(a) * r, c[2] + math.cos(a) * r)))
                      for a in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    for i in range(len(prof) - 1):
        for j in range(seg):
            bm.faces.new((rings[i][j], rings[i][(j + 1) % seg], rings[i + 1][(j + 1) % seg], rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    return add(name, me, m, angle=40)


# frame and interior
box("frame_floor", "dark", (0, .235, -.02), (1.62, .05, 2.05))
box("frame_front", "dark", (0, .30, 1.42), (1.0, .16, 1.15))
box("frame_rear", "dark", (0, .32, -1.42), (1.0, .18, 1.2))
box("frame_engine", "steel", (0, .58, -1.35), (.74, .34, .62), bevel=.03)
for k in (-1, 1):
    for i in range(4):
        box("frame_engine", "dark", (k * .24, .77, -1.12 - i * .15), (.22, .07, .09))
    g = "L" if k > 0 else "R"
    tube(f"frame_rail{g}", "steel", [(k * .80, .30, 1.0), (k * .83, .30, .2), (k * .83, .30, -.8), (k * .74, .42, -1.5)], .035)
    tube(f"frame_hoop{g}", "steel", [(k * .79, .32, .72), (k * .70, .84, .60), (k * .545, 1.10, -.02), (k * .545, 1.14, -.55), (k * .60, .93, -1.02), (k * .70, .50, -1.5)], .026)
    box(f"frame_seat{g}", "seat", (k * .40, .42, -.28), (.46, .15, .52), rx=-.10, bevel=.05)
    box(f"frame_seat{g}", "seat", (k * .40, .70, -.60), (.44, .56, .13), rx=.24, bevel=.05)
    box(f"frame_seat{g}", "seat", (k * .40, 1.00, -.70), (.22, .15, .09), rx=.2, bevel=.03)
tube("frame_cross", "steel", [(-.545, 1.14, -.55), (.545, 1.14, -.55)], .024)
tube("frame_cross", "steel", [(-.70, .84, .60), (.70, .84, .60)], .024)
box("frame_dash", "dark", (0, .74, .58), (1.46, .17, .32), bevel=.05)
box("frame_dash", "dark", (0, .46, .10), (.22, .24, .95), bevel=.04)
box("frame_dash", "lime", (.40, .80, .425), (.26, .07, .01), bevel=0)
bpy.ops.mesh.primitive_torus_add(major_radius=.165, minor_radius=.017, major_segments=28, minor_segments=8, location=put((.40, .79, .27)), rotation=(math.pi / 2 - .35, 0, 0))
o = bpy.context.object
bpy.ops.object.transform_apply()
me = o.data
bpy.data.objects.remove(o)
add("frame_steering", me, "dark")
box("frame_steering", "dark", (.40, .79, .275), (.30, .045, .02), rx=.35)

# wheels: tyre, rim, spokes, brake
for k, g in ((1, "L"), (-1, "R")):
    for z, f in ((FW, "F"), (RW, "B")):
        n = f"wheel_{f}{g}"
        c = (k * .855, .37, z)
        lathe(n, "rubber", [(-.13, .262), (-.135, .335), (-.115, .362), (-.07, .370), (.07, .370), (.115, .362), (.135, .335), (.13, .262)], 0, c, k)
        lathe(n, "steel", [(-.12, .262), (-.10, .245), (.09, .245), (.125, .268), (.132, .262)], 0, c, k)
        lathe(n, "steel", [(-.02, .17), (.01, .17), (.01, .06)], 0, c, k, 24)
        lathe(n, "dark", [(.02, .07), (.085, .062), (.10, .035), (.10, 0.001)], 0, c, k, 20)
        for i in range(10):
            a = 2 * math.pi * i / 10 + (.13 if i % 2 else -.13)
            d = .155
            box(n, "steel", (c[0] + k * .083, c[1] + math.sin(a) * d, c[2] + math.cos(a) * d), (.026, .19, .030), rx=-(a - math.pi / 2), bevel=.006)
        box(n, "red" if False else "lime", (c[0] - k * .0, c[1] + .10, c[2] - .13), (.07, .14, .07), bevel=.01)

# details
for k, g in ((1, "L"), (-1, "R")):
    box(f"light_head{g}", "white", (k * .60, .555, 2.215), (.33, .028, .05), ry=-k * .30, bevel=.006)
    box(f"light_head{g}", "white", (k * .745, .50, 2.155), (.028, .09, .05), ry=-k * .5, bevel=.006)
    box(f"body_mirror{g}", "paint", (k * 1.03, .925, .56), (.19, .11, .10), bevel=.035)
    box(f"body_mirror{g}", "dark", (k * .955, .885, .57), (.12, .025, .05))
    box(f"body_wingpost{g}", "dark", (k * .58, 1.09, -2.06), (.022, .24, .16), rx=.15)
    box(f"light_strip{g}", "lime", (k * .915, .205, .02), (.02, .02, 1.75), bevel=0)
    lathe(f"body_exhaust{g}", "steel", [(0, .055), (.0, .045)], 0, (k * .30, .36, -2.30), 1, 16)
    tube(f"body_exhaust{g}", "steel", [(k * .30, .36, -2.10), (k * .30, .36, -2.36)], .052, 12)
    tube(f"body_exhaust{g}", "dark", [(k * .30, .36, -2.30), (k * .30, .36, -2.366)], .042, 12)
    box(f"body_handle{g}", "dark", (k * .945, .80, -.36), (.03, .022, .17))
    for i in range(3):
        box(f"body_vent{g}", "dark", (k * (.33 + i * .0), .792 - i * .035, 1.25 + i * .14), (.30, .012, .05), rx=.2)
box("light_tail", "red", (0, .80, -2.325), (1.30, .030, .03), bevel=.004)
box("body_wing", "paint", (0, 1.215, -2.12), (1.66, .032, .34), rx=-.10, bevel=.012)
box("body_wing", "dark", (0, 1.235, -2.285), (1.66, .06, .02), bevel=.004)
box("body_splitter", "dark", (0, .165, 2.06), (1.56, .025, .42), bevel=.008)
for i in range(5):
    box("body_fins", "dark", (-.56 + i * .28, .21, -2.15), (.018, .12, .24))

# ------------------------------------------------------------------ join by part, set origins, export
bpy.ops.object.select_all(action="DESELECT")
final = []
for name, obs in parts.items():
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    o.data.name = name
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    final.append(o)
    bpy.ops.object.select_all(action="DESELECT")
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in final)
print("PARTS", len(final), "TRIS", tris)
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)), "car.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "car.glb"), export_format="GLB", export_yup=True, export_apply=True)

# one light mesh for cars parked in the street
for o in final:
    if o.name.startswith(("frame_engine", "frame_seat", "frame_hoop", "frame_rail", "frame_cross", "frame_steer", "body_vent", "body_fins", "body_wing", "light_strip", "body_exhaust")):
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = [o for o in bpy.data.objects if o.type == "MESH"][0]
bpy.ops.object.join()
o = bpy.context.object
o.name = "parked"
bpy.ops.object.transform_apply()
modify(o, "DECIMATE", ratio=.22)
print("PARKED", sum(len(p.vertices) - 2 for p in o.data.polygons))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "parked.glb"), export_format="GLB", export_yup=True, use_selection=True)
