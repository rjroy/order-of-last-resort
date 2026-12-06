"""Build the commissioned left retainer. Mesh coordinates are in the ground-root space."""
import bpy,math,sys
from pathlib import Path
from math import sin,cos,pi
from mathutils import Vector as V, Quaternion
D=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene; s.unit_settings.system='METRIC'; s.render.fps=24
pal={'Petrol':'30484A','Felled seam':'486163','Shadow cloth':'26393B','Cream':'C9AD83','Iron':'777975','Rolled steel':'A3A298','Brass':'BC924E','Leather':'755238','Boot':'49382E','Oak':'806043','Skin':'BE8865','Warm shadow':'955D47','Hair':'453528','Sclera':'E0C7A6','Ink':'312820','Lining':'987958'}
def linear(k):
 v=int(k,16)/255;return ((v+.055)/1.055)**2.4 if v>.04045 else v/12.92
M={}
for n,h in pal.items():
 m=bpy.data.materials.new(n);m.diffuse_color=tuple(linear(h[i:i+2]) for i in (0,2,4))+(1,);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=m.diffuse_color;b.inputs['Roughness'].default_value=.76 if n not in ('Iron','Brass','Rolled steel') else .42;b.inputs['Metallic'].default_value=.46 if n in ('Iron','Brass','Rolled steel') else 0
 if n in ('Petrol','Iron','Leather','Boot','Cream'):
  nd=m.node_tree.nodes;lk=m.node_tree.links;no=nd.new('ShaderNodeTexNoise');no.inputs['Scale'].default_value=54 if n=='Iron' else 26;no.inputs['Detail'].default_value=2.5;r=nd.new('ShaderNodeValToRGB');r.color_ramp.elements[0].color=tuple(c*.76 for c in m.diffuse_color[:3])+(1,);r.color_ramp.elements[1].color=tuple(c*1.28 for c in m.diffuse_color[:3])+(1,);lk.new(no.outputs['Fac'],r.inputs[0]);lk.new(r.outputs[0],b.inputs['Base Color'])
 M[n]=m
bones={};arms={};legs={}
def bone(n,a,b,p=None):bones[n]=(V(a),V(b),p)
bone('root',(0,0,0),(0,.13,0));bone('hips',(0,0,.8),(0,0,1.05),'root');bone('chest',(0,0,1.05),(0,0,1.48),'hips');bone('head',(0,0,1.48),(0,-.008,1.82),'chest')
for side,i in [('L',1),('R',-1)]:
 a=arms[side]=list(map(V,[(i*.214,0,1.42),(i*.295,-.012 if i==1 else -.029,1.17),(i*.316,-.086,.972) if i==1 else (-.365,-.202,1.265),(i*.325,-.09,.872) if i==1 else (-.373,-.232,1.32)]));l=legs[side]=list(map(V,[(i*.112,0,.85),(i*.147,-.034,.482),(i*.159,.006,.12),(i*.167,-.148,.053)]));
 for names,pts,parent in [(('upper','fore','hand'),a,'chest'),(('thigh','shin','foot'),l,'hips')]:
  for j,b in enumerate(names):name=b+'.'+side;bone(name,pts[j],pts[j+1],parent);parent=name
 bone('hem.'+side,(i*.112,0,.859),(i*.165,0,.56),'hips')
bone('implement',(-.379,-.248,1.294),(-.379,-.248,1.50),'hand.R');ad=bpy.data.armatures.new('House FK');rig=bpy.data.objects.new('Spear Guard_Rig',ad);s.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;rig.select_set(True);bpy.ops.object.mode_set(mode='EDIT')
for n,(a,b,p) in bones.items():
 e=ad.edit_bones.new(n);e.head=a;e.tail=b
 if p:e.parent=ad.edit_bones[p]
bpy.ops.object.mode_set(mode='OBJECT');ad.display_type='STICK';cur='';boneid='hips'
def group(n):
 global cur;cur=bpy.data.collections.new(n);s.collection.children.link(cur)
