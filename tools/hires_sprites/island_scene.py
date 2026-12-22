# args: out.png width height samples view(title|icon)
# A real 3D piece of the island: digger, Meanies, pit, grass, beach and breaking surf. One set, two cameras.
import os,sys
import numpy as np
from mathutils import Euler
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:];VIEW=a[4]
for f in("digger","meanie","obstacle","pit"):exec(open(HERE+"/%s_model.py"%f).read())
R=random.Random(7);SEA=-2.6;SPAN=520.0;TITLE=VIEW=="title"
PITS=[(Vector((-11.5,-38,0)),13)] if TITLE else [(Vector((8,-40,0)),13)]
def wob(x,y):return mn.noise(Vector((x*.018,y*.018,.5)))*15+mn.noise(Vector((x*.05,y*.05,2.5)))*5
def coast(x,y):  # units inland (+) of the waterline
    return (50 if TITLE else 40)-(.86*y-(.50 if TITLE else .12)*x)+wob(x,y)
def height(x,y):
    d=coast(x,y);t=max(0,min(1,d/11.0));z=SEA*(1-t*t*(3-2*t)) if d>0 else SEA+max(d*.16,-9)
    z+=.35*mn.noise(Vector((x*.06,y*.06,7)))*t
    for c,deep in PITS:
        if abs(x-c.x)<20 and abs(y-c.y)<20:z+=pit_profile(x-c.x,y-c.y,deep)[0]
    return z
def bare(x,y):return max([pit_profile(x-c.x,y-c.y,dp)[1] if abs(x-c.x)<20 and abs(y-c.y)<20 else 0 for c,dp in PITS])
# ---- textures laid over the whole SPAN, drawn with numpy
def vn(X,Y,s,seed):
    q=np.random.default_rng(seed).random((257,257));x=X*s;y=Y*s;xi=np.floor(x).astype(int);yi=np.floor(y).astype(int);u=x-xi;v=y-yi;u=u*u*(3-2*u);v=v*v*(3-2*v)
    g=lambda i,j:q[(yi+j)%256,(xi+i)%256];return (g(0,0)*(1-u)+g(1,0)*u)*(1-v)+(g(0,1)*(1-u)+g(1,1)*u)*v
def ss(a_,b_,x):t=np.clip((x-a_)/(b_-a_),0,1);return t*t*(3-2*t)
G=260;gx=np.linspace(-SPAN/2,SPAN/2,G+1);CO=np.array([[coast(x,y) for x in gx] for y in gx],np.float32)
T_=2600;ax_=(np.arange(T_)+.5)/T_*G;i0=np.clip(ax_.astype(int),0,G-1);fr=ax_-i0
def up2(Z):
    A=Z[i0]*(1-fr[:,None])+Z[i0+1]*fr[:,None];return A[:,i0]*(1-fr)+A[:,i0+1]*fr
D=up2(CO);px=(np.arange(T_)+.5)/T_*SPAN;X,Y=np.meshgrid(px,px);w1=vn(X,Y,.13,1)*2.2;w2=vn(X,Y,.13,2)*2.2
lace=np.clip((1-abs(vn(X+w1*7,Y+w2*7,.27,3)*2-1))*.6+(1-abs(vn(X-w1*3,Y-w2*3,.62,4)*2-1))*.4,0,1)
W=-D+(vn(X,Y,.22,9)-.5)*2;along=vn(X,Y,.025,5);ph=-W/17+along*1.7+.35;q_=ph-np.floor(ph);setn=vn(X+np.floor(ph)*31,Y,.035,6);near=1-ss(12,52,W);body_=near*ss(.25,.55,setn)
front=1-ss(.95,1,q_);amt=body_*(.62*ss(.45,.98,q_)*front+.6*ss(.82,.95,q_)*front);amt=np.maximum(amt,1.02*np.exp(-np.maximum(W,0)/2.6));amt=np.maximum(amt,.5*np.exp(-np.maximum(W,0)/9)*ss(.25,.7,along))
FOAM=ss(1.02-amt,1.28-amt,lace)*(W>-.6);CREST=body_*ss(.55,.93,q_)*front
def image(name,rgb):
    im=bpy.data.images.new(name,T_,T_,float_buffer=True);im.colorspace_settings.name="Non-Color";b=np.ones((T_,T_,4),np.float32);b[...,:rgb.shape[2]]=rgb;im.pixels.foreach_set(b.ravel());im.update();return im
