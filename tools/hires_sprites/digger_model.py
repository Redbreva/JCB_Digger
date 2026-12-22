
import bpy,bmesh,math,sys,os,glob
from mathutils import Vector,Matrix
RES=1200;SPP=128;GROUP="Body"
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def lin(c):
    c/=255;return c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
def mat(name,rgb,rough=.4,metal=0,coat=0,noise=.12,bump=.0,ao=True,emit=0,sss=0,sheen=0,scale=1.2):
    m=bpy.data.materials.new(name)
    try:m.use_nodes=True
    except Exception:pass
    nt=m.node_tree;b=next(n for n in nt.nodes if n.type=="BSDF_PRINCIPLED")
    col=(*[lin(c) for c in rgb],1);I=b.inputs
    I["Metallic"].default_value=metal;I["Coat Weight"].default_value=coat;I["Coat Roughness"].default_value=.08
    I["Subsurface Weight"].default_value=sss;I["Subsurface Radius"].default_value=(.6,.25,.15);I["Sheen Weight"].default_value=sheen
    if emit: I["Emission Color"].default_value=col;I["Emission Strength"].default_value=emit
    tc=nt.nodes.new("ShaderNodeTexCoord");nz=nt.nodes.new("ShaderNodeTexNoise");nz.inputs["Scale"].default_value=scale;nz.inputs["Detail"].default_value=6
    nt.links.new(tc.outputs["Object"],nz.inputs["Vector"])
    mr=nt.nodes.new("ShaderNodeMapRange");mr.inputs["To Min"].default_value=max(.03,rough-noise);mr.inputs["To Max"].default_value=min(1,rough+noise);mr.inputs["From Min"].default_value=.3;mr.inputs["From Max"].default_value=.7
    nt.links.new(nz.outputs[0],mr.inputs["Value"]);nt.links.new(mr.outputs[0],I["Roughness"])
    if ao:
        a=nt.nodes.new("ShaderNodeAmbientOcclusion");a.inputs["Distance"].default_value=1.3;a.samples=8
        cr=nt.nodes.new("ShaderNodeValToRGB");cr.color_ramp.elements[0].position=.25;cr.color_ramp.elements[1].position=.8
        dark=(col[0]*.42+.004,col[1]*.28+.002,col[2]*.3+.002,1)
        cr.color_ramp.elements[0].color=dark;cr.color_ramp.elements[1].color=col
        nt.links.new(a.outputs["AO"],cr.inputs[0]);nt.links.new(cr.outputs[0],I["Base Color"])
    else: I["Base Color"].default_value=col
    if bump:
        n2=nt.nodes.new("ShaderNodeTexNoise");n2.inputs["Scale"].default_value=9;n2.inputs["Detail"].default_value=4
        nt.links.new(tc.outputs["Object"],n2.inputs["Vector"])
        bp=nt.nodes.new("ShaderNodeBump");bp.inputs["Strength"].default_value=bump;bp.inputs["Distance"].default_value=.08
        nt.links.new(n2.outputs[0],bp.inputs["Height"]);nt.links.new(bp.outputs[0],I["Normal"])
    return m
YEL=mat("yellow",(255,200,0),.3,coat=1,bump=.06)
WHT=mat("white",(236,234,228),.34,coat=.6,bump=.05)
RED=mat("red",(214,22,14),.32,coat=.8,bump=.05)
RUB=mat("rubber",(30,28,30),.72,bump=.35)
BLK=mat("black",(26,26,30),.38,coat=.4)
STL=mat("steel",(120,118,122),.36,metal=.9,bump=.15)
CHR=mat("chrome",(236,234,232),.1,metal=1,noise=.05,ao=False)
BLU=mat("blue",(28,72,214),.75,sheen=.5,bump=.5)
PNK=mat("skin",(255,150,150),.42,coat=.2,sss=.15)
HAIR=mat("hair",(240,176,40),.6,bump=.4)
LMP=mat("lamp",(255,240,205),.15,coat=1,emit=.9,ao=False)
root=None
def new_root(n):
    global root
    root=bpy.data.objects.new(n,None);sc.collection.objects.link(root);return root
