"""Builds the player ship. Run: blender -b --factory-startup -P tools/build_ship.py
Blender +Y is the nose (becomes -Z in Godot), +Z is up. Metres."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from blend_kit import *
OUT = os.path.join(ROOT, "assets", "ship", "ship.glb")
RUBBER = mat("Rubber", (.03, .03, .032), 0, .8); WHITE = mat("Store", (.62, .62, .60), .1, .45)
LAMP_R = mat("LampR", (.8, .02, .01), 0, .3, (1, .03, .01)); LAMP_G = mat("LampG", (.02, .7, .2), 0, .3, (.02, 1, .25))
BURNT = mat("Burnt", (.16, .14, .13), 1, .38)


def turned(profile, n, cx, cz, step=0.0):
    """A shape turned on a lathe around the ship's long axis. profile: (y, radius, 1 where petals show)"""
    bm = bmesh.new(); rings = []
    for y, r, petal in profile:
        rings.append([bm.verts.new((cx + math.cos(2 * math.pi * i / n) * (r - (step if petal and i % 4 == 0 else 0)), y, cz + math.sin(2 * math.pi * i / n) * (r - (step if petal and i % 4 == 0 else 0)))) for i in range(n)])
    for a, b in zip(rings, rings[1:]):
        for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    return bm


def boxes(list_):
    bm = bmesh.new()
    for c, sz in list_:
        r = bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, verts=r["verts"], vec=sz); bmesh.ops.translate(bm, verts=r["verts"], vec=c)
    return bm


# a flat, broad body: long nose, sharp edges along its sides, and a thin tail between the engines
finish(loft([(7.7, .02, .02, .02, -.14, 2), (7.2, .13, .09, .07, -.13, 2), (6.4, .30, .20, .14, -.10, 2.1), (5.2, .52, .34, .23, -.05, 2.0), (4.0, .74, .46, .30, .0, 1.9),
  (2.6, .96, .52, .36, .04, 1.9), (1.0, 1.18, .50, .40, .06, 2.0), (-.8, 1.34, .44, .42, .06, 2.2), (-2.6, 1.34, .36, .40, .05, 2.5), (-4.2, 1.16, .26, .30, .04, 2.6), (-5.4, .98, .15, .17, .03, 2.6), (-6.3, .82, .07, .07, .02, 2.6), (-6.75, .74, .02, .02, .02, 2.6)], 36), "Body", HULL, .01)
finish(loft([(4.5, .06, .04, .1, .40, 2), (4.1, .24, .22, .1, .42, 2), (3.4, .39, .42, .1, .45, 2.1), (2.5, .47, .54, .1, .48, 2.1), (1.5, .47, .50, .1, .50, 2.1), (.7, .40, .40, .1, .50, 2.1), (.35, .34, .33, .1, .50, 2.1)], 24), "Canopy", GLASS, 0)
for i, (y, w, h, z) in enumerate(((3.05, .445, .485, .465), (.62, .405, .40, .50))): # frames of the canopy
    finish(loft([(y + .05, w, h, .1, z, 2.1), (y - .05, w + .004, h + .004, .1, z, 2.1)], 24), "Frame%d" % i, DARK, 0)
