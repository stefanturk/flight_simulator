# The walking machine and the Hammer, for the story. Run: blender -b --python tools/build_giants.py
# Metres. Forward is +Y here, which is -Z in the game.
import bpy, bmesh, math, os
from mathutils import Vector, Matrix
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "units")
bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)

def put(bm, name, m, bevel=0.0, smooth=False, parent=None, seg=1):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.materials.append(mat(m))
    if bevel > 0:
        b = ob.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = seg; b.limit_method = "ANGLE"; b.angle_limit = math.radians(28)
    if smooth:
        for p in me.polygons: p.use_smooth = True
    if parent: ob.parent = parent
    return ob

def loft(bm, rows):
    """rows: (y, half width, bottom, top, cut corner, x shift)"""
    rings = []
    for r in rows:
        y, w, b, t, c = r[:5]
        x = r[5] if len(r) > 5 else 0.0
        pts = [(w - c, t), (w, t - c), (w, b + c), (w - c, b), (-w + c, b), (-w, b + c), (-w, t - c), (-w + c, t)]
        rings.append([bm.verts.new((x + p[0], y, p[1])) for p in pts])
    for a, b in zip(rings, rings[1:]):
        for i in range(8): bm.faces.new((a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]))
    bm.faces.new(rings[0]); bm.faces.new(rings[-1])

def box(bm, at, size, turn=None):
    m = Matrix.Translation(at) @ (turn.to_4x4() if turn else Matrix.Identity(4)) @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)

def tube(bm, a, b, r0, r1, n=20):
    a, b = Vector(a), Vector(b)
    d = b - a
    q = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r0, radius2=r1, depth=d.length, matrix=Matrix.Translation((a + b) / 2) @ q)

def group(name, *obs):
    """several pieces become one object with several materials"""
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1: bpy.ops.object.join()
    obs[0].name = name
    obs[0].data.name = name
    return obs[0]

def save(path, obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, path), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    for o in obs: bpy.data.objects.remove(o)

# ------------------------------------------------------------- the walker
bm = bmesh.new()
loft(bm, [(-62, 14, -4, 18, 5), (-54, 24, -13, 24, 7), (-20, 31, -19, 27, 9), (18, 32, -20, 27, 9), (44, 25, -15, 23, 8), (58, 14, -6, 15, 5)])
hull = put(bm, "a", "Hull", 1.4)
bm = bmesh.new()
loft(bm, [(-52, 7, 22, 36, 3), (-40, 11, 22, 45, 4), (-8, 12, 24, 47, 4), (14, 8, 24, 36, 3), (34, 5, 20, 29, 2)])  # the hump on its back
for s in (-1, 1):
    loft(bm, [(-44, 5, -8, 10, 2, s * 31), (-26, 9, -11, 15, 3, s * 34), (26, 9, -11, 15, 3, s * 34), (42, 5, -8, 10, 2, s * 31)])  # shoulders
    for y in (-34, 34):
        tube(bm, (s * 24, y, -6), (s * 48, y, -6), 14, 12, 24)  # hips
    for i in range(5): box(bm, (s * 15.5, -44 + i * 7, 33), (3, 3.4, 16), Matrix.Rotation(s * 0.32, 3, "Y"))
    tube(bm, (s * 9, -62, 6), (s * 9, -76, 8), 5.2, 6.4, 18)
for i in range(6): box(bm, (0, -38 + i * 14, -22), (20 - abs(i - 2.5) * 3, 8, 7))
for x, y, h in ((9, 30, 24), (-12, 24, 16), (4, 8, 30), (-6, 2, 20)): tube(bm, (x, y, 24), (x, y, 26 + h), 0.6, 0.25, 6)
more = put(bm, "b", "Plate", 0.8)
bm = bmesh.new()
for s in (-1, 1):
    tube(bm, (s * 9, -75.6, 8), (s * 9, -76.6, 8.1), 5.4, 5.4, 18)
    for i in range(4): box(bm, (s * 32.6, -9 + i * 7, 20), (1.2, 4.5, 1.4), Matrix.Rotation(-s * 0.5, 3, "Y"))
box(bm, (0, -21, 47.4), (9, 26, 0.7))
hot = put(bm, "c", "Glow")
body = group("Body", hull, more, hot)
bm = bmesh.new()
loft(bm, [(-10, 8, -8, 7, 3), (4, 15, -13, 11, 5), (24, 14, -12, 9, 5), (38, 9, -8, 3, 3)])
for s in (-1, 1):
    loft(bm, [(2, 3, -4, 12, 1, s * 15), (20, 4, -6, 14, 1.4, s * 16), (44, 2, -3, 6, 0.8, s * 13)])
    tube(bm, (s * 8, 20, -14), (s * 8, 52, -14), 1.7, 1.3, 12)
