"""Tailor in native rest coordinates; retain the donor's pose library and skeleton."""
import bpy,bmesh,sys,math
from math import sin,cos,pi
from pathlib import Path
from mathutils import Vector
role,stage,out=sys.argv[sys.argv.index('--')+1:]; out=Path(out); assert not out.exists(); C,N,S=[role==r for r in ('caller','north','south')]; detail=stage=='finish'
r=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE'); H='pelvis' if S else 'hips'; prefix=r.animation_data.action.name.split(' | ')[0]; r.data.pose_position='REST'; bpy.context.view_layer.update()
col=bpy.data.collections.new(role.title()+' | Cut and sewn'); bpy.context.scene.collection.children.link(col)
def mat(name,lo,hi):
 m=bpy.data.materials.new(name); m.diffuse_color=(*hi,1); m.use_nodes=True; t=m.node_tree; bs=t.nodes.get('Principled BSDF'); bs.inputs['Roughness'].default_value=.89; noise=t.nodes.new('ShaderNodeTexNoise'); noise.inputs['Scale'].default_value=6.2; noise.inputs['Detail'].default_value=2.3; ramp=t.nodes.new('ShaderNodeValToRGB'); ramp.color_ramp.elements[0].position=.21;ramp.color_ramp.elements[0].color=(*lo,1);ramp.color_ramp.elements[1].position=.82;ramp.color_ramp.elements[1].color=(*hi,1);t.links.new(noise.outputs['Fac'],ramp.inputs[0]);t.links.new(ramp.outputs[0],bs.inputs['Base Color']);return m
cloth=mat('Petrol | worn wool',(.029,.065,.068),(.084,.157,.149)); shade=mat('Slate | folded wool',(.019,.039,.04),(.07,.102,.095)); flax=mat('Sand | weathered shoulder canvas',(.32,.232,.142),(.64,.509,.335)); welt=mat('Ochre | turned selvedge',(.19,.12,.064),(.39,.28,.15)); boot=mat('Umber | saddle hide',(.078,.041,.022),(.193,.103,.054)); hair=mat('Chestnut | swept locks',(.049,.021,.013),(.16,.074,.032)); brass=mat('Buckle | tarnished brass',(.19,.115,.058),(.34,.23,.112))
def remove(o):bpy.data.objects.remove(o,do_unlink=True)
for o in list(bpy.context.scene.objects):
 if o.type not in {'MESH','CURVE'}:continue
 n=o.name
 drop=('Fitted','Weighted split','Tail seam','Folded neck','Cast diagonal','Worn strap','Abraded patched','Simple iron','Short shoulder','Hammered','Dented kettle','Kettle brim','Helmet','Off-center','Scratched','Bound short','Bronze disk','Swept bronze','Forged compact','Waxed curling','Small chin','Recessed','Turned gold','Lapel','Row of coat','White high','Cravat','Gold brocade','Gold cuff','Low asym','Broad curled','Beaten','Inner crown','Drooping','Individual feather','Decorative brass','Polished baton','Baton mount','Baton lanyard','Silk tassel','Diagonal cloth puttee','Torso •','Open vest','Turned linen','Indigo mantle','Straw','Hat cord','Ochre sash','Wrapped sash','Sash knot','Hanging sash','Orchard hook','Folded sleeve cuff','Irregular rolled','Nape ringlet','Forelock','Hair base','Shaped curl','Moustache','Jaw following','Field-mended','Patch stitch')
 if (N and n.startswith(('Ear shell','Ear fold'))) or n.startswith(drop) or n.startswith(('Riding heel buckle',)):remove(o); continue
 if not S and n.startswith(('Gusseted field pouch','Pouch envelope flap','Pouch button','Waist buckle')):
  for v in o.data.vertices:
   if n.startswith('Waist buckle'): v.co.y-=.031
   else:v.co.x-=.023;v.co.y-=.115;v.co.z+=.061
 m=None
 if n.startswith(('Tapered forearm','Full gathered sleeve','Linen sleeve','Arm continuous skin')):m=cloth
 if n.startswith(('Gathered breeches','Knee gathering','Saddle of trousers','Trouser leg')):m=shade
 if n.startswith(('Wrist guard','Tapered shin','Folded riding','Welted pointed','Boot •','Turned leather','Waist belt','Gusseted')):m=boot
 if m:
  for slot in o.material_slots:slot.material=m
