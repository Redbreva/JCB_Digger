# args: outdir res samples    pits (3 depths) and trapped Meanies (4 facings x 2 frames), 44 units across
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:];NOMODELS=True
for f in("digger","meanie","obstacle","pit"):exec(open(HERE+"/%s_model.py"%f).read())
ELEV["P"]=50;sc.render.resolution_x=sc.render.resolution_y=int(a[1]);cy.samples=int(a[2])
P=[pit(d) for d in(2.6,6,13)]
# invisible turf that hides the outside of the pit walls below ground
root=None;bm=bmesh.new();c0=[bm.verts.new((math.cos(t*math.pi/60)*q,math.sin(t*math.pi/60)*q,-.35)) for q in(PIT_R+2.4,60) for t in range(120)]
for t in range(120):bm.faces.new((c0[t],c0[(t+1)%120],c0[120+(t+1)%120],c0[120+t]))
add(bm,SOIL).is_holdout=True
M={(i,k):trapped(i,k) for i in range(4) for k in(0,1)};bpy.context.view_layer.update();aim(basis("P"),Vector((0,0,0)),44)
J=[("pit_%d"%d,[P[d]]) for d in range(3)]+[("pit_meanie_%d_%d"%q,[P[2],m]) for q,m in M.items()]
for n,show in J:
    for r in P+list(M.values()):
        for o in r.children:o.hide_render=r not in show
    sc.render.filepath=a[0]+"/%s.png"%n;bpy.ops.render.render(write_still=True);print("DONE",n,flush=True)
