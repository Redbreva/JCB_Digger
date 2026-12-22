
# args: matched_render_dir meanie_render_dir out_dir
# Packs the transparent renders into the game's Hi-Res sprite sheet (PNG + JSON).
# Every entry: x,y,w,h = pixels on the sheet; ox,oy = centre offset from the digger body's
# centre (y up) and uw,uh = drawn size, all four in BBC scanline units.
import sys,json,numpy as np
from PIL import Image
mat,mea,out=sys.argv[1:4];L=json.load(open(mat+"/layout.json"));S=L["px_per_unit"];PPU=8.0;PAD=4
def lin(c):return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def srgb(c):return np.where(c<=.0031308,c*12.92,1.055*np.clip(c,1e-9,None)**(1/2.4)-.055)
def load(p):
    a=np.asarray(Image.open(p).convert("RGBA")).astype(np.float32)/255;return np.dstack([lin(a[...,:3])*a[...,3:],a[...,3]]).astype(np.float32)
def resize(a,w,h):return np.clip(np.dstack([np.asarray(Image.fromarray(a[...,k]).resize((w,h),Image.LANCZOS)) for k in range(4)]),0,1)
def trim(a):
    m=a[...,3]>.004;y=np.where(m.any(1))[0];x=np.where(m.any(0))[0]
    x0,x1,y0,y1=max(0,x[0]-2),min(a.shape[1],x[-1]+3),max(0,y[0]-2),min(a.shape[0],y[-1]+3);return x0,y0,x1,y1
items=[]
def item(name,a,src,ppu,cx=0,cy=0):
    x0,y0,x1,y1=trim(a);c=a[y0:y1,x0:x1];w,h=max(1,round((x1-x0)/src*ppu)),max(1,round((y1-y0)/src*ppu))
    items.append((name,resize(c,w,h),dict(ox=cx+((x0+x1)/2-a.shape[1]/2)/src,oy=cy-((y0+y1)/2-a.shape[0]/2)/src,uw=(x1-x0)/src,uh=(y1-y0)/src)))
N=["body","hoe_up","hoe_down","shovel_down","shovel_up"];R=[load(f"{mat}/s{i:02d}.png") for i in range(20)];K=R[0].shape[0]/300
for i in range(20):
    dx,dy=L["offset"][str(i)];item(f"jcb_{N[i//4]}_{i%4}",R[i],S*K,PPU,dx/S,-dy/S)
# small pre-shrunk whole digger for the lives display
Q=R[0].shape[0];C=np.zeros((Q*3,Q*3,4),np.float32)
for i in(7,3,19):
    dx,dy=L["offset"][str(i)];x,y=round(Q+dx*K),round(Q+dy*K);d=C[y:y+Q,x:x+Q];d[...]=R[i]+d*(1-R[i][...,3:])
item("jcb_icon",C,S*K,1.4)
M=[load(f"{mea}/s{i}.png") for i in range(20,24)];mk=None
m=M[0][...,3]>.5;x=np.where(m.any(0))[0];mk=(x[-1]-x[0]+1)/17.64
for i in range(4):item(f"meanie_{i}",M[i],mk,PPU)
W=1024;x=y=PAD;row=0;pos=[]
for n,a,_ in sorted(items,key=lambda t:-t[1].shape[0]):
    h,w=a.shape[:2]
    if x+w+PAD>W:x=PAD;y+=row+PAD;row=0
    pos.append((n,x,y));x+=w+PAD;row=max(row,h)
H=y+row+PAD;P={n:(x,y) for n,x,y in pos};sheet=np.zeros((H,W,4),np.uint8);J={}
for n,a,u in items:
    x,y=P[n];h,w=a.shape[:2];al=a[...,3:];rgb=np.where(al>0,a[...,:3]/np.maximum(al,1e-6),0)
    sheet[y:y+h,x:x+w]=np.round(np.dstack([np.clip(srgb(np.clip(rgb,0,1)),0,1),al])*255)
    J[n]=dict(x=x,y=y,w=w,h=h,**{k:round(float(v),3) for k,v in u.items()})
Image.fromarray(sheet).save(out+"/digger_sprites.png");json.dump(J,open(out+"/digger_sprites.json","w"),indent=1,sort_keys=True);print("sheet",W,H,len(J))