c=lambda r,g,b:np.array([lin(r),lin(g),lin(b)],np.float32)
def mx(A,B,t):return A*(1-t[...,None])+B*t[...,None]
sea=mx(np.broadcast_to(c(24,150,186),D.shape+(3,)),c(8,72,140),ss(8,95,W));sea=mx(sea,c(70,196,204),np.exp(-np.maximum(W,0)/16)*.85);sea=mx(sea,c(196,184,140),np.exp(-np.maximum(W,0)/2.8)*.6);sea=mx(sea,c(244,250,250),FOAM)
SEAI=image("sea",np.dstack([sea,FOAM[...,None]]).astype(np.float32))
grain=np.random.default_rng(8).random(D.shape)*.5+vn(X,Y,1.3,11)*.5;sand=c(226,196,144)*(.78+.34*grain[...,None]);wet=1-ss(1.5,5.5,D);sand=sand*(1-wet[...,None]*.5)
turf=mx(np.broadcast_to(c(44,74,28),D.shape+(3,)),c(70,104,40),vn(X,Y,.2,12));gline=10.5+(vn(X,Y,.12,13)-.5)*5;LANDI=image("land",mx(sand,turf,ss(-.6,1.2,D-gline)).astype(np.float32))
def tex_mat(name,im,rough,bumps,foam=False,coat=0,spec=.5):
    m=bpy.data.materials.new(name);m.use_nodes=True;nt=m.node_tree;b=next(n for n in nt.nodes if n.type=="BSDF_PRINCIPLED");tc=nt.nodes.new("ShaderNodeTexCoord");mp=nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value=(1/SPAN,1/SPAN,1);mp.inputs["Location"].default_value=(.5,.5,0);t=nt.nodes.new("ShaderNodeTexImage");t.image=im;t.extension="EXTEND"
    nt.links.new(tc.outputs["Object"],mp.inputs[0]);nt.links.new(mp.outputs[0],t.inputs[0]);nt.links.new(t.outputs[0],b.inputs["Base Color"]);b.inputs["Roughness"].default_value=rough;b.inputs["Coat Weight"].default_value=coat
    if foam:
        mr=nt.nodes.new("ShaderNodeMapRange");mr.inputs["To Min"].default_value=rough;mr.inputs["To Max"].default_value=.8;nt.links.new(t.outputs[1],mr.inputs["Value"]);nt.links.new(mr.outputs[0],b.inputs["Roughness"])
    prev=None
    for sc_,st,sx in bumps:
        n=nt.nodes.new("ShaderNodeTexNoise");n.inputs["Scale"].default_value=sc_;n.inputs["Detail"].default_value=5;m2=nt.nodes.new("ShaderNodeMapping");m2.inputs["Scale"].default_value=(sx,1,1);m2.inputs["Rotation"].default_value=(0,0,.5);nt.links.new(tc.outputs["Object"],m2.inputs[0]);nt.links.new(m2.outputs[0],n.inputs["Vector"])
        bp=nt.nodes.new("ShaderNodeBump");bp.inputs["Strength"].default_value=st;bp.inputs["Distance"].default_value=1.0;nt.links.new(n.outputs[0],bp.inputs["Height"])
        if prev:nt.links.new(prev.outputs[0],bp.inputs["Normal"])
        prev=bp
    nt.links.new(prev.outputs[0],b.inputs["Normal"]);return m