def add(bm,m,bev=0,seg=3):
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    me=bpy.data.meshes.new("m");bm.to_mesh(me);bm.free()
    for p in me.polygons:p.use_smooth=True
    o=bpy.data.objects.new(GROUP+"_"+m.name,me);o["group"]=GROUP;sc.collection.objects.link(o);o.parent=root;me.materials.append(m)
    if bev:
        d=o.modifiers.new("b","BEVEL");d.width=bev;d.segments=seg;d.limit_method="ANGLE";d.angle_limit=math.radians(38);d.harden_normals=True;d.use_clamp_overlap=True
    else:
        d=o.modifiers.new("e","EDGE_SPLIT");d.split_angle=math.radians(38)
    return o
def prism(pts,y0,y1,m,bev=.3):
    bm=bmesh.new();a=[bm.verts.new((x,y0,z)) for x,z in pts];b=[bm.verts.new((x,y1,z)) for x,z in pts];n=len(pts)
    bm.faces.new(a);bm.faces.new(b[::-1])
    for i in range(n):bm.faces.new((a[i],b[i],b[(i+1)%n],a[(i+1)%n]))
    return add(bm,m,bev)
def box(x0,x1,y0,y1,z0,z1,m,bev=.3):return prism([(x0,z0),(x1,z0),(x1,z1),(x0,z1)],y0,y1,m,bev)
def cyl(p,q,r,m,r2=None,bev=.12,n=40):
    p,q=Vector(p),Vector(q);d=q-p;bm=bmesh.new()
    bmesh.ops.create_cone(bm,cap_ends=True,segments=n,radius1=r,radius2=r if r2 is None else r2,depth=d.length)
    bm.transform(Matrix.Translation((p+q)/2)@d.to_track_quat("Z","Y").to_matrix().to_4x4())
    return add(bm,m,bev)
def ball(c,r,m,s=(1,1,1)):
    bm=bmesh.new();bmesh.ops.create_uvsphere(bm,u_segments=40,v_segments=24,radius=r)
    bm.transform(Matrix.Translation(c)@Matrix.Diagonal((*s,1)));return add(bm,m)
def torus(c,R,r,m,axis=(0,1,0),n=64,k=16):
    bm=bmesh.new();q=Vector(axis).normalized().to_track_quat("Z","Y").to_matrix()
    V=[[bm.verts.new(Vector(c)+q@Vector(((R+r*math.cos(b))*math.cos(a),(R+r*math.cos(b))*math.sin(a),r*math.sin(b)))) for b in [2*math.pi*j/k for j in range(k)]] for a in [2*math.pi*i/n for i in range(n)]]
    for i in range(n):
        for j in range(k):bm.faces.new((V[i][j],V[(i+1)%n][j],V[(i+1)%n][(j+1)%k],V[i][(j+1)%k]))
    return add(bm,m)
def tube(pts,r,m):
    for a,b in zip(pts,pts[1:]):cyl(a,b,r,m,bev=0)
    for p in pts:ball(p,r,m)
def path(pts,w):  # quadratic bezier or line, variable half width, round caps
    P=[Vector(p) for p in pts];N=24;C=[]
    for i in range(N+1):
        t=i/N
        if len(P)==2:c=P[0].lerp(P[1],t);d=P[1]-P[0]
        else:c=(1-t)**2*P[0]+2*t*(1-t)*P[1]+t*t*P[2];d=2*(1-t)*(P[1]-P[0])+2*t*(P[2]-P[1])
        ww=w[0]+(w[1]-w[0])*t if len(w)==2 else ((1-t)**2*w[0]+2*t*(1-t)*w[1]+t*t*w[2])
        d.normalize();C.append((c,d,ww))
    L=[c+Vector((-d.y,d.x))*k for c,d,k in C];R=[c-Vector((-d.y,d.x))*k for c,d,k in C]
    def cap(c,d,k,s):
        a0=math.atan2(d.y,d.x)+(math.pi/2 if s>0 else -math.pi/2)
        return [c+Vector((math.cos(a0-math.pi*j/12),math.sin(a0-math.pi*j/12)))*k for j in range(1,12)]
    return [tuple(v) for v in L+cap(*C[-1],1)+R[::-1]+cap(*C[0],-1)]
