import bpy,sys,json
from pathlib import Path
from mathutils import Vector as V,Euler
out=Path(sys.argv[-1]);assert out.is_dir();sc=bpy.context.scene;r=bpy.data.objects['Retired Dragon | FK'];c=sc.camera;c.rotation_euler=Euler((1.150829196,0,-.435386419));px=256/2.44*.375;c.data.ortho_scale=320/px;c.location=c.rotation_euler.to_quaternion()@V((0,(191-120)/px,9));sc.render.resolution_x=320;sc.render.resolution_y=240;sc.render.resolution_percentage=100;sc.cycles.samples=6;dg=bpy.context.evaluated_depsgraph_get();table=[]
for n,f in [('Ready',1),('Walk',25),('Descent',14),('Descent',57)]:
 r.animation_data.action=bpy.data.actions['Retired Dragon | '+n];sc.frame_set(f);fn=f'{n}-{f}';sc.render.filepath=str(out/(fn+'.png'));assert not Path(sc.render.filepath).exists();bpy.ops.render.render(write_still=True);p=[]
 for o in r.children:
  if 'limb' in o.name:
   p.append([(v.co.x*px,-v.co.y*px) for v in o.evaluated_get(dg).data.vertices if -.001<=v.co.z<=.047]);
 table.append([fn,p])
(out/'points.json').write_text(json.dumps(table))