# Closed strips and lofts use rest-space armature weights, not animated-frame parent transforms.
def geo(name,vs,fs,weights,ms,indices=None,smooth=False):
 d=bpy.data.meshes.new(name);d.from_pydata(vs,[],fs);d.update();o=bpy.data.objects.new(name,d);col.objects.link(o);o.parent=r
 for m in ms:d.materials.append(m)
 for i,p in enumerate(d.polygons):p.material_index=indices[i] if indices else 0;p.use_smooth=smooth
 bm=bmesh.new();bm.from_mesh(d);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(d);bm.free()
 for i,w in enumerate(weights):
  for bone,v in w.items():
   if v>0:(o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)).add([i],v,'REPLACE')
 mod=o.modifiers.new('Wearer | FK deformation','ARMATURE');mod.object=r;return o
def rings(name,rows,m,bone,rowslots=None,smooth=True,loop=True):
 n=len(rows[0]);vs=sum(rows,[]);fs=[];idx=[]
 for j in range(len(rows)-1):
  for i in range(n if loop else n-1):
   k=(i+1)%n;fs.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i));idx.append(rowslots[j] if rowslots else 0)
 if loop:fs+=[tuple(range(n-1,-1,-1)),tuple(range(len(vs)-n,len(vs)))];idx+=[0,0]
 else:
  z=len(vs)-n
  for i in range(n-1):fs.append((z+i,z+i+1,i+1,i));idx.append(0)
 if not loop:
  for i in (0,n-1):fs.append(tuple(j*n+i for j in range(len(rows))));idx.append(0)
 return geo(name,vs,fs,[bone(v) if callable(bone) else {bone:1} for v in vs],m,idx,smooth)
def sp(x,e):return math.copysign(abs(x)**e,x)
def circ(rx,ry,z,n=32,e=.9,cx=0,cy=0):return [(cx+rx*sp(sin(a),e),cy-ry*sp(cos(a),e),z(a) if callable(z) else z) for a in [2*pi*i/n for i in range(n)]]
waist,shoulder,w,dep=(.939,1.461,.255,.161) if C else ((.846,1.372,.313,.196) if N else (1.107,1.528,.281,.165)); clamp=lambda x:max(0,min(1,x))
def trunk(v):
 k=clamp((v[2]-waist-.015)/.22); leg=.76*clamp((waist-.06-v[2])/.22);return {H:1-k-leg,'chest':k,'thigh.'+('L' if v[0]>0 else 'R'):leg}
def shoulderbind(v):
 x=v[0]; side='L' if x>0 else 'R'; k=.77*clamp((abs(x)-w*.62)/(w*.76));return {'chest':1-k,'upper.'+side:k}
# Outline first: seamed frock, shoulder pitch and role-specific lower sweep.
hem=waist-(.32 if S else .264); hemz=lambda a:hem+(-.105*sin(a) if S else .012*cos(3*a))+.06*max(0,cos(a))**30
rows=[circ(w*1.13,dep*1.38,lambda a:hemz(a)+.007),circ(w*1.16,dep*1.41,hemz),circ(w*1.16,dep*1.40,lambda a:hemz(a)+.024),circ(w*1.03,dep*1.25,hem+.13),circ(w*.78,dep*.92,waist),circ(w*.87,dep*1.04,waist+.12),circ(w*1.03,dep*1.13,shoulder-.14),circ(w,dep,shoulder+.029),circ(.105,.105,shoulder+.078)]
rings('Road jacket | cutaway skirt and fitted waist',rows,[cloth,shade],trunk,[1,1,0,0,0,0,0,0]);
if detail:
 # Turned front edge follows the skirt through the waist to the yoke.
 seam=[]
 for j in range(8):
  x,y,z=rows[j][0];x+=-.017 if not S else .016*(j-3);seam.append(circ(.009,.006,z,n=8,cx=x,cy=y-.002))
 rings('Frock | narrow turned placket',seam,[shade],trunk)
