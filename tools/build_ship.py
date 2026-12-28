"""Builds the player ship. Run: blender -b --factory-startup -P tools/build_ship.py
Blender +Y is the nose (becomes -Z in Godot), +Z is up. Metres."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from blend_kit import *
OUT = os.path.join(ROOT, "assets", "ship", "ship.glb")
# fuselage: long nose, chined body
finish(loft([(7.6, .03, .02, .02, -.12, 2), (6.9, .22, .13, .10, -.10, 2.2), (5.6, .46, .30, .22, -.04, 2.4), (4.0, .72, .50, .34, .02, 2.6),
  (2.2, .98, .62, .44, .06, 3), (.4, 1.20, .64, .50, .06, 3.2), (-1.8, 1.32, .60, .52, .06, 3.4), (-3.8, 1.22, .50, .46, .06, 3.4), (-5.2, .92, .36, .34, .08, 3), (-5.8, .6, .22, .2, .1, 3)], 28), "Body", HULL, .015)
finish(loft([(4.3, .10, .05, .1, .44, 2), (3.7, .34, .34, .1, .46, 2.1), (2.7, .46, .52, .1, .50, 2.2), (1.5, .46, .48, .1, .56, 2.2), (.3, .30, .24, .1, .60, 2.1), (-.5, .10, .06, .06, .62, 2)], 20), "Canopy", GLASS, 0)
finish(loft([(.2, .20, .10, .1, .62, 2.4), (-1.6, .26, .20, .1, .62, 2.6), (-4.2, .16, .12, .1, .52, 2.4), (-5.4, .05, .04, .05, .40, 2)], 14), "Spine", DARK, .01)
finish(loft([(5.9, .10, .05, .10, -.24, 2.4), (5.2, .26, .05, .12, -.28, 2.8), (3.4, .40, .05, .12, -.36, 3), (2.4, .2, .05, .06, -.40, 3)], 14), "Chin", DARK, .01)
for s, n in ((-1, "L"), (1, "R")):
    # intake, nacelle, nozzle, glow
    finish(loft([(2.3, .36, .34, .34, -.02, 4), (1.6, .43, .40, .40, -.02, 4), (-1.0, .50, .46, .46, -.02, 3.2), (-3.6, .50, .48, .48, 0, 2.4), (-5.4, .44, .44, .44, .02, 2)], 24, s * 1.42), "Nacelle" + n, HULL, .02)
    finish(loft([(2.36, .31, .29, .29, -.02, 4), (2.2, .31, .29, .29, -.02, 4)], 20, s * 1.42), "Intake" + n, DARK, 0)
    finish(loft([(-5.2, .47, .47, .47, .02, 2), (-5.7, .45, .45, .45, .02, 2), (-6.5, .34, .34, .34, .02, 2)], 24, s * 1.42), "Nozzle" + n, METAL, .02)
    finish(loft([(-6.505, .29, .29, .29, .02, 2), (-6.52, .29, .29, .29, .02, 2)], 24, s * 1.42), "Glow" + n, GLOW, 0)
    # swing wing, pivots at the root; small fixed glove hides the joint
    piv = (s * 1.75, -.9, .02)
    finish(wing([(s * 1.5, -.9, 3.6, .17, .02), (s * 3.2, -1.25, 2.6, .12, .04), (s * 5.6, -1.85, 1.6, .07, .10), (s * 6.5, -2.15, 1.0, .04, .14)]), "Wing" + n, HULL, .008, origin=piv)
    finish(wing([(s * 6.35, -2.1, 1.25, .06, .13), (s * 6.62, -2.35, .9, .05, .34), (s * 6.7, -2.6, .55, .03, .62)]), "Tip" + n, ACC, .006, origin=piv)
    finish(wing([(s * .9, 1.0, 4.6, .20, .06), (s * 1.9, -.2, 2.6, .20, .04), (s * 2.35, -.8, 1.5, .19, .02)]), "Glove" + n, HULL, .01)
    f = finish(wing([(.3, -4.4, 2.2, .10, 0), (1.3, -5.0, 1.5, .07, 0), (2.05, -5.55, .85, .035, 0)], True), "Fin" + n, HULL, .006)
    f.location = (s * 1.42, 0, .1); f.rotation_euler = (0, s * .42, 0)
    f = finish(wing([(1.7, -5.42, 1.2, .062, 0), (2.08, -5.6, .84, .04, 0)], True), "FinTip" + n, ACC, .004)
    f.location = (s * 1.42, 0, .1); f.rotation_euler = (0, s * .42, 0)
    finish(wing([(s * 1.8, -4.9, 1.7, .08, 0), (s * 3.1, -5.5, .8, .04, -.02)]), "Stab" + n, HULL, .006)
    # cannon under each glove
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=.07, radius2=.055, depth=2.6)
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=__import__("mathutils").Matrix.Rotation(math.pi / 2, 3, "X")); bmesh.ops.translate(bm, verts=bm.verts, vec=(s * 1.98, 1.1, -.16))
    finish(bm, "Gun" + n, METAL, 0)
    # landing skids
    bm = bmesh.new()
    for c, sz in (((s * 1.35, -2.4, -.95), (.10, 1.5, .06)), ((s * 1.35, -2.4, -.70), (.07, .16, .5))):
        r = bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, verts=r["verts"], vec=sz); bmesh.ops.translate(bm, verts=r["verts"], vec=c)
    finish(bm, "Gear" + n, METAL, .015, smooth=False)
bm = bmesh.new()
for c, sz in (((0, 4.2, -.95), (.12, .9, .06)), ((0, 4.2, -.65), (.07, .14, .55))):
    r = bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, verts=r["verts"], vec=sz); bmesh.ops.translate(bm, verts=r["verts"], vec=c)
finish(bm, "GearN", METAL, .015, smooth=False)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
print("SHIP_OK", OUT, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"))
