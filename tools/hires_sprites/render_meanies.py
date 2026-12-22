
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:];NOMODELS=True
exec(open(HERE+"/digger_model.py").read());exec(open(HERE+"/meanie_model.py").read())
ELEV["M"]=8;sc.render.resolution_x=sc.render.resolution_y=int(a[1]);cy.samples=int(a[2])
M=[meanie(i) for i in range(4)];bpy.context.view_layer.update();ax=basis("M")
B=[pbounds(r.children,ax) for r in M];lo=[min(b[0][k] for b in B) for k in range(3)];hi=[max(b[1][k] for b in B) for k in range(3)]
aim(ax,ax[0]*(lo[0]+hi[0])/2+ax[1]*(lo[1]+hi[1])/2,max(hi[0]-lo[0],hi[1]-lo[1])*300/280)
print("DONE size",[round(hi[k]-lo[k],2) for k in(0,1)])
for i in range(4):
    for k,r in enumerate(M):
        for o in r.children:o.hide_render=k!=i
    sc.render.filepath=a[0]+"/s%02d.png"%(20+i);bpy.ops.render.render(write_still=True)