def mesh(n,vs,fs,mat,weights=None,smooth=True):
 import bmesh
 vs=[V(v) for v in vs];me=bpy.data.meshes.new(n);me.from_pydata(vs,[],fs);me.update();bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();o=bpy.data.objects.new(n,me);cur.objects.link(o);me.materials.append(M[mat]);o.parent=rig
 for f in me.polygons:f.use_smooth=smooth
 for j,v in enumerate(vs):
  for b,w in (weights(v) if weights else {boneid:1}).items():
   if w>0:(o.vertex_groups.get(b) or o.vertex_groups.new(name=b)).add([j],w,'REPLACE')
 m=o.modifiers.new('Fitted FK','ARMATURE');m.object=rig;return o
def surface(n,rings,m,weights=None,smooth=True):
 N=len(rings[0]);L=len(rings);return mesh(n,sum(rings,[]),[tuple(range(N-1,-1,-1)),*[(j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i) for j in range(L-1) for i in range(N)],tuple(range((L-1)*N,L*N))],m,weights,smooth)
def loft(n,rows,m,N=24,weights=None): # z, radius x/y, optional centre x/y, fold amplitude
 rings=[]
 for z,x,y,*d in rows:
  cx,cy,fold=(d+[0,0,0])[:3];ring=[]
  for k in range(N):
   t=k*2*pi/N;f=1+fold*(.7*sin(5*t+z*3)+.3*cos(7*t));ring.append((cx+x*f*sin(t),cy-y*f*cos(t),z))
  rings.append(ring)
 return surface(n,rings,m,weights)
def ell(n,p,rad,m):
 x,y,z=p;rx,ry,rz=rad;return loft(n,[(z+rz*sin(t),rx*cos(t),ry*cos(t),x,y) for t in [-1.567,-1.21,-.79,-.39,0,.39,.79,1.21,1.567]],m,20)
def tube(n,pts,rr,m,N=12):
 pts=list(map(V,pts));rings=[]
 for j,(p,r) in enumerate(zip(pts,rr)):
  d=(pts[min(j+1,len(pts)-1)]-pts[max(0,j-1)]).normalized();u=V((1,0,0));u=(u-d*u.dot(d));
  if u.length<.05:u=V((0,1,0))-d*d.y
  u.normalize();w=d.cross(u);rx,ry=r if type(r)==tuple else (r,r);rings.append([p+u*rx*cos(k*2*pi/N)+w*ry*sin(k*2*pi/N) for k in range(N)])
 return surface(n,rings,m)
def along(n,a,b,rows,m,N=20):return tube(n,[a.lerp(b,t) for t,x,y in rows],[(x,y) for t,x,y in rows],m,N)
def blend(a,b,t):t=max(0,min(1,t));return {a:1-t,b:t}
group('01 · Uniform & lining');tor=lambda v:blend('hips','chest',(v.z-.99)/.25)
loft('Fitted doublet',[(.974,.164,.116),(1.04,.184,.13),(1.115,.182,.13),(1.265,.213,.148),(1.385,.233,.148),(1.43,.22,.128),(1.473,.118,.096)],'Petrol',32,tor)
loft('Overlapping stand collar',[(1.444,.121,.102),(1.47,.112,.091),(1.53,.094,.085),(1.54,.092,.083)],'Shadow cloth',28,lambda v:{'chest':1});boneid='chest';tube('Placket piping',[(.005,-.096,1.535),(.002,-.11,1.47),(.001,-.149,1.38),(0,-.151,1.27),(0,-.135,1.09)],[.006]*5,'Felled seam')
for side,i in [('L',1),('R',-1)]:
 boneid='hem.'+side; wt=lambda v,side=side:blend('hips','hem.'+side,(1.02-v.z)/.28);rings=[]
 for z,rx,ry,slit in [(.567,.277,.193,.148),(.581,.275,.192,.144),(.68,.264,.193,.081),(.845,.229,.169,.047),(.982,.181,.129,.012),(1.045,.173,.122,.008)]:
  row=[]
  for k in range(27):
   t=slit+(pi-2*slit)*k/26;f=1+.039*cos(10*t+z*1.5)+.013*sin(6*t);row.append(V((i*rx*sin(t)*f,-ry*cos(t)*f,z+.009*cos(6*t)*(1.05-z))))
  rings.append(row+[V((p.x*.975,p.y*.975,p.z)) for p in reversed(row)])
 surface('Vented coat panel '+side,rings,'Petrol',wt);tube('Felldown at vent '+side,[r[0] for r in rings],[.004]*len(rings),'Felled seam');tube('Hem stitching '+side,rings[0][:27],[.003]*27,'Felled seam',6)
 # counter-facing panel follows inside of the opening
