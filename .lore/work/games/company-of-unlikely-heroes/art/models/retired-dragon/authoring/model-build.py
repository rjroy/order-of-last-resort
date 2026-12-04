import bpy, math, sys, random, os
from mathutils import Matrix
from mathutils import Vector,Quaternion
from math import sin,cos,pi
from pathlib import Path
out=Path(sys.argv[-1]); assert not out.exists()
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; sc.unit_settings.system='METRIC'; random.seed(32)
V=Vector
# Design space: longitudinal +X, transverse +Y, up +Z. Convert to cast forward -Y.
def W(p):return V((p[1],-p[0],p[2]))*.86
def unit(p):return V(p).normalized()
def lerp(a,b,t):return V(a).lerp(V(b),t)
def mat(n,c):
 m=bpy.data.materials.new(n); m.diffuse_color=(*c,1); m.use_nodes=True;t=m.node_tree;bs=t.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.86;tex=t.nodes.new('ShaderNodeTexNoise');tex.inputs['Scale'].default_value=8;tex.inputs['Detail'].default_value=3;r=t.nodes.new('ShaderNodeValToRGB');r.color_ramp.elements[0].color=(*[a*.72 for a in c],1);r.color_ramp.elements[1].color=(*[min(1,a*1.27) for a in c],1);t.links.new(tex.outputs['Fac'],r.inputs[0]);t.links.new(r.outputs[0],bs.inputs['Base Color']);return m
M=[mat(n,c) for n,c in [('Lichen hide',(.19,.135,.052)),('Dorsal olive',(.245,.182,.062)),('Ochre scutes',(.31,.229,.096)),('Throat parchment',(.56,.423,.26)),('Old ivory',(.72,.575,.37)),('Worn horn annuli',(.395,.267,.14)),('Russet sail',(.44,.126,.046)),('Copper web',(.50,.161,.058)),('Oxblood knuckles',(.255,.09,.033)),('Deep umber',(.045,.024,.011)),('Old gold iris',(.69,.355,.079)),('Eye glint',(.95,.79,.54))]]
arm=bpy.data.armatures.new('Articulation');rig=bpy.data.objects.new('Retired Dragon | FK',arm);sc.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;rig.select_set(True);bpy.ops.object.mode_set(mode='EDIT');B={}
def bone(n,a,b,parent=None):
 x=arm.edit_bones.new(n);x.head=W(a);x.tail=W(b);B[n]=(V(a),V(b));
 if parent:x.parent=arm.edit_bones[parent]
 return n
bone('Body',(-.84,0,.95),(.62,0,1.16));bone('Neck',(.62,0,1.16),(1.43,0,1.48),'Body');bone('Nape',(1.43,0,1.48),(1.91,0,1.46),'Neck');bone('Head',(1.91,0,1.46),(2.7,0,1.31),'Nape')
tail=[(-.86,0,1.08),(-1.55,.03,1.0),(-2.18,.07,.67),(-2.65,-.01,.34),(-2.79,-.30,.21),(-2.62,-.63,.15),(-2.20,-.83,.11),(-1.88,-.89,.11)]
for j in range(7):bone('Tail%d'%j,tail[j],tail[j+1],'Tail%d'%(j-1) if j else 'Body')
legs={};wings={};aim={}
for s,k in [(-1,'N'),(1,'F')]:
 for hind in [False,True]:
  n=('Hind' if hind else 'Fore')+k;dx=-.10 if k=='F' else 0
  pts=[(-.83,.335,1.08),(-.56,.54,.68),(-1.06,.55,.34),(-1.01,.57,.13),(-.77,.62,.084)] if hind else [(.52,.315,1.20),(.31,.60,.78),(.66,.64,.30),(.70,.66,.14),(.94,.69,.084)]
  pts=[(x+dx,y*s,z) for x,y,z in pts];legs[n]=pts
  for i in range(4):bone(n+str(i),pts[i],pts[i+1],n+str(i-1) if i else 'Body')
 root=(.48,s*.34,1.45);el=(.15,s*.55,1.70);wr=(.64,s*.65,2.02);tips=[(-1.68,.41,1.34),(-1.60,.62,1.04),(-1.38,.85,.78),(-.91,.92,.76),(-.42,.81,.93)];tips=[(x,s*y,z) for x,y,z in tips];wings[k]=(root,el,wr,tips);bone('Humerus'+k,root,el,'Body');bone('Radius'+k,el,wr,'Humerus'+k);aim['Humerus'+k]=(-.19,s*.98,.35);aim['Radius'+k]=(.78,s*.66,.42)
 for i,t in enumerate(tips):
  name='Ray'+k+str(i);bone(name,wr,t,'Radius'+k);aim[name]=[(.27,s*.97,-.06),(-.18,s*.96,-.12),(-.61,s*.79,-.19),(-.86,s*.49,-.27),(-.98,s*.20,-.31)][i]
