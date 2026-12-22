# Bushes, thistles, stones, lily pads and reeds. Origin = where the piece meets the ground; 1 unit = 1 BBC scanline.
import random
from mathutils import noise as mn
def vmat(name,c1,c2,rough=.6,scale=.5,bump=.0,bscale=3,coat=0,sss=0,ao=.42):
    """Two colours mixed by soft noise, darkened in the crevices."""
    m=mat(name,c1,rough,coat=coat,ao=False,sss=sss);nt=m.node_tree;b=next(n for n in nt.nodes if n.type=="BSDF_PRINCIPLED")
    tc=nt.nodes.new("ShaderNodeTexCoord");nz=nt.nodes.new("ShaderNodeTexNoise");nz.inputs["Scale"].default_value=scale;nz.inputs["Detail"].default_value=5
    nt.links.new(tc.outputs["Object"],nz.inputs["Vector"]);cr=nt.nodes.new("ShaderNodeValToRGB");e=cr.color_ramp.elements
    e[0].position=.36;e[1].position=.64;e[0].color=(*[lin(c) for c in c1],1);e[1].color=(*[lin(c) for c in c2],1);nt.links.new(nz.outputs[0],cr.inputs[0])
    a=nt.nodes.new("ShaderNodeAmbientOcclusion");a.inputs["Distance"].default_value=2.2;a.samples=8;nt.links.new(cr.outputs[0],a.inputs["Color"])
    mr=nt.nodes.new("ShaderNodeMapRange");mr.inputs["To Min"].default_value=ao;nt.links.new(a.outputs["AO"],mr.inputs["Value"])
    vm=nt.nodes.new("ShaderNodeVectorMath");vm.operation="SCALE";nt.links.new(cr.outputs[0],vm.inputs[0]);nt.links.new(mr.outputs[0],vm.inputs["Scale"]);nt.links.new(vm.outputs[0],b.inputs["Base Color"])
    if bump:
        n2=nt.nodes.new("ShaderNodeTexNoise");n2.inputs["Scale"].default_value=bscale;n2.inputs["Detail"].default_value=6;nt.links.new(tc.outputs["Object"],n2.inputs["Vector"])
        bp=nt.nodes.new("ShaderNodeBump");bp.inputs["Strength"].default_value=bump;bp.inputs["Distance"].default_value=.3;nt.links.new(n2.outputs[0],bp.inputs["Height"]);nt.links.new(bp.outputs[0],b.inputs["Normal"])
    return m
LEAF=[vmat("leaf%d"%i,a,b,.42,.35,coat=.25,sss=.08) for i,(a,b) in enumerate([((24,92,40),(40,122,48)),((36,116,46),(62,146,56)),((66,146,54),(104,176,66))])]
CORE=mat("core",(12,46,22),.9,ao=False)
BERRY=mat("berry",(228,58,24),.2,coat=1,ao=False,sss=.1)
THORN=[vmat("thorn%d"%i,a,b,.5,.4) for i,(a,b) in enumerate([((84,98,34),(112,122,44)),((126,134,56),(160,162,78))])]
TCORE=vmat("tcore",(58,70,26),(84,94,34),.8,.4)
PUR=mat("purple",(176,74,214),.5,sheen=.5,ao=False,sss=.1);PUL=mat("purple_light",(222,150,246),.5,ao=False,sss=.1)
GLD=mat("gold",(250,196,30),.5,sheen=.4,ao=False,sss=.1);GLL=mat("gold_light",(255,228,110),.5,ao=False,sss=.1)
ROCK=[vmat("rock%d"%i,a,b,.72,.45,.55,1.6) for i,(a,b) in enumerate([((128,126,124),(168,164,158)),((172,150,118),(206,186,152)),((104,102,106),(142,138,138)),((150,122,94),(188,164,134))])]
PAD=vmat("pad",(46,124,52),(88,164,66),.3,.3,.25,1.2,coat=.6);PADU=mat("pad_edge",(120,150,60),.4,ao=False)
PETAL=mat("petal",(255,166,204),.35,coat=.3,ao=False,sss=.15);PETW=mat("petal_white",(255,226,238),.35,coat=.3,ao=False,sss=.15)
REED=[vmat("reed%d"%i,a,b,.5,.3) for i,(a,b) in enumerate([((70,122,50),(104,150,62)),((120,156,70),(158,178,92))])];CAT=mat("cattail",(112,66,34),.85,bump=.5)
def blob(verts,faces,mats,idx):
    me=bpy.data.meshes.new("m");me.from_pydata(verts,[],faces);[me.materials.append(m) for m in mats]
    for p,i in zip(me.polygons,idx):p.material_index=i;p.use_smooth=True
    o=bpy.data.objects.new(GROUP,me);sc.collection.objects.link(o);o.parent=root;return o
