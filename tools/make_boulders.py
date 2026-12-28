"""Scanned stones at two levels of detail, about 1 m in radius: blender -b rock_moss_set_01.blend -P tools/make_boulders.py -- OUT.glb"""
import bpy, sys
from mathutils import Matrix
keep = []
for n, r in enumerate(("01", "04", "06")):
    for far in (0, 1):
        src = bpy.data.objects["rock_moss_set_01_rock" + r]
        o = bpy.data.objects.new(f"r{n}_{far}", src.data.copy()); bpy.context.scene.collection.objects.link(o)
        xs = [v.co for v in o.data.vertices]; lo = [min(v[i] for v in xs) for i in range(3)]; hi = [max(v[i] for v in xs) for i in range(3)]
        k = 2.2 / max(hi[0] - lo[0], hi[1] - lo[1])
        o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation([-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -(lo[2] * 0.7 + hi[2] * 0.3)]))
        o.data.materials.clear()
        m = o.modifiers.new("d", "DECIMATE"); m.ratio = (90 if far else 900) / len(o.data.polygons)
        keep.append(o)
for o in bpy.context.scene.objects: o.select_set(o in keep)
bpy.ops.export_scene.gltf(filepath=sys.argv[-1], use_selection=True, export_apply=True, export_materials="NONE", export_tangents=False)
