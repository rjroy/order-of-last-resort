"""Read-only diagnostics on the saved Bow Guard candidate."""
import argparse
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree


PREFIX = "Bow Guard | "
CHOSEN = {
    "Neutral T":(1,),
    "Ready":range(1,26),
    "Advance":range(1,26),
    "Draw and Release":range(1,34),
    "Defeat":range(1,32),
}
VIEWS = (
    ("ready", "Ready", 1, (.9,-6,2.24), (0,-.055,.905), 2.12),
    ("ready-side", "Ready", 1, (-3.8,-3.7,2.05), (.16,-.055,.905), 2.23),
    ("neutral-t", "Neutral T", 1, (0,-6,1.43), (0,0,.90), 2.07),
    ("advance", "Advance", 7, (.95,-6,2.24), (0,-.09,.92), 2.16),
    ("full-draw", "Draw and Release", 13, (1.20,-6,2.34), (.10,-.13,1.0), 2.38),
    ("draw-profile", "Draw and Release", 13, (-3.6,-3.4,2.45), (.12,-.13,1.12), 2.38),
    ("release", "Draw and Release", 17, (1.20,-6,2.34), (.14,-.185,1.0), 2.49),
    ("defeat", "Defeat", 27, (2,-5,2.72), (.45,-.30,.66), 2.50),
)


def set_pose(scene,rig,name,frame):
    rig.animation_data.action=bpy.data.actions[PREFIX+name]
    scene.frame_set(frame)
    bpy.context.view_layer.update()


def geom(obj,graph):
    ev=obj.evaluated_get(graph)
    mesh=ev.data
    vertices=[ev.matrix_world@v.co for v in mesh.vertices]
    faces=[tuple(p.vertices) for p in mesh.polygons]
    bounds=[(min(v[i] for v in vertices), max(v[i] for v in vertices)) for i in range(3)]
    return vertices, faces, bounds


def overlaps(a,b):
    va,fa,ba=a
    vb,fb,bb=b
    if any(amin>bmax or bmin>amax for (amin,amax),(bmin,bmax) in zip(ba,bb)):
        return 0
    if len(va)<3 or len(vb)<3:
        return 0
    return len(BVHTree.FromPolygons(va,fa).overlap(BVHTree.FromPolygons(vb,fb)))


def bounds_union(samples):
    return [[round(min(u[2][i][0] for u in samples),5),round(max(u[2][i][1] for u in samples),5)]
            for i in range(3)]


