# args: title.png sky.png logo.png icon.png resources_dir   -> HiRes/title_scene.png, title_sky.jpg, title_logo.png, Icon/icon_scene.png
import sys
from PIL import Image,ImageChops,ImageFilter as F
title,sky,logo,icon,out=sys.argv[1:6]
Image.open(title).convert("RGBA").save(out+"/HiRes/title_scene.png",optimize=True)
Image.open(sky).convert("RGB").save(out+"/HiRes/title_sky.jpg",quality=94,subsampling=0)
l=Image.open(logo).convert("RGBA");a=l.getchannel("A")   # shave off the thin spikes the bevel leaves where curves meet
l.putalpha(ImageChops.darker(a,a.filter(F.MinFilter(17)).filter(F.MaxFilter(17)).filter(F.GaussianBlur(.6))))
l.save(out+"/HiRes/title_logo.png",optimize=True)
Image.open(icon).convert("RGB").save(out+"/Icon/icon_scene.png",optimize=True)