def rdir(R,zmin=-.25):
    while 1:
        v=Vector((R.gauss(0,1),R.gauss(0,1),R.gauss(0,1))).normalized()
        if v.z>zmin:return v
def leaf(V,F,p,out,up,l,w,fold=.28,droop=.25):
    side=out.cross(up)
    side=(side if side.length>1e-3 else Vector((1,0,0))).normalized();n=side.cross(out).normalized();b=len(V)
    for t,k in((0,.12),(.35,1),(.7,.78),(1,0)):
        c=p+out*(l*t)-n*(droop*l*t*t)
        V.extend([c-side*w*k+n*fold*w*k,c,c+side*w*k+n*fold*w*k])
    for i in range(3):
        a=b+i*3;F.append((a,a+1,a+4,a+3));F.append((a+1,a+2,a+5,a+4))
def bush(i):
    global GROUP
    GROUP="Bush";r=new_root("bush%d"%i);R=random.Random(100+i);L=[]
    for k in range(R.choice([6,7])):
        a=2*math.pi*k/6+R.uniform(-.4,.4);d=R.uniform(3.4,6.2) if k else 0
        rr=R.uniform(3.6,5.0) if k else 5.8;L.append((Vector((math.cos(a)*d*1.15,math.sin(a)*d*.8,rr*.75+(3.2 if not k else R.uniform(0,1.4)))),rr))
    V=[];F=[];I=[]
    for c,rr in L:
        ball(c,rr*.86,CORE)
        for _ in range(int(rr*rr*17)):
            v=rdir(R);p=c+v*rr*R.uniform(.82,1.0)
            if p.z<.2 or any((p-c2).length<r2*.8 for c2,r2 in L if c2 is not c):continue
            out=(v*.75+rdir(R,-1)*.55+Vector((0,0,.15))).normalized();n0=len(F);leaf(V,F,p,out,v if abs(v.dot(out))<.95 else Vector((0,0,1)),R.uniform(1.3,2.0),R.uniform(.42,.62))
            h=v.z*.6+p.z*.07+R.uniform(-.35,.35);q=2 if h>.75 else 1 if h>.25 else 0;I+=[q]*(len(F)-n0)
    blob(V,F,LEAF,I)
    n=0
    while n<13:
        c,rr=R.choice(L);v=rdir(R,.05)
        if v.y>.35:continue
        p=c+v*(rr*1.1)
        if any((p-c2).length<r2 for c2,r2 in L if c2 is not c):continue
        ball(p,R.uniform(.5,.68),BERRY);n+=1
    return r
def flower(p,v,rad,m1,m2,R):
    V=[];F=[];I=[]
    for k in range(46):
        out=(v*R.uniform(.35,1.1)+rdir(R,-1)*.75).normalized();n0=len(F);leaf(V,F,p,out,v,rad*R.uniform(.8,1.15),rad*.14,droop=.1);I+=[k%2]*(len(F)-n0)
    blob(V,F,[m1,m2],I)
def thistle(i):
    global GROUP
    GROUP="Thistle";r=new_root("thistle%d"%i);R=random.Random(300+i);L=[(Vector((0,0,4.3)),4.9)]
    if i%2:L.append((Vector((4.6,-1.2,2.4)),2.9))
    if i>1:L.append((Vector((-4.7,-.8,2.6)),3.1))
    V=[];F=[];I=[]
    for c,rr in L:
        ball(c,rr*.9,TCORE)
        for _ in range(int(rr*rr*13)):
            v=rdir(R,-.5);p=c+v*rr*.84
            if p.z<0:continue
            out=(v+rdir(R,-1)*.28).normalized();n0=len(F);leaf(V,F,p,out,rdir(R,-1),rr*R.uniform(.34,.52),rr*.055,fold=.6,droop=.05);I+=[1 if R.random()<.35+.4*v.z else 0]*(len(F)-n0)
    blob(V,F,THORN,I)
    for k,(c,rr) in enumerate(L):
        g=(i+k)%2;v=Vector((R.uniform(-.25,.25),-.45,1)).normalized();flower(c+v*rr*.98,v,rr*.42,GLD if g else PUR,GLL if g else PUL,R)
    return r