bpy.ops.object.mode_set(mode='OBJECT');arm.display_type='OCTAHEDRAL';rig.show_in_front=False
# Store logical assemblies, including small repeated plates, as editable mesh islands.
correct={};sets={};group='01 | Torso and tail';
def vert(p,w):
 v,f,ma,ws=sets.setdefault(group,([],[],[],[]));v.append(W(p));ws.append({w:1} if isinstance(w,str) else w);return len(v)-1
def face(ids,mi):v,f,ma,ws=sets[group];f.append(ids);ma.append(mi)
def loft(ps,rs,ws,mi,nn=12,style=None):
 rings=[];a0=None
 for j,(p,(ry,rz),w) in enumerate(zip(ps,rs,ws)):
  d=unit(V(ps[min(j+1,len(ps)-1)])-V(ps[max(0,j-1)]));side=V((0,1,0));side-=d*side.dot(d)
  if side.length<.05:side=V((1,0,0))-d*d.x
  side.normalize();up=d.cross(side).normalized();ring=[]
  for i in range(nn):
   t=i*2*pi/nn;ring.append(vert(V(p)+side*cos(t)*ry+up*sin(t)*rz,w))
  rings.append(ring)
 for j in range(len(ps)-1):
  for i in range(nn):face((rings[j][i],rings[j][(i+1)%nn],rings[j+1][(i+1)%nn],rings[j+1][i]),style(j,i,nn) if style else mi)
 face(tuple(reversed(rings[0])),mi);face(tuple(rings[-1]),mi)
def tube(ps,r,w,mi,nn=9):loft(ps,[(v,v) if not isinstance(v,tuple) else v for v in r],[w]*len(ps),mi,nn)
def oval(p,sz,w,mi):
 x,y,z=p;a,b,c=sz;ts=[-.997,-.78,-.37,.18,.65,.95,.997];loft([(x+a*t,y,z) for t in ts],[(b*math.sqrt(1-t*t),c*math.sqrt(1-t*t)) for t in ts],[w]*7,mi)
def scute(p,u,v,n,w,mi):
 p=V(p);u=V(u);v=V(v);n=V(n);ring=[vert(p+u*a+v*b,w) for a,b in [(1,0),(.36,.82),(-.20,1),(-1,.49),(-1,-.49),(-.20,-1),(.36,-.82)]];peak=vert(p-.25*u+n,w);face(tuple(reversed(ring)),mi)
 for i in range(7):face((ring[i],ring[(i+1)%7],peak),mi)
