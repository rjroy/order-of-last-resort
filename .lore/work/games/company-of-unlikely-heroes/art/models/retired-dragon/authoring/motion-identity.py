import bpy,sys,hashlib,numpy as np,json
from pathlib import Path
sc=bpy.context.scene;r=bpy.data.objects['Retired Dragon | FK'];ms=sorted(r.children,key=lambda o:o.name);h=hashlib.sha256();put=lambda v:h.update(str(v).encode()+b'\0')
for o in ms:
 m=o.data;put(o.name);xyz=np.empty(3*len(m.vertices),dtype='f');m.vertices.foreach_get('co',xyz);h.update(xyz.tobytes());put([tuple(p.vertices) for p in m.polygons]);put([p.material_index for p in m.polygons]);put([[g.group,g.weight] for v in m.vertices for g in v.groups]);put([x.name for x in o.vertex_groups]);
 for k in m.shape_keys.key_blocks if m.shape_keys else []:
  put(k.name);xyz=np.empty(3*len(k.data),dtype='f');k.data.foreach_get('co',xyz);h.update(xyz.tobytes())
for b in r.data.bones:put((b.name,str(b.head_local),str(b.tail_local),str(b.matrix_local)))
for m in sorted(bpy.data.materials,key=lambda m:m.name):
 put((m.name,list(m.diffuse_color)));t=m.node_tree
 if t:
  put([(n.name,n.type) for n in t.nodes]);put([(l.from_node.name,l.from_socket.name,l.to_node.name,l.to_socket.name) for l in t.links]);
  for n in t.nodes:
   for sock in n.inputs:
    if hasattr(sock,'default_value'):
     v=sock.default_value;put(list(v) if hasattr(v,'__len__') and not isinstance(v,str) else v)
print('IDENTITY',h.hexdigest());
if 'Retired Dragon | Walk' in bpy.data.actions:
 a=bpy.data.actions['Retired Dragon | Walk'];r.animation_data.action=a;dg=bpy.context.evaluated_depsgraph_get()
 for n,off in [('HindN',.02),('ForeN',.26),('HindF',.52),('ForeF',.76)]:
  o=bpy.data.objects['03 | '+n+' limb'];idx=min(o.data.vertices,key=lambda v:v.co.z).index;prev=None;drift=[];speed=.275/.74/48
  for f in range(1,50):
   sc.frame_set(f);phase=((f-1)/48+off)%1;p=o.evaluated_get(dg).data.vertices[idx].co.copy();p.y-=speed*(f-1)
   if phase<.74:
    if prev is None:prev=p.copy()
    drift.append((prev-p).length)
   else:prev=None
  print('STANCE',n,'max corrected toe drift m',max(drift));assert max(drift)<.012
 for n,end in [('Walk',49),('Hit',31),('Defeat',49),('Roost',65),('Descent',81)]:
  r.animation_data.action=bpy.data.actions['Retired Dragon | '+n];sc.frame_set(end);print('END_BODY',n,tuple(round(v,3) for v in r.pose.bones['Body'].head-r.data.bones['Body'].head_local))
