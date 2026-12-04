"""Make editable motion Actions from a pinned, open approved cast model."""
import hashlib
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

V=Vector
Q=Quaternion
M=Matrix

def rotation(x=0,y=0,z=0):
    return Euler((x,y,z),'XYZ').to_quaternion()
def matrix(pos,rot):
    return M.LocRotScale(V(pos),rot,V((1,1,1)))
def safe_lerp(a,b,t):return a.lerp(b,t)
def smooth(t):return t*t*(3-2*t)
def mix(a,b,t):return a+(b-a)*t
def vec(x=0,y=0,z=0):return V((x,y,z))

src=Path(bpy.data.filepath)
dest=Path(sys.argv[sys.argv.index("--")+1])
sig=hashlib.sha256(src.read_bytes()).hexdigest()
S=src.stem=="slayer"
assert sig==("f23bc0b787ee5b15dea88bd792edfb1cf17d0b2b7a2bbdffa6566579286af4ba" if S else
             "eaeeb3c5fbe70682416bedc5553fa76a76a497ccc65fe7fd86ee18319a549970")
assert dest.is_absolute() and dest.parent.is_dir() and not dest.exists() and src.resolve()!=dest.resolve()
sc=bpy.context.scene
rig,=[o for o in sc.objects if o.type=='ARMATURE']
prefix=rig.name.removesuffix("_Rig")
orig=rig.animation_data.action
orig.use_fake_user=True
bones=rig.pose.bones
rest={p.name:p.bone.matrix_local.copy() for p in bones}
local={p.name:(rest[p.parent.name].inverted()@rest[p.name] if p.parent else rest[p.name]) for p in bones}
parent_name={p.name:p.parent.name if p.parent else "" for p in bones}
trunk=("pelvis","chest","head")
sides=("R","L")
closed=sides if S else ("R",)
grips={"R":-.231,"L":.191} if S else {"R":0}
sole_names=["Boot • stacked sole "+s for s in sides]

def read_checkpoint(frame):
    sc.frame_set(frame)
    bpy.context.view_layer.update()
    B={p.name:p.matrix.copy() for p in bones}
    L={p.name:p.matrix_basis.copy() for p in bones}
    return B,L

B0,L0=read_checkpoint(1)
B1,L1=read_checkpoint(17)
assert all((B0[k].translation-B1[k].translation).length>.05 for k in ("tool","foot.R","hand.R"))
rig.animation_data.action=None
bpy.data.actions.remove(orig)
sc.render.fps=24
sc.render.fps_base=1.
for tm in list(sc.timeline_markers):sc.timeline_markers.remove(tm)
for p in bones:p.rotation_mode="QUATERNION"

def solved_rotation(reference,dest_dir):
    """Parallel-transport a bone's reference twist onto the new local +Y."""
    old=reference.to_quaternion()
    return (old@vec(0,1,0)).rotation_difference(dest_dir.normalized())@old

def solve_link(B, up, low, end, elbow_world, refs, context):
    ua=(B[parent_name[up]]@local[up]).translation
    d=end-ua;l=d.length
    a=bones[up].length;b=bones[low].length
    if not abs(a-b)+.0001<l<a+b-.0001:
        raise ValueError(f"{context} {up}: reach {l:.3f} not in {abs(a-b):.3f}–{a+b:.3f}; start {tuple(ua)} end {tuple(end)}")
    u=d/l;q=elbow_world-ua;q-=u*q.dot(u)
    assert q.length>.003,(context,up,tuple(q))
    q.normalize()
    proj=(l*l+a*a-b*b)/(2*l)
    hi=ua+u*proj+q*math.sqrt(max(0,a*a-proj*proj))
    B[up]=matrix(ua,solved_rotation(refs[up],hi-ua))
    B[low]=matrix(hi,solved_rotation(refs[low],end-hi))

def checkpoint_ref(n,t):
    return matrix(B0[n].translation.lerp(B1[n].translation,t),B0[n].to_quaternion().slerp(B1[n].to_quaternion(),t))

def neutral_offsets():
    return {n:(vec(),Q()) for n in trunk}

def native_blend(t,offset,delta_rot,w):
    baseline=L0[t].translation.lerp(L1[t].translation,w)
    q=L0[t].to_quaternion().slerp(L1[t].to_quaternion(),w)
    return matrix(baseline+rest[t].to_3x3().transposed()@offset,q@delta_rot)