# Single ring loft from recurved tip to jaw socket: integrated belly, breech, shoulder and neck.
ps=list(reversed(tail)) + [(-.53,0,1.08),(-.06,0,1.09),(.35,0,1.15),(.62,0,1.21),(.86,0,1.30),(1.14,0,1.41),(1.43,0,1.48),(1.71,0,1.48),(1.96,0,1.47)]
rs=[(.012,.014),(.048,.045),(.085,.077),(.125,.10),(.165,.134),(.24,.21),(.39,.33),(.59,.50),(.67,.58),(.70,.64),(.65,.64),(.57,.57),(.45,.48),(.37,.36),(.31,.29),(.27,.25),(.24,.21)]
ws=['Tail6','Tail6','Tail5','Tail4','Tail3','Tail2','Tail1',{'Tail0':.55,'Body':.45},'Body','Body','Body',{'Body':.65,'Neck':.35},'Neck','Neck',{'Neck':.45,'Nape':.55},'Nape',{'Nape':.5,'Head':.5}];loft(ps,rs,ws,0,24,lambda j,i,n:3 if j>=11 and i>=15 and i<=20 else 0)
for j in range(3,len(ps)-1):
 p=V(ps[j]);ry,rz=rs[j];w=ws[j];d=unit(V(ps[j+1])-V(ps[j-1]));a=V((0,1,0));a=unit(a-d*d.dot(a));b=d.cross(a);span=(V(ps[j+1])-p).length
 for ii in range(2):
  t=ii*.48;pos=lerp(p,ps[j+1],t);rr=lerp((ry,rz,0),(*rs[j+1],0),t);ww=w if ii==0 else ws[j+1];
  for h in range(-4,12):
   ang=(h+(ii%2)*.45)*pi/14;normal=unit(a*cos(ang)+b*sin(ang));circ=unit(-a*sin(ang)+b*cos(ang));scute(pos+a*rr.x*cos(ang)*.99+b*rr.y*sin(ang)*.99,-d*min(.17,span*.36),circ*max(.025,rr.y*.142),normal*min(.025,rr.y*.09),ww,random.choice([0,1,1,2]))
 if j%1==0 and j<16:
  p=p+b*rz*.93;size=min(.23,rz*.53);tube([p,p+b*size*.55-d*size*.36,p+b*size-d*size*1.46],[size*.65,size*.45,.006],w,1)
# Long brow, low closed jaw, chin prickles and banded swept horns.
group='02 | Face and horns';w='Head'
ps2=[(1.70,0,1.48),(1.81,0,1.52),(2.00,0,1.55),(2.16,0,1.52),(2.34,0,1.46),(2.55,0,1.40),(2.72,0,1.40),(2.79,0,1.38)];loft(ps2,[(.20,.17),(.33,.26),(.38,.29),(.34,.235),(.26,.158),(.225,.13),(.19,.133),(.124,.08)],[w]*8,0,18)
loft([(1.85,0,1.41),(2.04,0,1.38),(2.23,0,1.345),(2.46,0,1.30),(2.68,0,1.29),(2.78,0,1.32)],[(.30,.16),(.36,.181),(.30,.151),(.246,.115),(.19,.089),(.104,.05)],[w]*6,3,16)
for s in [-1,1]:
 def side(ar):return [(x,y*s,z) for x,y,z in ar]
 tube(side([(1.98,.316,1.41),(2.18,.309,1.37),(2.42,.234,1.33),(2.65,.197,1.322),(2.765,.094,1.333)]),[.002,.017,.012,.010,.003],w,9)
 oval((2.152,s*.29,1.585),(.126,.065,.097),w,9);oval((2.174,s*.345,1.591),(.078,.029,.059),w,10);oval((2.20,s*.367,1.592),(.025,.013,.045),w,9);oval((2.211,s*.379,1.610),(.012,.007,.012),w,11)
 tube(side([(1.94,.28,1.72),(2.04,.323,1.70),(2.155,.347,1.645),(2.225,.31,1.633),(2.32,.232,1.59)]),[.045,.068,.044,.027,.008],w,1)
 oval((2.66,s*.162,1.455),(.072,.037,.05),w,2);oval((2.683,s*.184,1.464),(.038,.022,.032),w,9)
 for j in range(6):
  x=2.07+.099*j;y=.235-.019*j;z=1.25-.011*j;tube(side([(x,y,z+.031),(x-.014,y+.012,z-.022),(x-.112,y+.017,z-.056+.006*j)]),[.039,.027,.002],w,3)
 for j in range(3):
  x=2.00-.12*j;y=.30;z=1.50+.038*j;tube(side([(x,y,z),(x-.15,.39,z+.01),(x-.31,.44,z+.045)]),[(.071,.068),(.056,.057),.003],w,1)
 # paired asymmetrically worn horns built as continuous ridged profile
 pts=side([(1.98,.205,1.71),(1.85,.249,1.83),(1.68,.303,1.95),(1.50,.346,2.015),(1.34,.362,2.11),(1.26,.371,2.23),(1.14,.38,2.275),(1.055,.40,2.26+(s+1)*.017)]);rads=[.125,.124,.108,.093,.067,.041,.018,.003];hp=[];hr=[];bands=[]
 for i in range(len(pts)-1):
  for f,m in [(0,.97),(.09,1.07),(.26,1.01),(.82,.93)]:hp.append(lerp(pts[i],pts[i+1],f));r=(rads[i]*(1-f)+rads[i+1]*f)*m;hr.append((r,r));bands.append(5 if f==0 and i<5 else 4)
 hp.append(V(pts[-1]));hr.append((.002,.002));loft(hp,hr,[w]*len(hp),4,11,lambda j,i,n:bands[j]);
 for j in range(4):
  x=1.92+.115*j;scute((x,s*(.15-.025*j),1.805-.064*j),(-.110,0,.035),(0,s*.076,0),(0,0,.032),w,2)
