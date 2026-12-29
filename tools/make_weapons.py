"""The four weapons, approved by the owner, and the Shard that players fight.
    python3 tools/make_weapons.py snap|scatter|needle|breaker|shard     writes assets/weapons/<name>.glb
Game axes: z is where it points, y is up, the hand holds it at the origin.
The player's own cube glows in the heart of each one.
"""
import sys, math, bpy, bmesh
import numpy as np
import pack_character as pack
import kit
from mathutils import Vector, Matrix
W = sys.argv[1]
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

if W == "snap":
    # short carbine: two shells over a dark spine, the cube sits open behind the grip
    plate([(-.235, .030), (-.225, .088), (-.10, .104), (.20, .100), (.235, .082), (.235, .040), (.10, .022), (-.08, .018)], .040, "frame")
    both([(.035, .034), (.030, .096), (.075, .112), (.215, .106), (.262, .084), (.255, .058), (.17, .040)], .016, "shell", .027, .006)
    both([(-.255, .004), (-.262, .086), (-.225, .108), (-.128, .112), (-.120, .092), (-.150, .072), (-.158, .030), (-.20, -.022), (-.238, -.026)], .017, "shell", .025, .006)
    cube((0, .064, -.066), .060)
    both([(-.118, .100), (-.014, .100), (.004, .112), (-.012, .120), (-.112, .120), (-.128, .110)], .014, "tint", .020)
    box((0, .127, .035), (.026, .012, .300), "frame"); plate([(.010, .098), (.020, .124), (.165, .124), (.185, .098)], .020, "frame", bevel=.003); 
    for i in range(9): box((0, .134, -.085 + i * .030), (.028, .006, .014), "frame", bevel=.0015)
    # sight
    plate([(-.055, .136), (-.050, .176), (-.036, .184), (.004, .184), (.012, .172), (.012, .136)], .034, "tint", bevel=.006); box((0, .162, .011), (.022, .026, .006), "lit"); box((0, .162, -.054), (.022, .026, .004), "core")
    pipe((0, .074), .22, .345, .0135, "metal"); turn([(.262, .017), (.268, .022), (.330, .022), (.338, .018)], (0, .074, 0), "frame")
    for i in range(4): kit.ring(nm(), "lit", (0, .074, .274 + i * .015), .0215, .0022, "z", 16, 5)
    bore((0, .074), .345, .0135)
    grip(.022, .024); trigger(.022, .026)
    plate([(.115, .034), (.170, .042), (.165, -.040), (.150, -.056), (.128, -.050)], .030, "grip", bevel=.008) # front grip
    both([(.095, .064), (.225, .082), (.222, .076), (.100, .056)], .003, "lit", .0355, .001)
    both([(-.238, .040), (-.180, .052), (-.182, .044), (-.236, .030)], .003, "lit", .0335, .001)
    bolts([(.060, .094), (.205, .056), (-.225, .072)], .035)
    plate([(-.262, -.018), (-.272, .004), (-.274, .090), (-.258, .100), (-.250, -.018)], .044, "grip", bevel=.006)
