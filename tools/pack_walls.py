"""Packs scanned walls, roofs and street surfaces for the town shader.
Run: python3 -I tools/pack_walls.py <folder with one folder per scan: diff.jpg, nor.jpg, arm.jpg or rough.jpg>
NN_color.png = colour and roughness. NN_shape.png = slope x, slope y, shade."""
import os, site, sys
sys.path.append(site.getusersitepackages())
import numpy as np
from PIL import Image

SCANS = ["painted_plaster_wall", "concrete_wall_008", "rectangular_facade_tiles", "corrugated_iron_02", "clay_roof_tiles_02",
         "grey_roof_01", "gravel_concrete_03", "clean_asphalt", "rectangular_paving"]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "walls")
os.makedirs(OUT, exist_ok=True)
means = []
for i, n in enumerate(SCANS):
    def img(k, mode="RGB"):
        return np.asarray(Image.open(os.path.join(sys.argv[1], n, k + ".jpg")).convert(mode).resize((1024, 1024), Image.LANCZOS))
    c, nor = img("diff"), img("nor")
    if os.path.exists(os.path.join(sys.argv[1], n, "arm.jpg")):
        arm = img("arm"); ao, rough = arm[..., 0], arm[..., 1]
    else:
        rough = img("rough", "L"); ao = np.full_like(rough, 255)
    lin = ((c / 255.0) ** 2.2).reshape(-1, 3).mean(0)
    means.append(tuple(round(float(x), 3) for x in lin))
    Image.fromarray(np.dstack([c, rough])).save(os.path.join(OUT, "%02d_color.png" % i))
    Image.fromarray(np.dstack([nor[..., 0], nor[..., 1], ao])).save(os.path.join(OUT, "%02d_shape.png" % i))
print("mean colours, linear:", means)
with open(os.path.join(OUT, "SOURCES.md"), "w") as f:
    f.write("# Walls, roofs and streets\nAll from Poly Haven, license CC0. Packed by tools/pack_walls.py.\n")
    f.writelines("- %02d https://polyhaven.com/a/%s\n" % (i, n) for i, n in enumerate(SCANS))
