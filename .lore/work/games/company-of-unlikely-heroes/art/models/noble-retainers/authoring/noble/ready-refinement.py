"""Bounded Ready F1 revision; start on exact native source and save only a new file."""
from pathlib import Path
import bpy, hashlib
from mathutils import Vector as V,Quaternion as Q
from math import radians
D=Path(__file__).resolve().parent;source=Path(bpy.data.filepath);target=D/'noble-composed.blend'
assert source==D/'noble-tailored.blend' and not target.exists()
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();assert sha(source)=='093d80127b6420b85df01a5ad11558f37cad237fbdf97a636dcd94e7aa731ca6'
s=bpy.context.scene;r=bpy.data.objects['Noble_Rig'];a=r.animation_data.action;assert a.name=='Noble | Ready' and s.frame_current==1
# Compare the evaluated transform of every other saved action on all authored frames after editing Ready.
def sample_others():
 d={}
 for action in bpy.data.actions:
  if action==a:continue
  r.animation_data.action=action
  for f in range(1,int(action.frame_range[1])+1):
   s.frame_set(f);d[(action.name,f)]=tuple(float(x) for b in r.pose.bones for row in b.matrix for x in row)
 r.animation_data.action=a;s.frame_set(1);return d
before=sample_others()
def key(n,q):
 p=r.pose.bones[n];p.rotation_quaternion=q;p.keyframe_insert(data_path='rotation_quaternion',frame=1,group=n);bpy.context.view_layer.update()
def axes(n,ang):
 rest=r.data.bones[n].matrix_local.to_quaternion();q=Q((0,0,1),radians(ang[2]))@Q((0,1,0),radians(ang[1]))@Q((1,0,0),radians(ang[0]));key(n,rest.inverted()@q@rest)
def aim(n,desired,roll=0):
 p=r.pose.bones[n];parent=p.parent;rest=p.bone.matrix_local.to_quaternion();base=parent.matrix.to_quaternion()@parent.bone.matrix_local.to_quaternion().inverted()@rest;v=V(desired).normalized();current=base@V((0,1,0));q=Q(v,radians(roll))@current.rotation_difference(v)@base;key(n,base.inverted()@q)
axes('chest',(1.0,0,-2));axes('head',(-1.0,0,6))
for side,k in [('L',1),('R',-1)]:
 # The far arm folds back; the near hand stays at the back/side rather than disappearing behind the torso.
 near=side=='R';aim('upper.'+side,(k*(.113 if near else .083),.116 if near else .144,-.232));aim('fore.'+side,(k*(-.072 if near else -.133),.052 if near else .064,-.19));aim('hand.'+side,(k*(-.065 if near else -.109),.019,-.10 if near else -.048),k*12)
assert before==sample_others();assert s.frame_current==1 and r.animation_data.action==a
bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(target));print('READY_ONLY',target,sha(target),'other_pose_samples',len(before),'original',sha(source),flush=True)
