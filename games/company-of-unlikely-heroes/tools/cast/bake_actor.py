"""Blender-side renderer. Invoked by bake_cast.py; never saves the open master."""

import hashlib
import json
import argparse
import subprocess
import sys
from contextlib import contextmanager
from math import radians
from pathlib import Path
import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from takes import DERIVED_TAKES, PILOT, RELEASES, TAKES
from learner_poses import VIAL_FRAMES
from motion_library import append_actions_only, append_motion_library
from recipe import (
    ART, action_name, capture_config, capture_yaw, load_fragment, load_registered, load_supplements,
    prop_hidden_clips, release_prop_hidden, rig_name,
)

# Pilot's exact pixels/metre, enlarged symmetrically to protect tall/extending poses.
SIZE = 320
ANCHOR = [160, 248]


def ink_light(mat, bottle_glass=False):
    """Reuse the model's actual base pigment maps; break up light in object space.
    All lighting is deterministic and attached to surface geometry, not screen grain.
    """
    t = mat.node_tree
    p = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    nodes, link = t.nodes.new, t.links.new
    color = p.inputs["Base Color"]
    src = color.links[0].from_socket if color.is_linked else None
    n = nodes("ShaderNodeNewGeometry")
    dot = nodes("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    link(n.outputs["Normal"], dot.inputs[0])
    dot.inputs[1].default_value = Vector((-0.62, -0.64, 0.77)).normalized()
    tex = nodes("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 5
    tex.inputs["Detail"].default_value = 1.4
    coords = nodes("ShaderNodeTexCoord")
    link(coords.outputs["Generated"], tex.inputs[0])
    small = nodes("ShaderNodeMath")
    small.operation = "MULTIPLY_ADD"
    link(tex.outputs["Fac"], small.inputs[0])
    small.inputs[1].default_value = 0.32
    small.inputs[2].default_value = -0.16
    plus = nodes("ShaderNodeMath")
    plus.operation = "ADD"
    link(dot.outputs["Value"], plus.inputs[0])
    link(small.outputs[0], plus.inputs[1])
    ramp = nodes("ShaderNodeValToRGB")
    link(plus.outputs[0], ramp.inputs[0])
    cr = ramp.color_ramp
    cr.interpolation = "EASE"
    cr.elements.remove(cr.elements[1])
    cr.elements[0].color = (0.48, 0.47, 0.53, 1)
    for at, col in [
        (0.19, (0.55, 0.52, 0.55)),
        (0.28, (0.89, 0.83, 0.77)),
        (0.55, (0.91, 0.85, 0.80)),
        (0.68, (1.16, 1.07, 0.96)),
        (0.93, (1.42, 1.31, 1.15)),
    ]:
        cr.elements.new(at).color = (*col, 1)
    mix = nodes("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    if src is not None:
        link(src, mix.inputs[1])
    else:
        mix.inputs[1].default_value = color.default_value
    link(ramp.outputs[0], mix.inputs[2])
    em = nodes("ShaderNodeEmission")
    link(mix.outputs[0], em.inputs[0])
    em.inputs[1].default_value = 1.25
    surface = em.outputs[0]
    if bottle_glass:
        # Opaque ink would cover the dyed liquid. Use a soft tint with stronger
        # grazing edges so the vessel and its color both read in a flat sprite.
        facing = nodes("ShaderNodeLayerWeight")
        opacity = nodes("ShaderNodeMath")
        opacity.operation = "MULTIPLY_ADD"
        link(facing.outputs["Fresnel"], opacity.inputs[0])
        opacity.inputs[1].default_value = 0.34
        opacity.inputs[2].default_value = 0.15
        glass = nodes("ShaderNodeMixShader")
        link(opacity.outputs[0], glass.inputs[0])
        link(nodes("ShaderNodeBsdfTransparent").outputs[0], glass.inputs[1])
        link(surface, glass.inputs[2])
        surface = glass.outputs[0]
    link(
        surface,
        next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"],
    )


def setup(scene, role, anchor, size=SIZE):
    s = scene
    for mat in bpy.data.materials:
        if mat.node_tree and any(
            n.type == "BSDF_PRINCIPLED" for n in mat.node_tree.nodes
        ):
            ink_light(
                mat, bottle_glass=role == "alchemist" and mat.name.startswith("Bottle glass")
            )
    cam = bpy.data.cameras.new("Pilot common orthographic")
    c = bpy.data.objects.new("Registration camera", cam)
    s.collection.objects.link(c)
    s.camera = c
    c.rotation_euler = (1.150829196, 0, -0.435386419)
    cam.type = "ORTHO"
    cam.ortho_scale = 2.44 * size / 256
    # Off-axis framing preserves the common projection and ground anchor;
    # it only reallocates transparent capture space toward a long prop.
    c.location = c.rotation_euler.to_matrix() @ Vector(
        (
            cam.ortho_scale * (0.5 - anchor[0] / size),
            cam.ortho_scale * (anchor[1] / size - 0.5),
            6,
        )
    )
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = 12
    s.cycles.use_denoising = False
    s.cycles.use_adaptive_sampling = False
    s.cycles.use_animated_seed = False
    s.cycles.seed = 14
    s.render.resolution_x = s.render.resolution_y = size
    s.render.resolution_percentage = 100
    s.render.film_transparent = True
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    s.render.image_settings.color_depth = "8"
    s.view_settings.view_transform = "Standard"
    s.view_settings.look = "None"
    s.view_settings.exposure = 0
    s.render.dither_intensity = 0
    return s


def magick(*args):
    subprocess.run(["magick", *map(str, args)], check=True)


@contextmanager
def ready_turns(rig, turns, carried=None, shifts=()):
    """Turn bones in a sampled pose without keying the native take."""
    if not turns and carried is None and not shifts:
        yield
        return
    # A still render evaluates animation again. Hold the sampled FK channels
    # without the native action assigned so that evaluation cannot undo edits.
    channels = [
        (bone, bone.location.copy(), bone.rotation_quaternion.copy(), bone.scale.copy())
        for bone in rig.pose.bones
    ]
    offsets = {}
    for name, angles in turns:
        axes = rig.pose.bones[name].matrix.to_quaternion()
        turn = Euler(tuple(map(radians, angles))).to_quaternion()
        offsets[name] = axes.inverted() @ turn @ axes
    animation = rig.animation_data
    native, slot = animation.action, animation.action_slot
    if carried:
        prop, grip = (rig.pose.bones[name] for name in carried)
        grip_space = grip.matrix.inverted() @ prop.matrix
        prop_basis = prop.matrix_basis.copy()
    animation.action = None
    edited_rotations = []
    shifted_bases = {}
    try:
        for bone, location, rotation, scale in channels:
            assert bone.rotation_mode == "QUATERNION"
            bone.location = location
            turn = offsets.get(bone.name)
            if turn is not None:
                edited_rotations.append((bone, rotation))
            bone.rotation_quaternion = rotation @ turn if turn is not None else rotation
            bone.scale = scale
        bpy.context.view_layer.update()
        for name, offset in shifts:
            bone = rig.pose.bones[name]
            shifted_bases[bone] = bone.matrix_basis.copy()
            pose = bone.matrix.copy()
            pose.translation += Vector(offset)
            bone.matrix = pose
            bpy.context.view_layer.update()
        if carried:
            prop.matrix = grip.matrix @ grip_space
            bpy.context.view_layer.update()
        yield
    finally:
        if carried:
            prop.matrix_basis = prop_basis
        for bone, basis in shifted_bases.items():
            bone.matrix_basis = basis
        for bone, rotation in edited_rotations:
            bone.rotation_quaternion = rotation
        animation.action = native
        animation.action_slot = slot


def render_ink(scene, raw, out, size):
    scene.render.filepath = str(raw)
    bpy.ops.render.render(write_still=True)
    magick(
        raw, "-alpha", "extract", "-morphology", "Dilate", "Disk:2",
        "-write", "mpr:mask", "+delete", "-size", f"{size}x{size}", "xc:#352b28",
        "mpr:mask", "-compose", "CopyOpacity", "-composite", raw, "-compose",
        "Over", "-composite", "-strip", f"PNG32:{out}",
    )


def ground_travel(origin, position, axis):
    """Follow only the selected ground axis, preserving sway and vertical motion."""
    if axis not in ("X", "Y"):
        raise ValueError("in-place capture needs a world ground axis (X or Y)")
    component = "XY".index(axis)
    offset = Vector((0, 0, 0))
    offset[component] = position[component] - origin[component]
    return offset


def release_attachment(scene, rig, spec):
    """Resolve the visibility set and a live world-space launch point."""
    if isinstance(spec, str):
        root = scene.objects[spec]
        return {root, *root.children_recursive}, lambda: root.matrix_world.translation
    if not isinstance(spec, dict) or set(spec) != {"bone", "meshes"}:
        raise ValueError("release attachment must be an object name or {bone, meshes}")
    names = spec["meshes"]
    if not isinstance(names, list) or not names or not all(isinstance(n, str) for n in names):
        raise ValueError("skinned release requires an explicit list of mesh names")
    bone = rig.pose.bones.get(spec["bone"])
    if bone is None:
        raise ValueError(f"unknown release bone: {spec['bone']}")
    parts = set()
    for name in names:
        part = scene.objects.get(name)
        if (part is None or part.type != "MESH" or not part.vertex_groups.get(bone.name)
                or not any(m.type == "ARMATURE" and m.object == rig for m in part.modifiers)):
            raise ValueError(f"{name} is not skinned to release bone {bone.name}")
        parts.add(part)
    return parts, lambda: rig.matrix_world @ bone.head


def set_release_visibility(original, prop, masked, prop_only, hidden_prop):
    for obj, hidden in original.items():
        obj.hide_render = (
            hidden or obj in masked or (prop_only and obj not in prop)
            or (not prop_only and hidden_prop and obj in prop)
        )


def bake(role, work, recipe=None, supplementary=False, shelf_index=0):
    masters, takes, releases = load_registered(
        HERE / "actors", json.loads((HERE / "masters.json").read_text()), TAKES, RELEASES, [role]
    )
    masters, takes, releases = load_fragment(recipe, masters, takes, releases)
    master = masters[role]
    actor_takes = takes[role]
    release = releases.get(role)
    action_sources = []
    if supplementary:
        master, actor_takes, release, action_sources = load_supplements(role, master, actor_takes)[shelf_index]
    inputs = [master]
    library = master.get("motion_library")
    if library:
        inputs.append(library)
    inputs.extend(action_sources)

    def verify():
        for source in inputs:
            path = ART / source["source"]
            assert hashlib.sha256(path.read_bytes()).hexdigest() == source["sha256"], path

    verify()
    bpy.ops.wm.open_mainfile(filepath=str(ART / master["source"]))
    s = bpy.context.scene
    assert bpy.app.version[:3] == (5, 2, 2) and not bpy.data.libraries
    for o in s.objects:
        if o.type == "LIGHT" or (
            o.type == "MESH"
            and any(
                word in o.name.lower()
                for word in (
                    "review ground",
                    "review floor",
                    "studio floor",
                    "ground • review",
                    "paper ground",
                    "shadow ground",
                )
            )
        ):
            o.hide_render = True
    size, anchor = capture_config(master)
    if not supplementary and role in PILOT and size != SIZE:
        raise ValueError("pilot strip reuse requires the original 320px canvas")
    rig = bpy.data.objects[rig_name(role, master)]
    if library:
        append_motion_library(
            bpy, s, rig, library,
            (action_name(role, master, action) for action, *_ in actor_takes.values()),
            ART / library["source"],
        )
    if action_sources:
        append_actions_only(
            bpy, (action_name(role, master, action) for action, *_ in actor_takes.values()),
            [ART / library["source"] for library in action_sources],
        )
    vial = None
    if role == "rogue" and not supplementary:
        from rogue_vial import GRIP, GRIP_LOCAL, vial_for
        vial = vial_for(s)
    if yaw := capture_yaw(master):
        if rig.parent is not None or rig.matrix_world.translation.length >= 0.00001:
            raise ValueError(f"{role}: capture yaw requires a root rig at the ground origin")
        rig.matrix_world = Matrix.Rotation(yaw, 4, "Z") @ rig.matrix_world
        bpy.context.view_layer.update()
    setup(s, role, anchor, size)
    registration = s.camera.location.copy()
    in_place = master.get("in_place", {})
    if unknown := set(in_place) - actor_takes.keys():
        raise ValueError(f"{role}: in-place capture for unknown takes {sorted(unknown)}")
    prop = set()
    if release:
        actor_clip, prop_clip, attachment, release_frame, marker = release
        if in_place.keys() & {actor_clip, prop_clip}:
            raise ValueError(f"{role}: in-place capture does not support detached prop takes")
        prop, launch_point = release_attachment(s, rig, attachment)
    visibility = {
        o: o.hide_render
        for o in s.objects if o.type in {"MESH", "CURVE", "SURFACE", "FONT"}
    }
    hidden_parts = {clip: set() for clip in actor_takes}
    for name, draw_in in master.get("prop_visibility", {}).items():
        part = bpy.data.objects[name]
        for clip in prop_hidden_clips(draw_in, actor_takes.keys()):
            hidden_parts[clip].update([part, *part.children_recursive])
    cache = {}
    data = {}
    pilot_clip = None if supplementary else {"knight": "guard", "healer": "ally_heal"}.get(role)
    shield_draw = {}
    if role == "knight":
        shield_draw = {
            part: part.hide_render
            for part in bpy.data.objects["Shield_L_Detachable"].children_recursive
        }
    for clip, (action, frames, end, loop) in actor_takes.items():
        performance = DERIVED_TAKES.get((role, clip))
        motion = in_place.get(clip)
        if motion and performance:
            raise ValueError(f"{role}/{clip}: in-place capture requires a native take")
        motion_origin = None
        clip_hidden = hidden_parts[clip]
        clip_mask = frozenset(o.name for o in clip_hidden)
        source_action = performance.source_action if performance else action
        data[clip] = {
            "frames": [], "loop": loop, "anchor": anchor,
            "action": action_name(role, master, action),
        }
        for i, f in enumerate(frames):
            pose = performance.poses[i] if performance else None
            native_action = pose.native if pose and pose.native else source_action
            take = bpy.data.actions[action_name(role, master, native_action)]
            if rig.animation_data.action != take:
                rig.animation_data.action = take
                if supplementary:
                    assert len(take.slots) == 1
                    rig.animation_data.action_slot = take.slots[0]
            native_frame = pose.source if pose else f
            s.frame_set(int(native_frame), subframe=native_frame % 1)
            travel = Vector((0, 0, 0))
            if motion:
                bone, axis = motion
                position = rig.matrix_world @ rig.pose.bones[bone].head
                if motion_origin is None:
                    motion_origin = position
                travel = ground_travel(motion_origin, position, axis)
            variant = ""
            without_shield = role == "knight" and clip in (
                "shield_away", "rescue_line_unshielded", "bonk_unshielded",
                "down_unshielded", "recover_unshielded",
                "defeat_unshielded",
            )
            if without_shield:
                variant = "without_shield"
            for part, hidden in shield_draw.items():
                part.hide_render = without_shield or hidden
            at_release = False
            prop_only = hidden_prop = False
            if release:
                prop_only = clip == prop_clip
                empty_hand = clip == actor_clip and f >= release_frame
                window = master.get("release_visible_frames")
                hidden_prop = empty_hand or (window is not None and release_prop_hidden(window, clip, f))
                if prop_only:
                    variant = "prop_only"
                elif empty_hand:
                    variant = "empty_hand"
                elif hidden_prop:
                    variant = "hidden_prop"
                at_release = (prop_only or empty_hand) and f == release_frame
                if at_release:
                    if marker:
                        assert take.pose_markers[marker].frame == f
            if release or master.get("prop_visibility"):
                masked = clip_hidden.union(shield_draw) if without_shield else clip_hidden
                set_release_visibility(visibility, prop, masked, prop_only, hidden_prop)
            turns = pose.turns if pose else ()
            carried = pose.carried if pose else None
            shifts = pose.shifts if pose else ()
            held_vial = vial is not None and clip == "potion" and f in VIAL_FRAMES
            if vial is not None:
                vial.hide_render = not held_vial
            # A neutral start or reset can reuse the exact pilot drawing.
            # Keep the original full-canvas renders for later ready samples.
            use_pilot = pilot_clip is not None and (
                clip == pilot_clip or (
                    performance is not None and not turns and carried is None and not shifts
                    and not variant and not clip_hidden and (clip != "ready" or i == 0)
                    and native_frame in takes[role][pilot_clip][1]
                )
            )
            key = (
                native_action, native_frame, variant, turns, carried, shifts,
                held_vial, use_pilot, tuple(travel), clip_mask,
            )
            if at_release:
                # A derived release must use the same evaluated pose as the
                # drawing, including any offset inherited by the prop socket.
                with ready_turns(rig, turns, carried, shifts):
                    uv = world_to_camera_view(s, s.camera, launch_point())
                px = [round(uv.x * size, 3), round((1 - uv.y) * size, 3)]
                if prop_only:
                    data[clip]["anchor"] = px
                else:
                    data[clip]["release"] = {
                        "time_ms": round((f - frames[0]) * 1000 / 24),
                        "offset": [round(a - b, 3) for a, b in zip(px, anchor)],
                        "clip": prop_clip,
                    }
            if key not in cache:
                out = work / f"{role}-{len(cache):03d}.png"
                cache[key] = out
                if use_pilot:
                    name = f"{role}_{pilot_clip}"
                    index = takes[role][pilot_clip][1].index(native_frame)
                    src = ART / "pilots/ferryman-crossing/assets" / f"{name}.png"
                    assert hashlib.sha256(src.read_bytes()).hexdigest() == PILOT[role]
                    magick(
                        src,
                        "-crop",
                        f"256x256+{256 * index}+0",
                        "+repage",
                        "-bordercolor",
                        "none",
                        "-border",
                        32,
                        "-strip",
                        f"PNG32:{out}",
                    )
                else:
                    with ready_turns(rig, turns, carried, shifts):
                        if held_vial:
                            vial.matrix_world = rig.matrix_world @ rig.pose.bones[GRIP].matrix @ GRIP_LOCAL
                        if motion:
                            s.camera.location = registration + travel
                        try:
                            render_ink(s, work / f"{role}-raw.png", out, size)
                        finally:
                            if motion:
                                s.camera.location = registration
            start = frames[0]
            stop = frames[i + 1] if i + 1 < len(frames) else end
            ms = round((stop - start) * 1000 / 24) - round((f - start) * 1000 / 24)
            data[clip]["frames"].append(
                {"source_frame": f, "duration_ms": ms, "file": cache[key].name}
            )
    verify()
    (work / f"{role}.json").write_text(json.dumps(data))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("role")
    parser.add_argument("work", type=Path)
    parser.add_argument("--recipe", type=Path)
    parser.add_argument("--supplement", action="store_true")
    parser.add_argument("--shelf-index", type=int, default=0)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    bake(args.role, args.work, args.recipe, args.supplement, args.shelf_index)
