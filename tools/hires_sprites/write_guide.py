
# args: matched_sheet.png layout.json out.md
import sys,json,numpy as np
from PIL import Image
a=np.asarray(Image.open(sys.argv[1]));L=json.load(open(sys.argv[2]));S=L["px_per_unit"];O=L["offset"]
D=["Down","Left","Up","Right"];P=["Digger body","Backhoe raised","Backhoe lowered","Shovel lowered","Shovel raised","Meanie"]
bb={}
for i in range(24):
    c=~(a[i//8*300:i//8*300+300,i%8*300:i%8*300+300]==[0,255,0]).all(2);y=np.where(c.any(1))[0];x=np.where(c.any(0))[0]
    bb[i]=(int(x[0]),int(y[0]),int(x[-1]-x[0]+1),int(y[-1]-y[0]+1))
o=["# Matching-scale sprite sheet: sizes and positions","",
"For Hires_Sprites_Sheet_Matched.png (2400 x 900, 8 x 3 cells of 300 x 300, background #00FF00).","",
"All measurements are in pixels. X runs right, Y runs down, and 0,0 is the top left.","",
f"**Scale:** every image uses {S:.2f} px per BBC scanline. One MODE 2 pixel is therefore {2*S:.1f} px wide and {S:.2f} px high. To draw the art in a game that shows one BBC scanline as N px, scale every image by N / {S:.2f}.","",
"## Image sizes","",
"*Crop X/Y* is where the image starts on the sheet. *W x H* is the actual image size without the green border, including the soft edge.","",
"| Sprite | Image | Direction | Cell X, Y | Crop X, Y | W x H |","|---|---|---|---|---|---|"]
for i in range(24):
    x,y,w,h=bb[i];cx,cy=i%8*300,i//8*300;o.append(f"| {i} | {P[i//4]} | {D[i%4]} | {cx}, {cy} | {cx+x}, {cy+y} | {w} x {h} |")
o+=["","## Putting the digger together","",
"Draw in this order: backhoe, body, shovel. Use the body, backhoe and shovel for the same direction.","",
"- **Whole cells:** draw the body's 300 x 300 cell at X, Y, then draw the part's 300 x 300 cell at X, Y plus the *cell offset*.",
"- **Cropped images:** draw the cropped body at X, Y, then draw the cropped part at X, Y plus the *crop offset*.","",
"| Sprite | Image | Direction | Goes with body | Cell offset X, Y | Crop offset X, Y |","|---|---|---|---|---|---|"]
for i in range(4,20):
    dx,dy=O[str(i)];b=bb[i%4];p=bb[i];o.append(f"| {i} | {P[i//4]} | {D[i%4]} | {i%4} | {dx:+d}, {dy:+d} | {dx+p[0]-b[0]:+d}, {dy+p[1]-b[1]:+d} |")
o+=["","These offsets are for this artwork only. They replace the original BBC offsets, because the 3D views are slightly tilted.",""]
open(sys.argv[3],"w").write("\n".join(o))
