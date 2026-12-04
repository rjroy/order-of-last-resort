import bpy,sys,math,json,os
from mathutils import Vector as V,Euler
from pathlib import Path
out=Path(sys.argv[-1]);sc=bpy.context.scene;c=sc.camera;rig=next(o for o in sc.objects if o.type=='ARMATURE');mes=[o for o in sc.objects if o.type=='MESH'];assert all(o.parent==rig and o.modifiers[0].object==rig for o in mes);assert all(abs(sum(g.weight for g in v.groups)-1)<1e-5 for o in mes for v in o.data.vertices);assert not bpy.data.libraries and not any(i.filepath for i in bpy.data.images);print('RIG',len(rig.pose.bones),len(mes),sum(len(o.data.polygons) for o in mes));assert all(not o.data.validate(verbose=False) for o in mes)
def coords():
 dg=bpy.context.evaluated_depsgraph_get();return [o.matrix_world@v.co for ob in mes for o in [ob.evaluated_get(dg)] for v in o.data.vertices]
cache={};bb=lambda p: ([min(v[i] for v in p) for i in range(3)],[max(v[i] for v in p) for i in range(3)])
for frame in (1,25):
 sc.frame_set(frame);cache[frame]=coords();print('BOUND',frame,bb(cache[frame]));
assert max((a-b).length for a,b in zip(cache[1],cache[25]))>1
for label,frame,ang,reso in [('ground',1,(-6,-2.3,2), (900,460)),('flight',25,(-4,-4,3.5),(900,590)),('ground-cast',1,None,(640,640)),('flight-cast',25,None,(896,896))]:
 sc.frame_set(frame);p=cache[frame];c.rotation_euler=(-V(ang)).to_track_quat('-Z','Y').to_euler() if ang else Euler((1.150829196,0,-.435386419));q=c.rotation_euler.to_quaternion();lo,hi=bb([q.inverted()@v for v in p]);ctr=(V(lo)+V(hi))*.5;c.location=q@(ctr+V((0,0,9)));w,h=reso;c.data.ortho_scale=max(hi[0]-lo[0],(hi[1]-lo[1])*w/h)*1.1 if ang else 2.44*w/256;assert (hi[0]-lo[0])<c.data.ortho_scale and hi[1]-lo[1]<c.data.ortho_scale*h/w;sc.render.resolution_x=w;sc.render.resolution_y=h;sc.render.filepath=str(out/(label+'.png'));assert not Path(sc.render.filepath).exists();bpy.ops.render.render(write_still=True);print('CAM',label,'span',hi[0]-lo[0],hi[1]-lo[1],'ortho',c.data.ortho_scale,flush=True)