finish(loft([(.62, .38, .37, .1, .50, 2.1), (-.6, .40, .33, .1, .46, 2.2), (-2.2, .36, .25, .1, .40, 2.3), (-4.0, .24, .14, .1, .28, 2.3), (-5.4, .10, .05, .05, .16, 2.2)], 24), "Spine", HULL, .008)
finish(loft([(5.9, .10, .05, .10, -.22, 2.4), (5.2, .24, .05, .13, -.26, 2.6), (4.2, .26, .05, .13, -.30, 2.8), (3.7, .16, .05, .06, -.32, 2.8)], 16), "Chin", DARK, .008)
# small things that catch the eye: probe, blades, vents, tail boom
finish(loft([(8.75, .008, .008, .008, -.14, 2), (7.65, .022, .022, .022, -.14, 2)], 8), "Probe", METAL, 0)
finish(boxes([((0, -1.6, .80), (.025, .34, .22)), ((0, 2.0, -.44), (.025, .30, .18)), ((.0, -3.4, .52), (.02, .22, .16))]), "Blades", DARK, .006, smooth=False)
finish(boxes([((s * .62, -1.9 - k * .16, .435), (.34, .07, .03)) for s in (-1, 1) for k in range(5)] + [((s * .60, 3.35 - k * .12, .305), (.02, .05, .08)) for s in (-1, 1) for k in range(4)]), "Vents", DARK, 0, smooth=False)
finish(loft([(-6.3, .10, .10, .10, .03, 2), (-7.2, .075, .075, .075, .03, 2), (-7.45, .03, .03, .03, .03, 2)], 12), "Boom", DARK, .004)
for s, n in ((-1, "L"), (1, "R")):
    nx = s * 1.42
    # intake with a sharp slanted lip, engine housing
    finish(loft([(2.75, .30, .02, .34, .28, 5), (2.1, .40, .36, .38, -.02, 5), (1.2, .46, .42, .42, -.02, 4.5), (-1.0, .52, .46, .46, -.02, 3.0), (-3.4, .52, .49, .49, 0, 2.3), (-5.0, .47, .47, .47, .02, 2), (-5.35, .455, .455, .455, .02, 2)], 32, nx), "Nacelle" + n, HULL, .012)
    finish(loft([(2.14, .345, .30, .32, -.02, 5), (2.02, .345, .30, .32, -.02, 5)], 24, nx), "Intake" + n, RUBBER, 0)
    # the nozzle: petals outside, a deep throat inside, and the fire at the bottom of it
    finish(turned([(-5.30, .47, 0), (-5.42, .465, 0), (-5.44, .445, 1), (-5.95, .425, 1), (-6.52, .345, 1), (-6.54, .325, 1), (-6.42, .325, 1), (-5.9, .385, 1), (-5.45, .33, 0), (-5.0, .31, 0)], 64, nx, .02, .016), "Nozzle" + n, BURNT, 0)
    finish(turned([(-5.24, .485, 0), (-5.27, .492, 0), (-5.36, .492, 0), (-5.39, .47, 0)], 48, nx, .02), "Collar" + n, METAL, 0)
    finish(loft([(-5.0, .335, .335, .335, .02, 2), (-5.02, .335, .335, .335, .02, 2)], 32, nx), "Glow" + n, GLOW, 0)
    # swing wing, pivots at the root; small fixed glove hides the joint
    piv = (s * 1.75, -.9, .02)
    finish(wing([(s * 1.5, -.72, 3.24, .16, .02), (s * 3.2, -1.09, 2.28, .115, .04), (s * 5.6, -1.72, 1.34, .065, .10), (s * 6.5, -2.03, .80, .038, .14)]), "Wing" + n, HULL, .005, origin=piv)
    # flap and aileron, a finger's width behind the wing
    finish(wing([(s * 1.75, -2.60, .52, .045, .012), (s * 3.98, -2.54, .40, .036, .05)]), "WingFlap" + n, HULL, .004, origin=piv)
    finish(wing([(s * 4.05, -2.54, .40, .036, .052), (s * 6.2, -2.53, .24, .022, .125)]), "WingAileron" + n, HULL, .004, origin=piv)
    finish(wing([(s * 6.46, -2.1, 1.2, .05, .135), (s * 6.60, -2.32, .92, .045, .32), (s * 6.68, -2.6, .55, .03, .60)]), "Tip" + n, ACC, .005, origin=piv)
    finish(loft([(-1.62, .028, .028, .028, .145, 2), (-1.86, .035, .035, .035, .145, 2)], 10, s * 6.55), "TipLamp" + n, LAMP_G if s > 0 else LAMP_R, 0, origin=piv)
    for k, (x, y, z) in enumerate(((2.7, -2.45, -.055), (4.7, -2.45, .0))): # housings of the flap hinges
        finish(loft([(y + .55, .02, .02, .02, z, 2), (y + .2, .055, .04, .07, z, 2), (y - .25, .05, .03, .06, z, 2), (y - .62, .012, .012, .012, z + .01, 2)], 10, s * x), "WingHinge%d%s" % (k, n), HULL, 0, origin=piv)
    for k, (x, y, z) in enumerate(((3.25, -.55, -.30), (4.55, -.95, -.24))): # missiles under the wing
        finish(loft([(y + 1.55, .008, .008, .008, z, 2), (y + 1.35, .05, .05, .05, z, 2), (y + 1.05, .078, .078, .078, z, 2), (y - 1.35, .078, .078, .078, z, 2), (y - 1.42, .06, .06, .06, z, 2)], 14, s * x), "WingMissile%d%s" % (k, n), WHITE, 0, origin=piv)
        fins = [((s * x, y - 1.2, z), (.42, .24, .012)), ((s * x, y - 1.2, z), (.012, .24, .42)), ((s * x, y + .85, z), (.30, .14, .012)), ((s * x, y + .85, z), (.012, .14, .30))]
        finish(boxes(fins + [((s * x, y, z + .15), (.045, 1.3, .18)), ((s * x, y + .2, z), (.165, .05, .165))]), "WingRail%d%s" % (k, n), DARK, .004, smooth=False, origin=piv)
    finish(wing([(s * .72, 1.9, 5.4, .16, .06), (s * 1.5, .5, 3.6, .20, .06), (s * 1.95, -.2, 2.5, .20, .04), (s * 2.35, -.8, 1.5, .18, .02)]), "Glove" + n, HULL, .008)
    f = finish(wing([(.2, -4.3, 2.3, .10, 0), (1.3, -4.95, 1.55, .07, 0), (2.05, -5.5, .92, .035, 0)], True), "Fin" + n, HULL, .005)
    f.location = (nx, 0, .1); f.rotation_euler = (0, s * .42, 0)
    f = finish(wing([(.55, -5.72, .34, .036, 0), (1.62, -6.02, .26, .024, 0)], True), "FinRudder" + n, HULL, .003)
    f.location = (nx, 0, .1); f.rotation_euler = (0, s * .42, 0)
    f = finish(wing([(1.7, -5.36, 1.26, .058, 0), (2.09, -5.53, .90, .038, 0)], True), "FinTip" + n, ACC, .004)
    f.location = (nx, 0, .1); f.rotation_euler = (0, s * .42, 0)
    f = finish(wing([(.3, -3.6, 1.5, .05, 0), (.85, -4.0, .9, .03, 0)], True), "Keel" + n, HULL, .004)
    f.location = (nx, 0, -.15); f.rotation_euler = (0, math.pi - s * .35, 0)
    finish(wing([(s * 1.8, -4.95, 1.8, .08, 0), (s * 3.3, -5.65, .80, .035, -.03)]), "Stab" + n, HULL, .005)
    # cannon under each glove
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=.07, radius2=.055, depth=2.6)
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 2, 3, "X")); bmesh.ops.translate(bm, verts=bm.verts, vec=(s * 1.98, 1.1, -.16))
    finish(bm, "Gun" + n, METAL, 0)
    # landing gear: a strut, a wheel, and an open door
    bm = boxes([((s * 1.35, -2.4, -.62), (.09, .11, .62)), ((s * 1.35, -2.1, -.62), (.05, .5, .05)), ((s * 1.62, -2.4, -.52), (.025, .9, .36))])
    finish(bm, "Gear" + n, METAL, .008, smooth=False)
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=.27, radius2=.27, depth=.17)
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 2, 3, "Y")); bmesh.ops.translate(bm, verts=bm.verts, vec=(s * 1.35, -2.4, -.71))
    finish(bm, "GearWheel" + n, RUBBER, .03)