def pin(x,z,h,r=.55,m=STL):
    cyl((x,-h,z),(x,h,z),r,m,bev=.12);cyl((x,-h-.12,z),(x,h+.12,z),r*.5,CHR,bev=.06)
def ram(p,q,r,y=0,f=.58):
    p=Vector((p[0],y,p[1]));q=Vector((q[0],y,q[1]));m=p.lerp(q,f)
    cyl(p,m,r,BLK,bev=.1);cyl(m,m+(q-p).normalized()*.35,r*1.18,STL,bev=.08);cyl(m,q,r*.55,CHR,bev=0)
    for e in(p,q):cyl(e-Vector((0,r*1.15,0)),e+Vector((0,r*1.15,0)),r*.95,STL,bev=.08)
def wheel(x,z,r,yi,yo,n):
    global GROUP
    keep=GROUP;GROUP="Wheel_%s_%s"%("Rear" if r>5 else "Front","L" if yo>0 else "R")
    s=1 if yo>0 else -1;w=abs(yo-yi);mid=(yi+yo)/2
    cyl((x,yi,z),(x,yo,z),r-.35,RUB,bev=.75,n=72)
    torus((x,yo-s*.25,z),r*.76,.32,RUB)
    bm=bmesh.new()
    for i in range(n):
        for side in(-1,1):
            a=2*math.pi*(i+(.25 if side>0 else -.25))/n
            T=Matrix.Translation((x,mid,z))@Matrix.Rotation(a,4,"Y")@Matrix.Translation((0,side*w*.235,r-.42))@Matrix.Rotation(side*.42,4,"Z")@Matrix.Diagonal((2*math.pi*r/n*.46,w*.56,.95,1))
            bmesh.ops.create_cube(bm,size=1,matrix=T)
    add(bm,RUB,.12,2)
    h=r*.56
    cyl((x,yo-s*1.2,z),(x,yo+s*.06,z),h,RED,bev=.1,n=56);torus((x,yo+s*.08,z),h*.95,.28,RED)
    cyl((x,yo-s*.6,z),(x,yo+s*.4,z),h*.4,RED,bev=.18);cyl((x,yo,z),(x,yo+s*.55,z),h*.2,CHR,bev=.08)
    for i in range(6):
        a=math.pi*i/3+.3;c=(x+math.cos(a)*h*.64,z+math.sin(a)*h*.64)
        cyl((c[0],yo-s*.4,c[1]),(c[0],yo+s*.24,c[1]),.2 if r<5 else .28,CHR,bev=.05,n=6)
    GROUP=keep
