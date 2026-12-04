"""Author six independent actions on the hash-pinned Vent Creature mesh and rig."""
from hashlib import sha256
from math import cos, pi, sin, sqrt
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector


MODEL_SHA = "c5fb3241d1d7c4ea3e833e352c49895a322ffcdd555f7c32f7ddebae82ea6c92"
ACTION = "Vent Creature | "
CLIPS = {
    "Ready Idle": (37, True, {"ready": 1, "lift": 17}),
    "Move": (25, True, {"diagonal A": 7, "diagonal B": 19}),
    "Emergence": (27, False, {"tucked": 1, "crest": 14, "ready": 25}),
    "Paw Strike": (25, False, {"windup": 8, "contact": 12, "ready": 24}),
    "Hit": (17, False, {"flinch": 5, "ready": 17}),
    "Defeat": (35, False, {"buckles": 8, "contact": 24, "settled": 29}),
}
EASES = {
    "Emergence": [(1, 1), (4, .98), (8, .61), (14, -.18), (19, .08), (25, 0), (27, 0)],
    "Hit": [(1, 0), (3, .65), (5, 1), (8, .42), (13, -.12), (17, 0)],
    "Defeat": [(1, 0), (4, -.11), (8, .12), (13, .37), (19, .82), (24, 1.03), (29, 1), (35, 1)],
}


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def smooth(a):
    a = min(max(a, 0.), 1.)
    return a*a*(3-2*a)


def sample(keys, frame):
    for (a, v), (b, w) in zip(keys, keys[1:]):
        if a <= frame <= b:
            return v + (w-v)*smooth((frame-a)/(b-a))
    return keys[-1][1]


def delta(shift=(0, 0, 0), pitch=0, roll=0, yaw=0, pivot=(0, 0, .43)):
    center = Vector(pivot)
    return (Matrix.Translation(Vector(shift)+center) @ Matrix.Rotation(yaw, 4, "Z")
            @ Matrix.Rotation(pitch, 4, "Y") @ Matrix.Rotation(roll, 4, "X")
            @ Matrix.Translation(-center))


def choreography(clip, frame):
    """Body movement and world-anchored paws, independent of armature interpolation."""
    length = CLIPS[clip][0]
    t = (frame-1)/(length-1)
    x = 2*pi*t
    offsets = {}
    pitch = roll = yaw = head = 0
    shift = (0, 0, 0)
    if clip == "Ready Idle":
        breath = .5-.5*cos(x)
        lookout = sin(x)*breath
        shift = (-.010*breath, .010*lookout, .023*breath)
        pitch, roll, yaw, head = -.023*breath, .044*lookout, .055*lookout, -.068*breath
    elif clip == "Move":
        shift = (.022*sin(2*x), .018*sin(x), -.032 + .023*sin(x)**2)
        pitch, roll, yaw, head = .048*sin(2*x), .079*sin(x), -.025*sin(x), -.035*sin(2*x)
        for tag, phase in (("fore.L",.0),("hind.R",.06),("fore.R",.50),("hind.L",.56)):
            angle = x + 2*pi*phase
            lift = max(0, sin(angle))**1.5
            fore = tag.startswith("fore")
            offsets[tag] = (-(.104 if fore else .088)*cos(angle),
                            (.024 if tag.endswith(".R") else -.024)*lift,
                            (.098 if fore else .076)*lift, -.19*lift)
    elif clip == "Emergence":
        tuck = sample(EASES[clip], frame)
        step = sin(pi*min(max((frame-5)/14,0),1))**2
        shift = (-.133*tuck, 0, -.118*tuck)
        pitch, roll, head = .083*tuck, .022*step, .19*tuck - .05*step
        offsets = {"fore.L":(-.153*tuck+.08*step,.045*tuck,.088*step,-.14*step),
                   "fore.R":(-.134*tuck,-.045*tuck,0,0),
                   "hind.L":(-.077*tuck,.022*tuck,0,0),
                   "hind.R":(-.045*tuck,-.024*tuck,.052*step,-.12*step)}
    elif clip == "Paw Strike":
        brace = sample([(1,0),(5,.66),(8,1),(10,.57),(12,0),(25,0)],frame)
        jab = sample([(1,0),(7,0),(10,.46),(12,1),(14,.72),(17,.25),(24,0),(25,0)],frame)
        shift = (-.062*brace+.183*jab, .039*brace-.027*jab, -.065*brace+.076*jab)
        pitch, roll, yaw, head = .097*brace-.28*jab, .12*brace-.24*jab, .072*brace-.13*jab, .15*brace-.08*jab
        offsets = {"fore.L":(-.081*brace+.37*jab,-.12*jab,.060*brace+.226*jab,-.44*jab),
                   "fore.R":(.035*jab,.027*jab,0,0),
                   "hind.L":(-.026*brace-.020*jab,0,0,0),
                   "hind.R":(-.016*brace-.025*jab,0,0,0)}
    elif clip == "Hit":
        jerk = sample(EASES[clip], frame)
        shift = (-.086*jerk,.071*jerk,-.047*jerk)
        pitch, roll, yaw, head = -.143*jerk, .213*jerk, .074*jerk, .20*jerk
        offsets = {"fore.L":(-.049*jerk,-.027*jerk,.056*max(0,jerk),.22*jerk)}
    elif clip == "Defeat":
        fall = sample(EASES[clip], frame)
        shift = (-.066*fall, .13*fall, -.255*max(0,fall))
        pitch, roll, yaw, head = .115*fall, 1.23*fall, .14*fall, .14*fall
        # Limbs follow the rolling body, not the stationary stance world points.
        spread = max(fall,0)
        offsets = {"fore.L":(.077*spread,-.103*spread,-.113*spread,-.08*fall),
                   "fore.R":(.045*spread,.137*spread,-.113*spread,.25*fall),
                   "hind.L":(.003*spread,-.091*spread,-.076*spread,.18*fall),
                   "hind.R":(.019*spread,.115*spread,-.076*spread,.21*fall)}
    else:
        raise ValueError(clip)
    return delta(shift,pitch,roll,yaw), head, offsets