LANDM=tex_mat("land",LANDI,.9,[(2.5,.35,1)]);SEAM=tex_mat("sea",SEAI,.07,[(.035,.55,.45),(.15,.5,.5),(.55,.28,.7),(1.6,.10,.8)],foam=True)
# ---- ground: finer mesh round the pits
def grid(x0,x1,y0,y1,st,mat_,skip=None,z=None):
    nx,ny=round((x1-x0)/st),round((y1-y0)/st);V=[];F=[]
    for j in range(ny+1):
        for i in range(nx+1):
            x,y=x0+i*st,y0+j*st;V.append((x,y,(z or height)(x,y)))
    for j in range(ny):
        for i in range(nx):
            x,y=x0+(i+.5)*st,y0+(j+.5)*st
            if skip and skip(x,y):continue
            k=j*(nx+1)+i;F.append((k,k+1,k+nx+2,k+nx+1))
    return blob(V,F,[mat_],[0]*len(F))
GROUP="Ground";ISLAND=new_root("island");g=SPAN/2
grid(-g,g,-g,g,2,LANDM,lambda x,y:any(abs(x-c_.x)<20 and abs(y-c_.y)<20 for c_,_ in PITS))
for c_,dp in PITS:
    grid(c_.x-20,c_.x+20,c_.y-20,c_.y+20,.25,SOIL)
    p=pit(dp,3);p.location=c_
    for o in list(p.children)[:1]:bpy.data.objects.remove(o,do_unlink=True)   # the ground mesh already has the hole
root=ISLAND
def seaz(x,y):
    i=min(T_-1,max(0,int((x/SPAN+.5)*T_)));j=min(T_-1,max(0,int((y/SPAN+.5)*T_)));return SEA+1.5*float(CREST[j,i])+.35*mn.noise(Vector((x*.07,y*.07,5)))
GROUP="Sea";grid(-g,g,-60,g,.8,SEAM,skip=lambda x,y:coast(x,y)>16,z=seaz)
if TITLE:blob([(-9000,g-1,SEA),(9000,g-1,SEA),(9000,14000,SEA),(-9000,14000,SEA),(-9000,-3000,SEA),(1-g,-3000,SEA),(1-g,g-1,SEA)],[(0,1,2,3),(4,5,6,0)],[SEAM],[0,0])
# ---- grass: clumps instanced on the faces of a hidden carrier mesh
az=math.radians(-52 if TITLE else -45);CAMD=Vector((math.cos(az),math.sin(az),0));RIGHT=Vector((-math.sin(az),math.cos(az),0))
for k in range(5):
    V=[];F=[]
    for _ in range(15000 if TITLE else 9000):
        x,y=R.uniform(-190,190),R.uniform(-190,150);p=Vector((x,y,0));f_=p.dot(CAMD);s_=p.dot(RIGHT)
        if TITLE and (f_>150 or abs(s_)>70+(150-f_)*.42):continue
        if not TITLE and (abs(s_)>95 or abs(f_)>150):continue
        d=coast(x,y)
        low=not TITLE and 20<x<41 and abs(y-2)<16.2   # nothing grows up through the lowered bucket
        if low and 25<x<38.5 and abs(y-2)<14.4:continue
        if d<10.5+mn.noise(Vector((x*.12,y*.12,9)))*3+R.uniform(-1.2,1.2) or bare(x,y)>.35:continue
        z=height(x,y);t=R.uniform(0,6.28);e=R.uniform(.75,1.25)*(.72 if d<14 else 1)*(.5 if low else 1);n=len(V);ca,sa=math.cos(t)*e/2,math.sin(t)*e/2
        V+=[(x+ca,y+sa,z),(x-sa,y+ca,z),(x-ca,y-sa,z),(x+sa,y-ca,z)];F.append((n,n+1,n+2,n+3))
    car=blob(V,F,[SOIL],[0]*len(F));car.instance_type="FACES";car.use_instance_faces_scale=True;car.show_instancer_for_render=False
    q=blade_clump(34,random.Random(40+k),2.3,(2.0,3.8));cl=blob(q[0],q[1],BLADE,q[2]);cl.parent=car
