# args: render_dir out_dir [name=obstacles] [units_across=40]   -> name.png + name.json, same fields as digger_sprites.json
# (ox,oy = centre of the picture relative to the point where the piece meets the ground)
import sys,json,glob,os,numpy as np
from PIL import Image
src,out=sys.argv[1:3];NAME=(sys.argv[3:]+["obstacles"])[0];SPAN=float((sys.argv[4:]+[40])[0]);PPU=8.0;PAD=4;W=1024
def lin(c):return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def srgb(c):return np.where(c<=.0031308,c*12.92,1.055*np.clip(c,1e-9,None)**(1/2.4)-.055)
items=[]
for p in sorted(glob.glob(src+"/*.png")):
    a=np.asarray(Image.open(p).convert("RGBA")).astype(np.float32)/255;a=np.dstack([lin(a[...,:3])*a[...,3:],a[...,3]]).astype(np.float32);n=a.shape[0];S=n/SPAN
    m=a[...,3]>.004;y=np.where(m.any(1))[0];x=np.where(m.any(0))[0];x0,x1,y0,y1=max(0,x[0]-2),min(n,x[-1]+3),max(0,y[0]-2),min(n,y[-1]+3)
    c=a[y0:y1,x0:x1];w,h=round((x1-x0)/S*PPU),round((y1-y0)/S*PPU)
    c=np.clip(np.dstack([np.asarray(Image.fromarray(c[...,k]).resize((w,h),Image.LANCZOS)) for k in range(4)]),0,1)
    items.append((os.path.basename(p)[:-4],c,dict(ox=((x0+x1)/2-n/2)/S,oy=-((y0+y1)/2-n/2)/S,uw=(x1-x0)/S,uh=(y1-y0)/S)))
x=y=PAD;row=0;P={}
for n,a,_ in sorted(items,key=lambda t:-t[1].shape[0]):
    h,w=a.shape[:2]
    if x+w+PAD>W:x=PAD;y+=row+PAD;row=0
    P[n]=(x,y);x+=w+PAD;row=max(row,h)
H=y+row+PAD;sheet=np.zeros((H,W,4),np.uint8);J={}
for n,a,u in items:
    x,y=P[n];h,w=a.shape[:2];al=a[...,3:];rgb=np.where(al>0,a[...,:3]/np.maximum(al,1e-6),0)
    sheet[y:y+h,x:x+w]=np.round(np.dstack([np.clip(srgb(np.clip(rgb,0,1)),0,1),al])*255)
    J[n]=dict(x=x,y=y,w=w,h=h,**{k:round(float(v),3) for k,v in u.items()})
Image.fromarray(sheet).save(out+"/%s.png"%NAME);json.dump(J,open(out+"/%s.json"%NAME,"w"),indent=1,sort_keys=True);print("sheet",W,H,len(J))