def pose(w=0,tr=None,feet=None,tool_pos=None,tool_rot=None,free_pos=None,
         free_rot=None,label=""):
    tr=tr or neutral_offsets()
    B={"root":B0["root"].copy()}
    refs={n:checkpoint_ref(n,w) for n in bones.keys()}
    for n in trunk:
        off,dq=tr.get(n,(vec(),Q()))
        B[n]=B[parent_name[n]]@local[n]@native_blend(n,off,dq,w)
    if S:B["shield"]=B["chest"]@local["shield"]@L0["shield"]
    B["tool"]=matrix(refs["tool"].translation+(tool_pos or vec()),(tool_rot or Q())@refs["tool"].to_quaternion())
    hand_relative={}
    for s in closed:
        n="hand."+s
        hand_relative[s]=(B0["tool"].to_quaternion().inverted()@B0[n].to_quaternion()).slerp(
            B1["tool"].to_quaternion().inverted()@B1[n].to_quaternion(),w)
    # Project an unreachable authored handle along the shortest arm back
    # into the intersection of the reach spheres. Both grips travel with it.
    # Limit correction, so an irreconcilable story pose still fails.
    start_tool=B["tool"].translation.copy()
    for iteration in range(6):
        for s in closed:
            shoulder=(B["chest"]@local["upper."+s]).translation
            tq=B["tool"].to_quaternion()
            wp=B["tool"]@rest["tool"].inverted()@(rest["tool"].translation+vec(grips[s],0,0))-(tq@hand_relative[s]@vec(0,.091,0))
            limit=bones["upper."+s].length+bones["fore."+s].length-.006
            d=wp-shoulder
            if d.length>limit:B["tool"].translation-=d.normalized()*(d.length-limit)
    correction=(B["tool"].translation-start_tool).length
    assert correction<.067,(label,"excess prop reach correction",correction)
    tgt=B["tool"]@rest["tool"].inverted()
    for s in sides:
        if feet and s in feet:
            ft,rt=feet[s]
        else:
            ft,rt=refs["foot."+s].translation,refs["foot."+s].to_quaternion()
        knee=refs["shin."+s].translation
        # Bring the bend pole along with lateral foot placement without changing its front bias.
        knee+=vec((ft.x-refs["foot."+s].translation.x)*.39,-.14 if label.startswith("move ") else 0,0)
        solve_link(B,"thigh."+s,"shin."+s,ft,knee,refs,label)
        B["foot."+s]=matrix(ft,rt)
        if s in closed:
            n="hand."+s
            # Use the original grip orientation relative to the item, then blend
            # those offsets across two-handed wind-up and downstroke.
            adj=hand_relative[s]
            hand_rot=B["tool"].to_quaternion()@adj
            at=tgt@(rest["tool"].translation+vec(grips[s],0,0))
            wp=at-(hand_rot@vec(0,.091,0))
        else:
            hand_rot=(free_rot or Q())@refs["hand."+s].to_quaternion()
            wp=refs["hand."+s].translation+(free_pos or vec())
            a=(B["chest"]@local["upper."+s]).translation
            step=wp-a
            limit=bones["upper."+s].length+bones["fore."+s].length-.002
            if step.length>limit:wp=a+step.normalized()*limit
        # Elbow bows outward alongside, shoulder shape retained from the exact checkpoints.
        # Keep knee/elbow direction tied to a safe pole, not the moving tool.
        pole=refs["fore."+s].translation
        pole+=vec((wp.x-refs["hand."+s].translation.x)*.24,(wp.y-refs["hand."+s].translation.y)*.41,0)
        if s not in closed:
            a=(B["chest"]@local["upper."+s]).translation
            bend=vec(.105,.073,0)
            pole=a.lerp(wp,.53)+bend
        if S and s=="L" and label.startswith("defeat "):
            a=(B["chest"]@local["upper."+s]).translation
            draw=min(1.,(wp-refs["hand."+s].translation).length/.12)
            pole=pole.lerp(a.lerp(wp,.53)+vec(.13,.13,-.09),draw)
        if not S and s=="R" and label.startswith("strike "):
            # Keep the hook-side elbow out of the almost straight, rapidly
            # flipping bend plane during the compact drag into contact.
            a=(B["chest"]@local["upper."+s]).translation
            draw=smooth(min(1.,(wp-B0["hand.R"].translation).length/.19))
            pole=pole.lerp(a.lerp(wp,.53)+vec(-.17,.24,-.12),draw)
        solve_link(B,"upper."+s,"fore."+s,wp,pole,refs,label)
        B["hand."+s]=matrix(wp,hand_rot)
    return B