loft('Undertunic in vent',[(.596,.194,.146,0,0,.052),(.725,.175,.124,0,0,.035),(1.01,.159,.116)],'Lining',40,lambda v:blend('hips','hem.'+('L' if v.x>=0 else 'R'),(1.02-v.z)/.35))
boneid='chest'
for j,(z,y) in enumerate([(1.434,-.128),(1.365,-.149),(1.163,-.139)]):
 ell('Front placket stitch button',(.011,y-.006,z),(.008,.005,.009),'Leather')
group('02 · Marching kit');boneid='hips';loft('Waist belt',[(1.014,.184,.136),(1.022,.19,.143),(1.078,.19,.14),(1.087,.183,.134)],'Leather');
def loop(n,points,r,m):tube(n,points+[points[0]],[r]*(len(points)+1),m)
loop('Belt frame',[(-.052,-.144,1.075),(.013,-.147,1.075),(.017,-.148,1.025),(-.054,-.146,1.025)],.007,'Brass');tube('Tongue pin',[(-.023,-.153,1.048),(.019,-.152,1.049)],[.004,.004],'Brass');
# band formed as broad crowned strip; widths measured across path
strap=[(-.159,-.081,1.072),(-.124,-.128,1.131),(-.048,-.151,1.225),(.032,-.155,1.31),(.115,-.136,1.399),(.154,-.095,1.45),(.152,.006,1.468),(.144,.112,1.435),(.056,.159,1.32),(-.065,.145,1.209),(-.144,.113,1.104),(-.159,.078,1.071)]
rings=[]
for j,(x,y,z) in enumerate(strap):
 dx,dz=(.024,-.020) if j not in (5,6,7) else (.026,-.007);sg=-1 if j<6 else 1;rings.append([(x-dx,y,z-dz),(x,y+sg*.005,z),(x+dx,y,z+dz),(x+dx,y-sg*.008,z+dz),(x-dx,y-sg*.008,z-dz)])
surface('Crossbody baldric',rings,'Leather',tor);boneid='hips';loft('Gusseted belt pouch',[(.846,.044,.032,.164,-.106),(.86,.072,.044,.164,-.108),(.951,.077,.048,.164,-.107),(.99,.071,.037,.158,-.105),(1.014,.063,.03,.157,-.103)],'Leather',12);ell('Pouch overlap',(.165,-.14,.966),(.071,.029,.046),'Boot');ell('Pouch stud',(.171,-.167,.951),(.009,.005,.009),'Brass')
for side,i in [('L',1),('R',-1)]:
 l=legs[side];boneid='thigh.'+side;along('Gathered breeches '+side,l[0],l[1],[(.10,.054,.056),(.31,.064,.061),(.55,.071,.069),(.72,.083,.083),(.88,.103,.098),(.96,.096,.089),(1.03,.071,.071)],'Cream');boneid='shin.'+side;along('Knee tuck '+side,l[1],l[2],[(-.09,.079,.074),(.04,.089,.08),(.16,.083,.076),(.28,.066,.067)],'Cream');along('Gaiter '+side,l[1],l[2],[(.18,.081,.079),(.25,.083,.082),(.33,.077,.071),(.52,.079,.072),(.72,.065,.059),(1.08,.061,.06)],'Boot');
 for j,t in enumerate([.265,.42,.60,.78,.955]):
  r=[.082,.081,.077,.068,.065][j];along('Waxed boot wrap '+side,l[1],l[2],[(t-.034,r,.95*r),(t,r+.002,r),(t+.031,r-.001,.94*r)],'Leather')
 boneid='foot.'+side;x=l[2].x;loft('Welt & tread '+side,[(.004,.081,.126,x,-.058),(.013,.087,.133,x,-.057),(.038,.086,.134,x,-.056)],'Boot');loft('Lasted toe and heel '+side,[(.033,.086,.132,x,-.057),(.061,.085,.128,x,-.058),(.087,.077,.119,x,-.052),(.115,.067,.091,x,-.023),(.161,.063,.065,x,.001)],'Leather')