elif W == "scatter":
    # two fat barrels fed by a wheel of four cubes
    plate([(-.21, .010), (-.215, .080), (-.06, .118), (.16, .118), (.20, .090), (.20, .010), (.05, -.005), (-.09, .006)], .052, "frame", bevel=.008)
    for s in (1, -1):
        pipe((s * .026, .066), .12, .395, .0245, "metal"); turn([(.330, .026), (.336, .033), (.402, .033), (.412, .028)], (s * .026, .066, 0), "tint"); bore((s * .026, .066), .412, .026)
        for i in range(5): box((s * .0505, .066, .205 + i * .024), (.004, .024, .010), "lit", bevel=.001)
    plate([(.12, .078), (.115, .114), (.150, .126), (.300, .116), (.325, .096), (.315, .086)], .074, "shell", bevel=.008)
    plate([(.135, .046), (.155, .010), (.205, -.012), (.300, -.004), (.318, .026), (.305, .042)], .078, "shell", bevel=.010)
    for i in range(5): box((0, -.004 + (i - 2) ** 2 * .0008, .195 + i * .022), (.082, .010, .010), "grip", bevel=.002)
    # wheel
    turn([(-.050, .040), (-.046, .066), (.046, .066), (.050, .040)], (0, .046, .035), "frame", "z", 18)
    for q in range(6):
        a = q * math.pi / 3 + math.pi / 6
        c = Vector((math.cos(a) * .058, .046 + math.sin(a) * .058, .035)); box(c, (.033, .033, .060), "core", (0, 0, a), .004)
        for e in (-.037, .037): box(c + Vector((0, 0, e)), (.040, .040, .012), "frame", (0, 0, a), .003)
    plate([(-.030, .118), (-.026, .134), (.090, .134), (.104, .118)], .040, "tint", bevel=.005)
    plate([(-.075, .108), (-.215, .078), (-.300, .058), (-.345, .066), (-.352, -.052), (-.330, -.064), (-.225, .008), (-.10, .004)], .044, "shell", bevel=.010)
    plate([(-.345, .070), (-.366, .062), (-.372, -.050), (-.350, -.066)], .050, "grip", bevel=.006)
    both([(-.13, .070), (-.31, .040), (-.312, .030), (-.13, .058)], .003, "lit", .0225, .001)
    grip(-.072, .012, .110, .034, .038); trigger(-.072, .012); bolts([(.150, .094), (.290, .100), (.175, .020), (.290, .018)], .037, .005)
    plate([(.250, .112), (.262, .134), (.286, .134), (.300, .112)], .012, "frame", bevel=.002); box((0, .137, .274), (.007, .010, .012), "lit", bevel=.002)
elif W == "needle":
    # long rifle: two rails with light running between them
    plate([(-.20, .020), (-.21, .076), (-.02, .100), (.22, .100), (.27, .084), (.27, .038), (.12, .016), (-.06, .014)], .040, "frame", bevel=.006)
    cube((0, .060, .100), .056)
    both([(.145, .030), (.140, .094), (.165, .106), (.300, .100), (.345, .078), (.330, .046), (.20, .028)], .015, "shell", .026, .005)
    both([(-.225, .070), (-.10, .104), (.045, .108), (.058, .094), (.050, .026), (-.02, .018), (-.05, .030), (-.09, .060)], .015, "shell", .026, .005)
    for y, d in ((.092, 1), (.052, -1)): # rails
        plate([(.27, y - .010), (.27, y + .010), (.80, y + .006 + d * .004), (.850, y + d * .010), (.850, y - .004 + d * .004), (.80, y - .008)], .020, "metal", bevel=.003)
        for i in range(6): box((0, y + d * .004, .385 + i * .074), (.030, .026, .018), "shell" if i % 2 else "tint", bevel=.003)
    box((0, .072, .560), (.007, .009, .560), "core", bevel=.002)
    for i in range(3): box((0, .072, .425 + i * .148), (.012, .052, .012), "frame", bevel=.002)
    # scope
    pipe((0, .150), -.070, .150, .0175, "frame"); turn([(.120, .018), (.150, .027), (.196, .027), (.200, .023)], (0, .150, 0), "tint"); turn([(-.100, .020), (-.096, .024), (-.070, .024), (-.050, .018)], (0, .150, 0), "tint")
    turn([(.196, .021), (.2015, .019), (.2035, .001)], (0, .150, 0), "lit"); turn([(-.1005, .018), (-.1015, .001)], (0, .150, 0), "core")
    for z in (-.020, .090): plate([(z - .014, .100), (z + .014, .100), (z + .009, .138), (z - .009, .138)], .018, "frame", bevel=.002)
    turn([(0, .010), (.016, .010), (.018, .007)], (.016, .150, .030), "metal", "x", 16)
    # open stock
    plate([(-.19, .072), (-.20, .050), (-.40, .040), (-.40, .074)], .022, "metal", bevel=.004); plate([(-.16, .030), (-.15, .016), (-.395, -.048), (-.400, -.030)], .020, "metal", bevel=.004)
    plate([(-.385, .092), (-.415, .096), (-.432, .080), (-.436, -.050), (-.420, -.070), (-.388, -.058)], .038, "shell", bevel=.008); plate([(-.430, .082), (-.446, .070), (-.450, -.046), (-.432, -.062)], .042, "grip", bevel=.005)
    plate([(-.355, .072), (-.345, .094), (-.225, .098), (-.215, .078)], .032, "tint", bevel=.006)
    grip(-.008, .020); trigger(-.008, .022); both([(-.17, .078), (.03, .092), (.03, .086), (-.165, .070)], .003, "lit", .0342, .001)
    both([(.165, .062), (.315, .070), (.312, .062), (.165, .052)], .003, "lit", .0342, .001)
    for s in (1, -1): kit.tube(nm(), "metal", [(s * .012, .036, .335), (s * .028, .026, .43), (s * .032, .022, .53)], .0055, 6, 2); box((s * .032, .021, .535), (.013, .011, .022), "grip", bevel=.003)
    bolts([(.175, .092), (.300, .060), (-.02, .040), (.035, .096)], .0335)