# ---- the digger
OFF={"body":(0,0,0),"hoeU":(-12,0,4),"ldD":(44,0,1),"ldU":(24,0,13)};use=("body","hoeU","ldU" if TITLE else "ldD")
rig=bpy.data.objects.new("rig",None);sc.collection.objects.link(rig)
BK,BT=1.5,28   # title only: a deeper bucket, tipped less, that a Meanie really fits in
if TITLE:
    for o in list(MODELS["ldU"].children):bpy.data.objects.remove(o,do_unlink=True)
    MODELS["ldU"]=loader(1,0,BK,BT)
for k,r in MODELS.items():
    for o in r.children:o.hide_render=k not in use or (not TITLE and o["group"]=="Driver")
    if k in use:r.parent=rig;r.location=OFF[k]
if not TITLE:  # brackets joining the lowered arms to the body, as in the isometric view
    root=MODELS["body"];GROUP="Loader_Lowered"
    for s in(-1,1):
        box(43,45.6,s*5-1.15,s*5-.75,5,7.6,BLK,.18);box(43,45.6,s*5+.75,s*5+1.15,5,7.6,BLK,.18);prism([(42.4,9.8),(42.4,11.3),(45.2,11.3),(45.2,9.8)],s*5-1.1,s*5+1.1,BLK,.25)
rig.location=(-18,2,.2) if TITLE else (-22,2,.2);rig.rotation_euler=(0,0,math.radians(-9 if TITLE else 0))
bpy.context.view_layer.update()
face=math.degrees(az)+90
def put(r,x,y,z=None,rot=0,s=1,tilt=0):r.location=(x,y,height(x,y) if z is None else z);r.rotation_euler=(math.radians(tilt),0,math.radians(rot));r.scale=(s,s,s);return r
c_=PITS[0][0];put(trapped(3,1),c_.x,c_.y,-6.2 if TITLE else -6.6,face,1,-16 if TITLE else -24)
if TITLE:
    # resting on the bucket's floor, just clear of the rim along its back
    ms=.70;q=8.1*ms+.15;bx,bz=.62*BK+q+1.3,-2.4*BK+q;t=math.radians(BT);rot=Euler((math.radians(-6),0,math.radians(face+14)))
    c0=Vector((OFF["ldU"][0]+23.4+bx*math.cos(t)-bz*math.sin(t),0,OFF["ldU"][2]+3.1+bx*math.sin(t)+bz*math.cos(t)))
    m=meanie(3);m.parent=rig;m.scale=(ms,)*3;m.rotation_euler=rot;m.location=c0-rot.to_matrix()@Vector((0,0,8.1*ms))
    from mathutils.bvhtree import BVHTree
    def tree(objs):
        dg=bpy.context.evaluated_depsgraph_get();V=[];F=[]
        for o in objs:
            e_=o.evaluated_get(dg);me=e_.to_mesh();n=len(V);V+=[o.matrix_world@v.co for v in me.vertices];F+=[[n+i for i in p.vertices] for p in me.polygons];e_.to_mesh_clear()
        return BVHTree.FromPolygons(V,F)
    up_=Vector((-math.sin(t),0,math.cos(t)));lift=0;bpy.context.view_layer.update();bucket=tree(MODELS["ldU"].children)
    while (n:=len(tree(m.children).overlap(bucket))) and lift<1.5:lift+=.1;m.location+=up_*.1;bpy.context.view_layer.update()
    print("LOADER faces cutting into the Meanie:",n,"after lifting",round(lift,1))
    put(meanie(3),-46,-26,None,face+8);put(meanie(1),40.9,14.2,None,face-14)
    B=[(-92,-34,0,1.3),(-84,-52,2,1.1),(-102,-60,1,1.4),(-74,-70,3,1.0),(-60,8,4,1.15),(62,34,1,1.0),(72,22,3,1.2)]
    TH=[(-34,-74,0),(-22,-82,1),(74,-14,2),(84,-4,3)];ST=[(4,-74,0),(10,-79,1),(66,-32,2),(56,46,4),(-30,46,5)]