group('03 · Sleeves and gauntlets');
for side,i in [('L',1),('R',-1)]:
 a=arms[side];boneid='upper.'+side;along('Set-in livery sleeve '+side,a[0],a[1],[(-.19,.022,.028),(-.15,.054,.052),(-.08,.081,.077),(.035,.093,.095),(.14,.097,.101),(.42,.091,.093),(.78,.084,.09),(.91,.09,.092),(.96,.085,.087)],'Petrol');along('Turned sleeve hem '+side,a[0],a[1],[(.845,.09,.092),(.89,.092,.094),(.928,.09,.09)],'Shadow cloth');boneid='fore.'+side;along('Bunched linen '+side,a[1],a[2],[(-.21,.061,.061),(-.07,.08,.077),(.03,.089,.086),(.16,.079,.083),(.29,.085,.08),(.45,.068,.071),(.54,.061,.062),(.95,.044,.048),(1.02,.044,.044)],'Cream');along('House cuff '+side,a[1],a[2],[(.45,.068,.073),(.5,.072,.073),(.85,.058,.061),(.94,.056,.056)],'Shadow cloth');
 for j,t in enumerate([.565,.79]):
  r=.071 if j==0 else .063;along('Double cuff tab '+side,a[1],a[2],[(t-.048,r,.99*r),(t-.031,r+.002,r),(t+.034,r-.001,r-.003)],'Leather');p=a[1].lerp(a[2],t);d=(a[2]-a[1]).normalized();f=V((i*.33,-1,0));f=(f-d*d.dot(f)).normalized();ell('Paired brass fastening '+side,p+f*(r-.002),(.014,.012,.014),'Brass')
 boneid='hand.'+side
 if i==1:
  along('Relaxed palm',a[2],a[3],[(-.03,.042,.033),(.2,.052,.036),(.63,.051,.034),(.84,.043,.03)],'Skin');
  for j in range(4):
   x=.291+j*.021;z=.898+abs(1-j)*.004;tube('Curled finger L',[(x,-.094,z),(x+.001,-.099,z-.032),(x-.002,-.113,z-.052+abs(1-j)*.005),(x-.004,-.123,z-.052+abs(1-j)*.005)],[.013,.013,.011,.007],'Skin');
  tube('Thumb L',[(.285,-.105,.949),(.272,-.124,.929),(.271,-.131,.911)],[.019,.016,.01],'Skin')
 else:
  ell('Grip palm',(-.35,-.221,1.294),(.045,.035,.063),'Skin');
  for j in range(4):
   z=1.253+j*.023;tube('Wrapped finger R',[(-.348,-.239,z),(-.357,-.262,z),(-.378,-.272,z+.004),(-.395,-.255,z+.006)],[.016,.015,.012,.008],'Skin');
  tube('Opposing thumb R',[(-.334,-.223,1.318),(-.346,-.24,1.341),(-.373,-.254,1.339),(-.388,-.26,1.326)],[.021,.02,.016,.011],'Skin')
