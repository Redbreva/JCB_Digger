
import sys,os,numpy as np
from PIL import Image
# args: src_dir out.png cols rows first_id [layout.json guide.md]
src,out=sys.argv[1:3];COLS,ROWS,FIRST=map(int,sys.argv[3:6]);C=300
sheet=np.zeros((ROWS*C,COLS*C,3),np.uint8);sheet[...,1]=255
for i in range(COLS*ROWS):
    f=f"{src}/s{FIRST+i:02d}.png"
    if not os.path.exists(f):continue
    a=np.asarray(Image.open(f).convert("RGBA")).astype(np.float64)/255
    # premultiplied area/Lanczos downsample
    pm=np.dstack([a[...,:3]*a[...,3:],a[...,3]])
    ch=[np.asarray(Image.fromarray(pm[...,k].astype(np.float32),"F").resize((C,C),Image.LANCZOS)) for k in range(4)]
    pm=np.clip(np.dstack(ch),0,1);al=pm[...,3:]
    al=np.where(al<.02,0,np.where(al>.98,1,al));rgb=np.where(al>0,np.minimum(pm[...,:3],al),0)
    # sub-pixel slivers inside the prop: use the prop colour, never a green mix
    d=al[...,0]==0
    for _ in range(2):
        e=d.copy();e[1:]|=d[:-1];e[:-1]|=d[1:];e[:,1:]|=d[:,:-1];e[:,:-1]|=d[:,1:];d=e
    inner=(~d)&(al[...,0]<1);rgb[inner]=(rgb/np.maximum(al,1e-6))[inner];al=al.copy();al[inner]=1
    col=rgb+(1-al)*np.array([0,1.,0])
    y,x=i//COLS*C,i%COLS*C;sheet[y:y+C,x:x+C]=np.round(np.clip(col,0,1)*255)
Image.fromarray(sheet).save(out)
