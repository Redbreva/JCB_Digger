
# args: out.blend iso.png long_side samples loader(Raised|Lowered) backhoe(Raised|Lowered)
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:]
exec(open(HERE+"/digger_model.py").read())
root=MODELS["body"];GROUP="Loader_Lowered"
for s in(-1,1):
    box(43,45.6,s*5-1.15,s*5-.75,5,7.6,BLK,.18);box(43,45.6,s*5+.75,s*5+1.15,5,7.6,BLK,.18)
    prism([(42.4,9.8),(42.4,11.3),(45.2,11.3),(45.2,9.8)],s*5-1.1,s*5+1.1,BLK,.25)
GROUP="Loader_Raised"
for s in(-1,1):prism([(23.2,11.4),(23.6,14.4),(26,14.4),(28.2,11.4)],s*5-1.15,s*5-.75,BLK,.2);prism([(23.2,11.4),(23.6,14.4),(26,14.4),(28.2,11.4)],s*5+.75,s*5+1.15,BLK,.2)
OFF={"hoeU":(-12,0,4),"hoeD":(-24,0,1.5),"ldD":(44,0,1),"ldU":(24,0,13)}
for o in list(MODELS["ldUt"].children):bpy.data.objects.remove(o,do_unlink=True)
objs=[]
for k,r in MODELS.items():
    if k=="ldUt":continue
    for o in list(r.children):
        o.data.transform(Matrix.Translation(OFF.get(k,(0,0,0))));o.parent=None;o.hide_render=False;objs.append(o)
for r in MODELS.values():bpy.data.objects.remove(r,do_unlink=True)
top=bpy.data.collections.new("JCB_Digger");sc.collection.children.link(top)
main=bpy.data.objects.new("JCB_Digger_ROOT",None);main.empty_display_size=6;top.objects.link(main)
PIV={"Wheel_Rear_L":(15,10.75,6.1),"Wheel_Rear_R":(15,-10.75,6.1),"Wheel_Front_L":(35,10.8,4.3),"Wheel_Front_R":(35,-10.8,4.3),
 "Backhoe_Raised":(-1.6,0,6.6),"Backhoe_Lowered":(-2.4,0,5.9),"Loader_Lowered":(45,0,6.2),"Loader_Raised":(24.9,0,13.95)}
cols={};emp={}
for o in objs:
    g=o["group"]
    if g not in cols:
        cols[g]=bpy.data.collections.new(g);top.children.link(cols[g]);e=bpy.data.objects.new(g+"_CTRL",None);e.empty_display_size=2.5;e.location=PIV.get(g,(0,0,0));e.parent=main;cols[g].objects.link(e);emp[g]=e
    for c in list(o.users_collection):c.objects.unlink(o)
    cols[g].objects.link(o);o.data.transform(Matrix.Translation(-emp[g].location));o.parent=emp[g];del o["group"]
rig=bpy.data.collections.new("Camera_Lights");sc.collection.children.link(rig)
for o in[cam]+[l[0] for l in L]:
    for c in list(o.users_collection):c.objects.unlink(o)
    rig.objects.link(o)
cam.name="Isometric_Camera"
off={"Driver","Loader_"+("Lowered" if a[4]=="Raised" else "Raised"),"Backhoe_"+("Lowered" if a[5]=="Raised" else "Raised")}
for g in off:cols[g].hide_render=True;cols[g].hide_viewport=True
bpy.context.view_layer.update()
vis=[o for g,c in cols.items() if g not in off for o in c.objects if o.type=="MESH"]
az=math.radians(-45);el=math.asin(1/math.sqrt(3));b=Vector((math.cos(el)*math.cos(az),math.cos(el)*math.sin(az),math.sin(el)));rt=Vector((0,0,1)).cross(b).normalized();ax=(rt,b.cross(rt),b)
lo=[1e9]*3;hi=[-1e9]*3
for g in cols:
    if g in off:continue
    l,h=pbounds([o for o in cols[g].objects if o.type=="MESH"],ax,Matrix.Translation(emp[g].location))
    lo=[min(p,q) for p,q in zip(lo,l)];hi=[max(p,q) for p,q in zip(hi,h)]
w_,h_=(hi[0]-lo[0])*1.07,(hi[1]-lo[1])*1.07;big=max(w_,h_);N=int(a[2])
sc.render.resolution_x=round(N*w_/big);sc.render.resolution_y=round(N*h_/big);cy.samples=int(a[3])
aim(ax,rt*(lo[0]+hi[0])/2+ax[1]*(lo[1]+hi[1])/2,big);cam.data.sensor_fit="AUTO"
sc.render.filepath=a[1]
for i in bpy.data.images:
    if i.source=="FILE":i.pack()
print("DONE",sc.render.resolution_x,sc.render.resolution_y,sorted(cols),len(vis))
bpy.ops.render.render(write_still=True)
sc.render.filepath="//JCB_Isometric.png"
bpy.ops.wm.save_as_mainfile(filepath=a[0],compress=True)
