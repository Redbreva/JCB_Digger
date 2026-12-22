# args: out.png width height samples    chunky 3D "JCB DIGGER" lettering for the title page, transparent background
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:];NOMODELS=True
exec(open(HERE+"/digger_model.py").read())
F=bpy.data.fonts.load("/System/Library/Fonts/Supplemental/Arial Black.ttf")
def word(body,ext,off,y,m,bev):
    c=bpy.data.curves.new(body,"FONT");c.body=body;c.font=F;c.size=20;c.align_x="CENTER";c.align_y="CENTER";c.shear=.16;c.space_character=1.0;c.extrude=ext;c.offset=off;c.bevel_depth=bev;c.bevel_resolution=5;c.resolution_u=24;c.materials.append(m)
    o=bpy.data.objects.new(body,c);o.rotation_euler=(math.radians(90),0,0);o.location=(0,y,0);sc.collection.objects.link(o);return o
GOLD=mat("logo",(255,205,0),.2,coat=1,noise=.06,bump=.04,ao=False);DARK=mat("logo_dark",(18,18,22),.3,coat=1,ao=False);STEEL=mat("logo_steel",(210,214,222),.18,metal=1,noise=.05,ao=False)
word("JCB DIGGER",1.2,0,-1.2,GOLD,.45);word("JCB DIGGER",1.6,.34,1.8,DARK,.75)
sc.render.resolution_x,sc.render.resolution_y,cy.samples=int(a[1]),int(a[2]),int(a[3])
cam.data.type="PERSP";cam.data.lens=60;cam.location=(0,-186,-32);cam.rotation_euler=(cam.location-Vector((0,0,-1))).to_track_quat("Z","Y").to_euler()
for (o,_),v in zip(L,((-.5,-.8,.75),(.7,-.25,.6),(.2,-1,-.2))):o.rotation_euler=Vector(v).to_track_quat("Z","Y").to_euler()
L[0][0].data.energy=2.7;L[1][0].data.energy=2.6;L[2][0].data.energy=1.0
L[0][0].data.color=(1,.95,.86);L[1][0].data.color=(1,.9,.75);bg.inputs[1].default_value=.45
sc.render.filepath=a[0];bpy.ops.render.render(write_still=True);print("DONE logo")