def decode(B):
    return {n:local[n].inverted()@(B[pa].inverted()@B[n] if pa else B[n]) for n,pa in parent_name.items()}

def write_pose(B,frame,lastq=None):
    for n,x in decode(B).items():
        p=bones[n]
        p.location=x.translation
        q=x.to_quaternion()
        if lastq is not None:
            if n in lastq and lastq[n].dot(q)<0:q.negate()
            lastq[n]=q.copy()
        p.rotation_quaternion=q
        if frame is not None:
            p.keyframe_insert(data_path="location",frame=frame,group=n)
            p.keyframe_insert(data_path="rotation_quaternion",frame=frame,group=n)

def add_ground_transform(B,rot,pivot,tx,ty):
    # The board root stays at the origin. Transport the bent, articulated body
    # together only after it has begun falling, then floor the appraised mesh.
    A=matrix(pivot+vec(tx,ty,0),rot)@M.Translation(-pivot)
    T={n:(A@v if n!="root" else v) for n,v in B.items()}
    write_pose(T,None)
    bpy.context.view_layer.update()
    dg=bpy.context.evaluated_depsgraph_get()
    lo=999.;g=[]
    for ob in sc.objects:
        if ob.type=="MESH":
            eo=ob.evaluated_get(dg)
            tr=eo.matrix_world
            zrow=tr[2]
            for vt in eo.data.vertices:
                v=vt.co
                z=zrow[0]*v.x+zrow[1]*v.y+zrow[2]*v.z+zrow[3]
                if z<lo:lo=z;g=[ob.name]
    for n in T:
        if n!="root":T[n].translation.z+=.006-lo
    return T

def ready(f,n):
    if f in (1,n):return B0
    a=math.sin(math.pi*(f-1)/(n-1))**2
    if S:
        return pose(tr={"pelvis":(vec(z=.014*a),Q()),
                        "chest":(vec(),rotation(-.025*a,0,.014*a)),
                        "head":(vec(),rotation(.028*a,.146*a,.031*a))},
                    tool_pos=vec(.008*a,.013*a,.031*a),tool_rot=rotation(.025*a,-.022*a,.016*a),label=f"ready {f}")
    return pose(tr={"pelvis":(vec(.012*a,0,.009*a),Q()),
                    "chest":(vec(),rotation(-.036*a,.038*a,.020*a)),
                    "head":(vec(),rotation(.044*a,-.144*a,-.053*a))},
                tool_pos=vec(-.008*a,0,-.019*a),tool_rot=rotation(.08*a,-.08*a),
                free_pos=vec(-.015*a,.013*a,.024*a),label=f"ready {f}")

def stride(f,n):
    t=(f-1)/(n-1)
    phi=2*math.pi*t
    pace=.235 if S else .170
    air=.126 if S else .086
    feet={}
    for i,s in enumerate(sides):
        p=(t+i*.5)%1.
        if p<.53:
            q=p/.53
            y=mix(-pace,pace,q)
            z=0;pitch=0
        else:
            q=(p-.53)/.47
            y=mix(pace,-pace,smooth(q))
            z=air*(math.sin(math.pi*q)**1.25)
            pitch=.29*math.sin(2*math.pi*q)*math.sin(math.pi*q)
        pos=B0["foot."+s].translation
        feet[s]=(vec(pos.x*(.94 if S else .79)+(-1 if s=="R" else 1)*z*.16,y,z+.142),
                 rotation(pitch,0,0)@B0["foot."+s].to_quaternion())
    bounce=-.019*math.cos(2*phi)
    sway=math.sin(phi)
    return pose(tr={"pelvis":(vec(.023*sway,-.032,bounce-.028),rotation(0,.050*sway,.024*sway)),
                    "chest":(vec(),rotation(.16 if S else .095,-.072*sway,-.065*sway)),
                    "head":(vec(),rotation(-.11 if S else -.055,.098*sway,.026*sway))},
                feet=feet,tool_pos=vec(.028*sway,-.021,bounce+.014),
                tool_rot=rotation(.11*sway if not S else .03*sway,.102*sway,.13*sway),
                free_pos=vec(.011,.10*math.cos(phi),.03*math.cos(phi)),label=f"move {f}")

