
def ramp_mat(name,stops,rough=.3):
    m=mat(name,stops[1][1],rough,coat=1,bump=.04,ao=False,sss=.05);nt=m.node_tree;b=next(n for n in nt.nodes if n.type=="BSDF_PRINCIPLED")
    tc=nt.nodes.new("ShaderNodeTexCoord");sp=nt.nodes.new("ShaderNodeSeparateXYZ");mr=nt.nodes.new("ShaderNodeMapRange");mr.inputs["From Max"].default_value=16
    cr=nt.nodes.new("ShaderNodeValToRGB");nt.links.new(tc.outputs["Object"],sp.inputs[0]);nt.links.new(sp.outputs[2],mr.inputs["Value"]);nt.links.new(mr.outputs[0],cr.inputs[0])
    e=cr.color_ramp.elements
    while len(e)<len(stops):e.new(.5)
    for q,(p,c) in zip(e,stops):q.position=p
    for q,(p,c) in zip(e,stops):q.color=(*[lin(v) for v in c],1)
    nt.links.new(cr.outputs[0],b.inputs["Base Color"]);return m
ROY=ramp_mat("royal",[(0,(22,44,168)),(.45,(48,88,232)),(1,(98,140,255))])
RLT=mat("royal_light",(118,154,255),.35,coat=.8,ao=False)
RDK=mat("royal_dark",(24,44,150),.35,coat=.8,ao=False)
NVY=mat("navy",(10,16,58),.35,coat=.6,ao=False)
IRI=mat("iris",(20,60,215),.15,coat=1,ao=False);EYE=mat("eyewhite",(250,250,250),.12,coat=1,ao=False);GLT=mat("glint",(255,255,255),.2,emit=1.5,ao=False)
def oball(c,d,r,m,s=(1,1,1),cutn=None):
    bm=bmesh.new();bmesh.ops.create_uvsphere(bm,u_segments=64,v_segments=40,radius=r)
    q=Vector(d).normalized().to_track_quat("Z","Y").to_matrix().to_4x4()
    bm.transform(Matrix.Translation(c)@q@Matrix.Diagonal((*s,1)))
    if cutn is not None:
        g=bm.verts[:]+bm.edges[:]+bm.faces[:]
        res=bmesh.ops.bisect_plane(bm,geom=g,plane_co=Vector(c)+cutn*r*.12,plane_no=cutn,clear_inner=True)
        ed=[x for x in res["geom_cut"] if isinstance(x,bmesh.types.BMEdge)];bmesh.ops.contextual_create(bm,geom=ed)
        return add(bm,m,.1,3)
    return add(bm,m)
def meanie(i):
    global GROUP
    GROUP="Meanie";r=new_root("meanie%d"%i)
    yaw,pit={0:(0,-11),1:(-33,-2),2:(0,11),3:(33,-2)}[i];gz={0:(0,-26),1:(-24,0),2:(0,30),3:(24,0)}[i]
    C=Vector((0,0,8.1));RR=(7.6,7.2,7.7)
    def dr(az,el):
        a,e=math.radians(az),math.radians(el);return Vector((math.cos(e)*math.sin(a),-math.cos(e)*math.cos(a),math.sin(e)))
    def surf(az,el,k=1):
        v=dr(az,el);return C+v*(k/math.sqrt(sum((v[j]/RR[j])**2 for j in range(3))))
    body_=ball(C,1,ROY,RR);sd=body_.modifiers.new('s','SUBSURF');sd.levels=sd.render_levels=2
    for s in(-1,1):
        ball((s*3.3,-2.2,.95),1.0,RDK,(2.2,2.5,.95))
        oball(surf(s*78,-16,1.0),dr(s*78,-50),1.35,ROY,(1,1,1.55))
        # eyes
        az=yaw+s*25;el=pit+17;e=surf(az,el,.84);R=2.6
        oball(e,dr(az,el),R,EYE)
        g=dr(az*.55+gz[0]-s*6,el*.4+gz[1]);oball(e+g*(R*.93),g,1.38,IRI,(1,1,.25));oball(e+g*(R*1.0),g,.82,NVY,(1,1,.25))
        gl=(g+Vector((-.17,0,.2))).normalized();oball(e+gl*(R*1.09),gl,.3,GLT,(1,1,.4))
        # lids: heavier toward the nose for a scowl
        vv=dr(az,el);side=dr(yaw+90,0)
        n=(Vector((0,0,1))+side*(s*-.42)-vv*(.62 if i!=2 else 1.05)).normalized();oball(e,vv,R*1.075,ROY,cutn=n)
        for a,b_,q in((52,34,.55),(66,18,.4),(46,48,.38)):oball(surf(yaw*.3+s*a,b_+8,.995),dr(yaw*.3+s*a,b_+8),q,RDK,(1,1,.25))
    oball(surf(yaw,pit-10,1.03),dr(yaw,pit-10),1.75,RED,(1.1,.95,.9))
    P=[surf(yaw+a,pit-37+5.5*(1-(a/19)**2),1.0) for a in range(-19,20,2)];tube(P,.24,NVY)
    t=surf(yaw+9,pit-34.6,1.0);cyl(t+Vector((0,0,.1)),t+dr(yaw+9,-20)*.25+Vector((0,0,-1.05)),.5,EYE,r2=.12,bev=.06)
    return r