def body():
    global GROUP
    r=new_root("body");GROUP="Body"
    box(4,42,-4.6,4.6,3.6,6.4,BLK,.3)
    prism([(21.5,5.4),(21.5,12.4),(33,12.1),(39.5,11.2),(42.2,10),(42.8,8.6),(42.8,5.2)],-6.3,6.3,YEL,.6)
    prism([(23.5,12.3),(23.5,12.85),(33,12.55),(38.5,11.8),(38.5,11.3),(33,12)],-3.6,3.6,YEL,.22)
    box(42.3,43.3,-5,5,5.4,9.6,BLK,.25)
    for i in range(5):box(43.1,43.6,-4.5,4.5,5.85+i*.72,6.2+i*.72,STL,.1)
    for s in(-1,1):
        GROUP="Body"
        box(34.5,43.6,s*6.2-.35,s*6.2+.35,5.1,6.5,BLK,.2)
        cyl((42.6,s*4.9,9.5),(43.7,s*4.9,9.5),.95,BLK,bev=.15);cyl((43.5,s*4.9,9.5),(43.9,s*4.9,9.5),.72,LMP,bev=.15)
        for i in range(5):
            x=26+i*1.75;prism([(x,8),(x+.75,8),(x+1.35,10.6),(x+.6,10.6)],s*6.32-.12,s*6.32+.12,BLK,.06)
        prism([(20.6,13.1),(25.4,13.1),(24.6,11.4),(23,10),(20.6,10)],s*6.6-.45,s*6.6+.45,WHT,.25)
        box(20.5,24.5,s*7.6-.9,s*7.6+.9,5,5.6,STL,.15);box(21,21.6,s*7.4-.3,s*7.4+.3,5.4,8.4,BLK,.1);box(23.4,24,s*7.4-.3,s*7.4+.3,5.4,8.4,BLK,.1)
        wheel(15,6.1,6.1,s*8.5,s*13,18);wheel(35,4.3,4.3,s*8.8,s*12.8,15)
        # fender
        A=[math.radians(a) for a in range(28,173,6)]
        prism([(15+7.45*math.cos(a),6.1+7.45*math.sin(a)) for a in A]+[(15+6.6*math.cos(a),6.1+6.6*math.sin(a)) for a in A[::-1]],s*10.6-2.7,s*10.6+2.7,YEL,.22)
        box(4,9.2,s*9.4-1.5,s*9.4+1.5,7.6,12.4,YEL,.5)
        cyl((3.8,s*9.6,10.6),(4.0-.15,s*9.6,10.6),.01,RED)
        box(3.75,4.2,s*9.6-.9,s*9.6+.9,9.7,11.1,RED,.15)
        GROUP="Cab"
        y=s*7.3
        tube([(4.7,y,12.8),(4.7,y,19),(6.2,y,24.2)],.56,WHT);tube([(9.2,y,12.8),(9.2,y,24.2)],.52,WHT);tube([(22,y,12.8),(21.7,y,17),(19.8,y,24.2)],.56,WHT)
        box(4.2,22.6,y-.6,y+.6,12.3,13.3,WHT,.25);cyl((10.6,y+s*.3,13.9),(12.8,y+s*.3,13.9),.2,STL)
    GROUP="Body"
    cyl((35,-9,4.3),(35,9,4.3),.9,YEL);cyl((15,-9,6.1),(15,9,6.1),1.5,BLK)
    box(4,22.2,-7.7,7.7,6.8,12.7,YEL,.5)
    GROUP="Cab"
    for x in(4.7,22):cyl((x,-7.3,13),(x,7.3,13),.5,WHT,bev=0)
    box(4,22.4,-8.7,8.7,24,25.5,WHT,.65);box(6,20.4,-6.7,6.7,25.2,25.95,WHT,.35)
    for i in range(3):box(8,18.4,-4.6+i*4.6-.45,-4.6+i*4.6+.45,25.8,26.15,WHT,.16)
    for s in(-1,1):
        box(22.1,23,s*6-1.1,s*6+1.1,24.1,25.2,BLK,.2);box(22.8,23.15,s*6-.85,s*6+.85,24.3,25,LMP,.12)
        box(3.4,4.2,s*6-1,s*6+1,24.1,25.1,BLK,.2)
    GROUP="Body"
    box(1,4.6,-4.4,4.4,4,8.4,YEL,.4);box(-.2,2,-2.1,2.1,4.4,8,YEL,.35);cyl((.7,0,3.9),(.7,0,8.7),.7,STL)
    # exhaust
    cyl((31,2.6,12),(31,2.6,13.6),1.15,BLK,bev=.2);cyl((31,2.6,13.3),(31,2.6,21.4),.78,CHR,bev=.05);cyl((31,2.6,15),(31,2.6,18.4),1.02,WHT,bev=.18);cyl((31,2.6,21),(30.3,2.6,22.6),.78,CHR,r2=.9,bev=.05);ball((31,2.6,21.2),.8,CHR)
    # panel details
    for s in(-1,1):
        prism([(25,6.1),(25,6.5),(33,6.5),(33,6.1)],s*6.3-.1,s*6.3+.1,BLK,.05)
        prism([(5,9.7),(5,10.5),(8.2,10.5),(8.2,9.7)],s*10.9-.08,s*10.9+.08,BLK,.04)
        for x in(24.8,33.8,41):cyl((x,s*6.2,7.4 if x<41 else 8.9),(x,s*6.45,7.4 if x<41 else 8.9),.26,STL,bev=.06)
        cyl((38.6,s*6.2,9.9),(38.6,s*6.6,9.9),.5,LMP,bev=.12)
        tube([(27.5,s*4.9,12.35),(27.5,s*4.9,13),(30,s*4.9,12.95),(30,s*4.9,12.3)],.17,CHR)
        tube([(20.8,s*7.6,21),(22.3,s*9.2,20.6)],.17,BLK);box(22,22.5,s*9.4-.9,s*9.4+.9,18.6,21.2,BLK,.18)
    # interior
    before=set(r.children);GROUP="Cab_Interior"
    box(7.4,9.2,-2.7,2.7,13,19.6,BLK,.6);box(8,13,-2.7,2.7,12.8,14.4,BLK,.5)
    prism([(18.2,12.8),(20.8,12.8),(20.4,16),(18.8,16.4)],-4,4,YEL,.35);cyl((19,0,15.4),(17.2,0,17.3),.28,STL);torus((17.1,0,17.4),1.75,.27,BLK,axis=(-.62,0,.78))
    GROUP="Driver"
    ball((11,0,16.6),2.3,BLU,(.85,1.05,1.2));ball((11.6,0,21.0),1.95,PNK,(1,1,1.02))
    ball((11.3,0,21.9),2.02,BLU,(1,1.02,.72));prism([(12.2,21.7),(14.7,21.6),(14.7,21.95),(12.2,22.1)],-1.3,1.3,BLU,.15)
    ball((10.1,0,20.7),1.3,HAIR,(.85,1.35,1));ball((13.6,0,20.7),.42,PNK)
    for s in(-1,1):
        ball((13.05,s*1.02,21.0),.3,BLK,(1,1,1.35));ball((11.5,s*1.95,20.8),.45,PNK)
        tube([(11.2,s*2.1,18.2),(13.4,s*2.7,16.6),(16,s*1.6,17.4)],.72,BLU);ball((16.6,s*1.5,17.7),.72,PNK)
        tube([(11.4,s*1.2,15),(15.4,s*1.4,15),(16.2,s*1.4,13.4)],.85,BLU);ball((16.8,s*1.4,13.3),.8,BLK,(1.4,1,.8))
    for o in set(r.children)-before:o.data.transform(Matrix.Translation((.9,0,-1.0)))
    return r
