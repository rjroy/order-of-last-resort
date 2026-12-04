"""Fingerprint rig/rest geometry, topology and skin weights, excluding motion."""
from hashlib import sha256
import json
from pathlib import Path
import sys

import bpy


(output,) = (Path(arg).resolve() for arg in sys.argv[sys.argv.index("--")+1:])
assert not output.exists()
rig = bpy.data.objects["Vent_Creature_Rig"]
bones = sorted(rig.data.bones, key=lambda bone:bone.name)
objects = sorted(rig.children, key=lambda ob:ob.name)


def floats(values):
    return [round(x,10) for x in values]


def encode(candidate):
    return json.dumps(candidate,separators=(",",":"))


inventory = {
    "rig": rig.name,
    "rest": [(bone.name,bone.parent.name if bone.parent else None,bone.use_deform,
              [floats(row) for row in bone.matrix_local]) for bone in bones],
    "objects": [
        (ob.name,[floats(row) for row in ob.matrix_local],
         [floats(v.co) for v in ob.data.vertices],
         [(list(face.vertices),face.material_index) for face in ob.data.polygons],
         [sorted((ob.vertex_groups[g.group].name,round(g.weight,10)) for g in v.groups) for v in ob.data.vertices],
         [material.name for material in ob.data.materials])
        for ob in objects
    ],
}
output.write_text(sha256(encode(inventory).encode()).hexdigest()+"\n")
print("PASS generated rest-geometry/weight fingerprint",output.read_text().strip())
