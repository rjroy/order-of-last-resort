"""Generate three actions only, evaluated against the pinned native rigs, without saving those scenes."""
import hashlib
import json
import sys
from math import radians
from pathlib import Path

import bpy
from mathutils import Euler, Vector

HERE = Path(__file__).resolve().parent
ART = HERE.parents[4] / '.lore/work/games/company-of-unlikely-heroes/art'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def create(scene, rig, role, title, samples, turns, fall=False):
    animation = rig.animation_data
    animation.action = bpy.data.actions[role + ' | Ready']
    scene.frame_set(1)
    bones = rig.pose.bones
    base = {b.name: b.matrix_basis.copy() for b in bones}
    axes = {b.name: b.matrix.to_quaternion() for b in bones}
    take = bpy.data.actions.new(role + ' | ' + title)
    take.use_fake_user = True
    animation.action = take
    for f, level in samples:
        for b in bones:
            b.matrix_basis = base[b.name]
            if angles := turns.get(b.name):
                turn = Euler(tuple(radians(v * level) for v in angles)).to_quaternion()
                axes_b = axes[b.name]
                b.rotation_quaternion = b.rotation_quaternion @ (axes_b.inverted() @ turn @ axes_b)
            for prop in ('location', 'rotation_quaternion', 'scale'):
                b.keyframe_insert(data_path=prop, frame=f, group=b.name)
    if fall:
        # Fold towards the free side, not onto the bundle. Seat the actual deformed
        # character on the ground at every integer frame, not at an estimated hip height.
        meshes = [o for o in scene.objects if o.type == 'MESH']
        hips = bones['hips']
        up = hips.bone.matrix_local.to_quaternion().inverted() @ Vector((0, 0, 1))
        corrections = []
        for f in range(1, samples[-1][0] + 1):
            scene.frame_set(f)
            deps = bpy.context.evaluated_depsgraph_get()
            floor = min(v.co.z for o in meshes for v in o.evaluated_get(deps).data.vertices)
            corrections.append((f, hips.location.copy() + (.002 - floor) * up))
        for f, loc in corrections:
            hips.location = loc
            hips.keyframe_insert(data_path='location', frame=f, group='hips')
    return take


def main():
    out = Path(sys.argv[sys.argv.index('--') + 1]).resolve()
    assert bpy.app.version[:3] == (5, 2, 2) and not out.exists()
    libraries = []
    # Native scene resets between characters; write temporary action-only fragments,
    # then combine using only action datablocks. No second actor scene is packaged.
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        for role in ('Bomber', 'Seller'):
            spec = json.loads((HERE.parent / 'actors' / ('underneath_' + role.lower() + '.json')).read_text())['master']
            path = ART / spec['source']
            assert digest(path) == spec['sha256']
            bpy.ops.wm.open_mainfile(filepath=str(path))
            scene = bpy.context.scene
            rig = scene.objects[spec['rig_name']]
            acts = set()
            if role == 'Bomber':
                acts.add(create(scene, rig, role, 'Worried watch', [(1,0),(12,.15),(23,1),(29,.94),(42,0),(49,0)], {'head':(-3,2,12)}))
            else:
                acts.add(create(scene, rig, role, 'Watch the lane', [(1,0),(10,.16),(22,1),(30,.87),(43,0),(49,0)], {'head':(-5,-2,-13)}))
                acts.add(create(scene, rig, role, 'Lose footing', [(1,0),(5,.05),(9,.24),(14,.58),(19,.91),(24,1)], {'hips':(-32,80,-18), 'chest':(9,-16,6), 'head':(14,-11,-8),'thigh.L':(-28,0,0),'shin.L':(34,0,0),'hem.L':(-22,0,0),'thigh.R':(9,0,0),'shin.R':(8,0,0),'hem.R':(3,0,0)}, fall=True))
            shelf = Path(tmp) / (role + '.blend')
            bpy.data.libraries.write(str(shelf), acts, fake_user=True, compress=True)
            libraries.append(shelf)
            assert digest(path) == spec['sha256']
        bpy.ops.wm.read_factory_settings(use_empty=True)
        result = set()
        for shelf in libraries:
            with bpy.data.libraries.load(str(shelf)) as (available, loaded):
                assert not available.objects
                loaded.actions = list(available.actions)
            result.update(loaded.actions)
        assert len(result) == 3
        out.parent.mkdir(parents=True, exist_ok=True)
        bpy.data.libraries.write(str(out), result, fake_user=True, compress=True)
        print('ACTIONS ONLY', [a.name for a in result], digest(out))

if __name__ == '__main__':
    main()