group('04 · Portrait and sallet');boneid='head';loft('Neck',[(1.46,.073,.066),(1.55,.077,.071),(1.611,.084,.074)],'Skin');
# Craniofacial envelope: planar cheeks, tapered mandible and forward chin.
loft('Planes of head',[(1.535,.044,.047,0,-.026),(1.548,.071,.068,0,-.024),(1.568,.088,.083,0,-.018),(1.604,.096,.092,0,-.01),(1.638,.107,.101,0,-.006),(1.67,.112,.106,0,-.005),(1.698,.108,.102,0,-.002),(1.738,.112,.103),(1.785,.106,.103,0,.009),(1.811,.084,.087,0,.012),(1.83,.045,.057,0,.012)],'Skin',32)
for i in (-1,1):
 ell('Ear pinna',(i*.108,-.002,1.65),(.026,.023,.041),'Skin');ell('Ear concha',(i*.124,-.016,1.651),(.009,.012,.021),'Warm shadow');
 # eyes seated on sloping face: almond footprint, not white spheres
 p=[(i*.018,-.106,1.67),(i*.035,-.11,1.68),(i*.054,-.105,1.681),(i*.077,-.087,1.674),(i*.057,-.104,1.663),(i*.036,-.111,1.662)];surface('Eye aperture',[p,[(x,y+.006,z) for x,y,z in p]],'Sclera');ell('Iris',(i*.045,-.111,1.672),(.009,.0038,.010),'Hair');ell('Pupil',(i*.044,-.114,1.672),(.004,.002,.006),'Ink');tube('Upper lid',p[:4],[.002,.003,.003,.002],'Warm shadow');tube('Level brow',[(i*.014,-.105,1.69),(i*.033,-.109,1.693),(i*.057,-.102,1.697),(i*.081,-.083,1.692)],[.004,.009,.008,.003],'Hair');
 tube('Cheek sideburn',[(i*.104,-.046,1.704),(i*.109,-.044,1.678),(i*.104,-.044,1.641),(i*.096,-.053,1.627)],[.016,.017,.013,.005],'Hair')
loft('Shaped bridge and nose',[(1.629,.014,.011,0,-.114),(1.638,.026,.022,0,-.118),(1.646,.023,.026,0,-.12),(1.657,.017,.022,0,-.115),(1.69,.012,.011,0,-.103)],'Skin',18)
# Lower beard follows jaw contour, thin stubble rather than a projecting round beard.
rows=[]
for z,rx,ry,cy,off in [(1.534,.038,.039,-.031,0),(1.545,.069,.065,-.027,0),(1.562,.086,.083,-.021,0),(1.577,.096,.091,-.013,.035)]:
 rows.append([(rx*sin(t),cy-ry*cos(t),z+off*abs(sin(t))**3) for t in [2*pi*k/32 for k in range(32)]])
surface('Cropped jaw beard',rows,'Hair');tube('Mouth line',[(-.031,-.099,1.598),(-.014,-.108,1.596),(0,-.11,1.597),(.016,-.107,1.596),(.031,-.099,1.598)],[.002,.003,.003,.003,.002],'Warm shadow');
for i in (-1,1):tube('Short moustache',[(i*.003,-.109,1.614),(i*.015,-.111,1.612),(i*.03,-.104,1.609),(i*.042,-.097,1.604)],[.004,.007,.006,.002],'Hair')
loft('Nape under brim',[(1.607,.077,.052,0,.039),(1.625,.102,.067,0,.034),(1.671,.114,.091,0,.019),(1.744,.115,.105,0,.008)],'Hair');
# Brim sweeps down behind ears; rounded iron comb, riveted band, rolled lip.
rows=[]
for rx,ry,z,dip in [(.117,.113,1.726,.009),(.169,.156,1.71,.025),(.176,.161,1.711,.026),(.177,.162,1.717,.026),(.171,.157,1.721,.026),(.126,.123,1.752,.009),(.119,.116,1.758,.008)]:
 rows.append([(rx*sin(t),-ry*cos(t)+.004,z+dip*cos(t)) for t in [2*pi*k/48 for k in range(48)]])
