"""blender -b -t 4 -P tools/make_breakfield.py
One joined, vertex-painted mesh per repeating piece. Coordinates in game metres.
"""
from pathlib import Path
from math import sin, cos, tau, pi
import bpy
from mathutils import Vector, Euler

bpy.ops.wm.read_factory_settings(use_empty=True)
ink, steel, ash, bone = "191c2c", "394051", "796961", "d5be9b"
rust, red, gold, hot = "833728", "cf4924", "fcb746", "fff097"
teal, ice = "236877", "67faff"
verts, faces, colors = [], [], []


def part(position, rings, paint, rot=(0, 0, 0)):
    base = len(verts)
    m = Euler(rot).to_matrix()
    for ring in rings:
        for v in ring:
            x, y, z = m @ Vector(v) + Vector(position)
            verts.append((x, -z, y))
    n = len(rings[0])
    faces.append(list(range(base+n-1, base-1, -1)))
    faces.append(list(range(base+n, base+2*n)))
    for i in range(n):
        a, b = base+i, base+(i+1) % n
        faces.append((a, b, b+n, a+n))
    colors.extend([paint]*(n+2))


def box(p, size, paint, bevel=0, rot=(0, 0, 0)):
    x, y, z = [a/2 for a in size]
    k = min(x*.95, y*.95, bevel)
    profile = [(-x,-y),(x,-y),(x,y),(-x,y)]
    if k:
        profile = [(-x+k,-y),(x-k,-y),(x,-y+k),(x,y-k),(x-k,y),(-x+k,y),(-x,y-k),(-x,-y+k)]
    part(p, [[(u,v,w) for u,v in profile] for w in (-z,z)], paint, rot)


def wheel(p, r, width, paint, rot=(0,0,0)):
    part(p, [[(r*cos(i*tau/12),r*sin(i*tau/12),w) for i in range(12)]
             for w in (-width/2,width/2)], paint, rot)


