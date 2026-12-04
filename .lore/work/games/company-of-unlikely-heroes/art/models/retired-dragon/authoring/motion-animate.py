import bpy,math,sys,hashlib
from pathlib import Path
from mathutils import Vector as V,Quaternion as Q,Matrix as M
from math import sin,cos,pi
r=bpy.data.objects['Retired Dragon | FK'];sc=bpy.context.scene;src=Path(bpy.data.filepath);assert hashlib.sha256(src.read_bytes()).hexdigest()=='f581b3de8157338927b30cf61f4d39a8b8ad3e9e60342101c0cfef334670f039';out=Path(sys.argv[-1]);assert not out.exists()
sc.frame_set(25);flight={b.name:b.rotation_quaternion.copy() for b in r.pose.bones};old=r.animation_data.action;old.use_fake_user=True;r.animation_data.action=None;sc.timeline_markers.clear();sc.render.fps=24
B={b.name:b for b in r.data.bones};P={n:b.parent.name if b.parent else None for n,b in B.items()};R={n:b.matrix_local.to_quaternion() for n,b in B.items()};I=Q();Z=V((0,0,0));X=V((1,0,0));Y=V((0,1,0));UP=V((0,0,1));legnames=['ForeN','HindF','ForeF','HindN'];studies={'Ready':73,'Walk':49,'Hit':31,'Defeat':49,'Roost':65,'Descent':81}
def smooth(t):t=max(0,min(1,t));return t*t*(3-2*t)
def env(f,seq):
 for (a,x),(b,y) in zip(seq,seq[1:]):
  if f<=b:return x+(y-x)*smooth((f-a)/(b-a))
 return seq[-1][1]
