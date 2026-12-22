
# args: iso_transparent.png shadow_render.png meanie_right.png out_dir
# Lays the clean isometric render over just the ground shadow taken from render_icon_art.py.
import sys,numpy as np
from PIL import Image
iso,sh,me,out=sys.argv[1:5];Image.MAX_IMAGE_PIXELS=None;SZ=(1200,1002)
a=np.asarray(Image.open(sh).convert("RGBA").resize(SZ,Image.LANCZOS)).astype(np.float32)[...,3]/255
a=np.clip((a-.15)/.85,0,1)*.9   # drop the faint haze that would show the picture's edges
s=np.zeros((SZ[1],SZ[0],4),np.uint8);s[...,1]=26;s[...,3]=np.round(a*255)
c=Image.fromarray(s);c.alpha_composite(Image.open(iso).convert("RGBa").resize(SZ,Image.LANCZOS).convert("RGBA"));c.save(out+"/icon_digger.png")
Image.open(me).convert("RGBa").resize((360,360),Image.LANCZOS).convert("RGBA").save(out+"/icon_meanie.png")
