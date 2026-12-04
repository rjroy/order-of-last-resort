"""Reopen, verify and render an exact Mountain Vent Creature .blend without saving."""
from hashlib import sha256
import json
from pathlib import Path
import sys

import bmesh
import bpy
from bpy_extras.object_utils import world_to_camera_view


out, = (Path(arg).resolve() for arg in sys.argv[sys.argv.index("--") + 1:])
out.mkdir(parents=True, exist_ok=True)
assert not list(out.iterdir())
source = Path(bpy.data.filepath)
fingerprint = sha256(source.read_bytes()).hexdigest()
assert bpy.context.scene["concept_sha256"] == "4c171a421c6472306580a0c3ce013b26a2fb8a55c608f6594758ad170e69a01e"
scene = bpy.context.scene
rig = bpy.data.objects["Vent_Creature_Rig"]
assert rig.type == "ARMATURE" and rig.animation_data.action is not None
assert not bpy.data.libraries and all(img.packed_file or not img.filepath for img in bpy.data.images)
parts = sorted(rig.children, key=lambda part: part.name)
assert len(rig.data.bones) == 20 and len(parts) == 36
assert {name for name in rig.data.bones.keys() if name.startswith("shell.")} == {
    "shell.hind", "shell.middle", "shell.brow",
}
assert len([part for part in parts if part.name.startswith("Shingle")]) == 3
weights_count, topology = 0, []
for part in parts:
    assert part.type == "MESH"
    deform, = [m for m in part.modifiers if m.type == "ARMATURE"]
    assert deform.object == rig and part.data.materials
    for vertex in part.data.vertices:
        weights = [g for g in vertex.groups if g.weight > 0]
        assert abs(sum(g.weight for g in weights) - 1) < .00001
        assert all(rig.data.bones[part.vertex_groups[g.group].name].use_deform for g in weights)
        weights_count += 1
    data = bmesh.new()
    data.from_mesh(part.data)
    volume = data.calc_volume(signed=True)
    topology.append({
        "part": part.name, "vertices": len(data.verts), "faces": len(data.faces),
        "nonmanifold_edges": sum(not e.is_manifold for e in data.edges),
        "signed_volume": round(volume, 9),
    })
    assert all(e.is_manifold for e in data.edges), part.name
    assert volume > 0, (part.name, volume)
    data.free()


def evaluate():
    graph = bpy.context.evaluated_depsgraph_get()
    return [ob.matrix_world@v.co for original in parts for ob in [original.evaluated_get(graph)]
            for v in ob.data.vertices]


def bounds(vectors):
    return [[round(fn(v[i] for v in vectors), 5) for i in range(len(vectors[0]))] for fn in (min,max)]


def write_report(data):
    with (out/"checks.json").open("x") as f:
        json.dump(data,f,indent=2)
        f.write("\n")


angles = [
    ("ready", 1, "Tactical · front three-quarter"),
    ("move", 18, "Tactical · front three-quarter"),
    ("emergence", 35, "Tactical · front three-quarter"),
    ("strike", 53, "Tactical · front three-quarter"),
    ("defeat", 70, "Tactical · front three-quarter"),
    ("side", 1, "Side · plate and limb construction"),
    ("rear", 1, "Rear three-quarter · opposing legs"),
    ("stock-camera", 1, "Stock rotation · quarter from behind"),
]
records = {}
for label, frame, angle in angles:
    scene.frame_set(frame)
    scene.camera = bpy.data.objects[angle]
    evaluated = evaluate()
    world_bounds = bounds(evaluated)
    screen_bounds = bounds([world_to_camera_view(scene, scene.camera, v) for v in evaluated])
    assert -.002 <= world_bounds[0][2] <= .075, (label, world_bounds)
    assert .016 <= min(screen_bounds[0][:2]) and max(screen_bounds[1][:2]) <= .984, (label,screen_bounds)
    scene.render.filepath = str(out / f"{label}.png")
    bpy.ops.render.render(write_still=True)
    assert Path(scene.render.filepath).stat().st_size > 0
    records[label] = {"frame":frame,"camera":angle,"world_bounds":world_bounds,"camera_bounds":screen_bounds}
    print(f"PASS {label} | {angle} | {world_bounds} | {screen_bounds}", flush=True)

assert records["emergence"]["world_bounds"][1][2] < records["ready"]["world_bounds"][1][2] - .065
assert records["strike"]["world_bounds"][1][0] > records["ready"]["world_bounds"][1][0] + .06
assert len({tuple(vec for pair in pose["world_bounds"] for vec in pair)
            for name, pose in records.items() if name not in ("side","rear","stock-camera")}) == 5
assert sha256(source.read_bytes()).hexdigest() == fingerprint
write_report({
    "blend": str(source), "blend_sha256": fingerprint, "software": bpy.app.version_string,
    "rig":rig.name,"bone_count":len(rig.data.bones),"part_count":len(parts),
    "named_studies":[(m.name,m.frame) for m in scene.timeline_markers],
    "bound_vertices":weights_count,"topology":topology,"renders":records,
})
print("PASS native reopen, bindings, mesh edge closure, pose change, bounds, source integrity", flush=True)