def beats(frames,f):
    if f==frames[-1][0]:return frames[-1][1]
    for (a,v),(b,w) in zip(frames,frames[1:]):
        if a<=f<b:
            t=smooth((f-a)/(b-a))
            return tuple(mix(x,y,t) for x,y in zip(v,w))
    raise ValueError(f)

def strike(f,n):
    if f in (1,n):return B0
    # w, tool XYZ offset from blended checkpoints, additional pitch/roll/sweep,
    # body gather, optional free-hand draw.
    zero=(0,)*9
    if S:
        plan=[
            (1,zero),(5,(0,-.026,.030,.051,0,-.12,.08,.11,0)),
            (11,(.03,-.03,.096,.279,-.07,-1.09,.36,.78,0)),
            (12,(.06,-.03,.088,.288,-.06,-1.10,.34,.74,0)),
            (15,(1,0,-.017,-.016,0,.125,0,-.03,0)),
            (18,(1,.011,-.006,-.029,0,.263,-.06,-.11,0)),
            (21,(.88,-.01,.014,-.042,0,.14,-.07,-.04,0)),
            (27,(.34,-.004,.025,.048,-.05,-.22,.05,.14,0)),(34,zero)]
    else:
        plan=[(1,zero),(6,(0,-.058,.175,.160,-.29,.20,.10,.47,.09)),
              (7,(.02,-.064,.187,.164,-.31,.21,.12,.50,.11)),
              (9,(1,0,-.019,0,0,-.06,.06,-.05,0)),
              (11,(.96,-.022,-.037,-.050,0,.15,.19,-.12,0)),
              (15,(.62,.006,.014,.002,0,.08,.01,.02,0)),
              (19,(.19,.01,.023,-.041,0,0,0,-.05,0)),(24,zero)]
    w,x,y,z,rx,ry,rz,g,ff=beats(plan,f)
    tr={"pelvis":(vec(.036*g,.042*g,-.079*g),rotation(-.029*g,-.15*g,.11*g)),
        "chest":(vec(),rotation(-.197*g,-.37*g,.11*g)),
        "head":(vec(),rotation(.084*g,.11*g,-.019*g))}
    feet={}
    for s in sides:
        b=checkpoint_ref("foot."+s,w)
        lift=0
        if s=="R":
            start,end=(12,15) if S else (7,9)
            if start<f<end:lift=.044*math.sin(math.pi*(f-start)/(end-start))
        feet[s]=(b.translation+vec(0,0,lift),b.to_quaternion())
    return pose(w,tr=tr,feet=feet,tool_pos=vec(x,y,z),tool_rot=rotation(rx,ry,rz),
                free_pos=vec(.21*ff,-ff,ff*.27),label=f"strike {f}")

def hit(f,n):
    if f in (1,n):return B0
    a,b=beats([(1,(0,0)),(3,(1,.6)),(6,(.6,.89)),(10,(.28,.26)),(14,(-.08,-.12)),(18,(0,0))],f)
    d=-1 if S else 1
    return pose(tr={
        "pelvis":(vec(.057*a*d,.045*a,-.048*b),rotation(-.067*a,.094*a,-.047*a*d)),
        "chest":(vec(),rotation(-.20*a,.26*a*d,-.118*a*d)),
        "head":(vec(),rotation(-.15*a,-.17*a*d,.10*a*d))},
        tool_pos=vec(.055*b*d,.073*b,.070*a if S else .047*b),
        tool_rot=rotation(.205*b,-.169*b*d,-.12*b*d),
        free_pos=vec(.105*a,.084*a,.13*a),free_rot=rotation(-.35*a,-.06*b),
        label=f"hit {f}")

