"""Author art-only actions from Bailiff Ready. Never save the loaded master."""
import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
ART = HERE.parents[4] / '.lore/work/games/company-of-unlikely-heroes/art'
ROLE = 'underneath_bailiff'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def key_take(scene, rig, title, beats, turns):
    rig.animation_data.action = bpy.data.actions['Bailiff | Ready']
    scene.frame_set(1)
    bones = rig.pose.bones
    basis = {b.name: b.matrix_basis.copy() for b in bones}
    axes = {b.name: b.matrix.to_quaternion() for b in bones}
    action = bpy.data.actions.new('Bailiff | ' + title)
    action.use_fake_user = True
    rig.animation_data.action = action
    for f, t in beats:
        for b in bones:
            b.matrix_basis = basis[b.name]
            if angles := turns.get(b.name):
                q = Euler(tuple(math.radians(a*t) for a in angles)).to_quaternion()
                b.rotation_quaternion = b.rotation_quaternion @ (axes[b.name].inverted() @ q @ axes[b.name])
            b.keyframe_insert(data_path='rotation_quaternion', frame=f, group=b.name)
            b.keyframe_insert(data_path='location', frame=f, group=b.name)
    return action


def contact_take(scene, rig):
    # Ink-camera foreshortening hides the native palm. Keep its F11 thrust,
    # but carry the shoulder into it and turn the chest across the planted feet.
    native = bpy.data.actions['Bailiff | Close contact']
    rig.animation_data.action = native
    poses = []
    chest = rig.pose.bones['chest']
    for f in range(1,22):
        scene.frame_set(f)
        pose = {b.name: (b.rotation_quaternion.copy(), b.location.copy()) for b in rig.pose.bones}
        reach = math.sin(math.pi * (f-1)/20)**2
        turn = Euler(tuple(math.radians(a*reach) for a in (9,14,31))).to_quaternion()
        q = chest.matrix.to_quaternion()
        rot, loc = pose['chest']
        pose['chest'] = (rot @ q.inverted() @ turn @ q, loc)
        poses.append(pose)
    take = bpy.data.actions.new('Bailiff | Palm check')
    take.use_fake_user = True
    rig.animation_data.action = take
    for f, pose in enumerate(poses, 1):
        for b in rig.pose.bones:
            b.rotation_quaternion, b.location = pose[b.name]
            b.keyframe_insert(data_path='rotation_quaternion', frame=f, group=b.name)
            b.keyframe_insert(data_path='location', frame=f, group=b.name)
    return take


def floor(scene):
    deps = bpy.context.evaluated_depsgraph_get()
    return min(v.co.z for o in scene.objects if o.type == 'MESH' for v in o.evaluated_get(deps).data.vertices)


def main():
    out = Path(sys.argv[sys.argv.index('--') + 1]).resolve()
    spec = json.loads((HERE.parent / 'actors' / (ROLE+'.json')).read_text())['master']
    src = ART / spec['source']
    assert not out.exists() and digest(src) == spec['sha256']
    bpy.ops.wm.open_mainfile(filepath=str(src))
    scene = bpy.context.scene
    rig = scene.objects[spec['rig_name']]
    assert not bpy.data.libraries and scene.render.fps == 24
    idle = key_take(scene, rig, 'Check the aisle', [(1,0),(8,.03),(16,.46),(24,1),(30,.95),(38,.43),(46,0),(49,0)], {'head':(-3,2,18)})
    defeat = key_take(scene, rig, 'Give way', [(1,0),(4,.024),(8,.13),(12,.34),(16,.67),(20,.95),(24,1),(27,1)], {
        # Tip about the pelvis, not a boot. Legs gather underneath the coat.
        # The hand already guards the chest; keep that elbow beneath the lifted fold.
        'hips':(-21,83,-12), 'head':(4,-6,11),
        'thigh.L':(-30,1,0),'shin.L':(42,0,0),'thigh.R':(-14,-3,0),'shin.R':(28,0,0),
    })
    root = rig.pose.bones['root']
    up = root.bone.matrix_local.to_quaternion().inverted() @ Vector((0,0,1))
    scene.frame_set(1)
    ground = floor(scene)
    shifts = []
    for f in range(1,28):
        scene.frame_set(f)
        shifts.append(root.location.copy() + up*(ground - floor(scene)))
    for f, loc in enumerate(shifts,1):
        root.location = loc
        root.keyframe_insert(data_path='location', frame=f, group='root')

    # Verify evaluated contact, not just rig landmarks. Meshes are stock identity-transform skin.
    meshes = [o for o in scene.objects if o.type == 'MESH']
    selected = lambda prefixes: [o for o in meshes if o.name.startswith(prefixes)]
    layers = selected(('Office mantle','Turned shoulder'))
    coat = selected(('Flared charcoal','Linen standing collar'))
    hands = selected(('Palm','Finger','Opposed','Linen cuff'))
    sleeves = selected(('Tailored sleeve',))
    keys = selected(('Short office key','Long office key'))
    assert len(layers)==len(coat)==len(sleeves)==len(keys)==2 and len(hands)==14
    pairs = [(u,v) for u in hands+keys for v in layers+coat] + [(u,v) for u in sleeves for v in layers] + [(u,v) for u in keys for v in hands]
    contact = contact_take(scene, rig)
    for action, last in [(idle,49),(defeat,27),(contact,21)]:
        rig.animation_data.action = action
        for f in range(1,last+1):
            scene.frame_set(f)
            deps = bpy.context.evaluated_depsgraph_get()
            bv = {o: BVHTree.FromObject(o,deps) for o in {o for pair in pairs for o in pair}}
            collisions = [(u.name,v.name) for u,v in pairs if bv[u].overlap(bv[v])]
            assert not collisions,(action.name, f, collisions)
            assert abs(floor(scene)-ground) < .00002,(action.name, f)
    out.parent.mkdir(parents=True, exist_ok=True)
    bpy.data.libraries.write(str(out), {idle,defeat,contact}, fake_user=True, compress=True)
    assert digest(src) == spec['sha256']
    print('ACTIONS ONLY',out,digest(out),'FLOOR',ground,'97 INTEGER FRAMES CLEAR')


if __name__ == '__main__':
    main()
