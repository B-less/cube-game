"""Turns tools/cube_works.blend (from the owner) into models for the game.

python tools/export_cube_works.py
The .blend is not changed. Only collection 01 is used, never the studio.
cube_works keeps the bevels, cube_works_low drops them for slow phones.
"""
import os
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
for name in ("cube_works", "cube_works_low"):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "cube_works.blend"), use_scripts=False)
    shop = next(c for c in bpy.data.collections if c.name.startswith("01"))
    bpy.ops.object.select_all(action="DESELECT")
    kept = [o for o in shop.all_objects if o.type == "MESH"]
    for o in kept:
        for m in list(o.modifiers):
            if name.endswith("low"):
                o.modifiers.remove(m)
            elif m.type == "BEVEL":
                m.segments = 1 # one flat chamfer still catches the light
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = kept[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.name = o.data.name = name
    if name.endswith("low"):
        o.data.shade_flat()
    print("MODEL", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris")
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "..", "assets", "city", name + ".glb"), export_format="GLB",
        use_selection=True, export_yup=True, export_apply=True, export_cameras=False, export_lights=False)
