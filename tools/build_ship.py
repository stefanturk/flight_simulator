"""Builds the player ship. Run: blender -b --factory-startup -P tools/build_ship.py
Blender +Y is the nose (becomes -Z in Godot), +Z is up. Metres."""
import bpy, bmesh, math, os
from mathutils import Vector
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "ship", "ship.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, col, metal, rough, emit=None, alpha=1.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Metallic"].default_value = metal; b.inputs["Roughness"].default_value = rough
    if emit: b.inputs["Emission Color"].default_value = (*emit, 1); b.inputs["Emission Strength"].default_value = 1.0
    return m
HULL = mat("Hull", (.62, .64, .66), .35, .42); DARK = mat("Dark", (.05, .055, .06), .5, .5)
ACC = mat("Accent", (.75, .16, .03), .2, .4); METAL = mat("Metal", (.42, .39, .36), 1, .35)
GLASS = mat("Glass", (.015, .02, .03), .6, .05); GLOW = mat("Glow", (.1, .3, .6), 0, .5, (.3, .7, 1))

def finish(bm, name, m, bevel=.02, sub=0, smooth=True, origin=None, mirror=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(m)
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    if origin:
        me.transform(__import__("mathutils").Matrix.Translation(-Vector(origin))); o.location = origin
    if sub:
        s = o.modifiers.new("s", "SUBSURF"); s.levels = s.render_levels = sub
    if bevel:
        b = o.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = 2; b.limit_method = "ANGLE"; b.angle_limit = math.radians(35)
    if smooth:
        for p in me.polygons: p.use_smooth = True
        w = o.modifiers.new("w", "WEIGHTED_NORMAL"); w.keep_sharp = True
    return o

def loft(secs, n=20, cx=0.0):
    """secs: (y, half width, half height up, half height down, z, exponent)"""
    bm = bmesh.new(); rings = []
    for y, w, hu, hd, z, e in secs:
        r = []
        for i in range(n):
            a = 2 * math.pi * i / n; c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** (2 / e), c) * w; h = math.copysign(abs(s) ** (2 / e), s) * (hu if s > 0 else hd)
            r.append(bm.verts.new((cx + x, y, z + h)))
        rings.append(r)
    for a, b in zip(rings, rings[1:]):
        for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rings[0]); bm.faces.new(list(reversed(rings[-1])))
    return bm

def wing(secs, vertical=False):
    """secs: (span, y centre, chord, thickness, height). Diamond-ish airfoil."""
    prof = [(.5, 0), (.3, .55), (0, 1), (-.3, .7), (-.5, .06), (-.5, -.06), (-.3, -.35), (0, -.5), (.3, -.3)]
    bm = bmesh.new(); rings = []
    for sp, y, ch, th, h in secs:
        r = []
        for py, pz in prof:
            t = pz * th
            r.append(bm.verts.new((t, y + py * ch, sp) if vertical else (sp, y + py * ch, h + t)))
        rings.append(r)
    n = len(prof)
    for a, b in zip(rings, rings[1:]):
        for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rings[0]); bm.faces.new(list(reversed(rings[-1])))
    return bm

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
