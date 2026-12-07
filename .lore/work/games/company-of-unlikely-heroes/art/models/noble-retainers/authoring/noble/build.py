"""Build the unarmed center portrait; convention: metres, +Z up, -Y front, anatomical L = +X."""
import bpy, bmesh, math, sys
from pathlib import Path
from math import pi, sin, cos, exp, radians
from mathutils import Vector as V, Quaternion as Q
HERE=Path(__file__).resolve().parent
OUT=HERE/(sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'noble.blend')
assert OUT.parent==HERE and not OUT.exists(), OUT
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene; s.render.fps=24; s.unit_settings.system='METRIC'
def coll(name):
 c=bpy.data.collections.new(name);s.collection.children.link(c);return c
M={}
for name,hexcode in {'Petrol':'30484A','Facing':'486163','Linen':'C9AD83','Brass':'BC924E','Leather':'755238','Boot':'49382E','Lining':'293D40','Breeches':'92785B','Skin':'CC956F','Lip':'A66956','Lid':'A27155','Hair':'493223','Copper':'694B32','Brow':'483025','Iris':'5E5340','Eye':'D7BC9C','Pupil':'342920'}.items():
 vals=[int(hexcode[i:i+2],16)/255 for i in (0,2,4)];rgba=tuple(((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in vals)+(1,);m=bpy.data.materials.new(name);m.diffuse_color=rgba;m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=rgba;b.inputs['Metallic'].default_value=.4 if name=='Brass' else 0;b.inputs['Roughness'].default_value=.43 if name in ('Brass','Hair','Copper') else .76;M[name]=m
bones={}
def bone(n,a,b,parent=None):bones[n]=(V(a),V(b),parent)
bone('root',(0,0,0),(0,.13,0));bone('hips',(0,0,.85),(0,0,1.12),'root');bone('chest',(0,0,1.12),(0,0,1.515),'hips');bone('head',(0,0,1.515),(0,0,1.88),'chest')
for side,k in [('L',1),('R',-1)]:
 for n,a,b,p in [('upper',(.202,0,1.444),(.484,0,1.444),'chest'),('fore',(.484,0,1.444),(.720,0,1.444),'upper.'+side),('hand',(.720,0,1.444),(.852,0,1.444),'fore.'+side),('thigh',(.103,0,.88),(.117,-.011,.484),'hips'),('shin',(.117,-.011,.484),(.123,0,.119),'thigh.'+side),('foot',(.123,0,.119),(.124,-.16,.05),'shin.'+side),('hem',(.128,0,1.053),(.17,0,.529),'hips')]:bone(n+'.'+side,(a[0]*k,*a[1:]),(b[0]*k,*b[1:]),p)
ad=bpy.data.armatures.new('Grounded FK | T bind');rig=bpy.data.objects.new('Noble_Rig',ad);s.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;rig.select_set(True);bpy.ops.object.mode_set(mode='EDIT')
for n,(a,b,p) in bones.items():
 e=ad.edit_bones.new(n);e.head=a;e.tail=b
 if p:e.parent=ad.edit_bones[p]
bpy.ops.object.mode_set(mode='OBJECT');ad.display_type='STICK';rig.show_in_front=False
C=coll('01 Tailoring'); binding='hips'
def blend(a,b,t):t=max(0,min(1,t));return {a:1-t,b:t}
def torso(v):return blend('hips','chest',(v.z-1.035)/.215)
def obj(n,rows,mat,weight=None,closed=True):
 rows=[list(map(V,r)) for r in rows];L=len(rows);N=len(rows[0]);vs=sum(rows,[]);fs=[tuple(reversed(range(N))),tuple(range((L-1)*N,L*N))]+[(j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i) for j in range(L-1) for i in range(N)];me=bpy.data.meshes.new(n);me.from_pydata(vs,[],fs);me.update();bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();o=bpy.data.objects.new(n,me);C.objects.link(o);me.materials.append(M[mat]);o.parent=rig
 for f in me.polygons:f.use_smooth=True
 for idx,v in enumerate(vs):
  weights=weight(v) if weight else {binding:1}
  for bn,w in weights.items():
   if w>0:(o.vertex_groups.get(bn) or o.vertex_groups.new(name=bn)).add([idx],w,'REPLACE')
 mod=o.modifiers.new('Tailored deformation','ARMATURE');mod.object=rig;mod.use_deform_preserve_volume=True;return o
angs=[2*pi*i/32 for i in range(32)]
def loft(n,rows,m,w=None):return obj(n,[[(x+rx*sin(t),y-ry*cos(t),z) for t in angs] for z,x,y,rx,ry in rows],m,w)
def ell(n,p,r,m,w=None):
 x,y,z=p;rx,ry,rz=r;return loft(n,[(z+rz*sin(t),x,y,rx*cos(t),ry*cos(t)) for t in [-1.56,-1.19,-.78,-.39,0,.39,.78,1.19,1.56]],m,w)
def tube(n,pts,rads,m,w=None,N=12):
 pts=list(map(V,pts));rows=[]
 for j,(p,r) in enumerate(zip(pts,rads)):
  tang=(pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)]).normalized();ref=V((0,1,0)) if abs(tang.y)<.88 else V((0,0,1));a=(ref-tang*ref.dot(tang)).normalized();b=tang.cross(a);u,v=r if isinstance(r,tuple) else (r,r);rows.append([p+a*(u*cos(2*pi*i/N))+b*(v*sin(2*pi*i/N)) for i in range(N)])
 return obj(n,rows,m,w)