def defeat(f,n):
    if f==1:return B0
    # Sink then tip laterally; gear follows its anchors throughout the fall.
    a,sink,turn,slide=beats([
        (1,(0,0,0,0)),(4,(.62,.08,0,0)),(8,(1,.78,.10,.00)),(12,(1,1,.43,.31)),
        (16,(1,.94,.87,.89)),(19,(.89,.84,1.,1.)),(22,(.83,.83,.98,1.)),
        (25,(.83,.83,.998,1.)),(29,(.83,.83,.998,1.))],f)
    d=-1 if S else 1
    ft={}
    for s in sides:
        foot=B0["foot."+s]
        coeff=1 if s=="R" else -.48
        tuck=(-1 if s=="L" else 1)*(.154 if S else .079)*turn
        ft[s]=(foot.translation+vec(tuck,-.081*coeff*sink+.095*(s=="L")*turn,0),
               rotation(.18*turn*coeff,0,.31*coeff*slide)@foot.to_quaternion())
    pre=pose(tr={
        "pelvis":(vec(.035*a*d,.047*a,-.237*sink),rotation(.126*sink,.14*a*d,-.06*sink)),
        "chest":(vec(),rotation(.188*sink,.147*a*d,.074*a*d)),
        "head":(vec(),rotation(.176*sink+.11*turn,-.14*a*d,.144*a*d+.08*turn*d))},
        feet=ft,tool_pos=vec(.033*a*d+.10*turn*int(not S),.073*a-.058*turn,-.251*sink+.037*turn),
        tool_rot=rotation(.15*sink,.27*sink*d-.88*turn*int(S),.14*sink*d),
        free_pos=vec(.154*sink-.46*turn,.09*sink+.025*turn,-.158*sink),
        free_rot=rotation(.31*sink,-.24*sink),
        label=f"defeat {f}")
    if turn>0:
        # Fall onto the side and forward quarter, rather than balancing
        # vertically on the outer shield rim or the raider's bracing palm.
        roll=rotation(.58*turn,0,0)@rotation(0,(1.54 if S else 1.51)*turn*d,.15*turn*d)
        return add_ground_transform(pre,roll,
                                    vec(0,0,.55),.095*d*slide,.047*slide)
    return pre

spec=[
    ("Ready",37 if S else 41,True,ready,[(1,"Ready"),(19 if S else 21,"Weight shifts")]),
    ("Move",19 if S else 23,True,stride,[(1,"Lead boot plants"),(10 if S else 12,"Switch feet")]),
    ("Strike",34 if S else 24,False,strike,[(11 if S else 6,"Load"),(15 if S else 9,"Contact"),(18 if S else 11,"Follow through")]),
    ("Hit",18,False,hit,[(3,"Hit recoil"),(6,"Equipment catches up")]),
    ("Defeat",29,False,defeat,[(8,"Buckle"),(19,"Ground contact"),(25,"Down hold")]),
]
actions={}
for suffix,n,loop,sampler,marks in spec:
    a=bpy.data.actions.new(f"{prefix} | {suffix}")
    rig.animation_data.action=a
    a.use_fake_user=True
    a["loop"]=loop;a["fps"]=24;a["exclusive_stop"]=n if loop else n+1
    lastq={};poses=[]
    # Remove the previous active action before calculating every frame, so the
    # defeat collision sampling uses the intended FK values, not another take.
    rig.animation_data.action=None
    intervals=1 if loop else 4
    times=[1+i/intervals for i in range((n-1)*intervals+1)]
    for f in times:
        if loop and f==n:B=poses[0]
        else:B=sampler(f,n)
        poses.append(B)
    rig.animation_data.action=a
    for f,B in zip(times,poses):
        write_pose(B,f,lastq)
    for l in a.layers:
        for st in l.strips:
            for cb in st.channelbags:
                for fc in cb.fcurves:
                    for k in fc.keyframe_points:k.interpolation='LINEAR'
    for f,title in marks:
        m=a.pose_markers.new(title);m.frame=f
    actions[suffix]=a
    print(f"AUTHORED: {a.name} F1–{n} loop {loop}; markers {marks}",flush=True)

rig["status"]="Animation candidate derived from approved model. No gameplay or export changes."
rig["animation_source_sha256"]=sig
rig["posing"]="Choose Ready, Move, Strike, Hit, or Defeat in the Action Editor; named markers label beats. Dense FK bake."
for k in ("checkpoint_1","checkpoint_17"):
    if k in rig:del rig[k]
rig.animation_data.action=actions["Ready"]
sc.frame_start=1
sc.frame_end=int(actions["Ready"].frame_range[1])
sc.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(dest),compress=True)
print("SAVED",dest,"BASE",src,sig,flush=True)
