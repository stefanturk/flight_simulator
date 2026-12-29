# Puts pictures from shots/ under each other: python3 tools/sheet.py out.png name name ...
import sys
from PIL import Image
names=sys.argv[2:]
o=Image.new('RGB',(1280,720*len(names)))
for i,n in enumerate(names): o.paste(Image.open(f'shots/{n}.png').convert('RGB').resize((1280,720)),(0,720*i))
o.save(sys.argv[1])