surface('Sloping kettle brim',rows,'Iron');loop('Rolled kettle edge',rows[3],.004,'Rolled steel');loft('Raised iron skull',[(1.737,.12,.113,0,.004),(1.754,.125,.12,0,.003),(1.784,.119,.113,0,.005),(1.814,.105,.1,0,.009),(1.842,.08,.081,0,.011),(1.864,.043,.046,0,.014),(1.871,.014,.02,0,.015)],'Iron',40);tube('Rolled median seam',[(0,-.119,1.756),(0,-.109,1.786),(0,-.088,1.818),(0,-.061,1.844),(0,-.029,1.864),(0,.015,1.872),(0,.061,1.86),(0,.094,1.836),(0,.122,1.784)],[.004,.004,.004,.005,.005,.005,.005,.004,.004],'Rolled steel');loft('Helmet band',[(1.747,.125,.119,0,.003),(1.755,.127,.122,0,.003),(1.767,.124,.12,0,.003)],'Iron',36)
for j in range(10):
 t=2*pi*(j+.5)/10;ell('Helmet rivet',(.125*sin(t),.003-.122*cos(t),1.76),(.0055,.0055,.0055),'Rolled steel')
group('05 · Implement | spear');boneid='implement';x,y=-.379,-.248
loft('Octagonal ash shaft',[(.035,.014,.014,x,y),(.049,.021,.021,x,y),(.19,.02,.02,x,y),(1.15,.018,.018,x,y),(1.84,.017,.017,x,y),(1.928,.018,.018,x,y)],'Oak',12);loft('Butt ferrule',[(.031,.016,.016,x,y),(.038,.022,.022,x,y),(.087,.022,.022,x,y)],'Iron',12);loft('Leaf socket',[(1.874,.02,.02,x,y),(1.89,.024,.024,x,y),(1.949,.022,.021,x,y),(1.977,.017,.017,x,y)],'Iron',12)
for z in (1.888,1.906,1.924):loft('Collar binding',[(z,.023,.023,x,y),(z+.004,.025,.025,x,y),(z+.008,.023,.023,x,y)],'Leather',12)
blade=[]
for z,w,d in [(1.948,.015,.013),(1.978,.026,.018),(2.016,.053,.02),(2.102,.036,.015),(2.202,.004,.004),(2.211,.001,.001)]:blade.append([(x-w,y,z),(x,y-d,z),(x+w,y,z),(x,y+d,z)])
surface('Forged leaf with median ridge',blade,'Rolled steel',smooth=False)
# Motion studies; specify relative rotations in character axes, transformed to bone-local basis.
from mathutils import Matrix
rad=math.radians
def rotate(n,axis,angle):
 b=rig.pose.bones[n];q=b.bone.matrix_local.to_quaternion();b.rotation_quaternion=b.rotation_quaternion @ (q.inverted() @ Quaternion(axis,rad(angle)) @ q)
def post(name,turns,lift=True):
 a=bpy.data.actions.new('Spear Guard | '+name);a.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=a
 for f,angles in turns:
  for b in rig.pose.bones:b.matrix_basis=Matrix.Identity(4)
  for n,ax,ang in angles:rotate(n,{'x':(1,0,0),'y':(0,1,0),'z':(0,0,1)}[ax],ang)
  if lift:
   bpy.context.view_layer.update();lowest=min((rig.pose.bones['foot.'+side].matrix@rig.data.bones['foot.'+side].matrix_local.inverted() @ V((legs[side][2].x,-.058+j*.126,.004))).z for side in legs for j in (-1,1));b=rig.pose.bones['hips'];b.location=b.bone.matrix_local.to_quaternion().inverted() @ V((0,0,.004-lowest));
  for b in rig.pose.bones:b.keyframe_insert(data_path='rotation_quaternion',frame=f);b.keyframe_insert(data_path='location',frame=f)
 return a