def join(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    layer = mesh.color_attributes.new(name="Color", type='BYTE_COLOR', domain='CORNER')
    for poly, paint in zip(mesh.polygons, colors):
        c = [int(paint[i:i+2],16)/255 for i in (0,2,4)] + [1]
        for j in poly.loop_indices:
            layer.data[j].color_srgb = c
    bpy.context.collection.objects.link(bpy.data.objects.new(name,mesh))
    verts.clear()
    faces.clear()
    colors.clear()


# A half-buried rescue machine, face canted into the dirt. Forward is +Z.
box((0,4,-2),(14,13,8),ink,2)
box((0,5,-1),(15,10,8),teal,1.6)
for s in (-1,1):
    box((s*6.5,5,-1),(3,11,9),bone,1,(0,0,-s*.14))
    box((s*8.8,3,-1),(4,7,6),steel,.9)
    wheel((s*9,4,2.4),2.6,1.8,ink)
    wheel((s*9,4,3.4),1.9,.4,red)
    wheel((s*9,4,3.7),.83,.35,gold)
    for j in range(3):
        box((s*6.5,j*1.1+5,3.55),(1.5,.42,.35),rust,0,(0,0,s*.22))
# The face rests against the broken chest.
def face(x,y,z,w,h,d,c,b=.0):
    a=-.31
    box((x*cos(a)-y*sin(a)-.6, y*cos(a)+x*sin(a)+8.8,z),(w,h,d),c,b,(0,0,a))
face(0,0,3.1,10,9,7.5,ink,2)
face(0,.6,3.6,10.4,7.9,7,bone,1.65)
face(0,.25,7,9.6,4.6,1.4,steel,1)
face(0,.4,7.65,9,2.9,.9,ink,.8)
face(-.5,.5,8.15,6.8,.52,.3,ice,.22)
face(.7,.5,8.33,.43,1.12,.13,ink)
face(0,3.9,4.2,3.4,1.7,6,red,.4)
face(0,-2.3,7.1,4,2,1.8,rust,.5)
for i in range(-2,3):
    face(i*.57,-2.2,8.07,.31,1.4,.25,ink)
for i in [-1,1]:
    face(5*i,.1,4.9,1.5,4.9,4.9,red,.5)
    face(5*i,.4,7.48,1,1.6,.38,gold,.2)
join("Titan")

# Separated forearm and curled, individually jointed fingers.
box((0,1,0),(7,5,8),steel,.8)
box((0,2,-2),(7.6,4.5,5),teal,.8)
box((0,2,-1),(7.8,4.65,.7),gold,.6)
for i in range(4):
    x=i*1.72-2.58
    box((x,1.7,4),(1.52,3,3.3),bone,.27)
    wheel((x,2,5.4),1.02,1.6,ink,(0,pi/2,0))
    box((x,3.3,5.7),(1.44,3,1.8),red,.34,(.25,0,0))
    box((x,4.7,5),(1.4,1.45,2.5),steel,.23,(.32,0,0))
join("Fist")

# Broken concrete cooling stack, exposed ribs, one remaining side of the crown.
box((0,7,0),(9,17,9),steel)
for i in range(6):
    box((0,i*3.6,0),(10.5,.72,10.5),ash)
    if i<4:
        box((0,i*3.6+1.1,0),(9.4,.52,9.4),rust if i%2 else ink)
for i in range(4):
    for j in range(4):
        if i in (0,3) or j in (0,3):
            h=17+i*3.4+sin(i*43+j*12)*3.4
            x,z=(i-1.5)*3,(j-1.5)*3
            box((x,h/2-1,z),(1.24,h+2,1.24),bone if j==0 else ash)
            box((x,h+1,z),(.18,3.4,.18),ink,0,(.2,0,.17*i))
for i in range(3):
    box((3.1,19+i*3,0),(3.9,.66,10.4),steel,0,(0,0,.08*i))
box((-4.9,11,0),(1,6,8),red)
box((0,13,4.86),(8,1,1.05),gold)
join("Spire")

box((0,.26,0),(4.94,2.8,1.9),steel)
box((0,1.32,0),(5,.36,1.94),gold)
join("Lite")
box((0,.06,0),(4.6,3.4,2),ash,.72,(0,0,.13))
box((1.1,.09,.1),(2.6,2.7,2.21),rust,.44,(0,0,-.21))
join("Rubble")
box((0,.28,0),(4.8,2.75,1.65),steel,.26)
box((0,1.0,0),(4.94,1,1.72),ash,.19)
for i in (-1,1):
    box((i*1.85,.61,0),(.45,2.3,1.88),rust)
    box((i*1.85,1.35,0),(.47,.39,1.9),gold)
join("Baffle")

# One 13-metre prefabricated bridge bay. Local deck height is zero.
box((0,-.56,0),(13,1.1,14),steel)
for s in (-1,1):
    box((0,.015,5.6*s),(13,.04,.29),gold)
    box((0,.44,6.8*s),(13,1.12,.42),ash)
    box((0,.98,6.8*s),(13,.08,.46),red)
    box((0,-3,5*s),(2.2,5,2.2),ink)
    box((0,1.15,6.8*s),(.82,1.2,.88),ink)
    box((0,1.86,6.8*s),(.71,.32,.74),ice)
    box((0,.02,1.14*s),(1,.06,2.7),bone,0,(0,-s*.5,0))
join("Span")

# A high-visibility runway chevron.
for s in (-1,1):
    box((0,.05,2.4*s),(1.3,.06,5.7),gold,0,(0,-s*.5,0))
join("Chevron")
out = Path(__file__).resolve().parents[1]/"assets"/"battle"/"ruins.glb"
bpy.ops.export_scene.gltf(filepath=str(out), export_format='GLB', export_yup=True,
                         export_vertex_color='ACTIVE',export_all_vertex_colors=True)
