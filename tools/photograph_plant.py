"""Photographs one scanned plant from 48 sides for the game (src/terrain/plants.gdshader).
blender -b --factory-startup --disable-autoexec FILE.blend -P tools/photograph_plant.py -- OBJECT OUT.npz [cell]
Saves colour, coverage, direction, depth and shading of each view. Uses the processor only."""
import bpy, sys, os, math, tempfile
import numpy as np
from mathutils import Matrix, Vector

name, out = sys.argv[sys.argv.index("--") + 1:][:2]
rest = sys.argv[sys.argv.index("--") + 3:]
CELL = int(rest[0]) if rest else 256
AROUND, UPS = 12, (0.0, 25.0, 50.0, 78.0)
s = bpy.context.scene
src = bpy.data.objects[name]
sc = bpy.data.scenes.new("photo")
bpy.context.window.scene = sc
ob = bpy.data.objects.new("plant", src.data)
sc.collection.objects.link(ob)
n = len(src.data.vertices)
co = np.empty(n * 3, np.float32); src.data.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
base, top = co[:, 2].min(), co[:, 2].max()
H = float(top - base)
foot = co[co[:, 2] < base + H * 0.04]
ax = foot[:, :2].mean(0)
r = float(np.quantile(np.hypot(co[:, 0] - ax[0], co[:, 1] - ax[1]), 0.9995))
ob.location = (-ax[0], -ax[1], -base - H / 2)  # middle of the plant at the origin
W, V = 2 * r * 1.02, 2 * math.hypot(H / 2, r) * 1.0
V = max(V, W)
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 40
sc.cycles.use_denoising = False
sc.cycles.use_adaptive_sampling = False
sc.cycles.transparent_max_bounces = 32
sc.cycles.max_bounces = 0
sc.render.use_persistent_data = True
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = CELL
sc.render.resolution_percentage = 100
sc.render.pixel_aspect_x, sc.render.pixel_aspect_y = 1.0, V / W
w = bpy.data.worlds.new("w"); sc.world = w
w.light_settings.distance = H * 0.18
vl = sc.view_layers[0]
for p in ("diffuse_color", "transmission_color", "normal", "position", "ambient_occlusion"):
    setattr(vl, "use_pass_" + p, True)
cd = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", cd); sc.collection.objects.link(cam); sc.camera = cam
cd.type = "ORTHO"; cd.sensor_fit = "VERTICAL"; cd.ortho_scale = V; cd.clip_end = 1000
sc.render.image_settings.media_type = "MULTI_LAYER_IMAGE"
sc.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
sc.render.image_settings.color_depth = "32"
tmp = os.path.join(tempfile.mkdtemp(), "v.exr")
import OpenImageIO as oiio
shots = np.zeros((len(UPS), AROUND, CELL, CELL, 9), np.float32)
for e, up in enumerate(UPS):
    for a in range(AROUND):
        A, E = 2 * math.pi * a / AROUND, math.radians(up)
        g = lambda x, y, z: Vector((x, -z, y))  # game axes to Blender axes
        right = g(math.cos(A), 0, -math.sin(A))
        upv = g(-math.sin(E) * math.sin(A), math.cos(E), -math.sin(E) * math.cos(A))
        back = g(math.cos(E) * math.sin(A), math.sin(E), math.cos(E) * math.cos(A))
        m = Matrix((right, upv, back)).transposed().to_4x4()
        m.translation = back * (V * 2)
        cam.matrix_world = m
        sc.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        f = oiio.ImageInput.open(tmp); chans, parts, i = [], [], 0
        while f.seek_subimage(i, 0):  # each kind of picture is a part of its own
            sp = f.spec(); chans += list(sp.channelnames)
            parts.append(np.asarray(f.read_image(i, 0, 0, sp.nchannels, "float")).reshape(CELL, CELL, sp.nchannels)); i += 1
        f.close(); px = np.concatenate(parts, -1)
        def get(tag, letters):
            return np.stack([px[..., next(i for i, c in enumerate(chans) if tag in c and c.endswith("." + l))] for l in letters], -1)
        al = get("Combined", "A")[..., 0]
        k = np.maximum(al, 1e-3)[..., None]
        col = (get("Diffuse Color", "RGB") + get("Transmission Color", "RGB")) / k
        nn = get("Normal", "XYZ")
        nn = np.stack([nn[..., 0], nn[..., 2], -nn[..., 1]], -1)
        nn /= np.maximum(np.linalg.norm(nn, axis=-1, keepdims=True), 1e-4)
        pos = get("Position", "XYZ")
        hit = np.abs(pos).sum(-1) > 1e-5
        depth = np.where(hit, pos @ np.array(back) / (V / 2), 0)
        ao = get("Ambient Occlusion", "R")[..., 0] / k[..., 0]
        shots[e, a] = np.concatenate([col, al[..., None], nn, depth[..., None], np.clip(ao, 0, 1)[..., None]], -1)
    print("ROW", e, "cover", round(float(shots[e, ..., 3].mean()), 3), "colour", shots[e][shots[e, ..., 3] > 0.5][:, :3].mean(0), flush=True)
np.savez_compressed(out, shots=shots.astype(np.float16), size=np.array([H, W / H, V / H], np.float32))
print("SAVED", name, H, W / H, V / H)
