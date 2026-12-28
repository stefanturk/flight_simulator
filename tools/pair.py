"""Stacks two or more pictures at 1280 wide: python3 tools/pair.py out.jpg a.png b.jpg ..."""
import sys
from PIL import Image
ims=[Image.open(p).convert("RGB").resize((1280,720)) for p in sys.argv[2:]]
s=Image.new("RGB",(1280,720*len(ims)))
for i,m in enumerate(ims): s.paste(m,(0,720*i))
s.save(sys.argv[1],quality=88)