# muscular continuous leg contours with curled three-claw toes
for n,pp in legs.items():
 group='03 | '+n+' limb';hind=n.startswith('Hind');s=-1 if n[-1]=='N' else 1;rr=[(.32,.36),(.23,.246),(.124,.13),(.154,.114),(.158,.075)] if hind else [(.265,.303),(.205,.218),(.132,.14),(.143,.113),(.161,.078)];ps3=[];r3=[];w3=[]
 for i in range(4):
  for f,m in [(0,1),(.47,1.08),(.78,.96)]:ps3.append(lerp(pp[i],pp[i+1],f));r3.append(tuple((a*(1-f)+b*f)*m for a,b in zip(rr[i],rr[i+1])));w3.append(n+str(i) if f!=0 or i==0 else {n+str(i-1):.5,n+str(i):.5})
 ps3.append(pp[-1]);r3.append(rr[-1]);w3.append(n+'3');loft(ps3,r3,w3,0,14)
 for i,p in enumerate(ps3[1:8]):
  r=r3[1+i][0];scute(V(p)+V((0,s*r*.87,0)),(-.06,0,-.09),(0,s*.036,.054),(0,s*.042,0),w3[i+1],1)
 x,y,z=pp[-1];
 for j in [-1,0,1]:
  yy=y+j*.104;end=x+.20-abs(j)*.045;toe=[(x-.09,yy,z+.025),(x+.045,yy+j*.014,.105),(end,yy+j*.038,.079)];tube(toe,[(.075,.065),(.071,.072),(.047,.043)],n+'3',0);tube([toe[-1],(end+.065,yy+j*.044,.065),(end+.108,yy+j*.052,.024)],[.046,.033,.004],n+'3',5)
# Ribbed, scalloped membrane fans. Both poses use these same bound vertices.
for k,(root,el,wr,tips) in wings.items():
 s=-1 if k=='N' else 1;group='04 | '+k+' sail and arm';w='Radius'+k;h='Humerus'+k;wr=V(wr);tube([root,lerp(root,el,.56),el],[.18,.13,.113],h,8);tube([el,lerp(el,wr,.40),wr],[.11,.093,.112],w,8);oval(wr,(.13,.115,.135),w,8);tube([wr,wr+V((.072,s*.014,.12)),wr+V((.049,s*.028,.19))],[.062,.038,.004],w,5)
 def ray(i,t):return lerp(wr,tips[i],t)+V((0,s*.048*sin(t*pi),.10*sin(t*pi)))
 for i,t in enumerate(tips):
  name='Ray'+k+str(i);tube([ray(i,t) for t in [0,.25,.58,.85,1]],[.063-.005*i,.053-.004*i,.039,.025,.005],name,8)
 def cv(parts,offset=(0,0,0)):
  # Affine interpolation between corresponding points ON the digit bones.
  # Preserve in-between FK weighting and author an exact corrective for full spread.
  p=V(offset);weights={}
  for n,v,r in parts:
   p+=V(v)*r;weights[n]=weights.get(n,0)+r
  idx=vert(p,weights);correct.setdefault(group,[]).append((idx,parts,V(offset)));return idx
 for i in range(4):
  rows=[]
  for t in [.012,.16,.34,.53,.71,.85,1]:
   row=[]
   for j in range(17):
    f=j/16;tear=(.135 if j in (9,10) else .075 if j==4 else 0) if (i+(k=='N'))%2==0 else (.102 if j in (5,12) else 0);tt=t*(1-(.158*sin(pi*f)+tear)*t**4);row.append(cv([('Ray'+k+str(i),ray(i,tt),1-f),('Ray'+k+str(i+1),ray(i+1,tt),f)],(0,s*.043*sin(pi*f)*sin(pi*t),-.048*sin(pi*f)*t)))
   rows.append(row)
  for l in range(6):
   for j in range(16):face((rows[l][j],rows[l][j+1],rows[l+1][j+1],rows[l+1][j]),6 if i%2==0 else 7)
 # Broad proximal web anchored to flank, not a pair of disconnected hand fans.
 hip=V((-.87,s*.45,1.25));rows=[]
 for j in range(17):
  u=j/16;N=h if u<.5 else w;lead=lerp(root,el,u*2) if u<.5 else lerp(el,wr,(u-.5)*2);row=[]
  for l in range(9):
   v=l/8;parts=[(N,lead,1-v),('Body',hip,(1-u)*v),('Ray'+k+'4',ray(4,v),u*v)];row.append(cv(parts,(0,s*.045*sin(pi*u)*sin(pi*v),.083*sin(pi*u)*v)))
  rows.append(row)
 for j in range(16):
  for l in range(8):face((rows[j][l],rows[j+1][l],rows[j+1][l+1],rows[j][l+1]),6)
