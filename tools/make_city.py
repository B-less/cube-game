"""Models for the cyber city, all in one file: python tools/make_city.py

Every model stands on y = 0 with its origin in the middle of its foot. The
material called "neon" gets the colour of the district it is placed in.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, kit
from mathutils import Matrix, Euler, Vector
from kit import box, loft, tube, disc, ring

kit.MATS.update({"neon": ((0.2, 0.9, 0.95), 0.0, 0.5), "screen": ((0.10, 0.45, 0.75), 0.0, 0.3), "warm": ((1.0, 0.55, 0.20), 0.0, 0.5),
                 "shell": ((0.075, 0.085, 0.105), 0.55, 0.42), "plate": ((0.20, 0.22, 0.26), 0.6, 0.45)})
kit.GLOW.update({"neon": 1.6, "screen": 1.5, "warm": 1.8, "lime": 1.6})
SIDES = [(0, 0, 0), (math.pi, 0, 0), (math.pi / 2, 0, 0), (-math.pi / 2, 0, 0), (0, 0, math.pi / 2), (0, 0, -math.pi / 2)]
done = {}


def model(f):
    done[f.__name__] = f
    return f


@model
def core_block(n):
    """One block of the giant cube, 4.6 m wide."""
    h = 2.3
    box(n, "shell", (0, 0, 0), (4.1, 4.1, 4.1), bevel=.25, steps=1)
    for i, r in enumerate(SIDES):
        R = Euler(r, "XYZ").to_matrix()

        def p(m, c, s, bevel=0.0):
            box(n, m, R @ Vector(c), s, rot=tuple(R.to_euler("XYZ")), bevel=bevel, steps=1)
        for a in (-1, 1):
            for b in (-1, 1):
                p("plate", (a * 1.18, 2.08, b * 1.18), (1.5, .24, 1.5), .10)
                p("neon", (a * .72, 2.215, b * 1.18), (.10, .03, .8))
            p("steel", (0, 2.10, a * 1.2), (.34, .16, 1.2))
        p("steel", (0, 2.12, 0), (1.0, .30, 1.0), .12)
        p("neon", (0, 2.27, 0), (.62, .05, .62))
        p("neon", (0, 2.07, 0), (3.9, .05, .10))
        p("neon", (0, 2.07, 0), (.10, .05, 3.9))
    for ax in range(3):
        for a in (-1, 1):
            for b in (-1, 1):
                s, c = [.36] * 3, [0] * 3
                s[ax] = 4.55
                c[(ax + 1) % 3], c[(ax + 2) % 3] = a * (h - .2), b * (h - .2)
                box(n, "steel", c, s, bevel=0)
                q = [.12] * 3
                q[ax] = 3.7
                box(n, "neon", [v * 1.075 for v in c], q, bevel=0)


@model
def core_block_low(n):
    """The same block for slow phones."""
    box(n, "shell", (0, 0, 0), (4.3, 4.3, 4.3), bevel=0)
    for r in SIDES[::1]:
        R = Euler(r, "XYZ").to_matrix()
        box(n, "neon", R @ Vector((0, 2.16, 0)), (.7, .08, .7), rot=tuple(R.to_euler("XYZ")), bevel=0)
    for ax in range(3):
        for a in (-1, 1):
            for b in (-1, 1):
                s, c = [.22] * 3, [0] * 3
                s[ax] = 4.5
                c[(ax + 1) % 3], c[(ax + 2) % 3] = a * 2.15, b * 2.15
                box(n, "neon", c, s, bevel=0)


@model
def core_leg(n):
    """A 42 m leg: heavy foot, narrow waist, and a crown that carries the deck."""
    prof = [(0, 3.1), (1.2, 3.1), (2.6, 2.35), (10, 1.95), (24, 1.7), (33, 1.8), (38, 2.5), (40.8, 3.6)]
    loft(n, "shell", "y", [(y, 0, 0, r, r) for y, r in prof], seg=24, power=5)
    for y, r in [(4.5, 2.35), (9, 2.12), (14, 2.0), (19, 1.92), (24, 1.86), (29, 1.9), (34, 2.05)]:
        loft(n, "plate", "y", [(y, 0, 0, r, r), (y + .15, 0, 0, r + .16, r + .16), (y + .75, 0, 0, r + .16, r + .16), (y + .9, 0, 0, r, r)], seg=24, power=5)
    for k in range(4):
        R = Matrix.Rotation(k * math.pi / 2, 3, "Y")
        tube(n, "neon", [R @ Vector((0, y, r + .04)) for y, r in prof[1:]], .16, seg=5)
        for s in (-1, 1):
            tube(n, "steel", [R @ Vector((s * (.55 + .03 * y ** .5), y, r + .10)) for y, r in prof[2:]], .10, seg=6)
        C = Matrix.Rotation(k * math.pi / 2 + math.pi / 4, 3, "Y")
        box(n, "plate", C @ Vector((0, .9, 3.35)), (2.2, 1.8, .7), rot=(0, k * math.pi / 2 + math.pi / 4, 0), bevel=.12, taper=(.7, .6))
        box(n, "neon", C @ Vector((0, .55, 3.72)), (1.4, .10, .06), rot=(0, k * math.pi / 2 + math.pi / 4, 0), bevel=0)


@model
def gate(n):
    """A lit frame over an avenue: 22 m wide, 13.6 m high, with room for the name."""
    for s in (-1, 1):
        box(n, "plate", (s * 10.4, .6, 0), (1.5, 1.2, 2.0), bevel=.12, taper=(.8, .8))
        loft(n, "shell", "y", [(.8, s * 10.4, 0, .55, .8), (8.5, s * 10.4, 0, .42, .6), (11.2, s * 9.6, 0, .5, .6), (13.2, s * 7.6, 0, .6, .6)], seg=12, power=6)
        tube(n, "neon", [(s * 9.86, 1.3, 0), (s * 9.95, 8.4, 0), (s * 9.1, 10.9, 0), (s * 7.4, 12.0, 0)], .09, seg=5)
        for z in (-1, 1):
            tube(n, "steel", [(s * 10.7, .9, z * .8), (s * 10.6, 8.6, z * .62), (s * 9.9, 11.6, z * .6), (s * 7.6, 13.5, z * .5)], .07, seg=6)
            box(n, "neon", (s * 10.4, 3.4, z * .74), (.12, 3.0, .05), bevel=0)
        for k in range(3):
            box(n, "plate", (s * 10.75, 5.4 + k * .8, 0), (.35, .5, .9), bevel=.05)
    box(n, "shell", (0, 12.7, 0), (15.6, 1.5, 1.15), bevel=.12)
    for z in (-1, 1):
        box(n, "neon", (0, 11.93, z * .5), (15.2, .08, .1), bevel=0)
        box(n, "neon", (0, 13.49, z * .5), (15.2, .08, .1), bevel=0)
        for x in (-6.9, 6.9):
            box(n, "plate", (x, 12.7, z * .62), (1.2, 1.1, .12), bevel=.04)
    for x in (-4, 0, 4):
        tube(n, "steel", [(x, 13.4, 0), (x + .2, 15.2, 0)], .05, seg=5)
        box(n, "red", (x + .2, 15.25, 0), (.14, .14, .14), bevel=0)


@model
def lamp(n):
    """A blade of a street light, reaching over the road towards +x."""
    box(n, "plate", (0, .28, 0), (.42, .56, .42), bevel=.05, taper=(.7, .7))
    loft(n, "shell", "y", [(.4, 0, 0, .10, .16), (4.8, 0, 0, .07, .11), (5.7, .22, 0, .07, .10), (6.15, .75, 0, .05, .10)], seg=8, power=4)
    box(n, "shell", (1.25, 6.22, 0), (1.5, .10, .34), bevel=.03)
    box(n, "neon", (1.3, 6.15, 0), (1.25, .05, .20), bevel=0)
    box(n, "neon", (.115, 2.7, 0), (.03, 3.2, .07), bevel=0)
    box(n, "steel", (0, 3.6, .22), (.16, .34, .26), bevel=.03)


@model
def stall(n):
    """A street kitchen. The counter looks towards +z."""
    box(n, "plate", (0, .06, 0), (3.6, .12, 2.6), bevel=.03)
    box(n, "shell", (0, .62, .72), (3.3, 1.05, .6), bevel=.05)
    box(n, "steel", (0, 1.18, .82), (3.5, .08, .9), bevel=.02)
    box(n, "neon", (0, .32, 1.03), (3.1, .06, .05), bevel=0)
    box(n, "shell", (0, 1.5, -1.05), (3.3, 2.9, .3), bevel=.04)
    for s in (-1, 1):
        tube(n, "steel", [(s * 1.6, .1, 1.0), (s * 1.6, 2.7, 1.0)], .05, seg=6)
        box(n, "shell", (s * 1.58, 1.4, -.45), (.12, 2.6, 1.1), bevel=.02)
    box(n, "paint", (0, 2.92, .15), (3.9, .10, 3.0), rot=(.16, 0, 0), bevel=.03)
    box(n, "neon", (0, 2.66, 1.66), (3.9, .09, .07), bevel=0)
    box(n, "screen", (-.75, 2.15, -.88), (1.3, .75, .05), bevel=0)
    for k in range(4):
        loft(n, "warm", "y", [(2.05, -1.35 + k * .9, 1.25, .07, .07), (2.12, -1.35 + k * .9, 1.25, .15, .15), (2.32, -1.35 + k * .9, 1.25, .15, .15), (2.40, -1.35 + k * .9, 1.25, .07, .07)], seg=8, power=2)
        tube(n, "dark", [(-1.35 + k * .9, 2.4, 1.25), (-1.35 + k * .9, 2.75, 1.25)], .012, seg=4)
    for x in (-1.0, 0, 1.0):
        disc(n, "seat", [(.62, .20), (.70, .20)], (x, 0, 1.75), "y", 12)
        tube(n, "steel", [(x, 0, 1.75), (x, .62, 1.75)], .035, seg=5)
    for x in (.45, 1.0):
        disc(n, "steel", [(1.22, .17), (1.48, .19)], (x, 0, .65), "y", 12)
    tube(n, "steel", [(1.2, 1.4, -.9), (1.2, 3.2, -.9), (1.2, 3.7, -1.1)], .13, seg=8, smooth=3)


@model
def kiosk(n):
    """A cube point: a console with a small cube of light floating above it."""
    box(n, "plate", (0, .08, 0), (1.5, .16, 1.5), bevel=.04)
    loft(n, "shell", "y", [(.1, 0, 0, .50, .42), (.9, 0, 0, .30, .26), (1.25, 0, .04, .46, .38)], seg=8, power=5)
    box(n, "screen", (0, 1.30, .08), (.78, .03, .56), rot=(.35, 0, 0), bevel=0)
    for a in range(4):
        x, z = math.cos(a * math.pi / 2 + .785), math.sin(a * math.pi / 2 + .785)
        tube(n, "steel", [(x * .8, .1, z * .8), (x * .85, 1.4, z * .85), (x * .45, 2.9, z * .45)], .04, seg=5, smooth=3)
    ring(n, "neon", (0, 2.9, 0), .47, .035, "y", 20, 5)
    ring(n, "neon", (0, .18, 0), .72, .03, "y", 20, 5)
    e = .30
    for ax in range(3):
        for a in (-1, 1):
            for b in (-1, 1):
                s, c = [.05] * 3, [0, 2.15, 0]
                s[ax] = e * 2 + .05
                c[(ax + 1) % 3] += a * e
                c[(ax + 2) % 3] += b * e
                box(n, "neon", c, s, bevel=0)
    box(n, "neon", (0, 2.15, 0), (.24, .24, .24), bevel=0)


@model
def vendor(n):
    """Two drinks machines, fronts towards +z."""
    for x, m in ((-.55, "screen"), (.55, "neon")):
        box(n, "shell", (x, 1.05, 0), (1.02, 2.1, .8), bevel=.05)
        box(n, m, (x, 1.86, .405), (.86, .26, .03), bevel=0)
        for r in range(3):
            box(n, "dark", (x - .10, 1.42 - r * .34, .40), (.66, .28, .03), bevel=0)
            for c in range(4):
                box(n, ("warm", "neon", "lime", "red")[(r + c) % 4], (x - .34 + c * .16, 1.40 - r * .34, .42), (.09, .20, .03), bevel=0)
        box(n, "steel", (x + .36, 1.15, .41), (.12, .5, .04), bevel=.01)
        box(n, "dark", (x, .32, .40), (.7, .22, .04), bevel=0)


@model
def rig(n):
    """Machines for a tall roof: coolers, a dish and a mast with a red light."""
    box(n, "plate", (0, .12, 0), (5.0, .24, 4.4), bevel=.04)
    for x in (-1.5, .3):
        box(n, "shell", (x, .95, -1.0), (1.6, 1.4, 1.6), bevel=.06)
        disc(n, "steel", [(1.65, .62), (1.78, .62), (1.78, .5), (1.70, .5)], (x, 0, -1.0), "y", 16)
        for k in range(4):
            box(n, "dark", (x, .55 + k * .24, -.18), (1.3, .10, .05), bevel=0)
    tube(n, "plate", [(-1.5, .5, -.1), (-1.5, .5, .6), (.3, .5, .6), (.3, .5, 1.7)], .14, seg=6)
    tube(n, "steel", [(1.8, .2, 1.2), (1.8, 1.6, 1.2)], .11, seg=6)
    disc(n, "white", [(0, .15), (.10, .55), (.30, .95), (.55, 1.2), (.60, 1.2), (.34, .92), (.14, .5), (.06, 0.0)], (1.85, 2.0, 1.2), "x", 18)
    tube(n, "steel", [(1.9, 2.0, 1.2), (2.7, 2.0, 1.2)], .04, seg=5)
    box(n, "neon", (2.7, 2.0, 1.2), (.12, .16, .16), bevel=0)
    for a in range(3):
        c, s = math.cos(a * 2.094), math.sin(a * 2.094)
        tube(n, "steel", [(-1.4 + c * .5, .2, 1.2 + s * .5), (-1.4, 8.4, 1.2)], .05, seg=5)
    for y, r in ((2.0, .40), (4.0, .28), (6.0, .16)):
        ring(n, "steel", (-1.4, y, 1.2), r, .03, "y", 9, 4)
    box(n, "red", (-1.4, 8.5, 1.2), (.22, .30, .22), bevel=0)
    box(n, "neon", (0, .27, 2.0), (4.4, .05, .08), bevel=0)


@model
def wallbox(n):
    """Pipes and coolers for a side wall. The wall is at z = 0, the front looks to +z."""
    for y in (0.0, 3.2):
        box(n, "plate", (.1, y + .55, .38), (1.25, .85, .62), bevel=.05)
        disc(n, "dark", [(.70, .32), (.72, .32)], (.1, y + .55, 0), "z", 14)
        ring(n, "steel", (.1, y + .55, .72), .33, .025, "z", 14, 4)
        tube(n, "steel", [(-.35, y + .12, .3), (-.7, y - .1, .2), (-.7, y - .6, .14)], .035, seg=5, smooth=2)
    for k, x in enumerate((-.95, -.75, -.55)):
        tube(n, ("steel", "plate", "shell")[k], [(x, -1.6, .14), (x, 5.8, .14)], .07, seg=6)
    for y in (-.8, 1.8, 4.6):
        box(n, "dark", (-.75, y, .12), (.62, .10, .24), bevel=0)
    box(n, "neon", (.92, 1.9, .10), (.07, 5.0, .08), bevel=0)


@model
def holo(n):
    """A projector for a big roof, with a wire cube hanging in its light."""
    disc(n, "shell", [(0, 1.9), (.5, 1.9), (.9, 1.3), (1.1, 1.25)], (0, 0, 0), "y", 16)
    ring(n, "neon", (0, .55, 0), 1.9, .07, "y", 24, 5)
    ring(n, "neon", (0, 1.12, 0), 1.0, .08, "y", 20, 5)
    for a in range(4):
        x, z = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2)
        tube(n, "steel", [(x * 1.7, .4, z * 1.7), (x * 2.2, 1.6, z * 2.2), (x * 1.6, 2.6, z * 1.6)], .09, seg=5, smooth=3)
    R = Euler((.6155, 0, .7854)).to_matrix()
    for e, m, t in ((2.1, "neon", .13), (1.0, "white", .08)):
        for ax in range(3):
            for a in (-1, 1):
                for b in (-1, 1):
                    s, c = [t] * 3, [0] * 3
                    s[ax] = e * 2 + t
                    c[(ax + 1) % 3], c[(ax + 2) % 3] = a * e, b * e
                    box(n, m, R @ Vector(c) + Vector((0, 5.6, 0)), s, rot=tuple(R.to_euler("XYZ")), bevel=0)


@model
def pod(n):
    """Flying traffic, nose towards +z. The origin is in its middle."""
    loft(n, "shell", "z", [(-2.3, 0, .05, .30, .20), (-1.9, 0, .05, .70, .42), (-.6, 0, 0, .95, .55), (.8, 0, -.05, .90, .48), (1.9, 0, -.15, .60, .28), (2.4, 0, -.2, .25, .10)], seg=10, power=3)
    loft(n, "glass", "z", [(-1.0, 0, .42, .30, .10), (-.4, 0, .48, .62, .26), (.5, 0, .40, .58, .24), (1.4, 0, .15, .35, .12)], seg=8, power=2.6)
    for s in (-1, 1):
        for z in (-1.35, 1.25):
            ring(n, "plate", (s * 1.45, 0, z), .52, .10, "y", 10, 4)
            disc(n, "neon", [(-.06, .30), (-.03, .30)], (s * 1.45, 0, z), "y", 8)
            box(n, "steel", (s * 1.0, 0, z), (.5, .10, .28), bevel=0)
        box(n, "beam", (s * .38, -.12, 2.16), (.24, .07, .10), bevel=0)
        box(n, "red", (s * .42, .12, -2.12), (.34, .08, .10), bevel=0)
    box(n, "neon", (0, -.55, -.1), (.30, .04, 2.6), bevel=0)


bpy.ops.wm.read_factory_settings(use_empty=True)
kit.start()
for i, (name, f) in enumerate(done.items()):
    f(name)
    obs = kit.parts[name]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    print("MODEL", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris", [round(v, 1) for v in o.dimensions])
out = os.path.join(kit.HERE, "..", "assets", "city")
os.makedirs(out, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "city_kit.glb"), export_format="GLB", export_yup=True, export_apply=True)
x = 0
for name in done: # spread out, so the .blend is easy to look at
    o = bpy.data.objects[name]
    o.location.x = x + o.dimensions.x / 2
    x += o.dimensions.x + 3
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(kit.HERE, "city_kit.blend"), compress=True)
