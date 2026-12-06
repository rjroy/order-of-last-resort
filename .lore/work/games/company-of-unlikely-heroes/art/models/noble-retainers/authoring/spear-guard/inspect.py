"""Reopen audit and read-only renders. No save operations."""
import bpy,bmesh,hashlib,sys
from pathlib import Path
from mathutils import Vector as V
D=Path(__file__).resolve().parent;F=Path(bpy.data.filepath);sha=lambda:hashlib.sha256(F.read_bytes()).hexdigest();before=sha();s=bpy.context.scene;rig=bpy.data.objects['Spear Guard_Rig'];objs=[o for o in s.objects if o.type=='MESH'];print('SOURCE',F,before,flush=True);print('COUNTS',len(objs),len(rig.data.bones),len(bpy.data.materials),sum(len(o.data.vertices) for o in objs));assert not bpy.data.libraries
for o in objs:
 assert o.parent==rig and o.modifiers[0].object==rig and all(abs(sum(g.weight for g in v.groups)-1)<1e-5 for v in o.data.vertices),o.name
 bm=bmesh.new();bm.from_mesh(o.data);assert all(e.is_manifold for e in bm.edges),o.name;bm.free()
def pose(a,f):rig.animation_data.action=bpy.data.actions['Spear Guard | '+a];s.frame_set(f)
def verts(obs):
 dg=bpy.context.evaluated_depsgraph_get();return [o.matrix_world@v.co for o in obs for v in o.evaluated_get(dg).data.vertices]
def bounds(obs):
 pts=verts(obs);return [(round(min(v[i] for v in pts),4),round(max(v[i] for v in pts),4)) for i in range(3)]
pose('Neutral T',1)
for side,i in [('L',1),('R',-1)]:
 d=rig.data.bones['hand.'+side].tail_local-rig.data.bones['upper.'+side].head_local;print('T_REACH',side,tuple(d));assert abs(d.y)<.0001 and abs(d.z)<.0001 and i*d.x>.48
assert max((p.matrix.translation-p.bone.matrix_local.translation).length for p in rig.pose.bones)<1e-4
pose('Ready',1);gear=[o for o in objs if o.users_collection[0].name.startswith('05')];body=[o for o in objs if o not in gear];print('READY BODY BOUNDS',bounds(body),'EQUIPPED',bounds(objs));c=s.camera;s.cycles.samples=6
out=D/'review';out.mkdir(exist_ok=True)
def shot(n):s.render.filepath=str(out/(n+'.png'));bpy.ops.render.render(write_still=True)
def aim(loc,pt,scale):c.location=loc;c.rotation_euler=(V(pt)-c.location).to_track_quat('-Z','Y').to_euler();c.data.ortho_scale=scale
for a,f,n,loc,pt,scale in [('Ready',1,'ready',(1.3,-6,2.25),(-.03,0,1.1),2.43),('Ready',1,'reverse',(-3,5,2.7),(0,0,1.1),2.45),('Ready',1,'profile',(-5,-.6,2.1),(0,0,1.1),2.45),('March study',9,'march',(1.8,-5,2.5),(0,0,1.07),2.48),('Close thrust study',10,'thrust',(-4,-3,2.4),(-.13,-.32,.99),2.65),('Fall study',20,'fall',(-4,-3,2.3),(0,0,.65),2.7),('Recoil study',5,'recoil',(1.8,-5,2.5),(0,0,1.07),2.55),('Neutral T',1,'bind',(0,-5,1.4),(0,0,1),2.3)]:
 pose(a,f);print(n,'BOUNDS',bounds(objs),flush=True);aim(loc,pt,scale)
 for o in gear:o.hide_render=n=='bind'
 shot(n)
for o in gear:o.hide_render=False
repo=next(p for p in D.parents if (p/'games/company-of-unlikely-heroes/tools/cast').is_dir());sys.dont_write_bytecode=True;sys.path.insert(0,str(repo/'games/company-of-unlikely-heroes/tools/cast'));from bake_actor import setup,ANCHOR
setup(s,'grunt',ANCHOR);s.cycles.samples=6
for a,f,n in [('Ready',1,'ready'),('Close thrust study',10,'thrust'),('March study',9,'march')]:pose(a,f);shot('stock-'+n)
assert before==sha();print('UNCHANGED',sha(),flush=True)