def verify(scene,rig,out):
    expected={"root","hips","chest","head","implement","bow.tip.upper","bow.tip.lower",
              "bow.nock","arrow"}
    expected.update(f"{stem}.{side}" for side in ("L","R") for stem in
                    ("upper","fore","hand","thigh","shin","foot","hem"))
    assert expected==set(rig.data.bones.keys())
    assert scene.render.fps==24 and scene.frame_current==1
    assert rig.animation_data.action.name==PREFIX+"Ready"
    assert rig.data.bones["root"].head_local.length<1e-7
    assert rig.data.bones["hand.L"].head_local.x>0
    meshes=[o for o in scene.objects if o.type=="MESH"]
    assert meshes and all(o.parent==rig for o in meshes)
    for o in meshes:
        assert any(m.type=="ARMATURE" and m.object==rig for m in o.modifiers)
        assert all(abs(sum(g.weight for g in v.groups)-1)<1e-4 for v in o.data.vertices),o.name
    assert not bpy.data.libraries and not [i for i in bpy.data.images if i.source=="FILE"]
    bow=bpy.data.objects["Ash stave, continuous bent limbs"]
    assert bow.data.shape_keys.key_blocks.get("Draw tension") is not None
    assert bow.data.shape_keys.animation_data.drivers
    props=[o for o in meshes if o.name.startswith(("Ash stave","Leather bow","Grip binding",
                                                   "Linen string","String loop","Release arrow"))]
    check_body=[o for o in meshes if o.name.startswith(("Fitted petrol","Folded upright collar",
        "Vented tunic panel","Bunched linen","Dropped livery sleeve","House cuff","Cheek planes",
        "Rounded iron skull","Sloping kettle","Gaiter","Lasted field boot","Gathered field",
        "Capped leather quiver","Crowned quiver"))]
    assert props and check_body
    samples=[]
    for name,frames in CHOSEN.items():
        for frame in frames:
            set_pose(scene,rig,name,frame)
            graph=bpy.context.evaluated_depsgraph_get()
            if name=="Neutral T":
                for side,num in (("L",1),("R",-1)):
                    for b in ("upper","fore","hand"):
                        pose=rig.pose.bones[f"{b}.{side}"]
                        assert (pose.matrix_basis.to_translation()).length<1e-6
                        assert (pose.tail-pose.head).normalized().dot(V((num,0,0)))>.9999
            body={o.name:geom(o,graph) for o in check_body}
            live_props={o.name:geom(o,graph) for o in props if
                        not o.name.startswith("Release arrow") or rig.pose.bones["arrow"].scale.x>.1}
            hits=[(a,b,count) for a,pa in live_props.items() for b,pb in body.items()
                  if (count:=overlaps(pa,pb))]
            row={
                "action":name, "frame":frame, "draw":round(float(rig["draw"]),5),
                "bow_deflection":round(float(bow.evaluated_get(graph).data.shape_keys.key_blocks["Draw tension"].value),5),
                "live_arrow": "Release arrow · ash shaft" in live_props,
                "prop_bounds_m":bounds_union(live_props.values()),
                "prop_body_face_overlaps":hits,
            }
            samples.append(row)
    samples_index={(s["action"],s["frame"]):s for s in samples}
    assert samples_index[("Draw and Release",13)]["draw"]>.98
    assert samples_index[("Draw and Release",13)]["bow_deflection"]>.98
    assert samples_index[("Draw and Release",17)]["live_arrow"]
    assert not samples_index[("Draw and Release",20)]["live_arrow"]
    assert samples_index[("Defeat",27)]["prop_bounds_m"][2][0]>-.012
    stats={"meshes":len(meshes),"mesh_vertices":sum(len(o.data.vertices) for o in meshes),
           "polygons":sum(len(o.data.polygons) for o in meshes),"bones":len(expected),
           "pose_samples":samples}
    if out.exists():
        raise FileExistsError(out)
    out.write_text(json.dumps(stats,indent=2)+"\n")
    print(f"Checked {len(samples)} evaluated poses, weights, T bind, draw/arrow phases and ground.")
    for row in samples:
        if row["prop_body_face_overlaps"]:
            print(row["action"],row["frame"],row["prop_body_face_overlaps"])


def render(scene,rig,out):
    cam=scene.camera
    for label,act,frame,eye,target,scale in VIEWS:
        dest=out/f"{label}.png"
        if dest.exists():
            raise FileExistsError(dest)
        set_pose(scene,rig,act,frame)
        cam.data.ortho_scale=scale
        cam.location=eye
        cam.rotation_euler=(V(target)-cam.location).to_track_quat("-Z","Y").to_euler()
        scene.render.filepath=str(dest)
        detached=[o for o in scene.objects if o.type=="MESH" and
                  o.users_collection and o.users_collection[0].name.startswith("05 ·")]
        if act=="Neutral T":
            for o in detached:
                o.hide_render=True
        bpy.ops.render.render(write_still=True)
        if act=="Neutral T":
            for o in detached:
                o.hide_render=False
        if not dest.is_file() or dest.stat().st_size<100:
            raise RuntimeError(f"Missing actual render {dest}")


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output",type=Path)
    ap.add_argument("--only",choices=("check","images"))
    args=ap.parse_args(sys.argv[sys.argv.index("--")+1:])
    scene=bpy.context.scene
    rig=bpy.data.objects["Bow Guard_Rig"]
    if args.only!="images":
        verify(scene,rig,args.output/"clearance.json")
    if args.only!="check":
        render(scene,rig,args.output)


if __name__=="__main__":
    main()
