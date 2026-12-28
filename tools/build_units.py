"""Builds everything that fights: fighter, bomber, tank, launcher, artillery, gunboat, submarine.
Run: blender -b --factory-startup -P tools/build_units.py
Each file has a Base, and often a Turret and Barrel that pivot at their own origin."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from blend_kit import *

def box(c, s, m, bevel=.05, taper=1.0, rot=None):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        k = taper if v.co.z > 0 else 1
        v.co = Vector((v.co.x * s[0] * k, v.co.y * s[1] * k, v.co.z * s[2]))
    if rot: bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.radians(rot[1]), 3, rot[0]))
    bmesh.ops.translate(bm, verts=bm.verts, vec=c)
    return finish(bm, "p", m, bevel, smooth=False)

def tube(a, b, r0, r1, m, n=16, bevel=0):
    a, b = Vector(a), Vector(b); d = b - a
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r0, radius2=r1, depth=d.length)
    bm.transform(d.to_track_quat("Z", "Y").to_matrix().to_4x4()); bmesh.ops.translate(bm, verts=bm.verts, vec=(a + b) / 2)
    return finish(bm, "p", m, bevel)

def part(name, objs, origin=(0, 0, 0)):
    """Joins pieces into one object, so each part is one draw per paint."""
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world); o.modifiers.clear(); o.data = me; o.matrix_world = Matrix()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    o = objs[0]; o.name = name; o.data.transform(Matrix.Translation(-Vector(origin))); o.location = origin
    return o

def save(name):
    out = os.path.join(ROOT, "assets", "units"); os.makedirs(out, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", export_apply=True, export_yup=True)
    print("UNIT_OK", name, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"))
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)

# ---- fighter: a hooked crescent, wings swept forward past the nose
P = [finish(loft([(5.4, .04, .03, .03, 0, 2), (4.2, .34, .20, .18, .02, 2.2), (2.2, .78, .46, .34, .06, 2.4), (-.4, 1.05, .58, .42, .06, 2.6), (-3.0, .95, .46, .38, .04, 3), (-4.8, .62, .24, .24, .04, 4)], 26), "p", HULL, .012),
     finish(loft([(3.3, .05, .04, .05, .30, 2), (2.3, .30, .26, .1, .40, 2.2), (.6, .42, .34, .1, .54, 2.2), (-1.6, .16, .10, .1, .56, 2)], 18), "p", GLASS, 0),
     finish(loft([(-4.7, .56, .20, .20, .04, 5), (-5.3, .48, .15, .15, .04, 5)], 20), "p", DARK, .01),
     finish(loft([(-5.31, .42, .10, .10, .04, 5), (-5.34, .42, .10, .10, .04, 5)], 20), "p", GLOW, 0)]
for s in (-1, 1):
    P.append(finish(wing([(s * .7, -1.6, 4.4, .30, .04), (s * 2.6, -1.5, 3.0, .22, -.10), (s * 4.6, .1, 2.1, .14, -.42), (s * 5.7, 2.2, 1.5, .09, -.72), (s * 6.0, 4.3, .5, .04, -.86)]), "p", HULL, .008))
    P.append(finish(wing([(s * 5.75, 2.5, 1.5, .11, -.73), (s * 6.03, 4.4, .55, .06, -.86)]), "p", ACC, .004))
    f = finish(wing([(0, -3.4, 2.3, .10, 0), (1.5, -4.7, 1.0, .05, 0), (2.0, -5.5, .4, .03, 0)], True), "p", HULL, .005); f.location = (s * .75, 0, .2); f.rotation_euler = (0, s * .75, 0); bpy.context.view_layer.update(); P.append(f)
    P.append(tube((s * 1.5, .3, -.24), (s * 1.5, 2.9, -.24), .08, .06, METAL, 12))
    P.append(finish(loft([(.7, .12, .1, .1, -.05, 4), (-3.4, .22, .16, .16, -.02, 4), (-4.4, .16, .1, .1, 0, 4)], 14, s * 1.28), "p", DARK, .01))
part("Base", P); save("fighter")

# ---- heavy: a slow, thick flying wing with a top turret
P = [finish(loft([(9.0, .2, .12, .10, 0, 2.2), (6.8, 1.5, .7, .5, .05, 2.4), (2.5, 2.5, 1.25, .9, .1, 2.6), (-3.5, 2.6, 1.2, .9, .1, 3), (-8.0, 1.7, .6, .5, .1, 3.4)], 28), "p", HULL, .02),
     finish(loft([(7.0, .4, .16, .1, .50, 2.2), (5.4, .8, .42, .1, .72, 2.2), (3.4, .5, .2, .1, 1.1, 2)], 18), "p", GLASS, 0)]
for s in (-1, 1):
    P.append(finish(wing([(s * 1.8, -1.0, 11.0, 1.1, .05), (s * 6.5, -3.4, 7.4, .7, .1), (s * 12.5, -6.6, 3.6, .3, .5), (s * 14.0, -8.0, 1.4, .12, 1.0)]), "p", HULL, .015))
    P.append(finish(wing([(s * 12.4, -8.0, 1.3, .20, .5), (s * 14.0, -8.6, .9, .10, 1.0)]), "p", ACC, .01))
    for x in (4.0, 6.3):
        P.append(finish(loft([(1.6, .62, .4, .4, .32, 4), (-4.0, .74, .56, .5, .36, 3), (-7.6, .6, .4, .4, .3, 2.4)], 20, s * x), "p", HULL, .02))
        P.append(finish(loft([(1.66, .5, .3, .3, .32, 4), (1.6, .5, .3, .3, .32, 4)], 16, s * x), "p", DARK, 0))
        P.append(finish(loft([(-7.6, .56, .38, .38, .3, 2.4), (-8.3, .46, .3, .3, .3, 2.4)], 16, s * x), "p", METAL, .01))
        P.append(finish(loft([(-8.31, .4, .25, .25, .3, 2.4), (-8.34, .4, .25, .25, .3, 2.4)], 16, s * x), "p", GLOW, 0))
part("Base", P)
part("Turret", [finish(loft([(1.1, .5, .3, .1, 1.55, 2.6), (0, 1.0, .62, .2, 1.45, 2.6), (-1.2, .6, .4, .2, 1.5, 2.4)], 18), "p", DARK, .02)], (0, -1.2, 1.45) if False else (0, 0, 1.45))
part("Barrel", [tube((s * .35, .6, 1.72), (s * .35, 2.9, 1.72), .10, .07, METAL, 10) for s in (-1, 1)], (0, 0, 1.72)); save("heavy")

# ---- tank: low wedge on four track pods
P = [box((0, 0, 1.25), (3.0, 7.2, .8), HULL, .10, .86), box((0, 3.5, 1.05), (2.7, 1.6, .5), HULL, .08, .8, ("X", -16)), box((0, -3.3, 1.72), (2.0, 1.3, .22), DARK, .04)]
for s in (-1, 1):
    for y in (2.2, -2.2):
        P.append(finish(loft([(y + 2.0, .36, .15, .30, .62, 4), (y + 1.4, .40, .52, .58, .62, 4), (y - 1.4, .40, .52, .58, .62, 4), (y - 2.0, .36, .15, .30, .62, 4)], 20, s * 1.75), "p", DARK, .03))
        P.append(box((s * 1.78, y, 1.24), (.98, 3.5, .16), HULL, .04, .92))
        for k in (-1.2, -.4, .4, 1.2): P.append(tube((s * 2.12, y + k, .52), (s * 2.22, y + k, .52), .33, .30, METAL, 12))
    P.append(box((s * .75, -3.72, 1.35), (.5, .1, .22), GLOW, .01))
part("Base", P)
part("Turret", [finish(loft([(1.9, .55, .22, .1, 1.95, 3), (.9, 1.1, .5, .3, 1.98, 3.4), (-1.0, 1.2, .55, .3, 1.98, 3.4), (-2.1, .7, .35, .2, 1.95, 3)], 24), "p", HULL, .03), box((.62, -.5, 2.55), (.5, .7, .2), DARK, .04), box((0, -.2, 2.60), (.3, .3, .3), GLASS, .03),
    box((-.95, .2, 2.4), (.35, 1.4, .3), ACC, .03)], (0, -.2, 1.75))
part("Barrel", [tube((0, 1.2, 2.05), (0, 6.2, 2.05), .16, .11, METAL, 18), tube((0, 5.6, 2.05), (0, 6.4, 2.05), .19, .19, DARK, 18), tube((0, 1.2, 2.05), (0, 2.6, 2.05), .26, .21, HULL, 18)], (0, 1.0, 2.05)); save("tank")

# ---- launcher: anti-air missiles, four tubes on a turning cradle
P = [box((0, 0, .45), (5.4, 5.4, .9), HULL, .12, .8), box((0, 0, 1.05), (2.8, 2.8, .4), DARK, .06, .9)]
for a in range(4):
    c, s = math.cos(a * math.pi / 2 + math.pi / 4), math.sin(a * math.pi / 2 + math.pi / 4)
    P += [tube((c * 3.0, s * 3.0, .7), (c * 4.9, s * 4.9, .12), .22, .16, METAL, 12), box((c * 4.9, s * 4.9, .1), (1.0, 1.0, .2), DARK, .04)]
part("Base", P)
part("Turret", [tube((0, 0, 1.2), (0, 0, 1.8), 1.05, .9, HULL, 28, .03), box((-1.55, 0, 2.3), (.35, 1.4, 1.7), HULL, .06), box((1.55, 0, 2.3), (.35, 1.4, 1.7), HULL, .06), tube((2.3, -.2, 2.0), (2.3, -.2, 3.9), .09, .07, METAL, 10), box((2.3, 0, 4.1), (1.3, .14, .8), DARK, .03)], (0, 0, 1.2))
P = [box((0, .1, 2.7), (2.6, 2.6, 1.5), HULL, .08)]
for x in (-.62, .62):
    for z in (2.35, 3.05): P += [tube((x, -1.7, z), (x, 2.5, z), .33, .33, METAL, 20), tube((x, 2.42, z), (x, 2.55, z), .27, .27, ACC, 20), tube((x, -1.75, z), (x, -1.72, z), .26, .26, GLOW, 16)]
part("Barrel", P, (0, 0, 2.6)); save("launcher")

# ---- artillery: one huge gun
P = [box((0, -.5, .5), (6.4, 9.0, 1.0), HULL, .14, .84), tube((0, 0, 1.0), (0, 0, 1.5), 2.3, 2.1, DARK, 36, .04)]
for s in (-1, 1): P += [box((s * 3.6, -3.6, .35), (1.2, 4.6, .5), DARK, .08, .8, ("Z", s * 22)), box((s * 3.4, 3.4, .35), (1.0, 3.2, .5), DARK, .08, .8, ("Z", s * -22))]
part("Base", P)
part("Turret", [finish(loft([(2.6, 1.2, .8, .3, 2.0, 4), (1.4, 1.9, 1.5, .5, 2.0, 4), (-2.6, 2.0, 1.5, .5, 2.0, 4), (-3.6, 1.2, .9, .4, 2.0, 4)], 26), "p", HULL, .05), box((1.45, -.6, 3.65), (.6, 1.8, .4), DARK, .05), box((-1.4, -.6, 3.6), (.5, .5, .5), GLASS, .04), box((0, -3.65, 2.2), (1.4, .12, .5), GLOW, .02)], (0, 0, 1.5))
part("Barrel", [tube((0, 1.6, 2.6), (0, 6.0, 2.6), .62, .52, HULL, 24, .02), tube((0, 6.0, 2.6), (0, 14.0, 2.6), .36, .28, METAL, 24), tube((0, 13.2, 2.6), (0, 14.8, 2.6), .44, .44, DARK, 24, .02), tube((.7, 1.8, 3.1), (.7, 6.8, 3.1), .16, .16, METAL, 12), tube((-.7, 1.8, 3.1), (-.7, 6.8, 3.1), .16, .16, METAL, 12)], (0, 1.2, 2.6)); save("artillery")

# ---- gunboat: 46 m, knife bow
P = [finish(loft([(24, .06, 3.4, .3, 1.0, 1.6), (19, 1.5, 2.9, 1.8, .8, 1.7), (10, 3.3, 2.3, 2.6, .6, 2.2), (-4, 4.0, 2.0, 2.8, .5, 3), (-18, 3.8, 1.9, 2.3, .5, 4), (-22, 3.4, 1.9, 1.6, .5, 5)], 28), "p", HULL, .04),
     box((0, -2, 3.6), (5.0, 15, 2.4), HULL, .2, .82), box((0, 1.5, 5.9), (3.9, 7, 2.4), HULL, .2, .8), box((0, 4.4, 6.2), (3.2, .9, .6), GLASS, .05), box((0, -1.5, 8.0), (2.2, 3.4, 2.2), HULL, .15, .7),
     tube((0, -1.5, 9), (0, -1.5, 14.0), .22, .10, METAL, 12), box((0, -1.5, 11.4), (3.2, .3, .9), DARK, .05), box((0, -12, 3.0), (3.8, 4.4, 1.0), DARK, .1, .9), box((0, -8.4, 5.2), (1.6, 2.4, 2.4), DARK, .1, .8), box((0, -22.05, .4), (3.4, .1, .5), GLOW, .02)]
for s in (-1, 1): P += [box((s * 3.4, -3, 2.9), (.7, 12, .7), ACC, .06, .8), tube((s * 1.6, -5.5, 4.8), (s * 1.6, -5.5, 6.6), .5, .45, METAL, 14)]
part("Base", P)
part("Turret", [finish(loft([(2.0, .9, .5, .2, 3.5, 4), (.8, 1.6, 1.0, .5, 3.5, 4), (-1.7, 1.5, 1.0, .5, 3.5, 4)], 20), "p", HULL, .04)], (0, 12.0, 3.0) if False else (0, 0, 3.0))
part("Barrel", [tube((s * .45, 1.4, 3.8), (s * .45, 6.2, 3.8), .18, .13, METAL, 14) for s in (-1, 1)], (0, .8, 3.8)); save("gunboat")

# ---- submarine: 62 m, ribbed like a whale
P = [finish(loft([(31, .2, .2, .2, 0, 2), (29, 1.7, 1.6, 1.6, 0, 2), (24, 3.1, 3.0, 3.0, 0, 2.1), (10, 3.8, 3.7, 3.7, 0, 2.2), (-10, 3.7, 3.6, 3.6, 0, 2.2), (-22, 2.4, 2.4, 2.4, .3, 2), (-30, .7, .8, .8, .6, 2)], 32), "p", HULL, .03),
     finish(loft([(12.5, .3, 3.0, 0.1, 3.0, 2.4), (10, 1.0, 3.5, .1, 3.2, 2.6), (3, 1.1, 3.3, .1, 3.2, 2.6), (0, .3, 2.6, .1, 3.0, 2.2)], 22), "p", HULL, .03), tube((0, 7, 6), (0, 7, 9.2), .14, .10, METAL, 10), tube((0, 5, 6), (0, 5, 8.2), .2, .16, METAL, 10)]
for y in range(-14, 24, 4): P.append(finish(loft([(y + .35, 3.86, 3.76, 3.76, 0, 2.2), (y - .35, 3.86, 3.76, 3.76, 0, 2.2)], 32), "p", DARK, .05)) if -10 < y < 12 else None
P = [p for p in P if p]
for s in (-1, 1):
    P += [finish(wing([(s * 2.2, 20, 3.4, .5, .4), (s * 7.4, 18, 1.8, .24, .3)]), "p", ACC, .02), finish(wing([(s * .8, -26, 4.4, .5, .5), (s * 6.2, -28.4, 2.2, .22, .5)]), "p", HULL, .02), box((s * 2.7, 24.2, .9), (.5, 1.6, .5), GLOW, .1)]
    for y in (-2, -5, -8): P.append(tube((s * 1.3, y, 3.1), (s * 1.3, y, 3.75), .7, .7, METAL, 18))
P.append(finish(wing([(1, -26.5, 4.0, .5, 0), (6, -28.8, 2.0, .2, 0)], True), "p", HULL, .02))
P.append(tube((0, -30, .6), (0, -32.2, .6), 1.7, 1.4, DARK, 24)); P.append(tube((0, -32.2, .6), (0, -32.3, .6), 1.2, 1.2, GLOW, 24))
part("Base", P); save("submarine")
