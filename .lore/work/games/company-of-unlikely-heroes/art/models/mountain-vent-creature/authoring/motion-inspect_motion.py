"""Reopen the candidate, sample all the animation, and render review frames read-only."""
from hashlib import sha256
import json
import os
from pathlib import Path
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from motion import ACTION, CLIPS, MODEL_SHA


out, approved = (Path(arg).resolve() for arg in sys.argv[sys.argv.index("--")+1:])
diagnose = os.environ.get("OLR_VENT_DIAGNOSE") == "1"
assert out.is_dir() and not list(out.iterdir())
blend = Path(bpy.data.filepath)
fingerprint = sha256(blend.read_bytes()).hexdigest()
assert sha256(approved.read_bytes()).hexdigest() == MODEL_SHA
scene = bpy.context.scene
assert scene.render.fps == 24 and scene["motion_source_sha256"] == MODEL_SHA
assert not bpy.data.libraries and all(img.packed_file or not img.filepath for img in bpy.data.images)
rig = bpy.data.objects["Vent_Creature_Rig"]
parts = tuple(rig.children)
assert len(parts) == 36 and len(rig.data.bones) == 20
for ob in parts:
    [arm] = [mod for mod in ob.modifiers if mod.type == "ARMATURE"]
    assert arm.object == rig
    for v in ob.data.vertices:
        assert abs(sum(g.weight for g in v.groups)-1) < 1e-5
        assert all(rig.data.bones[ob.vertex_groups[g.group].name].use_deform for g in v.groups)
assert sum(len(ob.data.vertices) for ob in parts) == 7470

plates = [ob for ob in parts if ob.name.startswith("Shingle")]
limbs = [ob for ob in parts if ob.name.startswith(("fore.","hind."))]
assert len(plates) == 3 and len(limbs) == 16
camera = bpy.data.objects["Tactical · front three-quarter"]
scene.camera = camera
camera.data.ortho_scale = 2.745
camera.location = Vector((.05,0,.32)) + camera.rotation_euler.to_matrix()@Vector((0,0,6))
bpy.data.objects["Proof floor · excluded from cast"].hide_render = True
scene.render.film_transparent = True
scene.render.image_settings.color_mode = "RGBA"
scene.render.resolution_x,scene.render.resolution_y = 288,264
scene.cycles.samples = 8
scene.cycles.use_denoising = True
contact = {ob.name: ob for ob in (*plates,*limbs)}
pose = rig.pose.bones


def metric(frame, collisions=True):
    scene.frame_set(frame)
    graph = bpy.context.evaluated_depsgraph_get()
    world = []
    shapes = {}
    for ob in parts:
        ev = ob.evaluated_get(graph)
        coords = [ev.matrix_world @ v.co for v in ev.data.vertices]
        world.extend(coords)
        if collisions and ob.name in contact:
            shapes[ob.name] = BVHTree.FromPolygons(coords,[tuple(p.vertices) for p in ev.data.polygons])
    screen = [world_to_camera_view(scene,scene.camera,v) for v in world]
    bounds = [
        [round(fn(v[i] for v in collection),5) for i in range(3)]
        for collection in (world,screen) for fn in (min,max)
    ]
    if not diagnose:
        assert bounds[0][2] >= -.003, (frame,bounds[0])
        assert bounds[0][2] <= .095, (frame,bounds[0])
        assert min(bounds[2][:2]) >= .012 and max(bounds[3][:2]) <= .988, (frame,bounds[2:])
    intersection = {}
    if collisions:
        for plate in plates:
            for limb in limbs:
                overlaps = shapes[plate.name].overlap(shapes[limb.name])
                if overlaps:
                    intersection[f"{plate.name}/{limb.name}"] = len(overlaps)
    paw = pose["fore.L.paw"].head
    return {
        "world": bounds[:2], "screen": bounds[2:],
        "root": list(pose["ROOT"].head), "strike_paw": list(paw),
        "opposing_paws": [list(pose[name].head) for name in ("fore.R.paw","hind.L.paw","hind.R.paw")],
        "intersections": intersection,
    }