def turn(ax,a):return Q(ax,math.radians(a))
def local(n,axis,angle):return turn(R[n].inverted()@axis,angle)
def sgn(n):return -1 if n.endswith('N') else 1
for name,end in studies.items():
 a=bpy.data.actions.new('Retired Dragon | '+name);a.use_fake_user=True;r.animation_data.action=a;last={};saved={}
 # Posed FK coordinates solved offline; no temporary IK targets or constraints in delivered file.
 for f in range(1,end+1):
  t=(f-1)/(end-1);u=2*pi*t;q={n:I.copy() for n in B};shift=V((0,0,0));targets={n:V((0,0,0)) for n in legnames};flair=0;neck=head=roll=pitch=tail=0;fl=0;footroll={n:0 for n in legnames}; tuck=None
  if name=='Ready':
   breath=(1-cos(u))/2;shift.z=.031*breath;neck=-2.7*breath;head=1.1*breath;tail=2.9*sin(u);flair=1.8*breath
  if name=='Walk':
   shift.z=-.023+.014*cos(4*u);shift.x=.035*sin(u);roll=2.1*sin(u);pitch=1.65*sin(2*u);neck=-3.0*sin(2*u-.25);head=1.6*sin(2*u-.63);tail=4.6*sin(u-.35);flair=1.4*(1-cos(2*u))/2
   for n,off in [('HindN',.02),('ForeN',.26),('HindF',.52),('ForeF',.76)]:
    v=(t+off)%1;d=.275;dur=.74
    if v<dur:dy=(v/dur-.5)*d;lift=0
    else:
     x=(v-dur)/(1-dur);dy=(.5-x+sin(2*pi*x)*.19)*d;lift=(sin(pi*x)**1.65)*(.106 if 'Fore' in n else .084);footroll[n]=-9*sin(2*pi*x)*sin(pi*x)
    targets[n]=V((0,dy,lift))
  if name=='Hit':
   e=env(f,[(1,0),(4,-.11),(8,1),(13,.77),(24,-.09),(31,0)]);shift.z=-.135*e;shift.y=.075*e;roll=4*e;pitch=-4.8*e;neck=19*e;head=8*e;tail=env(f,[(1,0),(8,-3),(15,8),(23,-2),(31,0)]);flair=8*e
  if name=='Roost':
   e=env(f,[(1,0),(10,-.10),(33,.58),(48,1),(65,.96)]);shift.z=-.27*e;shift.y=.056*e;pitch=-4.5*e;roll=2.6*e;neck=21*e;head=8*e;tail=8.5*e;flair=env(f,[(1,0),(16,5),(32,8),(51,-1.1),(65,-1.0)])
  if name=='Defeat':
   e=env(f,[(1,0),(7,-.1),(13,.19),(22,.91),(29,1),(36,.97),(49,.97)]);shift.z=-.55*e;shift.x=-.20*e;roll=72*e;pitch=4*e;neck=21*e;head=15*e;tail=env(f,[(1,0),(14,-2),(25,-12),(37,4),(49,3)]);flair=env(f,[(1,0),(10,2),(18,19),(28,9),(40,5)]);tuck=None
   for n in legnames:
    v=max(0,e);near=n.endswith('N');targets[n]=V((-.38*v if near else -.05*v,.27*v if near else .15*v,(.48 if near else .035)*v));footroll[n]=(24 if near else 8)*v
  if name=='Descent':
   fl=env(f,[(1,1),(36,1),(48,.88),(58,.64),(72,.04),(81,0)]);bank=env(f,[(1,-14),(14,-21),(27,-12),(40,6),(51,2),(59,0)]);roll=bank;pitch=env(f,[(1,6),(24,9),(41,-7),(51,-4),(60,3),(72,0)]);shift.z=env(f,[(1,1.45),(15,1.30),(29,.97),(44,.37),(54,.02),(59,-.13),(70,-.04),(81,0)]);shift.x=env(f,[(1,-.38),(23,-.23),(43,-.055),(55,0)]);shift.y=env(f,[(1,.50),(23,.39),(42,.14),(55,0)]);neck=-pitch*.65;head=-pitch*.33;tail=env(f,[(1,8),(20,12),(41,-4),(57,-7),(72,2),(81,0)]);tuck=env(f,[(1,1),(29,1),(41,.68),(54,0)]);flair=0
   for n in B:q[n]=I.slerp(flight[n],fl)
  q['Body']=local('Body',Y,roll)@local('Body',X,pitch);q['Neck']=q['Neck']@local('Neck',X,neck);q['Head']=q['Head']@local('Head',X,head)
  tail_lift={'Walk':3.8,'Roost':max(0,-shift.z*73),'Hit':max(0,-shift.z*66),'Descent':max(0,-shift.z*62)}.get(name,0);q['Tail0']=q['Tail0']@local('Tail0',X,tail_lift)
  for j in range(1,7):q['Tail'+str(j)]=q['Tail'+str(j)]@local('Tail'+str(j),UP,tail*(.48+j*.05))
  for k,s in [('N',-1),('F',1)]:
   n='Humerus'+k;wing=flair if name!='Descent' else env(f,[(1,6),(11,18),(24,-14),(35,3),(45,18),(54,8),(62,-2),(75,0)])
   # rotate posed limb about the body longitudinal axis; preserve the approved ray poses.
   q[n]=local(n,Y,s*-wing)@q[n];n='Radius'+k;q[n]=local(n,UP,s*wing*.22)@q[n]
  def solve(n):
   par=P[n];qp=world(par) if par else I;return qp@R[n]@q[n]@R[n].inverted()
  cache={};hc={}
  def world(n):
   if n not in cache:cache[n]=solve(n)
   return cache[n]
  def hd(n):
   if n not in hc:
    par=P[n];hc[n]=hd(par)+world(par)@(B[n].head_local-B[par].head_local) if par else B[n].head_local+shift
   return hc[n]
  for n in legnames:
   names=[n+str(i) for i in range(4)];b0,b1,b2,b3=names;h,k,ank=[B[bn].head_local for bn in names[:3]];a=(k-h).length;b=(ank-k).length;start=hd(b0);dest=ank+targets[n]+(V((shift.x,shift.y,max(0,shift.z))) if name=='Descent' else Z);axis=(dest-start).normalized();d=min(a+b-.0002,max(abs(a-b)+.0002,(dest-start).length));along=(a*a-b*b+d*d)/(2*d);oldaxis=(ank-h).normalized();pole=(k-h)-oldaxis*(k-h).dot(oldaxis);pole-=axis*axis.dot(pole);pole.normalize();joint=start+axis*along+pole*math.sqrt(max(0,a*a-along*along));ends=[joint-start,start+axis*d-joint];
   for j,bn in enumerate(names):
    parq=world(P[bn]);dr=B[bn].tail_local-B[bn].head_local;target=dr.rotation_difference(ends[j]) if j<2 else turn(X,footroll[n]);q[bn]=R[bn].inverted()@parq.inverted()@target@R[bn];world(bn)
   if tuck is not None:
    for bn in names:q[bn]=(I if name=='Defeat' else q[bn]).slerp(flight[bn],max(0,min(1,tuck*(1.65 if name=='Defeat' else 1))))
  # Sample FK fine enough to retain sole placement in the lift/plant phases, without 24 keys/s for every channel.
  if name=='Walk':write=(f%2==1)
  elif name=='Ready':write=(f%6==1)
  else:write=(f%3==1 or f==end or f in (4,8,11,14,18,22,29,32,41,48,54,59,65,72))
  if write:
   for n,p in r.pose.bones.items():
    val=q[n];prev=last.get(n)
    if prev and prev.dot(val)<0:val.negate()
    p.rotation_quaternion=val;p.keyframe_insert('rotation_quaternion',frame=f,group=n);last[n]=val.copy()
   p=r.pose.bones['Body'];p.location=R['Body'].inverted()@shift;p.keyframe_insert('location',frame=f,group='Body')
 a=r.animation_data.action
 for layer in a.layers:
  for st in layer.strips:
   for bag in st.channelbags:
    for fc in list(bag.fcurves):
     keys=fc.keyframe_points
     if len(keys)>2 and max(k.co.y for k in keys)-min(k.co.y for k in keys)<1e-7:
      while len(keys)>2:keys.remove(keys[1],fast=True)
     for k in keys:k.interpolation='BEZIER';k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'
     fc.update()
 # Compress the down-side limbs and mantle as weight rolls onto the flank.
 # Conserve bone lengths; rotate proximal joints toward a contact plane at the underside,
 # before locating the complete body on the floor. Do not prop the chest up on its sail.
 if name=='Defeat':
  import numpy as np
  dg=bpy.context.evaluated_depsgraph_get();changes=[]
  for f in range(1,end+1):
   sc.frame_set(f);blend=env(f,[(1,0),(15,0),(24,.94),(29,1)]);grp={}
   def lowpoint(mesh):
    me=bpy.data.objects[mesh].evaluated_get(dg).data;arr=np.empty(len(me.vertices)*3,dtype='f');me.vertices.foreach_get('co',arr);pp=arr.reshape((-1,3));return V(pp[pp[:,2].argmin()])
   floor=lowpoint('01 | Torso and tail').z-.035
   for bn,mesh in [('ForeF0','03 | ForeF limb'),('HindF0','03 | HindF limb'),('HumerusF','04 | F sail and arm')]:
    pb=r.pose.bones[bn];point=lowpoint(mesh);v=point-pb.head;dist=v.length;hor=math.hypot(v.x,v.y);height=(floor-point.z)*blend
    if height>0 and dist>.02 and hor>.01:
     dz=min(dist*.999,v.z+height);h=math.sqrt(dist*dist-dz*dz);tar=V((v.x*h/hor,v.y*h/hor,dz));delta=v.rotation_difference(tar);absq=pb.matrix.to_quaternion();grp[bn]=pb.rotation_quaternion@(absq.inverted()@delta@absq)
    else:grp[bn]=pb.rotation_quaternion.copy()
   changes.append((f,grp))
  for f,grp in changes:
   for bn,val in grp.items():
    p=r.pose.bones[bn];p.rotation_quaternion=val;p.keyframe_insert('rotation_quaternion',frame=f,group=bn)
 # Contact cleanup on the two actions with airborne/tipped limbs. Correct only the body Z channel,
 # using evaluated skin rather than bone endpoints; armature object origin remains untouched.
 if name in ('Defeat','Descent'):
  import numpy as np
  dg=bpy.context.evaluated_depsgraph_get();keys=[]
  for f in range(1,end+1):
   sc.frame_set(f);low=100
   for o in r.children:
    me=o.evaluated_get(dg).data;vv=np.empty(len(me.vertices)*3,dtype='f');me.vertices.foreach_get('co',vv);low=min(low,vv[2::3].min())
   goal=(env(f,[(1,.72),(24,.58),(40,.22),(49,.080),(55,.005)]) if name=='Descent' else .005);base=r.pose.bones['Body'].location.copy();keys.append((f,base+R['Body'].inverted()@V((0,0,max(0,goal-low)))))
  for f,loc in keys:
   p=r.pose.bones['Body'];p.location=loc;p.keyframe_insert('location',frame=f,group='Body')
 for title,fr in {'Ready':[('Breathe in',37)],'Walk':[('Careful stride',1),('Weight crosses',25)],'Hit':[('Guarded recoil',8)],'Defeat':[('Yield',13),('Side contact',29),('Still',49)],'Roost':[('Release shoulders',33),('At rest',65)],'Descent':[('Bank',14),('Flare',45),('Feet take weight',57),('Fold',72)]}[name]:a.pose_markers.new(title).frame=fr
 print('BUILT',a.name,list(a.frame_range))
r.animation_data.action=bpy.data.actions['Retired Dragon | Walk'];sc.frame_start=1;sc.frame_end=49;sc.frame_set(1);bpy.ops.wm.save_as_mainfile(filepath=str(out))