def edge(n,pts,r,m,w=None):return tube(n,pts,[r]*len(pts),m,w,8)
# Two continuous front-to-back panels: centre fronts diverge below the waist, with closed facings.
levels=[(.515,.293,.177,.184),(.527,.292,.177,.18),(.67,.258,.178,.137),(.88,.211,.165,.072),(1.042,.169,.119,.024),(1.095,.168,.121,.019),(1.22,.184,.139,.015),(1.355,.206,.147,.015),(1.419,.229,.139,.022),(1.465,.195,.119,.036),(1.499,.098,.082,.21)]
for side,k in [('L',1),('R',-1)]:
 def coatwt(v,side=side):return blend('hips','hem.'+side,(1.04-v.z)/.29) if v.z<1.045 else torso(v)
 rows=[];surf=[]
 for z,rx,ry,gap in levels:
  row=[]
  for j in range(41):
   t=gap+(pi-gap-(.052 if z<.89 else .006))*j/40;f=1+.023*max(0,(1.06-z)/.54)*(cos(6*t-.42)+.55*cos(10*t));row.append(V((k*rx*sin(t)*f,-ry*cos(t)*f,z+.007*sin(3*t)*max(0,1-z))))
  rows.append(row+[V((p.x*.972,p.y*.972,p.z+.0005)) for p in reversed(row)]);surf.append(row)
 obj('Long fitted walking coat | '+side,rows,'Petrol',coatwt);edge('Narrow bound front | '+side,[r[0] for r in surf],.0035,'Brass',coatwt);edge('Bound lower hem | '+side,surf[1],.0032,'Brass',coatwt);edge('Princess seam | '+side,[r[12] for r in surf],.0026,'Facing',coatwt);edge('Back shaping | '+side,[r[29] for r in surf],.0022,'Facing',coatwt)
 # Tall, opening stand collar; front edges climb away from linen throat.
 rows=[]
 for lev in (0,.08,.9,1):
  row=[]
  for j in range(29):
   t=.24+.11*lev+(pi-.24-.11*lev)*j/28;z=1.468+lev*(.079+.028*sin(t));row.append(V((k*(.106+.002*lev)*sin(t),-(.091-.002*lev)*cos(t),z)))
  rows.append(row+[V((p.x*.93,p.y*.93,p.z)) for p in reversed(row)])
 binding='chest';obj('Standing collar | '+side,rows,'Petrol');edge('Gilt collar binding | '+side,rows[-1][:29],.0033,'Brass');edge('Collar opening | '+side,[r[0] for r in rows],.003,'Brass')