# Yoke follows an oval shoulder saddle. Front binding turns inward at the closure and South wraps off center.
span=.435 if N else (.408 if S else .39); top=shoulder+.131
angles=[.035+(2*pi-.07)*i/44 for i in range(45)]; rows=[]
for t,underside in [(0,0),(.32,0),(.66,0),(.94,0),(1,0),(1,.011),(.5,.013),(0,.013)]:
 row=[]
 for a in angles:
  a=a+(.78-1.63*t if S else 0);ss,cc=sin(a),cos(a); endx=span*sp(ss,.89);endy=-(dep+.068)*sp(cc,.72); front=max(cc,0); dip=(.067 if not S else .146)*front**1.9; notch=.049*front**40 if not S else -.039*ss*front; h=top-(.105+dip-notch)*t**2.5+.052*sin(pi*t)*abs(ss)-underside
  x=(.11*ss)*(1-t)+endx*t; y=-.114*cc*(1-t)+endy*t
  if S:y-=.022*t*front;h+=.079*ss*t
  row.append((x,y,h));
 rows.append(row)
rings('Shoulder yoke | turned open saddle' if not S else 'Shoulder yoke | bias-cut crossover',rows,[flax,welt],shoulderbind,[0,0,0,1,1,1,1],False,False)
if C:
 agrid=[.53+(2*pi-1.06)*i/32 for i in range(33)];rows=[]
 for z,rx,ry in [(1.535,.097,.096),(1.548,.12,.117),(1.695,.176,.161),(1.705,.175,.16),(1.703,.163,.149),(1.545,.095,.093)]: rows.append([(rx*sp(sin(a),.78),-.015-ry*sp(cos(a),.78),z-.012*cos(a)) for a in agrid]);
 rings('Standing collar | square-cut split throat',rows,[shade,welt],'chest',[0,0,1,1,0],False,False)
 # Scalloped hairline plus individually tapered swept locks on crown, not a hat.
 rows=[circ(.124,.147,lambda a:1.753+.063*cos(a)+.013*sin(7*a),cy=-.018),circ(.132,.152,1.824,cy=-.021),circ(.123,.14,1.871,cy=-.01),circ(.093,.104,1.899,cx=.009),circ(.03,.048,1.911,cx=.017)]
 rings('Bare head | cropped chestnut hairline',rows,[hair],'head');
 if detail:
  for i in range(11):
   a=2*pi*i/11; x=.095*sin(a);y=-.107*cos(a)-.016;z=1.815+.027*cos(a); path=[(x,y,z,.022),(x*.98,y*.98,z+.038,.045),(x*.82+.012,y*.82+.011,z+.063,.041),(x*.60+.033,y*.60+.014,z+.081,.029),(x*.43+.072,y*.43+.022,z+.098,.003)];rings('Swept lock %02d'%i,[circ(rad,.81*rad,zz,9,cx=xx,cy=yy) for xx,yy,zz,rad in path],[hair],'head')
if N:
 # Crown flattens across top. Lower cheek wings frame the face rather than masking it.
 agrid=[.77+(2*pi-1.54)*i/36 for i in range(37)]; rows=[]
 for z,rx,ry,tip in [(1.423,.18,.167,1),(1.444,.183,.17,1),(1.595,.166,.173,.18),(1.726,.163,.178,0),(1.753,.154,.173,0),(1.742,.14,.153,0),(1.586,.143,.15,.1),(1.43,.165,.151,1)]:rows.append([(rx*sp(sin(a),.68),-.021-ry*sp(cos(a),.68),z-.045*tip*cos(2*a-1.4)) for a in agrid]);
 rings('Blunt hood | face opening and cheek wings',rows,[shade,cloth],'head',[1,0,0,0,1,0,0],False,False)
 rings('Blunt hood | boxed crown', [circ(rx,ry,lambda a:z+d*cos(a),e=.65,cy=-.018) for rx,ry,z,d in [(.152,.17,1.711,.013),(.166,.182,1.732,.012),(.164,.174,1.795,.006),(.147,.157,1.831,.004),(.109,.125,1.842,.003),(.06,.078,1.844,0)]],[shade,cloth],'head',[0,0,1,1,1])