def hoe_bucket(px,pz,ang):
    R=lambda x,z:(px+x*math.cos(ang)-z*math.sin(ang),pz+x*math.sin(ang)+z*math.cos(ang))
    A=[math.radians(a) for a in range(70,306,8)]
    out=[(2.75*math.cos(a),-2.6+2.75*math.sin(a)) for a in A];inn=[(2.25*math.cos(a),-2.6+2.25*math.sin(a)) for a in A]
    prism([R(*p) for p in out+inn[::-1]],-3.6,3.6,YEL,.14)
    for s in(-1,1):prism([R(*p) for p in out],s*3.6-.22,s*3.6+.22,YEL,.12)
    for s in(-1,1):
        prism([R(x*.68,-2.6+(z+2.6)*.68) for x,z in out],s*3.86-.1,s*3.86+.1,YEL,.08)
    for i in(-1,0,1):prism([R(2.98*math.cos(a),-2.6+2.98*math.sin(a)) for a in A[3:-1]]+[R(2.7*math.cos(a),-2.6+2.7*math.sin(a)) for a in A[3:-1][::-1]],i*1.8-.22,i*1.8+.22,YEL,.08)
    a=A[-1];ex,ez=2.5*math.cos(a),-2.6+2.5*math.sin(a);t=(-math.sin(a),math.cos(a));n=(math.cos(a),math.sin(a))
    for i in range(4):
        y=-2.85+i*1.9
        prism([R(ex-t[0]*.5+n[0]*.35,ez-t[1]*.5+n[1]*.35),R(ex+t[0]*1.3,ez+t[1]*1.3),R(ex-t[0]*.5-n[0]*.35,ez-t[1]*.5-n[1]*.35)],y-.45,y+.45,STL,.08)
    for s in(-1,1):prism([R(-1,-.4),R(-.7,.7),R(.7,.7),R(1,-.4)],s*1.45-.2,s*1.45+.2,YEL,.12)
    pin(px,pz,1.9,.5)
