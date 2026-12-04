import bpy,math
from mathutils import Quaternion
sc=bpy.context.scene;r=next(o for o in sc.objects if o.type=='ARMATURE');sc.frame_set(1)
for name,mesh in [('ForeN1','03 | ForeN limb'),('Tail3','01 | Torso and tail'),('Nape','02 | Face and horns'),('RayF2','04 | F sail and arm')]:
 o=bpy.data.objects[mesh];pb=r.pose.bones[name];orig=pb.rotation_quaternion.copy();dg=bpy.context.evaluated_depsgraph_get();p=[v.co.copy() for v in o.evaluated_get(dg).data.vertices];pb.rotation_quaternion=Quaternion((.8,.3,.5),.34);bpy.context.view_layer.update();delta=max((v.co-a).length for a,v in zip(p,o.evaluated_get(dg).data.vertices));print(name,'test deflection metres',delta);assert delta>.035;pb.rotation_quaternion=orig;bpy.context.view_layer.update()
for f,k in [(1,0),(25,1)]:
 sc.frame_set(f)
 for o in r.children:
  if o.data.shape_keys:
   val=o.data.shape_keys.key_blocks[1].value;print('Spread tension',o.name,f,val);assert abs(val-k)<.001