binding='chest';loft('Linen folded stock',[(1.451,0,0,.091,.085),(1.491,0,-.005,.096,.087),(1.536,0,-.002,.086,.082),(1.554,0,0,.08,.077)],'Linen');loft('Inner placket',[(.55,0,.008,.21,.143),(.81,0,.005,.191,.14),(1.048,0,0,.161,.116),(1.36,0,0,.20,.144),(1.462,0,0,.12,.105)],'Lining',lambda v:torso(v) if v.z>1.03 else blend('hips','hem.'+('L' if v.x>0 else 'R'),(1.03-v.z)/.33))
for j,(z,y) in enumerate([(1.359,-.15),(1.224,-.142),(1.08,-.124)]):
 pts=[(-.055,y+.006,z),(-.045,y-.004,z),(0,y-.008,z+.001),(.045,y-.004,z),(.055,y+.006,z)];tube('Frog clasp %d'%(j+1),pts,[(.006,.010),(.008,.016),(.009,.013),(.008,.016),(.006,.010)],'Leather',torso)
 for x in (-.043,.043):ell('Chased brass boss',(x,y-.011,z),(.014,.007,.015),'Brass',torso)
C=coll('02 Arms and open hands');
for side,k in [('L',1),('R',-1)]:
 def armwt(v,side=side):
  x=abs(v.x);return blend('chest','upper.'+side,(x-.145)/.089) if x<.236 else blend('upper.'+side,'fore.'+side,(x-.438)/.091)
 def sleeve(n,profiles,m,w):
  return obj(n,[[(k*x,ry*cos(t),1.444+rz*sin(t)) for t in angs] for x,ry,rz in profiles],m,w)
 sleeve('Shaped sleeve | '+side,[(.153,.06,.045),(.178,.078,.057),(.21,.084,.073),(.245,.085,.078),(.32,.069,.067),(.404,.064,.061),(.45,.065,.062),(.476,.062,.058),(.49,.06,.061),(.52,.061,.057),(.575,.064,.06),(.63,.057,.051),(.691,.044,.044)],'Petrol',armwt)
 binding='fore.'+side;sleeve('Fitted cuff | '+side,[(.605,.062,.059),(.615,.064,.06),(.679,.054,.049),(.698,.051,.047)],'Facing',None);sleeve('Fold of linen | '+side,[(.687,.047,.043),(.697,.049,.044),(.713,.043,.039)],'Linen',None)
 for x,r in ((.63,.062),(.668,.056)):
  ell('Cuff button | '+side,(k*x,-r*.85,1.444+.018),(.009,.006,.009),'Brass')
 binding='hand.'+side
 # Thumb faces anterior; hands extend in bind, naturally hanging empty in Ready.
 tube('Palm | '+side,[(k*x,y,1.444+z) for x,y,z in [(.699,0,0),(.724,-.002,0),(.749,-.004,-.001),(.776,-.004,-.003),(.792,-.003,-.004)]],[(.032,.026),(.033,.024),(.040,.025),(.041,.022),(.035,.018)],'Skin')
 for j,(y,length) in enumerate([(-.03,.067),(-.011,.074),(.008,.069),(.026,.055)]):
  tube('Finger %d | %s'%(j+1,side),[(k*(.779+length*f),y-.002*f,1.442-.012*f*f) for f in (0,.32,.68,.93,1)], [.012,.011,.009,.007,.003],'Skin',N=10)
 tube('Thumb | '+side,[(k*.735,-.025,1.45),(k*.751,-.04,1.45),(k*.774,-.05,1.446),(k*.793,-.052,1.435)],[.017,.016,.013,.006],'Skin')
