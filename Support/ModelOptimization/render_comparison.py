"""Blender background preview: left original, right optimized, equal framing."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

here = Path(__file__).resolve().parent
output = Path(sys.argv[sys.argv.index("--") + 1])
names = sys.argv[sys.argv.index("--") + 2:] or ["Yangpaka", "GardenHouse", "GardenPearTree", "GardenOnion"]
posed = "--pose" in names
names = [name for name in names if name != "--pose"]
for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    for x, path in [(-1.15, here / "Originals" / (name + ".usdz")), (1.15, output / (name + ".usdz"))]:
        before = set(bpy.data.objects)
        bpy.ops.wm.usd_import(filepath=str(path))
        imported = set(bpy.data.objects) - before
        if posed:
            for obj in imported:
                if obj.type == "ARMATURE":
                    for bone in obj.pose.bones:
                        key = bone.name.split("/")[-1]
                        if key in ("arm_R", "body", "head"):
                            bone.rotation_mode = "XYZ"
                            bone.rotation_euler.x = {"arm_R": .75, "body": .18, "head": .12}[key]
        meshes = [o for o in imported if o.type == "MESH"]
        coords = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
        low = Vector([min(v[i] for v in coords) for i in range(3)])
        high = Vector([max(v[i] for v in coords) for i in range(3)])
        factor = 1.85 / max(high.x - low.x, high.z - low.z)
        parent = bpy.data.objects.new("comparison", None)
        scene.collection.objects.link(parent)
        for obj in imported:
            if obj.parent not in imported:
                obj.parent = parent
        parent.scale = (factor,) * 3
        parent.location = (x - (high.x + low.x) / 2 * factor, -(high.y + low.y) / 2 * factor, -low.z * factor)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.65, .65, .65, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = .7
    for position, power, size in [((0, -4, 5), 550, 5), ((-4, 0, 3), 300, 4)]:
        bpy.ops.object.light_add(type="AREA", location=position)
        bpy.context.object.data.energy = power
        bpy.context.object.data.size = size
    bpy.ops.object.camera_add(location=(0, -6, 3.0 if name != "Yangpaka" else 1.5))
    camera = bpy.context.object
    camera.rotation_euler = (Vector((0, 0, .95)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 4.8
    scene.camera = camera
    scene.render.filepath = str(output / (name + ("-posed" if posed else "") + "-comparison.png"))
    bpy.ops.render.render(write_still=True)
