
# args: JCB_Digger.blend out.png long_side samples   (isometric digger with a real ground shadow; the .blend is not changed)
import bpy,sys
a=sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.open_mainfile(filepath=a[0]);s=bpy.context.scene
bpy.ops.mesh.primitive_plane_add(size=600,location=(20,0,0));bpy.context.object.is_shadow_catcher=True
try:
    p=bpy.context.preferences.addons["cycles"].preferences;p.compute_device_type="METAL";p.get_devices()
    for d in p.devices:d.use=True
    s.cycles.device="GPU"
except Exception as e:print("CPU",e)
k=int(a[2])/max(s.render.resolution_x,s.render.resolution_y)
s.render.resolution_x=round(s.render.resolution_x*k);s.render.resolution_y=round(s.render.resolution_y*k);s.render.resolution_percentage=100
s.cycles.samples=int(a[3]);s.render.filepath=a[1];bpy.ops.render.render(write_still=True);print("DONE",s.render.resolution_x,s.render.resolution_y)