C=coll('03 Breeches and boots')
for side,k in [('L',1),('R',-1)]:
 x=k*.122
 def legwt(v,side=side):return blend('thigh.'+side,'shin.'+side,(.535-v.z)/.113)
 loft('Pleated breeches | '+side,[(z,k*cx,y,rx,ry) for z,cx,y,rx,ry in [(.30,.123,0,.059,.062),(.323,.123,0,.068,.07),(.35,.123,.002,.083,.082),(.386,.12,-.003,.084,.087),(.42,.117,.001,.078,.082),(.455,.117,-.004,.083,.084),(.51,.116,-.006,.086,.09),(.67,.107,.002,.091,.1),(.82,.103,.004,.094,.1),(.9,.099,.006,.09,.102)]],'Breeches',legwt)
 binding='shin.'+side;loft('Tall boot quarters | '+side,[(z,x,y,a,b) for z,y,a,b in [(.089,0,.057,.067),(.13,0,.06,.069),(.176,.003,.058,.061),(.198,.004,.063,.066),(.22,.005,.061,.064),(.275,.002,.066,.072),(.313,.001,.072,.077),(.344,0,.073,.078)]],'Boot');loft('Turnover | '+side,[(.306,x,0,.073,.079),(.313,x,0,.078,.082),(.35,x,0,.076,.081)],'Leather')
 binding='foot.'+side;loft('Stacked welt | '+side,[(.005,x,-.055,.069,.135),(.017,x,-.055,.074,.14),(.033,x,-.055,.073,.139)],'Boot');loft('Polished vamp | '+side,[(.03,x,-.055,.073,.138),(.05,x,-.06,.074,.136),(.07,x,-.055,.07,.13),(.087,x,-.045,.067,.115),(.11,x,-.018,.061,.084),(.143,x,0,.059,.064)],'Leather')
C=coll('04 Portrait');binding='head'
loft('Neck and nape',[(1.488,0,.005,.064,.067),(1.56,0,0,.066,.066),(1.607,0,.004,.075,.072)],'Skin')
# Continuous jaw-to-brow section mesh: planar cheeks, narrow chin and recessed eye sockets.
profile=[(1.564,.029,.042,.022,-.054),(1.58,.057,.052,.047,-.044),(1.603,.077,.076,.071,-.019),(1.628,.089,.086,.085,-.008),(1.65,.095,.092,.094,-.006),(1.68,.103,.094,.1,-.004),(1.705,.107,.097,.103,-.004),(1.724,.109,.095,.107,-.003),(1.741,.11,.1,.108,-.003),(1.766,.109,.102,.111,-.002),(1.802,.109,.101,.11,0),(1.832,.098,.088,.1,.005),(1.858,.071,.066,.076,.007),(1.872,.035,.038,.041,.007)]
rows=[]
for z,rx,rf,rb,cy in profile:
 row=[]
 for i in range(64):
  t=2*pi*i/64;u=sin(t);v=cos(t);x=rx*u;y=cy-(rf if v>0 else rb)*math.copysign(abs(v)**.65,v);y+=.010*exp(-((abs(x)-.047)/.025)**2-((z-1.72)/.013)**2)*max(v,0);y-=.009*exp(-((abs(x)-.066)/.027)**2-((z-1.695)/.018)**2)*max(v,0);row.append((x,y,z))
 rows.append(row)
obj('Portrait | cheekbones, forehead and jaw',rows,'Skin')
for side,k in [('L',1),('R',-1)]:
 ell('Pinna | '+side,(k*.103,.001,1.687),(.021,.026,.04),'Skin');ell('Ear fold | '+side,(k*.118,-.008,1.69),(.006,.015,.022),'Lid');ell('Eye | '+side,(k*.047,-.093,1.72),(.025,.008,.011),'Eye');ell('Iris | '+side,(k*.047,-.1006,1.719),(.008,.0025,.009),'Iris');ell('Pupil | '+side,(k*.047,-.1023,1.719),(.0043,.0017,.0065),'Pupil');
 pts=[(.022,-.102,1.72),(.035,-.105,1.727),(.052,-.104,1.73),(.063,-.098,1.726),(.071,-.091,1.721)];tube('Upper eyelid | '+side,[(k*x,y,z) for x,y,z in pts],[.002,.003,.0034,.0024,.0015],'Lid');tube('Arched brow | '+side,[(k*x,y,z) for x,y,z in [(.022,-.105,1.741),(.036,-.106,1.746),(.054,-.103,1.749),(.074,-.09,1.743),(.081,-.084,1.739)]],[.0035,.0058,.005,.0038,.0018],'Brow')
