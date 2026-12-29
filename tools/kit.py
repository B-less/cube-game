"""Shared Blender helpers for the vehicle scripts.

Work in game axes: x is left, y is up, z is forward, in metres.
A part is every piece added under one name. Names are group_joint_detail,
where group is frame, wheel, body, glass or light (the order things form in).
"""
import math, os
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
MATS = {
    "paint": ((0.60, 0.05, 0.03), 0.45, 0.24), "white": ((0.62, 0.63, 0.60), 0.15, 0.35),
    "dark": ((0.018, 0.020, 0.022), 0.2, 0.55), "glass": ((0.015, 0.022, 0.026), 0.4, 0.05),
    "steel": ((0.45, 0.46, 0.48), 0.9, 0.32), "rubber": ((0.02, 0.02, 0.021), 0.0, 0.85),
    "seat": ((0.11, 0.06, 0.04), 0.0, 0.75), "gold": ((0.55, 0.33, 0.08), 0.9, 0.35),
    "beam": ((1.0, 0.95, 0.85), 0.0, 0.3), "red": ((1.0, 0.05, 0.02), 0.0, 0.3), "lime": ((0.62, 0.95, 0.08), 0.0, 0.4)}
GLOW = {"beam": 3.0, "red": 3.0, "lime": 1.6}
mat, parts = {}, {}


def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat.clear()
    parts.clear()
    for n, (c, metal, rough) in MATS.items():
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*c, 1)
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        if n in GLOW:
            b.inputs["Emission Color"].default_value = (*c, 1)
            b.inputs["Emission Strength"].default_value = GLOW[n]
        mat[n] = m


def _finish(name, m, bm, angle=35):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.transform(TO_BLENDER)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat[m])
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(angle))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    parts.setdefault(name, []).append(ob)
    return ob


def box(name, m, c, s, rot=(0, 0, 0), bevel=.02, taper=None, steps=2):
    """taper: (x, z) scale of the top face."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        if taper and v.co.y > 0:
            v.co.x *= taper[0]
            v.co.z *= taper[1]
        v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
    b = min(bevel, min(s) * .4)
    if b > .0005:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=steps, affect="EDGES", profile=.6)
    bm.transform(Matrix.Translation(c) @ Euler(rot, "XYZ").to_matrix().to_4x4())
    return _finish(name, m, bm)


def loft(name, m, axis, stations, seg=24, power=2.4, caps=True):
    """A smooth body along an axis. Station: (along, centre a, centre b, half a, half b).

    Along z: a is x, b is y. Along y: a is x, b is z. Along x: a is z, b is y.
    """
    bm = bmesh.new()
    rings = []
    for t, ca, cb, ha, hb in stations:
        row = []
        for k in range(seg):
            an = 2 * math.pi * k / seg
            c, s = math.cos(an), math.sin(an)
            a = ca + ha * math.copysign(abs(c) ** (2 / power), c)
            b = cb + hb * math.copysign(abs(s) ** (2 / power), s)
            row.append(bm.verts.new({"z": (a, b, t), "y": (a, t, b), "x": (t, b, a)}[axis]))
        rings.append(row)
    for i in range(len(rings) - 1):
        for k in range(seg):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % seg], rings[i + 1][(k + 1) % seg], rings[i + 1][k]))
    if caps:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return _finish(name, m, bm, 40)


def curve(points, n=8):
    """Extra stations along a smooth line through the given ones."""
    p = [np.array(q, float) for q in points]
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3)))
    return out + [tuple(p[-1])]


def tube(name, m, pts, r, seg=8, smooth=0):
    pts = [Vector(p) for p in (curve(pts, smooth) if smooth else pts)]
    bm = bmesh.new()
    rows = []
    up = Vector((0.13, 1, 0.07)).normalized()
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.cross(up)
        if a.length < .05:
            a = d.cross(Vector((1, 0, 0)))
        a.normalize()
        b = d.cross(a)
        rows.append([bm.verts.new(p + (a * math.cos(q) + b * math.sin(q)) * r) for q in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    for i in range(len(rows) - 1):
        for k in range(seg):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % seg], rows[i + 1][(k + 1) % seg], rows[i + 1][k]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1])
    return _finish(name, m, bm, 50)


def disc(name, m, prof, c, axis="x", seg=32):
    """Turn a profile of (along, radius) about an axis through c."""
    bm = bmesh.new()
    rings = []
    for d, r in prof:
        row = []
        for a in np.linspace(0, 2 * math.pi, seg, endpoint=False):
            u, v = math.cos(a) * r, math.sin(a) * r
            o = {"x": (d, u, v), "y": (u, d, v), "z": (u, v, d)}[axis]
            row.append(bm.verts.new((c[0] + o[0], c[1] + o[1], c[2] + o[2])))
        rings.append(row)
    for i in range(len(rings) - 1):
        for k in range(seg):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % seg], rings[i + 1][(k + 1) % seg], rings[i + 1][k]))
    if prof[0][1] > .002:
        bm.faces.new(rings[0])
    if prof[-1][1] > .002:
        bm.faces.new(rings[-1])
    return _finish(name, m, bm, 40)


def ring(name, m, c, big, small, axis="x", seg=36, sides=10, wide=1.0):
    """A tyre or hoop. wide stretches it along the axis."""
    prof = [(math.sin(a) * small * wide, big + math.cos(a) * small) for a in np.linspace(0, 2 * math.pi, sides + 1)]
    bm = bmesh.new()
    rows = []
    for d, r in prof[:-1]:
        row = []
        for a in np.linspace(0, 2 * math.pi, seg, endpoint=False):
            u, v = math.cos(a) * r, math.sin(a) * r
            o = {"x": (d, u, v), "y": (u, d, v), "z": (u, v, d)}[axis]
            row.append(bm.verts.new((c[0] + o[0], c[1] + o[1], c[2] + o[2])))
        rows.append(row)
    for i in range(sides):
        for k in range(seg):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % seg], rows[(i + 1) % sides][(k + 1) % seg], rows[(i + 1) % sides][k]))
    return _finish(name, m, bm, 60)


def wing(name, m, stations, seg=18):
    """Aerofoil skin across x. Station: (x, y, z of the front edge, chord, thickness)."""
    bm = bmesh.new()
    rows = []
    for x, y, z, chord, thick in stations:
        row = []
        for k in range(seg):
            a = 2 * math.pi * k / seg
            u = (1 - math.cos(a)) / 2
            h = thick * 5 * (.2969 * math.sqrt(u) - .126 * u - .3516 * u**2 + .2843 * u**3 - .1015 * u**4)
            camber = .035 * chord * math.sin(math.pi * u)
            row.append(bm.verts.new((x, y + camber + (h if a < math.pi else -h * .7), z - u * chord)))
        rows.append(row)
    for i in range(len(rows) - 1):
        for k in range(seg):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % seg], rows[i + 1][(k + 1) % seg], rows[i + 1][k]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1])
    return _finish(name, m, bm, 45)


def save(file):
    bpy.ops.object.select_all(action="DESELECT")
    tris = 0
    for name, obs in parts.items():
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        o = bpy.context.object if len(obs) > 1 else obs[0]
        o.name = name
        o.data.name = name
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
        tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
        bpy.ops.object.select_all(action="DESELECT")
    print("SAVED", file, "parts", len(parts), "tris", tris)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, file + ".blend"), compress=True)
    out = os.path.join(HERE, "..", "assets", "vehicles")
    os.makedirs(out, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, file + ".glb"), export_format="GLB", export_yup=True, export_apply=True)
