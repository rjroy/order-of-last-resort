"""Fingerprint approved model data, verify reopened Actions, and render proof stills."""
import hashlib, json, math, sys
from pathlib import Path
import bpy
from mathutils import Vector as V
from bpy_extras.object_utils import world_to_camera_view

mode, t, *args=sys.argv[sys.argv.index("--")+1:]
sc=bpy.context.scene
rig,=[o for o in sc.objects if o.type=='ARMATURE']
prefix=rig.name.removesuffix("_Rig")
S=prefix=="Slayer"
skin=sorted([o for o in sc.objects if o.type=="MESH"],key=lambda x:x.name)
bones=rig.pose.bones

def flatten(A):return tuple(v for row in A for v in row)
def sig():
    h=hashlib.sha256()
    def digest(*val):h.update(repr(val).encode())
    for obj in skin:
        digest(obj.name,obj.parent.name,obj.parent_type,obj.parent_bone,flatten(obj.matrix_parent_inverse))
        digest([(m.name,m.type,{k:getattr(m,k) for k in ("width","segments","affect") if hasattr(m,k)}) for m in obj.modifiers])
        digest([g.name for g in obj.vertex_groups])
        digest([(tuple(v.co),tuple((g.group,g.weight) for g in v.groups)) for v in obj.data.vertices])
        digest([(tuple(f.vertices),f.material_index,f.use_smooth) for f in obj.data.polygons])
        digest([s.name for s in obj.material_slots])
    for b in rig.data.bones:
        digest(b.name,b.parent.name if b.parent else "",flatten(b.matrix_local),b.use_connect,b.use_deform)
    for m in sorted(bpy.data.materials,key=lambda x:x.name):
        digest(m.name,tuple(m.diffuse_color))
        for n in m.node_tree.nodes if m.node_tree else ():
            digest(n.name,n.bl_idname,[(s.name,tuple(s.default_value) if hasattr(s.default_value,'__iter__') else s.default_value) for s in n.inputs if hasattr(s,'default_value')])
            if n.type=="VALTORGB":digest([(e.position,tuple(e.color)) for e in n.color_ramp.elements])
        if m.node_tree:digest([(l.from_node.name,l.from_socket.identifier,l.to_node.name,l.to_socket.identifier) for l in m.node_tree.links])
    return h.hexdigest()
def poses():
    return {b.name:flatten(b.matrix) for b in bones}
def diff(a,b):
    return max(abs(x-y) for name in a for x,y in zip(a[name],b[name]))
if mode=="fingerprint":
    p=Path(t)
    assert not p.exists()
    sc.frame_set(1);bpy.context.view_layer.update()
    p.write_text(json.dumps({"geometry":sig(),"ready":poses()},indent=2)+"\n")
    print("MODEL FINGERPRINT:",sig(),flush=True)
    raise SystemExit(0)

assert mode in ("verify","render")
base=json.loads(Path(t).read_text())
assert sig()==base["geometry"],(sig(),base["geometry"])
assert not bpy.data.libraries and all(i.source!="FILE" for i in bpy.data.images)
assert sc.render.fps==24 and rig.animation_data.action.name==prefix+" | Ready" and sc.frame_current==1
assert diff(base["ready"],poses())<.00002
print("APPROVED GEOMETRY MATCH / native ready pose max deviation",diff(base["ready"],poses()),flush=True)

spec={"Ready":37 if S else 41,"Move":19 if S else 23,
      "Strike":34 if S else 24,"Hit":18,"Defeat":29}
assert {a.name for a in bpy.data.actions}=={f"{prefix} | {n}" for n in spec}
grips={"R":-.231,"L":.191} if S else {"R":0}
gear={tag:[o for o in skin if o.parent_type=="BONE" and o.parent_bone==tag] for tag in ("tool","shield") if tag in bones}
assert gear["tool"] and (not S or gear["shield"])
origs={tag:bones[tag].bone.matrix_local.inverted() for tag in gear}
chest_to_shield=(bones["chest"].matrix.inverted()@bones["shield"].matrix) if S else None
soles=[next(o for o in skin if o.name=="Boot • stacked sole "+s) for s in "RL"]
to_check=skin
cam=sc.camera
cam.data.ortho_scale=3.20
cam.location=cam.rotation_euler.to_matrix()@V((-.07,.86,6))
bpy.context.view_layer.update()

def bounds(obs):
    dg=bpy.context.evaluated_depsgraph_get()
    pmn=[999.]*3;pmx=[-999.]*3
    cmn=[999.]*2;cmx=[-999.]*2
    pv=cam.matrix_world.inverted()
    for obj in obs:
        eo=obj.evaluated_get(dg)
        ot=eo.matrix_world
        ct=pv@ot
        for v in eo.data.vertices:
            co=v.co
            p=ot@co; c=ct@co
            for i in range(3):
                pmn[i]=min(pmn[i],p[i]);pmx[i]=max(pmx[i],p[i])
            for i in range(2):
                pp=c[i]/cam.data.ortho_scale+.5
                cmn[i]=min(cmn[i],pp);cmx[i]=max(cmx[i],pp)
    return pmn,pmx,cmn,cmx
def contact_at():
    # Striking portion on exact approved geometry in the tool's pre-pose coordinates.
    d=bones["tool"].matrix@origs["tool"]
    return d@(bones["tool"].bone.head_local+V((.503,0,-.155) if S else (-.15,0,-.31)))
def select(n):
    a=bpy.data.actions[f"{prefix} | {n}"]
    rig.animation_data.action=a
    if rig.animation_data.action_slot is None:rig.animation_data.action_slot=a.slots[0]
    return a