ready=post('Ready',[(1,[]),(13,[('chest','x',-1.1),('head','z',3),('fore.R','x',2)]),(25,[])]);move=[('thigh.L','x',-23),('shin.L','x',12),('foot.L','x',11),('thigh.R','x',16),('shin.R','x',17),('foot.R','x',-24),('upper.L','x',9),('upper.R','x',-9),('fore.R','x',12),('hem.L','x',-23),('hem.R','x',16),('chest','z',-4)];post('March study',[(1,[]),(9,move),(17,[]),(25,[(n.replace('.L','.T').replace('.R','.L').replace('.T','.R') if n.startswith(('thigh','foot','shin','hem')) else n,ax,ang if n.startswith(('thigh','foot','shin','hem')) else -ang) for n,ax,ang in move]),(33,[])]);strike=[('hips','x',5),('chest','x',8),('chest','z',12),('upper.R','x',-52),('fore.R','x',88),('hand.R','x',45),('upper.L','x',29),('fore.L','x',-36),('thigh.R','x',-19),('shin.R','x',17),('hem.R','x',-15)];post('Close thrust study',[(1,[]),(5,[('chest','z',-11),('hand.R','x',31),('upper.R','x',7)]),(10,strike),(20,[])]);post('Recoil study',[(1,[]),(5,[('chest','x',-18),('head','x',-13),('upper.L','y',-24),('hand.R','x',-10)]),(15,[])]);post('Fall study',[(1,[]),(9,[('hips','x',-25),('thigh.L','x',-40),('shin.L','x',67),('hem.L','x',-29)]),(20,[('hips','x',-97),('thigh.R','x',-19),('shin.R','x',27),('hem.R','x',-15),('thigh.L','x',-13),('shin.L','x',12),('hem.L','x',-11),('hand.R','x',3),('chest','x',4),('head','x',13)])]);
# Retime the bind to a neutral T without changing Ready geometry: retain original fitted pivot frames
# per action; neutral reach is an inspection pose (not a stock animation-compatible rest pose).
neutral=bpy.data.actions.new('Spear Guard | T reach check');neutral.use_fake_user=True;rig.animation_data.action=neutral
for b in rig.pose.bones:b.matrix_basis=Matrix.Identity(4)
for side,i in [('R',-1),('L',1)]:
 for pref in ['upper','fore','hand']:
  bpy.context.view_layer.update();b=rig.pose.bones[pref+'.'+side];d=(b.tail-b.head).normalized();world=d.rotation_difference(V((i,0,0)));q=b.matrix.to_quaternion();b.rotation_quaternion=b.rotation_quaternion @ (q.inverted()@world@q)
for b in rig.pose.bones:b.keyframe_insert(data_path='rotation_quaternion',frame=1);b.keyframe_insert(data_path='location',frame=1)
# Rebase to the checked T reach. Only single-influence arm/hand/implement vertices
# move at T: the torso and blended coat groups retain their original bind matrix.
frame_map={'Ready':[1,13,25],'March study':[1,9,17,25,33],'Close thrust study':[1,5,10,20],'Recoil study':[1,5,15],'Fall study':[1,9,20],'T reach check':[1]}
poses={}
for name,frames in frame_map.items():
 act=bpy.data.actions['Spear Guard | '+name];rig.animation_data.action=act;poses[name]={}
 for frame in frames:
  s.frame_set(frame);poses[name][frame]={p.name:p.matrix.copy() for p in rig.pose.bones}
rig.animation_data.action=neutral;s.frame_set(1);dg=bpy.context.evaluated_depsgraph_get();tverts={o.name:[v.co.copy() for v in o.evaluated_get(dg).data.vertices] for o in s.objects if o.type=='MESH'}
rig.animation_data.action=None;bpy.context.view_layer.objects.active=rig;bpy.ops.object.mode_set(mode='POSE');bpy.ops.pose.armature_apply(selected=False);bpy.ops.object.mode_set(mode='OBJECT')
for n,vs in tverts.items():
 o=bpy.data.objects[n]
 for v,co in zip(o.data.vertices,vs):v.co=co
 o.data.update()
