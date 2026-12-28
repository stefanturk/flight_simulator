"""Joins up to four test pictures into one sheet: python3 tools/joined.py name name ...  -> shots/sheet.jpg"""
import sys
from PIL import Image
s=Image.new("RGB",(1920,1080))
for i,x in enumerate(sys.argv[1:5]): s.paste(Image.open(f"shots/{x}.png").convert("RGB").resize((960,540)),((i%2)*960,i//2*540))
s.save("shots/sheet.jpg",quality=90)