if mode=="verify":
    for n,nf in spec.items():
        a=select(n)
        loop=n in ("Ready","Move")
        assert a.use_fake_user and a["loop"]==loop and tuple(a.frame_range)==(1,nf)
        assert a["exclusive_stop"]==nf+int(not loop)
        grip_max=0.;sub_max=0.;zt=99.;ridge=[]; fw=[];wt=[]; tips=[]; arms_max=0.; low=""; min_margin=1.
        assert rig.animation_data.action_slot.identifier == a.slots[0].identifier
        for f in range(1,nf+1):
            sc.frame_set(f)
            bpy.context.view_layer.update()
            ridge.append(poses())
            assert (bones["root"].head-V((0,0,0))).length<.00001,n
            for tag,objs in gear.items():
                d=bones[tag].matrix@origs[tag]
                assert all(max(abs(x-y) for x,y in zip(flatten(o.matrix_world),flatten(d)))<.00002 for o in objs),(n,tag,f)
                if tag=="shield":
                    assert max(abs(x-y) for x,y in zip(flatten(bones["chest"].matrix.inverted()@bones[tag].matrix),flatten(chest_to_shield)))<.00002,(n,f)
            for s in "RL":
                arms_max=max(arms_max,(bones["fore."+s].tail-bones["hand."+s].head).length,
                              (bones["shin."+s].tail-bones["foot."+s].head).length)
            for s,a0 in grips.items():
                dist=((bones["tool"].matrix@origs["tool"]@(bones["tool"].bone.head_local+V((a0,0,0))))-
                       bones["hand."+s].matrix@V((0,.091,0))).length
                grip_max=max(grip_max,dist)
            l,h,c0,c1=bounds(to_check)
            mm=min(*c0,1.-c1[0],1.-c1[1])
            min_margin=min(mm,min_margin)
            assert mm>.015,(n,f,c0,c1)
            if l[2]<zt:zt=l[2];low=f
            if n=="Move":
                fw.append(tuple(bones["foot."+s].head.z for s in "RL"))
                wt.append(tuple(bones["foot."+s].head.y for s in "RL"))
            tips.append(contact_at())
            if f<nf:
                # Include interpolation between authored quarter-frame keys.
                for subframe in (.125,.375,.5,.625,.875):
                    sc.frame_set(f,subframe=subframe)
                    bpy.context.view_layer.update()
                    for s,a0 in grips.items():
                        sub_max=max(sub_max,((bones["tool"].matrix@origs["tool"]@(bones["tool"].bone.head_local+V((a0,0,0))))-
                           bones["hand."+s].matrix@V((0,.091,0))).length)
        assert zt>-.006,(n,low,zt)
        assert grip_max<.00002 and arms_max<.00002 and sub_max<.010,(n,grip_max,arms_max,sub_max)
        unique=len({tuple(round(x,4) for values in p.values() for x in values) for p in ridge})
        assert unique>=6,(n,unique)
        if loop or n in ("Strike","Hit"):
            assert diff(ridge[0],ridge[-1])<.00002,(n,"not closed")
        if n=="Move":
            for i in (0,1):
                assert max(p[i] for p in fw)-min(p[i] for p in fw)>.075
                assert max(p[i] for p in wt)-min(p[i] for p in wt)>.27
            assert max(min(p) for p in fw)<.148,"both feet airborne"
            print("MOVE ALTERNATION:",[[round(min(x[i] for x in fw),3),round(max(x[i] for x in fw),3)] for i in range(2)],flush=True)
        if n=="Strike":
            mark={m.name:m.frame for m in a.pose_markers}
            pa,pb,pc=[tips[mark[m]-1] for m in ("Load","Contact","Follow through")]
            if S: assert pa.z-pb.z>.30 and pb.z-pc.z>.02,(pa,pb,pc)
            else: assert pa.y-pb.y>.30,(pa,pb)
            print("STRIKE TIP (metres) load/contact/follow",*[tuple(round(x,3) for x in m) for m in (pa,pb,pc)],flush=True)
        if n=="Defeat":
            assert diff(ridge[24],ridge[-1])<.00002 and diff(ridge[0],ridge[-1])>.7
            sc.frame_set(nf);bpy.context.view_layer.update()
            l,h,_,_=bounds(to_check)
            assert l[2]<.012 and h[2]<1.05,(l,h)
            print("DEFEAT FINAL Z:",round(l[2],3),round(h[2],3),"m",flush=True)
        print(f"VERIFIED {n} F1-{nf}: {unique} distinct poses, grip {grip_max*1000:.4f} mm at frames / {sub_max*1000:.3f} mm between frames; "
              f"min Z {zt*1000:.2f} mm at F{low}; frame margin {min_margin:.1%}",flush=True)
    print("CHECKS PASSED",flush=True)
else:
    out=Path(args[0]);assert out.is_dir()
    sc.render.resolution_x=sc.render.resolution_y=288
    sc.render.image_settings.file_format="PNG";sc.render.image_settings.color_mode='RGBA'
    sc.render.film_transparent=True
    sc.cycles.samples=12
    for n,nf in spec.items():
        a=select(n)
        subdir=out/n.lower()
        subdir.mkdir()
        even_beats={m.frame for m in a.pose_markers}
        samples=set(range(1,a["exclusive_stop"],2))|even_beats
        if not a["loop"]:samples.add(nf)
        for f in sorted(samples):
            sc.frame_set(f)
            sc.render.filepath=str(subdir/f"{f:03d}.png")
            bpy.ops.render.render(write_still=True)
    print("RENDERED ALL MOTION SAMPLES",flush=True)