elif W == "breaker":
    # hammer: the cube itself, grown huge
    # shaft along z, head at the far end
    turn([(-.62, .012), (-.61, .019), (-.40, .017), (.20, .017), (.36, .021)], (0, 0, 0), "metal"); turn([(-.655, .012), (-.65, .026), (-.615, .026), (-.605, .019)], (0, 0, 0), "tint", seg=8)
    turn([(-.59, .021), (-.585, .023), (-.36, .023), (-.355, .021)], (0, 0, 0), "grip"); turn([(-.10, .021), (-.095, .023), (.08, .023), (.085, .021)], (0, 0, 0), "grip")
    for z in [-.57 + i * .026 for i in range(8)] + [-.085 + i * .026 for i in range(7)]: kit.ring(nm(), "frame", (0, 0, z), .0225, .0028, "z", 12, 4)
    for z in (-.33, -.13, .11, .20): kit.ring(nm(), "lit", (0, 0, z), .0185, .0035, "z", 14, 5)
    plate([(.22, -.026), (.22, .026), (.33, .060), (.36, .060), (.36, -.060), (.33, -.060)], .060, "frame", bevel=.006)
    Z = .47
    box((0, 0, Z), (.150, .150, .150), "core", bevel=.006); box((0, 0, Z), (.090, .330, .090), "frame", bevel=.006)
    for s in (1, -1): # two striking faces
        box((0, s * .150, Z), (.222, .110, .222), "shell", bevel=.016); box((0, s * .213, Z), (.196, .026, .196), "metal", bevel=.008); box((0, s * .229, Z), (.120, .010, .120), "lit", bevel=.003); box((0, s * .232, Z), (.092, .012, .092), "metal", bevel=.004)
        box((0, s * .088, Z), (.190, .022, .190), "tint", bevel=.006)
        for a in (1, -1):
            for b in (1, -1):
                box((a * .078, s * .045, Z + b * .078), (.026, .100, .026), "frame", bevel=.004); box((a * .106, s * .150, Z + b * .106), (.034, .122, .034), "tint", (0, math.pi / 4, 0), .006)
            box((a * .1125, s * .150, Z), (.004, .012, .120), "lit", bevel=.001); box((0, s * .150, Z + a * .1125), (.120, .012, .004), "lit", bevel=.001)
    plate([(.55, -.040), (.55, .040), (.60, .022), (.612, 0), (.60, -.022)], .050, "tint", bevel=.005)

else:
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