class VentRig:
    def __init__(self):
        self.scene = bpy.context.scene
        self.rig = bpy.data.objects["Vent_Creature_Rig"]
        self.parts = tuple(self.rig.children)
        self.bones = self.rig.data.bones
        self.pose = self.rig.pose.bones
        self.animation = self.rig.animation_data
        self.scene.frame_set(1)
        self.start = {item.name:item.matrix_basis.copy() for item in self.pose}
        self.animation.action.use_fake_user = True
        self.animation.action = None
        self.limbs = {}
        for end in ("L","R"):
            for kind in ("fore","hind"):
                tag = f"{kind}.{end}"
                names = tuple(f"{tag}.{n}" for n in ("upper","lower","paw"))
                points = tuple(self.bones[name].head_local.copy() for name in names)
                self.limbs[tag] = names, points

    def reset(self):
        for name, basis in self.start.items():
            self.pose[name].matrix_basis = basis
        bpy.context.view_layer.update()

    def world(self,name,transform):
        self.pose[name].matrix = transform @ self.bones[name].matrix_local
        bpy.context.view_layer.update()

    def swing(self,name,start,end):
        bone = self.bones[name]
        rest = (bone.tail_local-bone.head_local).normalized()
        rot = rest.rotation_difference((end-start).normalized()).to_matrix().to_4x4()
        self.world(name, Matrix.Translation(start) @ rot @ Matrix.Translation(-bone.head_local))

    def solve_paw(self,names,points,body,target,curl,foot_orientation):
        a,b,c = points
        start = body@a
        direction = target-start
        axis = direction.normalized()
        l1,l2 = (b-a).length,(c-b).length
        reach = min(max(direction.length, abs(l1-l2)+.001),l1+l2-.003)
        end = start + reach*axis
        length = (l1*l1-l2*l2+reach*reach)/(2*reach)
        rest_axis = (c-a).normalized()
        pole = (b-a) - rest_axis*(b-a).dot(rest_axis)
        space = body.to_3x3()@pole.normalized()
        outward = (space-axis*space.dot(axis)).normalized()
        elbow = start + length*axis + sqrt(max(0,l1*l1-length*length))*outward
        self.swing(names[0],start,elbow)
        self.swing(names[1],elbow,end)
        self.world(names[2], Matrix.Translation(end)@foot_orientation@Matrix.Rotation(curl,4,"Y")@Matrix.Translation(-c))

    def floor(self):
        graph = bpy.context.evaluated_depsgraph_get()
        return min((ev.matrix_world@v.co).z for o in self.parts for ev in (o.evaluated_get(graph),) for v in ev.data.vertices)

    def perform(self,clip,frame):
        self.reset()
        exact_ready = (
            (clip in ("Ready Idle","Paw Strike","Hit","Defeat") and frame == 1)
            or (clip in ("Ready Idle","Hit") and frame == CLIPS[clip][0])
            or (clip in ("Paw Strike","Emergence") and frame >= CLIPS[clip][2]["ready"])
        )
        if exact_ready:
            return
        motion, head, offsets = choreography(clip,frame)
        z = (self.pose["ROOT"].matrix@self.bones["ROOT"].matrix_local.inverted()).translation.z
        base = Matrix.Translation((0,0,z))
        body = base@motion
        self.world("body",body)
        self.world("head",body@delta(pitch=head, pivot=self.bones["head"].head_local))
        for tag,(names,points) in self.limbs.items():
            x,y,lift,curl = offsets.get(tag,(0,0,0,0))
            if clip=="Defeat":
                target = body@(points[2]+Vector((x,y,lift)))
                foot = motion.to_3x3().to_4x4()
            else:
                target = base@(points[2]+Vector((x,y,lift)))
                foot = Matrix.Identity(4)
            self.solve_paw(names,points,body,target,curl,foot)
        # Shape accents are keyed rig pivots, never mesh transforms.
        if clip == "Paw Strike":
            thrust = sample([(1,0),(8,.15),(12,1),(17,.13),(24,0),(25,0)],frame)
            shell_follow = self.pose["head"].matrix @ self.bones["head"].matrix_local.inverted()
            self.world("shell.brow",shell_follow@delta((0,0,.035*thrust),-.11*thrust,0,0,
                                                     self.bones["shell.brow"].head_local))
        elif clip == "Emergence":
            tuck = sample(EASES[clip],frame)
            self.pose["shell.middle"].rotation_quaternion = Quaternion((0,1,0), .07*tuck)
            self.pose["shell.brow"].rotation_quaternion = Quaternion((0,1,0), -.07*tuck)
        elif clip == "Defeat":
            fall = max(0,sample(EASES[clip],frame))
            # Shingles tilt away from curled limbs; this is part of the pose.
            for name,pitch,lift in (("shell.hind",-.13,.067),("shell.middle",-.10,.05),("shell.brow",-.13,.073)):
                bone = self.bones[name]
                self.world(name,body@delta((0,0,fall*lift),pitch*fall,0,-.075*fall,bone.head_local))
        self.pose["tail.tip"].rotation_quaternion = Quaternion((1,0,0), .16*head)
        bpy.context.view_layer.update()
        floor = self.floor()
        if (clip == "Defeat" and frame >= 18) or floor < .008:
            self.world("ROOT",Matrix.Translation((0,0,z+.008-floor)))

    def author(self,clip):
        action = bpy.data.actions.new(ACTION+clip)
        action.use_fake_user = True
        action.use_frame_range = True
        action.frame_start,action.frame_end = 1,CLIPS[clip][0]
        action.use_cyclic = CLIPS[clip][1]
        previous = {}
        # Precompute poses with no action bound. The generated action owns one
        # editable quaternion/location key per bone per 24 fps sample.
        samples = []
        for frame in range(1,CLIPS[clip][0]+1):
            self.perform(clip,frame)
            channels = {}
            for p in self.pose:
                q = p.rotation_quaternion.copy()
                if p.name in previous and q.dot(previous[p.name]) < 0:
                    q.negate()
                previous[p.name] = q
                channels[p.name] = (p.location.copy(),q,p.scale.copy())
            samples.append(channels)
        if CLIPS[clip][1]:
            samples[-1] = samples[0]
        self.animation.action = action
        for frame,channels in enumerate(samples,1):
            for name,(loc,rot,scale) in channels.items():
                p = self.pose[name]
                p.location,p.rotation_quaternion,p.scale = loc,rot,scale
                for path in ("location","rotation_quaternion","scale"):
                    p.keyframe_insert(data_path=path, frame=frame, group=name)
        slot = self.animation.action_slot
        channelbag = action.layers[0].strips[0].channelbag(slot)
        for curve in channelbag.fcurves:
            for point in curve.keyframe_points:
                point.interpolation = "LINEAR"
            curve.update()
        for name,frame in CLIPS[clip][2].items():
            action.pose_markers.new(name).frame = frame
        self.animation.action = None
        print(f"AUTHORED {action.name} F1–{CLIPS[clip][0]} | {len(channelbag.fcurves)} edit curves",flush=True)
        return action


def main():
    out, = (Path(arg).resolve() for arg in sys.argv[sys.argv.index("--")+1:])
    source = Path(bpy.data.filepath).resolve()
    assert not out.exists() and out != source and digest(source) == MODEL_SHA
    model = VentRig()
    actions = {clip:model.author(clip) for clip in CLIPS}
    for marker in list(model.scene.timeline_markers):
        model.scene.timeline_markers.remove(marker)
    for name,frame in CLIPS["Paw Strike"][2].items():
        model.scene.timeline_markers.new(f"Strike study: {name}",frame=frame)
    model.animation.action = actions["Ready Idle"]
    model.animation.action_slot = actions["Ready Idle"].slots[0]
    model.scene.frame_start,model.scene.frame_end = 1,CLIPS["Ready Idle"][0]
    model.scene.frame_set(1)
    model.scene["motion_source_sha256"] = MODEL_SHA
    model.scene["motion_scope"] = "Editable motion candidate, not a sprite or integration"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(out))
    assert digest(source) == MODEL_SHA
    print("PASS saved derivative, approved model unchanged",flush=True)


if __name__ == "__main__":
    main()
