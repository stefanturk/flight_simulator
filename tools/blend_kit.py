"""Shared shapes and paints for the Blender scripts.
Blender +Y is the nose (becomes -Z in Godot), +Z is up. Metres."""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix
bpy.ops.wm.read_factory_settings(use_empty=True)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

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

