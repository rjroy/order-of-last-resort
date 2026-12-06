"""Reopen and inspect the native model, render offline proofs, never resave."""
import bpy,bmesh,sys,hashlib,json
from pathlib import Path
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
D=Path(__file__).resolve().parent; src=Path(bpy.data.filepath); assert src.parent==D;sha=lambda:hashlib.sha256(src.read_bytes()).hexdigest();start=sha();dest=D/(sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'proof');assert dest.parent==D;dest.mkdir(exist_ok=False)
s=bpy.context.scene;r=bpy.data.objects['Noble_Rig'];meshes=[o for o in s.objects if o.type=='MESH'];assert r.animation_data.action.name=='Noble | Ready' and s.frame_current==1 and s.render.fps==24
assert not bpy.data.libraries and not any(x.type=='IMAGE' for m in bpy.data.materials if m.use_nodes for x in m.node_tree.nodes)
counts={k:len(v) for k,v in [('meshes',meshes),('materials',bpy.data.materials),('actions',bpy.data.actions),('bones',r.data.bones)]};counts['vertices']=sum(len(o.data.vertices) for o in meshes)
for o in meshes:
 assert o.parent==r and o.modifiers[0].object==r and all(abs(sum(g.weight for g in v.groups)-1)<.00001 for v in o.data.vertices),o.name
 bm=bmesh.new();bm.from_mesh(o.data);assert all(e.is_manifold for e in bm.edges),o.name;bm.free()
def pose(name,f):r.animation_data.action=bpy.data.actions['Noble | '+name];s.frame_set(f);bpy.context.view_layer.update()
def verts(obs):
 dg=bpy.context.evaluated_depsgraph_get();return [o.matrix_world@v.co for o in obs for v in o.evaluated_get(dg).data.vertices]
def bounds(obs):
 pts=verts(obs);return [[round(min(v[i] for v in pts),4),round(max(v[i] for v in pts),4)] for i in range(3)]
pose('Neutral T',1);bb=bounds(meshes);assert max((p.matrix.translation-p.bone.matrix_local.translation).length for p in r.pose.bones)<1e-5
for side,k in [('L',1),('R',-1)]:
 reach=r.pose.bones['hand.'+side].tail-r.pose.bones['upper.'+side].head;assert reach.x*k>.60 and abs(reach.y)+abs(reach.z)<1e-5
floor={};coats=[o for o in meshes if o.name.startswith('Long fitted')];hands=[o for o in meshes if o.name.startswith(('Palm','Finger','Thumb'))];intersections={}
for act in bpy.data.actions:
 name=act.name.split(' | ')[1];amin=10;touches=[]
 for f in range(1,int(act.frame_range[1])+1):
  pose(name,f);amin=min(amin,bounds(meshes)[2][0]);dg=bpy.context.evaluated_depsgraph_get();ct=[BVHTree.FromObject(o,dg) for o in coats]
  touched=sorted(o.name for o in hands if any(c.overlap(BVHTree.FromObject(o,dg)) for c in ct));
  if touched:touches.append([f,touched]);
 floor[name]=amin;intersections[name]=touches
pose('Ready',1);data={'sha256':start,'blender':bpy.app.version_string,'counts':counts,'bind_bounds_m':bb,'ready_bounds_m':bounds(meshes),'sampled_min_z':floor,'sampled_hand_coat_overlaps':intersections};print('AUDIT',json.dumps(data),flush=True);(dest/'audit.json').write_text(json.dumps(data,indent=2)+'\n')
# Neutral studio; no material or source edits are saved.
s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=5;s.render.threads_mode='FIXED';s.render.threads=3;s.render.film_transparent=True;s.render.resolution_percentage=100;s.render.image_settings.color_mode='RGBA';s.render.image_settings.file_format='PNG';s.render.resolution_x=s.render.resolution_y=520
w=bpy.data.worlds.new('Proof studio');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.32,.32,.32,1);w.node_tree.nodes['Background'].inputs[1].default_value=.7
for label,loc,power,size in [('large window',(-3,-4,5),430,4),('soft bounce',(3,-1,2.5),200,3),('rim',(1,3,4),400,3)]:
 l=bpy.data.lights.new(label,'AREA');l.energy=power;l.shape='DISK';l.size=size;o=bpy.data.objects.new(label,l);s.collection.objects.link(o);o.location=loc;o.rotation_euler=(V((0,0,1))-o.location).to_track_quat('-Z','Y').to_euler()
cam=bpy.data.cameras.new('Neutral review');c=bpy.data.objects.new('Neutral review',cam);s.collection.objects.link(c);s.camera=c;cam.type='ORTHO'
def shot(n):s.render.filepath=str(dest/(n+'.png'));bpy.ops.render.render(write_still=True)
for n,act,f,loc,target,scale in [('ready','Ready',1,(1.6,-5,2.25),(0,0,.98),2.07),('face','Ready',1,(1.6,-5,2.22),(0,-.008,1.66),.57),('back','Ready',1,(-2.3,5,2.1),(0,0,.98),2.07),('bind','Neutral T',1,(0,-5,1.6),(0,0,.99),2.15),('walk','Walk',1,(1.4,-4,2.21),(0,0,.97),2.1),('retreat','Retreat',13,(-2,-4,2.1),(0,0,.97),2.12),('hit','Hit',5,(1.6,-4,2),(0,0,.97),2.12),('fall','Fall',26,(2.7,-4,2.2),(0,.05,.45),2.15)]:
 pose(act,f);c.location=loc;c.rotation_euler=(V(target)-c.location).to_track_quat('-Z','Y').to_euler();cam.ortho_scale=scale;shot(n)
repo=next(p for p in D.parents if (p/'games/company-of-unlikely-heroes/tools/cast/bake_actor.py').is_file());sys.dont_write_bytecode=True;sys.path.insert(0,str(repo/'games/company-of-unlikely-heroes/tools/cast'));from bake_actor import setup,ANCHOR
pose('Ready',1);setup(s,'captain',ANCHOR);assert s.camera.data.ortho_scale==3.05 or abs(s.camera.data.ortho_scale-3.05)<1e-6;s.cycles.samples=6;shot('common-ready');
for a,f in [('Walk',1),('Retreat',13),('Hit',5),('Fall',26)]:
 pose(a,f);shot('common-'+a.lower())
assert start==sha();print('SOURCE_UNCHANGED',start,flush=True)