finish(boxes([((0, 4.0, -.60), (.07, .09, .62)), ((0, 4.3, -.55), (.045, .5, .045)), ((.2, 4.0, -.48), (.02, .8, .3))]), "GearN", METAL, .008, smooth=False)
bm = bmesh.new()
for x in (-.09, .09):
    r = bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=.2, radius2=.2, depth=.09)
    bmesh.ops.rotate(bm, verts=r["verts"], matrix=Matrix.Rotation(math.pi / 2, 3, "Y")); bmesh.ops.translate(bm, verts=r["verts"], vec=(x, 4.0, -.78))
finish(bm, "GearWheelN", RUBBER, .015)
# fewer, larger parts draw faster: join what moves together and is made of the same thing
for n in "LR":
    for into, parts in (("Wing", ["WingFlap", "WingAileron", "WingHinge0", "WingHinge1"]), ("WingMissile0", ["WingMissile1"]), ("WingRail0", ["WingRail1"]),
                        ("Fin", ["FinRudder", "Keel"]), ("Nacelle", ["Glove", "Stab"])):
        objs = [bpy.data.objects[p + n] for p in [into] + parts if p + n in bpy.data.objects]
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs: o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.join()
objs = [bpy.data.objects[p] for p in ("Frame0", "Frame1", "Blades", "Vents", "Boom", "Chin")]
bpy.ops.object.select_all(action="DESELECT")
for o in objs: o.select_set(True)
bpy.context.view_layer.objects.active = objs[-1]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
print("SHIP_OK", OUT, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"))
