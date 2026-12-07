"""Write a small, actions-only library from the two exact authored Ready poses.

Run inside Blender 5.2.2 with `-- /absolute/new/library.blend`. Never saves a model.
"""
import hashlib
import sys
from math import radians
from pathlib import Path

import bpy
from mathutils import Euler

ART = Path(__file__).resolve().parents[5] / '.lore/work/games/company-of-unlikely-heroes/art'
MODELS = ART / 'models/noble-retainers'
BOW = ('bow-guard-model.blend', '56cb93aa1c91742fc393fc6957806021451ea21bab2fa51be642e1801d13a7c5', 'Bow Guard')
NOBLE = ('noble-composed.blend', 'efdeefa2583001216bcbad9a008f3940c370a1e8b65bc41bc257c05f307b23b9', 'Noble')


def author(source, suffix, turns, beats):
    filename, digest, performer = source
    path = MODELS / filename
    assert hashlib.sha256(path.read_bytes()).hexdigest() == digest
    # Append only the rig object and Ready action (plus the rig's normal deps).
    # The source scene is not opened or changed. The library writer below
    # serializes only new actions, so source meshes/armatures never ship twice.
    with bpy.data.libraries.load(str(path)) as (_, lib):
        lib.objects = [performer + '_Rig']
        lib.actions = [performer + ' | Ready']
    rig = lib.objects[0]
    scene = bpy.context.scene
    scene.collection.objects.link(rig)
    rig.animation_data.action = lib.actions[0]
    scene.frame_set(1)
    channels = {b.name: b.matrix_basis.copy() for b in rig.pose.bones}
    axes = {b.name: b.matrix.to_quaternion() for b in rig.pose.bones}
    native_draw = rig.get('draw')
    action = bpy.data.actions.new(performer + ' | ' + suffix)
    action.use_fake_user = True
    rig.animation_data.action = action
    for frame, intensity in beats:
        for b in rig.pose.bones:
            b.matrix_basis = channels[b.name]
            if angles := turns.get(b.name):
                turn = Euler(tuple(radians(v * intensity) for v in angles)).to_quaternion()
                basis = axes[b.name]
                b.rotation_quaternion = b.rotation_quaternion @ (basis.inverted() @ turn @ basis)
            for prop in ('location', 'rotation_quaternion', 'scale'):
                b.keyframe_insert(data_path=prop, frame=frame, group=b.name)
        if native_draw is not None:
            rig['draw'] = native_draw
            rig.keyframe_insert(data_path='["draw"]', frame=frame)
    assert hashlib.sha256(path.read_bytes()).hexdigest() == digest
    return action


if __name__ == '__main__':
    out = Path(sys.argv[sys.argv.index('--')+1]).resolve()
    if out.exists():
        raise FileExistsError(out)
    assert bpy.app.version[:3] == (5, 2, 2)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Bow follows the left grip; quiver follows the chest. The shaft stays in
    # the quiver. This is a quick recoil with a slower recovery, not a fall.
    hit = author(BOW, 'Ward recoil', {
        'chest': (-19, -7, 9), 'head': (-13, 6, -10),
        'upper.R': (-21, 11, -12), 'fore.R': (-24, 2, 5),
        'upper.L': (-6, -3, 6),
    }, [(1, 0), (4, 1), (8, .62), (13, .14), (17, 0)])
    # Keep the approved composed arm silhouette. A turn toward the pursuit,
    # short pause, then settle. Hands stay behind the waist, not on a weapon.
    idle = author(NOBLE, 'Composed watch', {
        'head': (-3, 1, 18), 'chest': (-1.3, -.5, 4),
    }, [(1, 0), (11, .2), (20, 1), (27, .94), (40, 0), (49, 0)])
    out.parent.mkdir(parents=True, exist_ok=True)
    bpy.data.libraries.write(str(out), {hit, idle}, fake_user=True, compress=True)
    print('ACTIONS ONLY', out, hashlib.sha256(out.read_bytes()).hexdigest())