for name,frames in poses.items():
 orig=bpy.data.actions['Spear Guard | '+name];bpy.data.actions.remove(orig);label='Neutral T' if name=='T reach check' else name;act=bpy.data.actions.new('Spear Guard | '+label);act.use_fake_user=True;rig.animation_data.action=act
 for f,matrices in frames.items():
  for p in rig.pose.bones:
   pose=matrices[p.name];rest=p.bone.matrix_local
   local=rest.inverted()@pose if not p.parent else rest.inverted()@p.parent.bone.matrix_local@matrices[p.parent.name].inverted()@pose
   p.matrix_basis=local;p.keyframe_insert(data_path='rotation_quaternion',frame=f);p.keyframe_insert(data_path='location',frame=f)
# Sample floor contacts from evaluated geometry after rebind. For gait, the butt
# clears the treads by pitching the held shaft as a whole, with the fingers.
for name,frames in frame_map.items():
 if name in ('T reach check','Ready'):continue
 act=bpy.data.actions['Spear Guard | '+name];rig.animation_data.action=act
 for frame in frames:
  s.frame_set(frame)
  if name=='March study' and frame in (9,25):
   b=rig.pose.bones['hand.R'];q=b.matrix.to_quaternion();b.rotation_quaternion=b.rotation_quaternion@(q.inverted()@Quaternion((1,0,0),rad(16))@q);b.keyframe_insert(data_path='rotation_quaternion',frame=frame)
 # Bake only the small root-relative pelvis adjustment. Hold each correction until all samples are known.
 offs={}
 for frame in range(1,max(frames)+1):
  s.frame_set(frame);dg=bpy.context.evaluated_depsgraph_get();parts=[o for o in s.objects if o.type=='MESH' and not o.users_collection[0].name.startswith('05')];low=min(v.co.z for o in parts for v in o.evaluated_get(dg).data.vertices);b=rig.pose.bones['hips'];offs[frame]=b.location+b.bone.matrix_local.to_quaternion().inverted()@V((0,0,.004-low))
 for frame,off in offs.items():
  b=rig.pose.bones['hips'];b.location=off;b.keyframe_insert(data_path='location',frame=frame)
ready=bpy.data.actions['Spear Guard | Ready']
rig.animation_data.action=ready;s.frame_start=1;s.frame_end=25;s.frame_set(1);s.world=bpy.data.worlds.new('Studio world');s.world.color=(.31,.31,.31);s.render.engine='CYCLES';s.cycles.samples=12;s.cycles.use_denoising=True;s.render.film_transparent=True;s.view_settings.view_transform='AgX'
def aim(o,target):o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
group('06 · Review studio');cam=bpy.data.cameras.new('Evidence ortho');c=bpy.data.objects.new('Evidence camera',cam);cur.objects.link(c);s.camera=c;c.location=(2.15,-6,2.53);aim(c,(0,0,1.1));cam.type='ORTHO';cam.ortho_scale=2.44
for n,loc,power,size in [('Large window',(-3,-4,5),460,4),('Bounce',(3,-2,3),260,3),('Edge',(1,3,4),380,3)]:
 data=bpy.data.lights.new(n,'AREA');data.energy=power;data.shape='DISK';data.size=size;o=bpy.data.objects.new(n,data);cur.objects.link(o);o.location=loc;aim(o,(0,0,1))
s.render.resolution_percentage=100;s.render.resolution_x=512;s.render.resolution_y=600;s.render.image_settings.color_mode='RGBA';rig.show_in_front=False;rig.select_set(False);s['Role']='House spear retainer | unaccepted model';bpy.context.preferences.filepaths.save_version=1
for screen in bpy.data.screens:
 for area in screen.areas:
  if area.type=='VIEW_3D':
   sp=area.spaces.active;sp.region_3d.view_rotation=c.rotation_euler.to_quaternion();sp.region_3d.view_distance=3.65;sp.region_3d.view_location=(0,0,1.08);sp.region_3d.view_perspective='ORTHO';sp.shading.color_type='MATERIAL';sp.overlay.show_overlays=False
bpy.ops.wm.save_as_mainfile(filepath=str(D/'spear-guard.blend'))