def hoe(low):
    global GROUP
    GROUP="Backhoe_"+("Lowered" if low else "Raised")
    r=new_root("hoe%d"%low)
    if not low:
        prism(path([(10.4,2.6),(11.6,11),(7.6,20.6)],(1.5,1.7,1.05)),-1.35,1.35,YEL,.28)
        prism(path([(8.2,21.3),(2.9,6.4)],(1.25,.85)),-1.0,1.0,YEL,.25)
        for s in(-1,1):prism(path([(8.9,17.2),(7.6,20.6)],(1.0,1.15)),s*1.55-.2,s*1.55+.2,YEL,.12)
        ram((4.6,17.2),(1.3,7.3),.62);ram((9.3,7),(6.6,16.6),.6)
        pin(7.6,20.6,2,.62);pin(10.4,2.6,2.3,.75)
        for s in(-1,1):box(8.6,12.2,s*2-.35,s*2+.35,.2,4.4,YEL,.3)
        box(11.2,12.4,-2.6,2.6,.4,4.2,YEL,.3)
        for s in(-1,1):
            prism(path([(10.7,5),(11.2,11),(8.5,16)],(.5,.62,.4)),s*1.35-.13,s*1.35+.13,YEL,.1)
            prism(path([(6.7,17.2),(3.9,9.2)],(.5,.36)),s*1.0-.13,s*1.0+.13,YEL,.1)
            tube([(11.7,s*.75,5.2),(12.0,s*.75,10),(11.1,s*.75,15),(9.6,s*.75,18.6)],.2,BLK)
            for z in(1.2,3.6):cyl((11.4,s*2.3,z),(11.4,s*2.5,z),.24,STL,bev=.05,n=6)
        hoe_bucket(2.75,5.6,0)
    else:
        prism(path([(21.6,4.4),(17.5,10.6),(9.3,10.7)],(1.4,1.8,1.05)),-1.35,1.35,YEL,.28)
        prism(path([(10.2,11.5),(3,5.6)],(1.25,.85)),-1.0,1.0,YEL,.25)
        for s in(-1,1):prism(path([(12.6,10.3),(9.3,10.7)],(1.0,1.15)),s*1.55-.2,s*1.55+.2,YEL,.12)
        ram((18.2,10.3),(10.9,12.6),.62);ram((8,11.7),(1.7,7.4),.58)
        pin(9.3,10.7,2,.62);pin(21.6,4.4,2.3,.75)
        for s in(-1,1):box(19.9,23.4,s*2-.35,s*2+.35,2.2,6.2,YEL,.3)
        box(22.6,23.9,-2.6,2.6,2.4,6,YEL,.3)
        for s in(-1,1):
            prism(path([(20.2,6.6),(17.3,9.6),(13.2,10.3)],(.5,.62,.4)),s*1.35-.13,s*1.35+.13,YEL,.1)
            prism(path([(8.0,9.7),(4.4,6.8)],(.5,.36)),s*1.0-.13,s*1.0+.13,YEL,.1)
            for z in(3,5.5):cyl((23,s*2.3,z),(23,s*2.5,z),.24,STL,bev=.05,n=6)
        hoe_bucket(2.85,5.0,0)
    return r
