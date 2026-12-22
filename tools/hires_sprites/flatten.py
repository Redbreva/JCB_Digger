
# args: transparent.png out.png  -> pure #00FF00 behind a large render
import sys,numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS=None
a=np.asarray(Image.open(sys.argv[1]).convert("RGBA")).astype(np.float32)/255
al=a[...,3:];al=np.where(al<.02,0,np.where(al>.98,1,al));d=al[...,0]==0
for _ in range(3):  # slivers inside the model keep the model colour, never a green mix
    e=d.copy();e[1:]|=d[:-1];e[:-1]|=d[1:];e[:,1:]|=d[:,:-1];e[:,:-1]|=d[:,1:];d=e
al=np.where(d[...,None],al,1);c=a[...,:3]*al+(1-al)*np.array([0,1,0],np.float32)
Image.fromarray(np.round(np.clip(c,0,1)*255).astype(np.uint8)).save(sys.argv[2])