tube(bm, (0, 34, -2), (0, 42, -3), 8.6, 7.6, 32)
h1 = put(bm, "a", "Hull", 0.8)
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=14, radius=6.4, matrix=Matrix.Translation((0, 40, -3)))
h2 = put(bm, "b", "Glow", smooth=True)
head = group("Head", h1, h2)
def limb(name, long, w0, w1, extra):
    bm = bmesh.new()  # hangs down from the joint: z runs from 0 to -long
    rings = []
    for z, w, d in ((4, w0 * 0.7, w0 * 0.75), (-6, w0, w0 * 1.15), (-long * 0.45, (w0 + w1) * 0.5, (w0 + w1) * 0.62), (-long + 6, w1, w1 * 1.1), (-long - 2, w1 * 0.7, w1 * 0.8)):
        c = w * 0.35
        rings.append([bm.verts.new((x, y, z)) for x, y in ((w - c, d), (w, d - c), (w, -d + c), (w - c, -d), (-w + c, -d), (-w, -d + c), (-w, d - c), (-w + c, d))])
    for a, b in zip(rings, rings[1:]):
        for i in range(8): bm.faces.new((a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]))
    bm.faces.new(rings[0]); bm.faces.new(rings[-1])
    p = put(bm, "a", "Hull", 0.8)
    bm = bmesh.new()
    for s in (-1, 1):
        tube(bm, (s * w0 * 0.75, -w0 * 1.25, -long * 0.12), (s * w1 * 0.7, -w1 * 1.2, -long * 0.62), 1.9, 1.9, 12)
        tube(bm, (s * w1 * 0.7, -w1 * 1.2, -long * 0.55), (s * w1 * 0.7, -w1 * 1.05, -long * 0.88), 1.1, 1.1, 10)
    for i in range(extra): box(bm, (0, (w0 + (w1 - w0) * i / extra) * 1.12, -long * (0.16 + 0.68 * i / extra)), (w0 * 1.25, 2.4, long * 0.07))
    q = put(bm, "b", "Plate", 0.4)
    return group(name, p, q)
thigh = limb("Thigh", 96, 9.5, 8, 5)
shin = limb("Shin", 116, 8.5, 6, 6)
bm = bmesh.new()
tube(bm, (-13, 0, 0), (13, 0, 0), 12.5, 12.5, 28)
tube(bm, (-15, 0, 0), (15, 0, 0), 7, 7, 20)
knee = group("Knee", put(bm, "a", "Plate", 0.9))
bm = bmesh.new()
tube(bm, (0, 0, 0), (0, 0, 12), 17, 8.5, 20)
for i in range(4):
    t = Matrix.Rotation(math.pi / 4 + i * math.pi / 2, 3, "Z")
    box(bm, t @ Vector((0, 19, 3.4)), (10, 20, 7), t)
    box(bm, t @ Vector((0, 31, 1.6)), (7.5, 9, 4), t)
foot = group("Foot", put(bm, "a", "Hull", 0.9))
save("walker.glb", [body, head, thigh, shin, knee, foot])

# ------------------------------------------------------------- the Hammer: a gun barrel 1600 m long, muzzle toward +Y
L0, L1, BORE = -760.0, 840.0, 60.0
def ring(bm, y0, y1, r0, r1, n=48, inner=None):
    """a stepped sleeve round the bore"""
    inner = inner or BORE + 1.0
    def circ(y, r): return [bm.verts.new((math.cos(2 * math.pi * i / n) * r, y, math.sin(2 * math.pi * i / n) * r)) for i in range(n)]
    c = [circ(y0, inner), circ(y0, r0), circ(y1, r1), circ(y1, inner)]
    for a, b in zip(c, c[1:]):
        for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
bm = bmesh.new()
for y0, y1, r0, r1 in ((-760, -640, 130, 170), (-640, -300, 170, 170), (-300, -270, 170, 128), (-270, 560, 118, 100), (560, 600, 100, 126), (600, 800, 126, 118), (800, 840, 118, 86)): ring(bm, y0, y1, r0, r1)
h1 = put(bm, "a", "Hull", 3.0)
bm = bmesh.new()
for i in range(11):
    y = -230 + i * 70
    ring(bm, y, y + 22, 136 - i * 1.6, 136 - i * 1.6, 40, 96)
for i in range(3):  # three great rails down its length, and the back block
    t = Matrix.Rotation(2 * math.pi * i / 3 + math.pi / 2, 3, "Y")
    box(bm, t @ Vector((150, 120, 0)), (46, 900, 26), t)
    box(bm, t @ Vector((196, -470, 0)), (110, 300, 64), t)
    box(bm, t @ Vector((236, -470, 0)), (60, 380, 34), t)
    for k in range(9): box(bm, t @ Vector((176, -290 + k * 100, 0)), (16, 40, 40), t)
    for k in range(2):
        u = Matrix.Rotation(2 * math.pi * (i + 0.5) / 3 + math.pi / 2 + (k - 0.5) * 0.35, 3, "Y")
        a, b = u @ Vector((160, -660, 0)), u @ Vector((160, 540, 0))
        tube(bm, a, b, 7, 7, 10)
h2 = put(bm, "b", "Plate", 1.6)
bm = bmesh.new()
for i in range(11):
    y = -230 + i * 70
    ring(bm, y + 7, y + 15, 139 - i * 1.6, 139 - i * 1.6, 40, 100)
ring(bm, 834, 843, 74, 72, 48)
h3 = put(bm, "c", "Glow")
bm = bmesh.new()  # the bore, seen from inside
n = 48
rows = [[bm.verts.new((math.cos(2 * math.pi * i / n) * BORE, L0 + 1 + (L1 - L0 - 2) * k / 40, math.sin(2 * math.pi * i / n) * BORE)) for i in range(n)] for k in range(41)]
fs = []
for a, b in zip(rows, rows[1:]):
    for i in range(n): fs.append(bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])))
me = bpy.data.meshes.new("Bore")
bm.normal_update()
if fs[0].normal.dot(fs[0].calc_center_median() * Vector((1, 0, 1)).length if False else Vector((fs[0].calc_center_median().x, 0, fs[0].calc_center_median().z))) > 0:
    for f in fs: f.normal_flip()
bm.to_mesh(me); bm.free()
bore = bpy.data.objects.new("Bore", me); bpy.context.collection.objects.link(bore); me.materials.append(mat("Inner"))
for p in me.polygons: p.use_smooth = True
barrel = group("Barrel", h1, h2, h3)
save("hammer.glb", [barrel, bore])
print("done")