def loader_bucket(px,pz,ang,k=1):   # k: deeper bucket, same width
    R=lambda x,z:(px+k*(x*math.cos(ang)-z*math.sin(ang)),pz+k*(x*math.sin(ang)+z*math.cos(ang)))
    out=[(.5,3.4),(.05,2),(0,.3),(.3,-1.2),(1.1,-2.3),(2.4,-2.9),(7.4,-3)];inn=[(7.4,-2.55),(2.6,-2.4),(1.5,-1.95),(.8,-1),(.5,.3),(.55,1.9),(1,3.3)]
    prism([R(*p) for p in out+inn],-13,13,RED,.12)
    prism([R(*p) for p in[(.4,3.0),(1.5,3.0),(1.5,3.6),(.4,3.6)]],-13,13,RED,.2)
    for s in(-1,1):prism([R(*p) for p in out+[(7.4,-2.3),(2.2,3.4)]],s*13-.3,s*13+.3,RED,.18)
    prism([R(*p) for p in[(6.4,-2.62),(6.4,-3.12),(8.1,-3.0),(8.3,-2.85)]],-13.2,13.2,STL,.07)
    for s in(-1,1):
        prism([R(*p) for p in[(1.0,-1.6),(.75,1.2),(1.1,2.2),(5.6,-2.2),(2.2,-2.4)]],s*13.32-.1,s*13.32+.1,RED,.08)
        for q in((1.5,-1.4),(1.4,1.2),(4.4,-1.9)):
            c=R(*q);cyl((c[0],s*13.3,c[1]),(c[0],s*13.62,c[1]),.26,STL,bev=.06,n=6)
    for i in range(7):
        y=-11.7+i*3.9;prism([R(*p) for p in[(6.9,-2.35),(6.9,-3.2),(9.1,-2.95)]],y-.5,y+.5,STL,.09)
    for s in(-1,1):
        prism([R(*p) for p in[(.2,-1.6),(-1,-1),(-1,1.6),(.2,2.6)]],s*5-1.05,s*5-.7,RED,.1);prism([R(*p) for p in[(.2,-1.6),(-1,-1),(-1,1.6),(.2,2.6)]],s*5+.7,s*5+1.05,RED,.1)
def loader(high,x0=0,k=1,tilt=40):
    global GROUP
    GROUP="Loader_"+("Raised" if high else "Lowered")+("_Short" if x0 else "")
    r=new_root("loader%d_%d"%(high,x0))
    if not high:
        for s in(-1,1):
            y=s*5
            prism(path([(1,5.2),(5,5),(7.6,2.4)],(1.05,1.15,.8)),y-.65,y+.65,YEL,.2)
            ram((.6,9.4),(7.4,4.6),.6,y,.5);cyl((7.5,y-1.2,2.4),(7.5,y+1.2,2.4),.5,STL)
            cyl((1,y-.9,5.2),(1,y+.9,5.2),.6,STL)
        cyl((4.6,-5,4.6),(4.6,5,4.6),.85,YEL)
        loader_bucket(8.3,3.1,0)
    else:
        for s in(-1,1):
            y=s*5
            prism(path([(max(.9,x0+.9),.9+x0*.06),(max(12,x0+3),1.2),(22.4,2.8)],(.9,1.1,.8)),y-.65,y+.65,YEL,.2)
            if x0<9:prism(path([(9.6,1.6),(9.3,5)],(.8,.65)),y-.75,y+.75,YEL,.18)
            prism(path([(20.2,2.5),(20,5)],(.8,.6)),y-.75,y+.75,YEL,.18)
            a=max(9.4,x0+.8);ram((a,5),(20,5),.62,y,.55);ram((20.2,4.9),(22.6,4.0),.35,y,.5)
            cyl((22.4,y-1.2,2.8),(22.4,y+1.2,2.8),.5,STL)
            if x0<9:cyl((.9,y-.95,.95),(.9,y+.95,.95),.62,STL)
        for x in((14,) if x0<9 else (18.6,)):cyl((x,-5,1.9),(x,5,1.9),.85,YEL)
        loader_bucket(23.4,3.1,math.radians(tilt),k)
    return r