def stone(i):
    global GROUP
    GROUP="Stone";r=new_root("stone%d"%i);R=random.Random(520+i)
    def one(c,s,m,seed):
        bm=bmesh.new();bmesh.ops.create_icosphere(bm,subdivisions=5,radius=1);off=Vector((seed*7.3,seed*3.1,seed*1.7))
        pl=[(rdir(R,-.4),R.uniform(.74,.9)) for _ in range(7)]
        for v in bm.verts:
            p=v.co.copy()
            for n,d in pl:
                e=p.dot(n)-d
                if e>0:p-=n*e*.82
            p*=1+.13*mn.noise(p*1.1+off)+.035*mn.noise(p*3.7+off);v.co=Vector((p.x*s[0],p.y*s[1],p.z*s[2]))
        bm.transform(Matrix.Translation(c)@Matrix.Rotation(R.uniform(0,6),4,"Z"));return add(bm,m)
    s=[(6,5,3.9),(5.2,5.4,4.4),(6.6,4.6,3.2),(4.8,4.6,3.6),(6,5.4,4.6),(5.4,4.4,3.0)][i];one(Vector((0,0,s[2]*.6)),s,ROCK[i%4],i+1)
    if i%2==0:one(Vector((5.6,-2.6,1.2)),(2.4,2.1,1.7),ROCK[(i+1)%4],i+11);one(Vector((-4.6,-3.6,.8)),(1.7,1.5,1.2),ROCK[(i+2)%4],i+21)
    return r
def lily(i):
    global GROUP
    GROUP="Lily";r=new_root("lily%d"%i);R=random.Random(700+i)
    for k,(x,y,q) in enumerate([[(0,0,5.4)],[(-2.6,.8,4.6),(4.6,-1.8,3.3)],[(0,0,5.0),(5.8,2.2,2.7),(-5.2,-2.4,2.9)]][i]):
        a0=R.uniform(0,6.28);V=[Vector((x,y,.25+k*.1))];N=72
        for j,(t,z) in enumerate(((.5,.12),(.93,.2),(1,.62))):
            for n in range(N+1):
                a=a0+.22+(2*math.pi-.44)*n/N;w=1+.02*math.sin(a*9+k);V.append(Vector((x+math.cos(a)*q*t*w,y+math.sin(a)*q*t*w,.25+k*.1+z+.05*math.sin(a*14)*t)))
        F=[(0,1+n,2+n) for n in range(N)];I=[0]*N
        for j in range(2):
            for n in range(N):b=1+j*(N+1)+n;F.append((b,b+N+1,b+N+2,b+1));I.append(j)
        blob(V,F,[PAD,PADU],I)
    if i!=1:
        c=Vector((.6,.4,.7));V=[];F=[];I=[]
        for ring,(n,el,l) in enumerate(((9,.35,3.3),(8,.85,2.9),(6,1.25,2.3))):
            for k in range(n):
                a=2*math.pi*(k+ring*.5)/n;o=Vector((math.cos(a)*math.cos(el),math.sin(a)*math.cos(el),math.sin(el)));n0=len(F);leaf(V,F,c,o,Vector((0,0,1)) if el<1 else Vector((-math.cos(a),-math.sin(a),.2)),l,.72,fold=.5,droop=-.18);I+=[ring%2]*(len(F)-n0)
        blob(V,F,[PETAL,PETW],I);ball(c+Vector((0,0,1.3)),.7,GLD)
    return r
def reeds(i):
    global GROUP
    GROUP="Reeds";r=new_root("reeds%d"%i);R=random.Random(900+i);V=[];F=[];I=[]
    for k in range(34):
        a=R.uniform(0,6.28);d=R.uniform(0,2.8);p=Vector((math.cos(a)*d*1.3,math.sin(a)*d*.7,0));o=Vector((math.cos(a)*R.uniform(.05,.42),math.sin(a)*.2-.05,1)).normalized()
        n0=len(F);leaf(V,F,p,o,Vector((0,-1,.1)),R.uniform(9,16),R.uniform(.28,.42),fold=.5,droop=.12);I+=[k%2]*(len(F)-n0)
    blob(V,F,REED,I)
    for k in range(3+i):
        x=(k-1.2)*1.5+R.uniform(-.4,.4);h=R.uniform(11,15);l=R.uniform(-.9,.9);y=R.uniform(-1,.6)
        tube([(x,y,0),(x+l*.4,y,h*.6),(x+l,y,h)],.13,REED[1]);cyl((x+l,y,h-3),(x+l*1.05,y,h),.52,CAT,bev=.35);cyl((x+l*1.05,y,h),(x+l*1.1,y,h+1.2),.09,REED[1],bev=0)
    return r
OBSTACLES={**{"bush_%d"%i:(bush,i) for i in range(5)},**{"thistle_%d"%i:(thistle,i) for i in range(4)},**{"stone_%d"%i:(stone,i) for i in range(6)},**{"lily_%d"%i:(lily,i) for i in range(3)},**{"reeds_%d"%i:(reeds,i) for i in range(2)}}