loft('Tapered aquiline bridge',[(1.665,0,-.103,.008,.008),(1.671,0,-.117,.015,.016),(1.68,0,-.119,.018,.018),(1.69,0,-.112,.014,.018),(1.716,0,-.101,.012,.011),(1.744,0,-.098,.011,.008)],'Skin');
for k in [-1,1]:ell('Nose wing',(k*.013,-.112,1.673),(.011,.009,.007),'Skin')
tube('Cupid bow',[(-.032,-.091,1.64),(-.018,-.101,1.643),(-.006,-.104,1.645),(0,-.104,1.642),(.007,-.104,1.645),(.02,-.1,1.642),(.032,-.092,1.64)],[.0015,.0035,.004,.0035,.004,.003,.0015],'Lip');tube('Lower lip',[(-.024,-.097,1.636),(0,-.102,1.635),(.024,-.097,1.636)],[.0015,(.003,.0045),.0015],'Lip')
C=coll('05 Side-parted waves');binding='head'
def hairpoint(t,f):
 edge=1.682+.103*cos(t)+.009*sin(3*t+.4)+.012*sin(2*t);angle=math.acos((edge-1.743)/.169)*(1-f);return V((.132*sin(t)*sin(angle)-.009*cos(angle),.004-.133*cos(t)*sin(angle),1.743+.169*cos(angle)))
obj('Swept hair volume',[[hairpoint(2*pi*j/56,f) for j in range(56)] for f in (0,.14,.32,.52,.72,.9,.99)],'Hair')
for j in range(21):
 t=2*pi*j/21;pts=[]
 for f in (.88,.72,.5,.3,.14,.025,-.027):
  a=t+.76*(1-f)+.18*sin(2*pi*f+t);p=hairpoint(a,max(f,0));out=V((sin(a),-cos(a),.34));p+=out*(.004+.003*cos(j));p.z+=min(f,0)*.25;pts.append(p)
 tube('Combed S wave %02d'%j,pts,[.003,.009,.012,.014,.009,.006,.0025],'Copper' if j%4==0 else 'Hair')
for j in range(4):
 pts=[(.086-j*.009,-.045,1.842+j*.006),(.066-j*.012,-.08,1.872+j*.003),(.032-j*.012,-.099,1.876-j*.002),(.009-j*.015,-.112,1.856-j*.003),(.004-j*.017,-.118,1.824-j*.004),(-.005-j*.017,-.119,1.803-j*.004),(-.025-j*.015,-.112,1.799-j*.005)];tube('Swept forelock %d'%j,pts,[.006,.013,.018,.019,.015,.009,.0025],'Copper' if j==1 else 'Hair')
# Quaternion FK poses expressed about ground-space rest axes, not assumed bone roll.
X=V((1,0,0));Y=V((0,1,0));Z=V((0,0,1));I=Q()
def rotation(n,angles):
 q=Q(Z,radians(angles[2]))@Q(Y,radians(angles[1]))@Q(X,radians(angles[0]));r=ad.bones[n].matrix_local.to_quaternion();return r.inverted()@q@r