else:
    B=[(-62,-22,0,1.05),(-72,-8,2,1.2),(-58,-40,3,.9)];TH=[];ST=[(-26,-52,0),(36,-38,1),(-54,20,4)]
for x,y,i,s in B:put(bush(i),x,y,None,face+R.uniform(-30,30),s)
for x,y,i in TH:put(thistle(i),x,y,None,face)
for x,y,i in ST:put(stone(i),x,y,None,R.uniform(0,360))
# ---- cameras and light
for m,k in zip(BLADE,(1.5,1.45,1.35)):
    for n in m.node_tree.nodes:
        if n.type=="VALTORGB":
            for q in n.color_ramp.elements:q.color=(*[min(1,v*k) for v in q.color[:3]],1)
sc.view_settings.exposure=.25
if TITLE:  # a sunset sky all round, so the sea and paintwork reflect the same sky as paint_sky.py draws
    yy,xx=np.mgrid[0:512,0:1024];el_=(yy+.5)/512*math.pi-math.pi/2;az_=(xx+.5)/1024*2*math.pi-math.pi;d3=np.dstack([np.cos(el_)*np.cos(az_),np.cos(el_)*np.sin(az_),np.sin(el_)])
    sv=(-CAMD+RIGHT*.42+Vector((0,0,.17))).normalized();cs=np.clip(d3@np.array(sv),-1,1);h_=np.clip(d3[...,2],0,1)
    sk=mx(np.broadcast_to(c(255,206,150),h_.shape+(3,)),c(214,180,176),ss(0,.22,h_));sk=mx(sk,c(116,170,214),ss(.15,.45,h_));sk=mx(sk,c(44,108,186),ss(.45,1,h_))
    sk=sk+c(255,186,104)*(1.6*np.exp((cs-1)*14))[...,None]+c(255,224,170)*(26*np.exp((cs-1)*900))[...,None];sk=mx(sk,c(70,84,48),ss(0,.03,-d3[...,2]))
    im=bpy.data.images.new("sky",1024,512,float_buffer=True);im.colorspace_settings.name="Non-Color";bf=np.ones((512,1024,4),np.float32);bf[...,:3]=sk;im.pixels.foreach_set(bf.ravel());im.update();env.image=im;bg.inputs[1].default_value=1.0
bpy.context.view_layer.update()
sc.render.resolution_x,sc.render.resolution_y,cy.samples=int(a[1]),int(a[2]),int(a[3])
if TITLE:
    cam.data.type="PERSP";cam.data.lens=35;cam.data.clip_end=30000;tgt=Vector((4,-12,21.5));el=math.radians(6.5);cam.location=tgt+(CAMD*math.cos(el)+Vector((0,0,math.sin(el))))*104
    cam.rotation_euler=(cam.location-tgt).to_track_quat("Z","Y").to_euler();cam.data.dof.use_dof=True;cam.data.dof.focus_distance=(cam.location-Vector((20,-8,10))).length;cam.data.dof.aperture_fstop=.055
    for o,v in((L[0][0],-RIGHT*.75+CAMD*.45+Vector((0,0,.55))),(L[1][0],RIGHT*.55-CAMD*.8+Vector((0,0,.32))),(L[2][0],CAMD+Vector((0,0,.8)))):o.rotation_euler=v.to_track_quat("Z","Y").to_euler()
    L[0][0].data.energy=3.6;L[1][0].data.energy=4.6;L[1][0].data.color=(1,.66,.36);L[2][0].data.energy=.7
else:
    e=math.asin(1/math.sqrt(3));b=Vector((math.cos(e)*math.cos(az),math.cos(e)*math.sin(az),math.sin(e)));rt=Vector((0,0,1)).cross(b).normalized();aim((rt,b.cross(rt),b),Vector((3,-1,6)),86)
sc.render.filepath=a[0];bpy.ops.render.render(write_still=True);print("DONE",VIEW,flush=True)