MODELS={} if globals().get("NOMODELS") else {"body":body(),"hoeU":hoe(0),"hoeD":hoe(1),"ldD":loader(0),"ldU":loader(1),"ldUt":loader(1,13)}
# id -> (model, view, yaw)   T=top S=side ; dir 0=down 1=left 2=up 3=right
ORDER=["body","hoeU","hoeD","ldD","ldU"];YAW=[-90,180,90,0]
def spec(i):
    d=i%4;m=ORDER[i//4]
    if m=="ldU" and d in(0,2):m="ldUt"
    return m,("T" if d in(0,2) else "S"),YAW[d]
ELEV={"T":74,"S":10}
sc.render.engine="CYCLES";cy=sc.cycles
try:
    p=bpy.context.preferences.addons["cycles"].preferences;p.compute_device_type="METAL";p.get_devices()
    for d in p.devices:d.use=True
    cy.device="GPU"
except Exception as e:print("CPU",e)
cy.samples=SPP;cy.use_denoising=True;cy.max_bounces=8;cy.sample_clamp_indirect=6
sc.render.film_transparent=True;sc.render.resolution_x=sc.render.resolution_y=RES
sc.render.image_settings.file_format="PNG";sc.render.image_settings.color_mode="RGBA"
try:sc.view_settings.view_transform="Khronos PBR Neutral"
except Exception as e:print(e)
w=bpy.data.worlds.new("w");sc.world=w
try:w.use_nodes=True
except Exception:pass
nt=w.node_tree;bg=next((n for n in nt.nodes if n.type=="BACKGROUND"),None) or nt.nodes.new("ShaderNodeBackground")
f=glob.glob("/Applications/Blender.app/Contents/Resources/*/datafiles/studiolights/world/sunset.exr");print("HDRI",f)
env=nt.nodes.new("ShaderNodeTexEnvironment");env.image=bpy.data.images.load(f[0]);nt.links.new(env.outputs[0],bg.inputs[0]);bg.inputs[1].default_value=.8
cam=bpy.data.objects.new("cam",bpy.data.cameras.new("cam"));cam.data.type="ORTHO";sc.collection.objects.link(cam);sc.camera=cam;cam.data.clip_end=1000
def sun(name,col,st,ang):
    l=bpy.data.lights.new(name,"SUN");l.color=col;l.energy=st;l.angle=math.radians(ang);o=bpy.data.objects.new(name,l);sc.collection.objects.link(o);return o
L=[(sun("key",(1,.84,.6),3.5,4),(-.62,.62,.62)),(sun("rim",(1,.62,.3),3.2,6),(.8,.5,-.35)),(sun("fill",(.7,.72,1),.5,40),(.6,-.1,.9))]
def basis(v):
    e=math.radians(ELEV[v]);back=Vector((0,-math.cos(e),math.sin(e)));right=Vector((1,0,0));upv=back.cross(right);return right,upv,back

def pbounds(objs,ax,M=Matrix()):
    dg=bpy.context.evaluated_depsgraph_get();lo=[1e9]*3;hi=[-1e9]*3
    for o in objs:
        ev=o.evaluated_get(dg);me=ev.to_mesh()
        for vt in me.vertices:
            p=M@vt.co
            for k,a in enumerate(ax):
                q=p.dot(a);lo[k]=min(lo[k],q);hi[k]=max(hi[k],q)
        ev.to_mesh_clear()
    return lo,hi
def aim(ax,c,scale):
    rt,u,b=ax;cam.location=c+b*200;cam.rotation_euler=Matrix((rt,u,b)).transposed().to_euler();cam.data.ortho_scale=scale
    for o,d in L:o.rotation_euler=(rt*d[0]+u*d[1]+b*d[2]).to_track_quat("Z","Y").to_euler()
