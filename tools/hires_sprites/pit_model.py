# Dug pits with a crumbly spoil rim. Needs digger_model, meanie_model and obstacle_model loaded first.
SOIL=vmat("soil",(98,64,36),(142,98,58),.95,.5,.9,2.2,ao=.3);SOILD=vmat("soil_dark",(66,42,24),(104,70,42),.95,.6,.8,2.5,ao=.3)
BLADE=[vmat("blade%d"%i,a,b,.55,.08,sss=.06) for i,(a,b) in enumerate([((58,104,34),(76,128,42)),((80,136,48),(102,158,58)),((112,166,66),(134,184,80))])]
PIT_R=11.6
def pit_profile(x,y,deep):
    """Height at a point relative to the pit's centre, and how much bare soil is there (0-1)."""
    r=math.hypot(x,y);w=mn.noise(Vector((x*.16,y*.16,3.1+deep)))*1.5+mn.noise(Vector((x*.5,y*.5,8.2)))*.5
    q=r+w*.8;edge=PIT_R
    lip=2.0*math.exp(-((q-edge-1.5)/1.9)**2)*(1+.5*mn.noise(Vector((x*.45,y*.45,1))))
    t=max(0,min(1,(edge-q)/3.4+.12));t=t*t*(3-2*t)
    return lip*(1-t)-deep*t+.25*mn.noise(Vector((x*1.1,y*1.1,4)))*(1 if q<edge+4 else 0),max(0,min(1,(edge+5.0-q)/1.2))
def blade_clump(n,R,spread=1.6,tall=(2.2,4.2)):
    V=[];F=[];I=[]
    for _ in range(n):
        a=R.uniform(0,6.28);d=spread*math.sqrt(R.random());p=Vector((math.cos(a)*d,math.sin(a)*d,-.1));o=Vector((R.gauss(.1,.3),R.gauss(0,.3),1)).normalized()
        s=Vector((R.gauss(0,1),R.gauss(0,1),0)).normalized();n0=len(F);leaf(V,F,p,o,s,R.uniform(*tall),R.uniform(.13,.2),fold=.5,droop=R.uniform(.1,.32));I+=[R.choice((0,0,1,1,1,2))]*(len(F)-n0)
    return V,F,I
def pit(deep,seed=0,tufts=True):
    global GROUP
    GROUP="Pit";r=new_root("pit%d_%d"%(deep,seed));R=random.Random(60+seed);N=150;S=19.0;V=[];K=[];F=[]
    for j in range(N+1):
        for i in range(N+1):
            x,y=(i/N*2-1)*S,(j/N*2-1)*S;z,k=pit_profile(x,y,deep);V.append((x,y,z));K.append(k)
    for j in range(N):
        for i in range(N):
            a=j*(N+1)+i;q=(a,a+1,a+N+2,a+N+1)
            if min(K[v] for v in q)>.5:F.append(q)
    blob(V,F,[SOIL],[0]*len(F))
    for _ in range(70):
        a=R.uniform(0,6.28);d=PIT_R+R.gauss(2.0,1.3);x,y=math.cos(a)*d,math.sin(a)*d;s=R.uniform(.25,.85)
        bm=bmesh.new();bmesh.ops.create_icosphere(bm,subdivisions=2,radius=s)
        for v in bm.verts:v.co*=1+.35*mn.noise(v.co*2/s+Vector((a*9,0,0)))
        bm.transform(Matrix.Translation((x,y,pit_profile(x,y,deep)[0]+s*.3)));add(bm,SOILD if R.random()<.4 else SOIL)
    if tufts:
        for k in range(46):
            a=2*math.pi*k/46+R.uniform(-.06,.06);d=PIT_R+R.uniform(4.3,5.4);V,F,I=blade_clump(R.randint(5,9),R,1.0,(1.6,3.0));o=blob(V,F,BLADE,I);o.location=(math.cos(a)*d,math.sin(a)*d,0)
    return r
def trapped(i,frame,look=38,sink=-9.6):
    """A Meanie down in a pit, tipped back to glare up at the viewer; two frames of scrabbling."""
    m=meanie(i);m.name="trapped%d_%d"%(i,frame);m.rotation_euler=(math.radians(-look),math.radians(5 if frame else -5),0);m.location=(0,-3.2,sink+(1.4 if frame else 0));return m