for name,(v,f,mais,weights) in sets.items():
 me=bpy.data.meshes.new(name);me.from_pydata(v,[],f);me.update();ob=bpy.data.objects.new(name,me);sc.collection.objects.link(ob);ob.parent=rig
 for m in M:me.materials.append(m)
 for p,ma in zip(me.polygons,mais):p.material_index=ma;p.use_smooth=True
 for idx,wt in enumerate(weights):
  for bn,a in wt.items():
   if a>0:(ob.vertex_groups.get(bn) or ob.vertex_groups.new(name=bn)).add([idx],a,'REPLACE')
 mod=ob.modifiers.new('Bound to elder skeleton','ARMATURE');mod.object=rig;mod.use_deform_preserve_volume=True
# Workspace study keys: two discrete poses, NOT an animation.
sc.frame_start=1;sc.frame_end=25
for p in rig.pose.bones:p.rotation_mode='QUATERNION';p.keyframe_insert('rotation_quaternion',frame=1)
for n in legs:
 s=-1 if n[-1]=='N' else 1; hind=n.startswith('Hind');aim[n+'0']=(-.85,s*.25,-.25) if hind else (-.73,s*.19,-.37);aim[n+'1']=(.59,s*.07,-.24) if hind else (.46,s*.05,-.22);aim[n+'2']=(-.25,0,-.16);aim[n+'3']=(-.43,s*.03,-.19)
for n,delta in aim.items():
 p=rig.pose.bones[n];rest=p.bone.matrix_local.to_quaternion();parent=p.parent;par=parent.matrix.to_quaternion()@parent.bone.matrix_local.to_quaternion().inverted();start=unit(W(B[n][1]-B[n][0]));target=unit(W(delta));new=start.rotation_difference(target)@rest;p.rotation_quaternion=rest.inverted()@par.inverted()@new;bpy.context.view_layer.update()
for n,degs in {'Neck':7,'Nape':-8,'Tail2':-12,'Tail3':-13}.items():
 p=rig.pose.bones[n];axis=p.bone.matrix_local.to_quaternion().inverted()@V((1,0,0));p.rotation_quaternion=Quaternion(axis,math.radians(degs))
# Armature-driven corrective on sail only. Zero at folded pose, full at open shoulder angle.
bpy.context.view_layer.update()
for group,entries in correct.items():
 ob=bpy.data.objects[group];ob.modifiers[0].use_deform_preserve_volume=False;ob.shape_key_add(name='Folded web');key=ob.shape_key_add(name='Spread | web tension');ks=group[5];bn='Humerus'+ks;pb=rig.pose.bones[bn];axis=max(range(1,4),key=lambda i:abs(pb.rotation_quaternion[i]));full=pb.rotation_quaternion[axis];drv=key.driver_add('value').driver;var=drv.variables.new();var.name='turn';var.type='SINGLE_PROP';var.targets[0].id=rig;var.targets[0].data_path='pose.bones["%s"].rotation_quaternion[%d]'%(bn,axis);drv.expression='min(1,max(0,turn/(%.12f)))'%full
 for idx,parts,off in entries:
  mats=[rig.pose.bones[n].matrix@arm.bones[n].matrix_local.inverted() for n,v,r in parts];blend=sum((mat*r for mat,(_,_,r) in zip(mats,parts)),Matrix.Identity(4)*0);goal=W(off)+sum(((mat@W(v))*r for mat,(_,v,r) in zip(mats,parts)),V());key.data[idx].co=blend.inverted_safe()@goal
