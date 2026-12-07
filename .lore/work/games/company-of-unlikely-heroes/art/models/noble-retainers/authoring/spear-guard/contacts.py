"""Sample held-pole registration, actual surface ground clearance and stock view margins."""
import bpy
from mathutils import Vector as V,Euler
from bpy_extras.object_utils import world_to_camera_view
s=bpy.context.scene;r=bpy.data.objects['Spear Guard_Rig'];o=s.camera;o.rotation_euler=(1.150829196,0,-.435386419);o.data.ortho_scale=3.05;o.location=o.rotation_euler.to_matrix()@V((0,3.05*(248/320-.5),6));s.render.resolution_x=s.render.resolution_y=320
meshes=[ob for ob in s.objects if ob.type=='MESH'];gear=[ob for ob in meshes if ob.users_collection[0].name.startswith('05')];rest=None
for act in sorted(bpy.data.actions,key=lambda a:a.name):
 if act.name.endswith('Neutral T'):continue
 r.animation_data.action=act;minz=(100,0,'');ming=(100,0,'');margin=(1,0);err=0
 for f in range(1,int(act.frame_range[1])+1):
  s.frame_set(f);dg=bpy.context.evaluated_depsgraph_get();rel=r.pose.bones['hand.R'].matrix.inverted()@r.pose.bones['implement'].matrix
  if rest is None:rest=rel.copy()
  err=max(err,max(abs(a-b) for row,col in zip(rest,rel) for a,b in zip(row,col)))
  for ob in meshes:
   ev=ob.evaluated_get(dg);vs=ev.data.vertices;z=min(v.co.z for v in vs)
   if ob in gear:ming=min(ming,(z,f,ob.name))
   else:minz=min(minz,(z,f,ob.name))
   for v in (vs[j] for j in range(0,len(vs),12)):
    uv=world_to_camera_view(s,o,v.co);margin=min(margin,(min(uv.x,1-uv.x,uv.y,1-uv.y),f))
 print(act.name,'min body',minz,'min pole',ming,'sampled margin px',round(margin[0]*320,1),'frame',margin[1],'grip matrix err',round(err,6),flush=True);assert err<.0001