if S:
 rings('Watch cap | soft crown', [circ(rx,ry,z,cx=dx,cy=.001+dy) for rx,ry,z,dx,dy in [(.135,.129,1.864,0,0),(.153,.147,1.912,.001,0),(.145,.141,1.979,-.009,.007),(.114,.116,2.017,-.018,.014),(.052,.064,2.037,-.024,.012),(.018,.026,2.038,-.026,.014)]],[cloth],'head')
 rings('Watch cap | bias-rolled brimless band',[circ(rx,ry,lambda a:z+.019*sin(a)+.012*cos(a),cy=-.003) for z,rx,ry in [(1.848,.137,.132),(1.853,.15,.144),(1.868,.158,.154),(1.909,.158,.155),(1.923,.147,.146)]],[shade,cloth],'head',[0,0,1,0]);
# Sleeves taper along each donor's rest arm, with rolled working cuffs.
for sgn,side in [(-1,'R'),(1,'L')]:
 b=r.data.bones['fore.'+side];u=b.head_local.copy();v=b.tail_local.copy();axis=(v-u).normalized();forward=Vector((0,-1,0));up=axis.cross(forward).normalized();
 def sleeve(t,rad):
  cen=u.lerp(v,t);return [tuple(cen+forward*(rad*cos(a))+up*(rad*1.04*sin(a))) for a in [2*pi*i/20 for i in range(20)]]
 rings('Working sleeve | '+side,[sleeve(t,rr) for t,rr in [(-.06,.093),(.05,.102),(.25,.098),(.5,.084),(.71,.075),(.93,.064)]],[cloth],'fore.'+side)
 rings('Folded wrist cuff | '+side,[sleeve(t,rr) for t,rr in [(.68,.076),(.68,.088),(.74,.089),(.97,.079),(1,.072),(1,.063)]],[boot,welt],'fore.'+side,[0,1,0,0,0]);
 if N:
  b=r.data.bones['shin.'+side]; x=b.head_local.x;rings('Boot top | '+side,[circ(rx,rx*.99,z,cy=-.035,cx=x) for z,rx in [(.295,.084),(.30,.098),(.383,.116),(.398,.11)]],[boot],'shin.'+side)
if not S:
 rings('Field belt | weathered saddle band',[circ(w*.83,dep*1.015,waist+dz) for dz in [-.037,-.03,.031,.036]],[boot],H)
if S:
 rings('Field belt | slung waist',[circ(rx,ry,lambda a:z+.025*sin(a)) for rx,ry,z in [(.219,.159,1.079),(.235,.172,1.084),(.237,.175,1.151),(.220,.158,1.16)]],[boot],H)
 if detail:
  rings('Hip pouch | gusset',[circ(rx,ry,z,16,.45,.193,-.089) for rx,ry,z in [(.067,.04,.885),(.079,.055,.898),(.084,.056,1.047),(.071,.046,1.064)]],[boot],H)
  rings('Hip pouch | folded flap',[circ(rx,ry,z,16,.5,.193,-.092) for rx,ry,z in [(.073,.057,.996),(.084,.062,1.009),(.083,.059,1.064),(.064,.046,1.07)]],[welt],H)
  rings('Belt clasp | squared brass',[circ(rx,ry,z,16,.35,-.037,-.166) for rx,ry,z in [(.042,.012,1.084),(.048,.018,1.09),(.048,.017,1.144),(.042,.012,1.15)]],[brass],H)