for p in rig.pose.bones:p.keyframe_insert('rotation_quaternion',frame=25)
act=rig.animation_data.action;act.name='Study only | ground / spread';
for layer in act.layers:
 for st in layer.strips:
  for bag in st.channelbags:
   for fc in bag.fcurves:
    for kf in fc.keyframe_points:kf.interpolation='CONSTANT'
# Procedural broken scale pigmentation and fine grain, in material only.
for m in M[:9]:
 tree=m.node_tree;n=tree.nodes;link=tree.links.new;coord=n.new('ShaderNodeTexCoord');noise=next(x for x in n if x.type=='TEX_NOISE');link(coord.outputs['Object'],noise.inputs['Vector']);noise.inputs['Scale'].default_value=8;old=next(x for x in n if x.type=='VALTORGB');bs=n.get('Principled BSDF');vo=n.new('ShaderNodeTexVoronoi');vo.feature='DISTANCE_TO_EDGE';vo.inputs['Scale'].default_value=17 if m in M[:3] else 24;link(coord.outputs['Object'],vo.inputs['Vector']);r=n.new('ShaderNodeValToRGB');r.color_ramp.elements[0].position=.012;r.color_ramp.elements[0].color=(.40,.39,.34,1);r.color_ramp.elements[1].position=.075;r.color_ramp.elements[1].color=(1,1,1,1);link(vo.outputs['Distance'],r.inputs[0]);mix=n.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';mix.inputs[0].default_value=.63 if m in M[:3] else .27;link(old.outputs[0],mix.inputs[1]);link(r.outputs[0],mix.inputs[2]);link(mix.outputs[0],bs.inputs['Base Color']);bump=n.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.17;bump.inputs['Distance'].default_value=.009;link(r.outputs[0],bump.inputs['Height']);link(bump.outputs[0],bs.inputs['Normal']);
sc.timeline_markers.new('Grounded | resting weight',frame=1);sc.timeline_markers.new('Flight | wing articulation study',frame=25);sc.frame_set(1);sc.world=bpy.data.worlds.new('Soft parchment studio');sc.world.use_nodes=True;sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.68,.60,.48,1);sc.world.node_tree.nodes['Background'].inputs[1].default_value=.33
for name,loc,pow,size in [('Window',(-4,-4,7),550,5),('Warm rim',(3,4,6),730,4),('Face fill',(3,-4,3),200,3)]:
 l=bpy.data.lights.new(name,'AREA');l.energy=pow;l.shape='DISK';l.size=size;o=bpy.data.objects.new(name,l);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=(V((0,0,.9))-o.location).to_track_quat('-Z','Y').to_euler()
cam=bpy.data.cameras.new('Inspection');o=bpy.data.objects.new('Inspection',cam);sc.collection.objects.link(o);sc.camera=o;cam.type='ORTHO';cam.ortho_scale=5.9;o.location=(-6,-2.3,2.65);o.rotation_euler=(V((0,0,1.0))-o.location).to_track_quat('-Z','Y').to_euler();sc.render.engine='CYCLES';sc.cycles.samples=8;sc.cycles.use_denoising=True;sc.render.resolution_x=780;sc.render.resolution_y=455;sc.render.resolution_percentage=100;sc.render.film_transparent=True
for ar in bpy.context.screen.areas:
 if ar.type=='VIEW_3D':ar.spaces.active.region_3d.view_perspective='CAMERA';ar.spaces.active.overlay.show_overlays=False;ar.spaces.active.shading.color_type='MATERIAL'
bpy.ops.wm.save_as_mainfile(filepath=str(out))
