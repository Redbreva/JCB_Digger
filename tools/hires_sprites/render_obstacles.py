# args: outdir res samples   (every piece at one shared scale: 40 units across, ground point at the image centre)
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:];NOMODELS=True
exec(open(HERE+"/digger_model.py").read());exec(open(HERE+"/obstacle_model.py").read())
ELEV["O"]=42;sc.render.resolution_x=sc.render.resolution_y=int(a[1]);cy.samples=int(a[2])
M={n:f(i) for n,(f,i) in OBSTACLES.items()};bpy.context.view_layer.update();aim(basis("O"),Vector((0,0,0)),40)
for n in M:
    for k,r in M.items():
        for o in r.children:o.hide_render=k!=n
    sc.render.filepath=a[0]+"/%s.png"%n;bpy.ops.render.render(write_still=True);print("DONE",n,flush=True)
