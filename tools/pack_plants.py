"""Packs the views made by photograph_plant.py into game textures: python3 tools/pack_plants.py NPZ_DIR
assets/plants/NN_color.png: colour, coverage. NN_shape.png: direction (2), depth, shading. sizes.json: proportions."""
import sys, os, json
import numpy as np
from PIL import Image
ORDER = ["fir_a", "fir_b", "fir_c", "sap_a", "sap_b", "isl_1", "isl_2", "small", "jac", "quiver", "bush_1", "bush_2", "bush_3", "bush_4", "fern", "grass"]
os.makedirs("assets/plants", exist_ok=True)
def fill(x, k):  # spreads the values of covered pixels over the empty ones, coarse to fine
    if x.shape[0] == 1: return x / np.maximum(k, 1e-6)
    pool = lambda q: q.reshape(q.shape[0] // 2, 2, q.shape[1] // 2, 2, -1).sum((1, 3))
    low = fill(pool(x), pool(k)).repeat(2, 0).repeat(2, 1)
    w = np.clip(k, 0, 1)
    return np.where(k > 1e-4, x / np.maximum(k, 1e-6), low) * w + low * (1 - w)
sizes = []
for i, n in enumerate(ORDER):
    z = np.load(f"{sys.argv[1]}/{n}.npz"); s = np.nan_to_num(z["shots"].astype(np.float32)); C = s.shape[2]
    col = np.zeros((4 * C, 12 * C, 4), np.float32); shp = np.zeros_like(col)
    for e in range(4):
        for a in range(12):
            v = s[e, a]; k = v[..., 3:4]
            solid = k * (np.abs(v[..., 7:8]) > 1e-6)
            rgb = fill(v[..., :3] * k, k); rest = fill(v[..., 4:9] * solid, solid)
            ao = rest[..., 4]; ao = np.clip(ao, 0, 1)
            m = rest[..., :3]; m = m / np.maximum(np.abs(m).sum(-1, keepdims=True), 1e-5)
            o = m[..., [0, 2]].copy(); low = m[..., 1] < 0  # folded so up is the middle
            sg = np.where(o >= 0, 1.0, -1.0); o[low] = ((1 - np.abs(o[..., ::-1])) * sg)[low]
            sl = np.s_[e * C:(e + 1) * C, a * C:(a + 1) * C]
            col[sl][..., :3] = np.clip(rgb, 0, 1) ** (1 / 2.2); col[sl][..., 3] = k[..., 0]
            shp[sl] = np.concatenate([o * 0.5 + 0.5, rest[..., 3:4] * 0.5 + 0.5, ao[..., None]], -1)
    for t, x in (("color", col), ("shape", shp)): Image.fromarray((np.clip(x, 0, 1) * 255 + 0.5).astype("u1")).save(f"assets/plants/{i:02d}_{t}.png")
    sizes.append([round(float(q), 4) for q in z["size"]])
json.dump({"names": ORDER, "size": sizes}, open("assets/plants/sizes.json", "w"))
print(sizes)
