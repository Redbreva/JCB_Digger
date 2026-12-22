
# args: outdir res samples fill|matched
# fill = every part fills its 300px cell; matched = every part at one shared scale + layout.json
import os,sys,json
HERE=os.path.dirname(os.path.abspath(__file__));a=sys.argv[sys.argv.index("--")+1:]
exec(open(HERE+"/digger_model.py").read());exec(open(HERE+"/meanie_model.py").read())
sc.render.resolution_x=sc.render.resolution_y=int(a[1]);cy.samples=int(a[2]);matched=a[3]=="matched"
ELEV["M"]=8
if matched:
    for i in range(4):MODELS["meanie%d"%i]=meanie(i)
bpy.context.view_layer.update()
OFF={"body":(0,0,0),"hoeU":(-12,0,4),"hoeD":(-24,0,1.5),"ldD":(44,0,1),"ldU":(24,0,13),"ldUt":(31,0,1)}
def sp(i):return spec(i) if i<20 else ("meanie%d"%(i-20),"M",0)
def bd(i):
    m,v,y=sp(i);return pbounds(MODELS[m].children,basis(v),Matrix.Rotation(math.radians(y),4,"Z"))
N=24 if matched else 20;B={i:bd(i) for i in range(N)}
wh=lambda i:max(B[i][1][k]-B[i][0][k] for k in(0,1))
S=280/max(wh(i) for i in range(4));META={"px_per_unit":S,"offset":{}}
for i in range(N):
    m,v,yaw=sp(i);ax=basis(v);lo,hi=B[i];cu,cv=(lo[0]+hi[0])/2,(lo[1]+hi[1])/2
    if matched:
        scale=300/S
        if i<20:
            d=i%4;l0,h0=B[d];bu,bv=(l0[0]+h0[0])/2,(l0[1]+h0[1])/2
            t=Matrix.Rotation(math.radians(yaw),3,"Z")@Vector(OFF[m]);tu,tv=t.dot(ax[0]),t.dot(ax[1])
            dx,dy=round((cu+tu-bu)*S),round((cv+tv-bv)*S);cu,cv=dx/S+bu-tu,dy/S+bv-tv
            META["offset"][i]=[dx,-dy]
    else:
        pair=i+2 if i%4<2 else i-2;scale=max(wh(i),wh(pair))*300/280
    aim(ax,ax[0]*cu+ax[1]*cv,scale)
    for k,r in MODELS.items():
        r.rotation_euler=(0,0,math.radians(yaw) if k==m else 0)
        for o in r.children:o.hide_render=k!=m
    sc.render.filepath=a[0]+"/s%02d.png"%i;bpy.ops.render.render(write_still=True)
    print("DONE",i,m,flush=True)
if matched:json.dump(META,open(a[0]+"/layout.json","w"))