def pose(frame,mode='ready',phase=0):
 par={n:[0,0,0] for n in bones};offset=[0,0,0]
 if mode!='bind':
  par['chest']=[-3,0,-3];par['head']=[3,0,7]
  for side,k in [('L',1),('R',-1)]:
   par['upper.'+side]=[0,73*k,-4*k];par['fore.'+side]=[0,6*k,-8*k];par['hand.'+side]=[0,1*k,-5*k];par['thigh.'+side]=[-2*k,1*k,0];par['shin.'+side]=[2,0,0];par['hem.'+side]=[-1*k,0,0]
 if mode in ('walk','retreat'):
  walk=phase*(1 if mode=='walk' else -1);par['head'][2]=10 if mode=='retreat' else 3;par['chest'][0]=5 if mode=='retreat' else -7
  for side,k in [('L',1),('R',-1)]:
   par['thigh.'+side][0]=walk*k*21;par['shin.'+side][0]=max(0,-walk*k)*19;par['foot.'+side][0]=-walk*k*9;par['hem.'+side][0]=walk*k*17;par['upper.'+side][2]=-8*k+walk*12;par['fore.'+side][2]=-9*k+walk*5
 if mode=='hit':
  par['chest']=[12*phase,0,-16*phase];par['head']=[5*phase,0,16*phase];par['upper.L']=[0,73-28*phase,-4-28*phase];par['fore.R']=[0,-6+20*phase,8+37*phase]
 if mode=='fall':
  par['hips']=[-93*phase,8*phase,-5*phase];par['chest']=[6*phase,-4*phase,8*phase];par['head']=[13*phase,0,-14*phase];offset=[0,-.18*phase,-.70*phase];
  for side,k in [('L',1),('R',-1)]:
   par['upper.'+side]=[0,k*(73-22*phase),-k*(4+31*phase)];par['fore.'+side]=[0,k*(6+12*phase),-k*(8+30*phase)];par['thigh.'+side]=[phase*(4+6*k),k*3,0];par['shin.'+side]=[phase*(12-8*k),0,0];par['hem.'+side]=[phase*(3+3*k),0,0]
 for n,p in rig.pose.bones.items():
  p.rotation_mode='QUATERNION';p.rotation_quaternion=rotation(n,par[n]);p.location=ad.bones[n].matrix_local.to_quaternion().inverted()@V(offset) if n=='hips' else V((0,0,0));p.keyframe_insert(data_path='rotation_quaternion',frame=frame,group=n);p.keyframe_insert(data_path='location',frame=frame,group=n)
rig.animation_data_create();actions={}
for title,frames in {'Neutral T':[(1,'bind',0)],'Ready':[(1,'ready',0)],'Walk':[(1,'walk',1),(7,'walk',0),(13,'walk',-1),(19,'walk',0),(25,'walk',1)],'Retreat':[(1,'retreat',1),(7,'retreat',0),(13,'retreat',-1),(19,'retreat',0),(25,'retreat',1)],'Hit':[(1,'ready',0),(5,'hit',1),(10,'hit',.5),(17,'ready',0)],'Fall':[(1,'ready',0),(8,'hit',.7),(17,'fall',.6),(26,'fall',1)]}.items():
 act=bpy.data.actions.new('Noble | '+title);act.use_fake_user=True;rig.animation_data.action=act;actions[title]=act
 for f,mode,ph in frames:pose(f,mode,ph)
# Sample the uncorrected poses before adding pelvis translation keys so every foot/fall contact seats on ground.
for title,act in actions.items():
 if title=='Neutral T':continue
 rig.animation_data.action=act;corrections=[];hip=rig.pose.bones['hips'];local_up=ad.bones['hips'].matrix_local.to_quaternion().inverted()@V((0,0,1))
 obs=[o for o in s.objects if o.type=='MESH' and (title=='Fall' or o.name.startswith(('Stacked welt','Polished vamp')))]
 for f in range(1,int(act.frame_range[1])+1):
  s.frame_set(f);dg=bpy.context.evaluated_depsgraph_get();lowest=min(v.co.z for o in obs for v in o.evaluated_get(dg).data.vertices);corrections.append((f,hip.location.copy()+local_up*(.004-lowest)))
 for f,loc in corrections:
  hip.location=loc;hip.keyframe_insert(data_path='location',frame=f,group='hips')
rig.animation_data.action=actions['Ready'];s.frame_start=1;s.frame_end=26;s.frame_set(1);bpy.context.view_layer.update();s.view_settings.view_transform='Standard';bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(OUT));print('SAVED',OUT,len(bpy.data.meshes),len(ad.bones),list(actions))
