"""Exercise both release attachment modes in a synthetic, disposable Blender scene."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bake_actor import release_attachment, set_release_visibility

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.object.armature_add(location=(2, -1, 0))
rig = bpy.context.object
bone = rig.pose.bones[0]
bone.location.x = 0.43

def piece(name, parent=None):
    bpy.ops.mesh.primitive_cube_add()
    obj = bpy.context.object
    obj.name = name
    obj.parent = parent
    return obj

body = piece('Body', rig)
shaft = piece('Launch', rig)
other = piece('Reserve', rig)
group = shaft.vertex_groups.new(name=bone.name)
group.add(list(range(8)), 1, 'REPLACE')
shaft.modifiers.new('Skin', 'ARMATURE').object = rig
bpy.context.view_layer.update()
prop, origin = release_attachment(scene, rig, {'bone': bone.name, 'meshes': ['Launch']})
assert prop == {shaft}
assert (origin() - rig.matrix_world @ bone.head).length < 1e-6
prior = origin().copy()
bone.location.x += 0.51
bpy.context.view_layer.update()
assert (origin() - prior).length > 0.50, 'must evaluate at each release, not at setup'
for isolate, released, visible in [(False, False, {shaft, body, other}),
                                    (False, True, {body, other}), (True, True, {shaft})]:
    set_release_visibility({obj: False for obj in [body, shaft, other]}, prop, set(), isolate, released)
    assert {obj for obj in [body, shaft, other] if not obj.hide_render} == visible
# Ordinary detached-subtree behavior and native hidden children remain intact.
base = piece('ObjectRoot'); base.location = (4, 1, -2)
child = piece('Held', base); tip = piece('Point', child)
bpy.context.view_layer.update()
prop, origin = release_attachment(scene, rig, base.name)
assert prop == {base, child, tip} and (origin() - Vector((4, 1, -2))).length < 1e-6
set_release_visibility({o: o == tip for o in (body, base, child, tip)}, prop, set(), True, False)
assert not base.hide_render and not child.hide_render and body.hide_render and tip.hide_render
for spec in ({'object': base.name, 'bone': bone.name, 'meshes': [shaft.name]},
             {'bone': 'absent', 'meshes': [shaft.name]}, {'bone': bone.name, 'meshes': ['absent']},
             {'bone': bone.name, 'meshes': []}, {'bone': bone.name, 'meshes': [body.name]}):
    try:
        release_attachment(scene, rig, spec)
    except ValueError:
        continue
    raise AssertionError(f'accepted invalid attachment: {spec}')
print('PASS: animated world release, isolated arrow/released actor, object subtree and invalid specifications')
