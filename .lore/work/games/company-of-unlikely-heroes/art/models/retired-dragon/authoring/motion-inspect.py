import bpy,sys,numpy as np,json,math
from pathlib import Path
from mathutils import Vector as V,Euler
out=Path(sys.argv[-1]);draft='--draft' in sys.argv;assert out.is_dir();rig=bpy.data.objects['Retired Dragon | FK'];sc=bpy.context.scene;cam=sc.camera;dg=bpy.context.evaluated_depsgraph_get();obs=sorted(rig.children,key=lambda o:o.name);assert len(obs)==8 and all(o.modifiers[0].object==rig for o in obs);assert not bpy.data.libraries and not any(i.filepath for i in bpy.data.images);assert list(rig.location)==[0,0,0] and list(rig.scale)==[1,1,1];axes=Euler((1.150829196,0,-.435386419)).to_matrix();px=256/2.44*.375
# Cast XY image plane positive up; local plan view XY on ground, all in metres.
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,0));flr=bpy.context.object;flr.name='Temporary review floor';mat=bpy.data.materials.new('Matte linen | preview only');mat.diffuse_color=(.57,.485,.365,1);flr.data.materials.append(mat);sc.render.film_transparent=False
report={};scan=[];globalbase=None
for n,end in {'Ready':73,'Walk':49,'Hit':31,'Defeat':49,'Roost':65,'Descent':81}.items():
 ac=bpy.data.actions['Retired Dragon | '+n];rig.animation_data.action=ac;assert list(ac.frame_range)==[1,end];res=[];start=None;motion=0;mover=[];foot=[];ab=[];wings=[];contacts=[];amp=[];rnglist=[];preview=[];proofcam=(-V((-5.8,-3.0,2.75))).to_track_quat('-Z','Y');proofrot=np.asarray(proofcam.to_matrix())
 for f in range(1,end+1):
  sc.frame_set(f);pts=[];lg=[];sole=[];contactCount=0
  for o in obs:
   me=o.evaluated_get(dg).data;vv=np.empty(len(me.vertices)*3,dtype=np.float32);me.vertices.foreach_get('co',vv);v=vv.reshape((-1,3));pts.append(v);assert np.isfinite(v).all()
   if 'limb' in o.name:
    lg.append(v[:,2].min());ss=v[v[:,2]<.047];sole.extend(ss);contactCount+=bool(len(ss))
  p=np.vstack(pts);pc=p@proofrot;preview.append([*pc[:,:2].min(0),*pc[:,:2].max(0)]);pa=p@np.asarray(axes);mn=p.min(0);mx=p.max(0);ab.append([*mn,*mx]);res.append([*pa[:,:2].min(0),*pa[:,:2].max(0)]);foot.append([float(x) for x in lg]);contacts.append(contactCount);wings.append([o.data.shape_keys.key_blocks[1].value for o in obs if o.data.shape_keys]);
  if len(sole):s=np.array(sole);rnglist.append([*s[:,:2].min(0),*s[:,:2].max(0)])
  if start is None:start=p.copy()
  delta=np.linalg.norm(start-p,axis=1).max();motion=max(delta,motion);amp.append(float(delta));scan.append([n,f,round(float(mn[2]),3),*[round(float(z),3) for z in lg],contactCount])
  if n=='Ready' and f==1:globalbase=start
  mover.append(float(np.linalg.norm(p-globalbase,axis=1).max()));
  if f==end:close=delta
 assert motion>.045
 if n in ('Ready','Walk'):assert close<.0002,(n,close)
 arr=np.asarray(res);lo=arr[:,:2].min(0);hi=arr[:,2:].max(0);u=np.array(ab);v=np.array(rnglist);summary={'max_frame_drawing_px':np.ceil(((arr[:,2:]-arr[:,:2])*px).max(0)).astype(int).tolist(),'registered_union_px':np.ceil((hi-lo)*px).astype(int).tolist(),'registered_xy_edges_px_y_up':np.round(np.r_[lo,hi]*px,1).tolist(),'world_union_minmax_m':np.round(np.r_[u[:,:3].min(0),u[:,3:].max(0)],3).tolist(),'low_limb_vertex_xy_union_m':np.round(np.r_[v[:,:2].min(0),v[:,2:].max(0)],3).tolist() if len(v) else [],'grounded_legs_minmax':[min(contacts),max(contacts)],'greatest_vertex_excursion_m':round(float(motion),3),'end_vs_start_m':round(float(close),5),'end_vs_ready_m':round(mover[-1],5),'wing_driver_range':np.round([np.min(wings),np.max(wings)],4).tolist()};report[n]=summary;print(n,summary,flush=True)
 assert u[:,2].min()>=-.001,(n,u[:,2].min())
 if n=='Walk':assert min(contacts)>=3
 if n=='Descent':assert np.max(wings)>.95 and mover[-1]<.0002
 # Fixed camera for all frames in a clip, including touchdown. No per-frame fitting.
 d=out/n;d.mkdir();cam.rotation_euler=(-V((-5.8,-3.0,2.75))).to_track_quat('-Z','Y').to_euler();center=V((-.05,.03,.96)) if n!='Descent' else V((-.07,.13,1.83));cam.location=center+cam.rotation_euler.to_quaternion()@V((0,0,10));cam.data.ortho_scale=5.7 if n!='Descent' else 7.8;bb=np.asarray(preview);cl=np.asarray(proofcam.inverted()@center)[:2];radius=np.maximum(abs(bb[:,:2].min(0)-cl),abs(bb[:,2:].max(0)-cl));required=2*max(radius[0],radius[1]*440/285)*1.09;cam.data.ortho_scale=max(cam.data.ortho_scale,required);print('PREVIEW FIT',n,cam.data.ortho_scale,'required',required)
 sc.render.resolution_x=440;sc.render.resolution_y=285;sc.render.resolution_percentage=100;sc.cycles.samples=5
 shots={'Ready':[1,37], 'Walk':[1,11,25,35], 'Hit':[1,8,31], 'Defeat':[1,22,49], 'Roost':[1,33,65], 'Descent':[1,37,51,65,81]};frames=shots[n] if draft else list(range(1,end+1,3));
 if end not in frames:frames.append(end)
 for f in frames:sc.frame_set(f);sc.render.filepath=str(d/('%03d.png'%f));bpy.ops.render.render(write_still=True)
(out/'measurements.json').write_text(json.dumps(report,indent=2));(out/'ground.csv').write_text('action,frame,min_z,fore_far,fore_near,hind_far,hind_near,legs_within_0.047m\n'+'\n'.join(','.join(map(str,row)) for row in scan));