# Ordinary Ready must present an upright caller and an unobstructed open left palm.
r.data.pose_position='POSE';bpy.context.scene.frame_set(1);bpy.context.view_layer.update();
if S:r.scale=(.93,)*3
if C:
 # Model a longer relaxed fan from the donor's editable palm and four finger meshes.
 for o in bpy.context.scene.objects:
  if o.name.startswith(('Palm heel L','Separate extended finger','Open thumb')):
   for v in o.data.vertices:
    p=v.co;p.x=.765+(p.x-.765)*1.57;p.y*=1.42;p.z=1.461+(p.z-1.461)*1.16
 from mathutils import Quaternion
 act=r.animation_data.action; assert act.name.endswith('Ready'); bones=['hips','chest','head','upper.L','fore.L','hand.L','upper.R','fore.R'];
 def aim(name,direction):
  pb=r.pose.bones[name]; now=(pb.tail-pb.head).normalized(); mat=pb.matrix.copy(); mat=now.rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4() @ mat;mat.translation=pb.head;pb.matrix=mat;bpy.context.view_layer.update()
 frames=range(1,34,4)
 for f in frames:
  bpy.context.scene.frame_set(f); wave=sin((f-1)/32*2*pi)
  for nm in bones[:3]:
   p=r.pose.bones[nm];q=p.matrix_basis.to_quaternion().slerp(Quaternion(),0 if nm=='hips' else .80);p.rotation_mode='QUATERNION';p.rotation_quaternion=q;bpy.context.view_layer.update()
  for nm,vec in [('upper.L',(.83,-.28,-.44)),('fore.L',(.76,-.47,.40+.04*wave)),('hand.L',(.86,-.50,.22)),('upper.R',(-.32,.02,-.95)),('fore.R',(-.04,-.35,-.88))]:aim(nm,vec)
  for j in range(4):
   p=r.pose.bones['finger_%d.L'%j];p.rotation_quaternion=Quaternion((0,0,1),(.16-j*.095));p.keyframe_insert(data_path='rotation_quaternion',frame=f,group=p.name)
  for nm in bones:
   p=r.pose.bones[nm];p.keyframe_insert(data_path='rotation_quaternion' if p.rotation_mode=='QUATERNION' else 'rotation_euler',frame=f,group=nm)
 # Store all modified bones in original rotation modes for compatibility with donor takes.
 for nm in bones[:3]:
  p=r.pose.bones[nm];original=bpy.data.actions[prefix+' | Hit'];bag=original.layers[0].strips[0].channelbag(original.slots[0]);paths=[fc.data_path for fc in bag.fcurves if '"'+nm+'"' in fc.data_path];
  if any(q.endswith('rotation_euler') for q in paths):
   rots=[]
   for f in frames:bpy.context.scene.frame_set(f);rots.append(p.rotation_quaternion.to_euler('XYZ'))
   p.rotation_mode='XYZ'
   for f,e in zip(frames,rots):p.rotation_euler=e;p.keyframe_insert(data_path='rotation_euler',frame=f,group=nm)
if S or N:
 from mathutils import Quaternion,Matrix
 end=41 if S else 33
 for f in range(1,end+1,4):
  bpy.context.scene.frame_set(f);wave=sin((f-1)*2*pi/(end-1));p=r.pose.bones['head'];mt=Matrix.Rotation(-.22+.035*wave,4,'Z')@Matrix.Rotation(-.07,4,'X')@r.data.bones['head'].matrix_local;mt.translation=p.head;p.matrix=mt;p.keyframe_insert(data_path='rotation_quaternion',frame=f,group='head');bpy.context.view_layer.update()
  if N:
   for nm,vec in [('upper.L',(.40,-.06,-.91)),('fore.L',(.20,-.63,-.71+.06*wave))]:
    p=r.pose.bones[nm];mt=p.matrix.copy();mt=(p.tail-p.head).normalized().rotation_difference(Vector(vec).normalized()).to_matrix().to_4x4()@mt;mt.translation=p.head;p.matrix=mt;p.keyframe_insert(data_path='rotation_quaternion',frame=f,group=nm);bpy.context.view_layer.update()
bpy.context.scene.frame_set(1);bpy.context.view_layer.update();bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
