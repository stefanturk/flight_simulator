"""Puts small test pictures on one sheet: python3 tools/sheet.py out.jpg a.jpg b.jpg ..."""
import sys
from PIL import Image
ims=[Image.open(p).convert("RGB") for p in sys.argv[2:]]
w,h=ims[0].size; cols=2; rows=-(-len(ims)//cols)
s=Image.new("RGB",(w*cols,h*rows))
for i,m in enumerate(ims): s.paste(m,(i%cols*w,i//cols*h))
s.save(sys.argv[1],quality=88)