def signature(frame):
    scene.frame_set(frame)
    return [n for p in pose for row in p.matrix for n in row]


def gap(a,b):
    return max(abs(x-y) for x,y in zip(a,b,strict=True))


def flat(action):
    slot, = action.slots
    channelbag = action.layers[0].strips[0].channelbag(slot)
    return slot, channelbag.fcurves


review = {}
for clip,(last,loop,markers) in CLIPS.items():
    action = bpy.data.actions[ACTION+clip]
    slot, curves = flat(action)
    assert tuple(action.frame_range) == (1,last) and action.use_cyclic == loop
    assert len(curves) == 200 and all(len(c.keyframe_points) == last for c in curves)
    assert {m.name:m.frame for m in action.pose_markers} == markers
    rig.animation_data.action = action
    rig.animation_data.action_slot = slot
    frames = {frame:metric(frame) for frame in range(1,last+1)}
    assert all(max(abs(v) for v in record["root"][:2]) < .00001 for record in frames.values())
    first,end = signature(1),signature(last)
    samples = sorted(set(range(1,last+(not loop),3))|set(markers.values()))
    if loop:
        assert gap(first,end)<1e-5
        samples = [f for f in samples if f != last]
    else:
        samples = sorted(set(samples)|{last})
    if clip=="Paw Strike":
        samples = sorted(set(samples)|{10,11,13,14})
    if clip=="Defeat":
        assert gap(signature(29),end)<1e-5
    summary = {
        "range":[1,last],"loop":loop,"curves":len(curves),"markers":markers,
        "sample_frames": samples,"loop_closure_matrix_delta":gap(first,end) if loop else None,
        "half_frame_clearance": {},
        "frames":frames,
    }
    for f in range(1,last):
        scene.frame_set(f,subframe=.5)
        graph = bpy.context.evaluated_depsgraph_get()
        bottom = min((ev.matrix_world@v.co).z for part in parts
                     for ev in (part.evaluated_get(graph),) for v in ev.data.vertices)
        if not diagnose:
            assert bottom >= -.004, (clip,f+.5,bottom)
        summary["half_frame_clearance"][str(f)+".5"] = round(bottom,6)
    folder = out / clip.lower().replace(" ","-")
    folder.mkdir()
    for frame in ([] if diagnose else samples):
        scene.frame_set(frame)
        scene.render.filepath = str(folder/f"F{frame:03}.png")
        bpy.ops.render.render(write_still=True)
        assert Path(scene.render.filepath).stat().st_size > 0
    review[clip] = summary
    collision_frames = [n for n,record in frames.items() if record["intersections"]]
    print(f"PASS {clip} F1–{last} | {0 if diagnose else len(samples)} renders"
          f" | shingle/limb intersections recorded in {len(collision_frames)} integer frames",flush=True)

ready = review["Ready Idle"]["frames"][1]
move = review["Move"]["frames"]
strike = review["Paw Strike"]["frames"][12]
tucked = review["Emergence"]["frames"][1]
differences = {
    "strike_vertical": strike["strike_paw"][2] - max(f["strike_paw"][2] for f in move.values()),
    "strike_horizontal": strike["strike_paw"][0] - max(f["strike_paw"][0] for f in move.values()),
    "emergence_lower": ready["world"][1][2] - tucked["world"][1][2],
}
if not diagnose:
    assert differences["strike_vertical"] > .075 and differences["strike_horizontal"] > .11, differences
    assert differences["emergence_lower"] > .08, differences
assert sha256(blend.read_bytes()).hexdigest() == fingerprint
assert sha256(approved.read_bytes()).hexdigest() == MODEL_SHA
(out/"mechanical-checks.json").write_text(json.dumps({
    "blend_sha256":fingerprint, "source_sha256":MODEL_SHA, "blender":bpy.app.version_string,
    "source_fps":24,"ortho_scale":camera.data.ortho_scale,"proof_image_size":[288,264],
    "pose_differences":differences,"diagnostic_only":diagnose,"actions":review,
},indent=2)+"\n")
print("PASS exact model and candidate hashes unchanged; timeline, normalized binding and distinctive strike/stride checked",flush=True)
