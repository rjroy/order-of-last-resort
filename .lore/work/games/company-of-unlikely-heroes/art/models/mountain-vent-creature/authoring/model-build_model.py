"""Build the editable Mountain Vent Creature candidate in Blender 5.2."""
from hashlib import sha256
from math import cos, pi, sin, sqrt
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector


CONCEPT_HASH = "4c171a421c6472306580a0c3ce013b26a2fb8a55c608f6594758ad170e69a01e"
output, concept = (Path(arg).resolve() for arg in sys.argv[sys.argv.index("--") + 1:])
assert not output.exists() and concept.is_file() and sha256(concept.read_bytes()).hexdigest() == CONCEPT_HASH
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.render.fps = 24
scene["concept_sha256"] = CONCEPT_HASH
scene["scope"] = "Unaccepted model candidate; pose studies only, no runtime export."
scene["facing_and_origin"] = "+X forward; Z up; (0,0,0) ground anchor."


def collection(name, parent):
    result = bpy.data.collections.new(name)
    parent.children.link(result)
    return result


actor = collection("VENT CREATURE  |  editable source", scene.collection)
forms = collection("01  skin and limbs", actor)
stone = collection("02  articulated slate shingles", actor)
details = collection("03  expression and claws", actor)
stage = collection("PREVIEW  |  cameras, lighting and ground", scene.collection)


def surface(name, a, b, size=8, grain=.12, rough=.75):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*a, 1)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = rough
    coords = nodes.new("ShaderNodeTexCoord")
    coords.object = texture_space
    coords.label = "Continuous actor-space pigment"
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = size
    noise.inputs["Roughness"].default_value = .64
    links.new(coords.outputs["Object"], noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = .18
    ramp.color_ramp.elements[0].color = (*a, 1)
    ramp.color_ramp.elements[1].position = .80
    ramp.color_ramp.elements[1].color = (*b, 1)
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    fine = nodes.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 72
    links.new(coords.outputs["Object"], fine.inputs["Vector"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = grain
    bump.inputs["Distance"].default_value = .022
    links.new(fine.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    return material


texture_space = bpy.data.objects.new("Pigment origin", None)
actor.objects.link(texture_space)
texture_space.hide_set(True)
skin = surface("Hide · smoke umber", (.087, .036, .019), (.231, .109, .054), 10, .22)
belly = surface("Cheek and sole · dusty buff", (.285, .185, .118), (.505, .341, .217), 13, .16)
paw = surface("Shovel paws · pale limestone", (.423, .299, .197), (.731, .555, .352), 11, .19)
nails = surface("Blunted claws · ochre chalk", (.602, .454, .288), (.790, .641, .461), 15, .11)
slate = surface("Shingles · blue basalt", (.041, .052, .064), (.157, .180, .198), 6, .26)
edge = surface("Shingles · soot edge", (.055, .058, .064), (.178, .192, .194), 13, .20)
seam = surface("Shingles · chalk and iron seam", (.105, .099, .088), (.620, .476, .315), 16, .32)
lip = surface("Lids and mouth · bark brown", (.069, .032, .021), (.156, .077, .048), 17, .08)
iris = surface("Eyes · smoked amber", (.232, .100, .028), (.549, .280, .071), 20, .05, .32)
pupil = surface("Pupil · near-black amber", (.014, .008, .006), (.030, .017, .010), 13, .03, .26)
catch = surface("Eyes · small natural catch", (.67, .53, .35), (.75, .63, .46), 20, .0, .27)
floor = surface("Proof floor · warm slate paper", (.185, .167, .148), (.245, .222, .198), 1, .02)


def limb_surface():
    material = skin.copy()
    material.name = "Limbs · hide shading into pale shovel paws"
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes.get("Principled BSDF")
    dark = shader.inputs["Base Color"].links[0].from_socket
    source = nodes.get("Color Ramp").inputs["Fac"].links[0].from_socket
    light = nodes.new("ShaderNodeValToRGB")
    light.color_ramp.elements[0].color = (.337,.199,.117,1)
    light.color_ramp.elements[1].color = (.700,.481,.271,1)
    links.new(source,light.inputs["Fac"])
    attr = nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "paw_pigment"
    mix = nodes.new("ShaderNodeMixRGB")
    links.new(attr.outputs["Fac"],mix.inputs[0])
    links.new(dark,mix.inputs[1])
    links.new(light.outputs["Color"],mix.inputs[2])
    links.new(mix.outputs["Color"],shader.inputs["Base Color"])
    return material


limb_hide = limb_surface()


armature = bpy.data.armatures.new("Vent Creature Armature")
rig = bpy.data.objects.new("Vent_Creature_Rig", armature)
actor.objects.link(rig)
rig.show_in_front = True
armature.display_type = "OCTAHEDRAL"
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, head, tail, parent=None, deform=True):
    result = armature.edit_bones.new(name)
    result.head, result.tail = head, tail
    result.use_deform = deform
    if parent:
        result.parent = armature.edit_bones[parent]
    return result


bone("ROOT", (0, 0, 0), (0, 0, .23), deform=False)
bone("body", (-.38, 0, .47), (.38, 0, .46), "ROOT")
bone("head", (.32, 0, .43), (.83, 0, .43), "body")
bone("tail.base", (-.58, .015, .35), (-.84, .04, .23), "body")
bone("tail.tip", (-.84, .04, .23), (-1.00, -.012, .12), "tail.base")
for name, center, parent in (
    ("shell.hind", (-.40, 0, .65), "body"),
    ("shell.middle", (-.06, 0, .72), "body"),
    ("shell.brow", (.39, 0, .63), "head"),
):
    bone(name, center, (center[0] + .20, 0, center[2]), parent)

limbs = {}
for side, sign in (("L", -1), ("R", 1)):
    for kind, start, bend, end, toe in (
        ("fore", (.24, .255, .44), (.41, .365, .270), (.59, .39, .121), (.84, .39, .077)),
        ("hind", (-.47, .235, .43), (-.51, .353, .244), (-.48, .365, .100), (-.30, .37, .061)),
    ):
        tag = f"{kind}.{side}"
        points = [Vector((a, sign*b, c)) for a, b, c in (start, bend, end, toe)]
        names = [f"{tag}.upper", f"{tag}.lower", f"{tag}.paw"]
        bone(names[0], points[0], points[1], "body")
        bone(names[1], points[1], points[2], names[0])
        bone(names[2], points[2], points[3], names[1])
        limbs[tag] = names, points
bpy.ops.object.mode_set(mode="OBJECT")
skin_bones = armature.collections.new("Deformation and plate pivots")
for b in armature.bones:
    skin_bones.assign(b)
    rig.pose.bones[b.name].rotation_mode = "QUATERNION"


def mesh(name, vs, fs, mats, target, weights=None, material_indices=None, smooth=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vs, [], fs)
    data.update()
    ob = bpy.data.objects.new(name, data)
    target.objects.link(ob)
    for mat in mats:
        data.materials.append(mat)
    for i, face in enumerate(data.polygons):
        face.use_smooth = smooth
        if material_indices:
            face.material_index = material_indices[i]
    if isinstance(weights, str):
        weights = [{weights: 1}] * len(vs)
    if weights:
        groups = {key: ob.vertex_groups.new(name=key) for key in sorted({key for d in weights for key in d})}
        for i, d in enumerate(weights):
            for key, weight in d.items():
                if weight > 0:
                    groups[key].add([i], weight, "REPLACE")
        deform = ob.modifiers.new("Vent rig deformation", "ARMATURE")
        deform.object = rig
        deform.use_deform_preserve_volume = True
        ob.parent = rig
    return ob


def loft(name, rings, mats, group, target=forms, sectors=24, phase=0, pigments=None, blended_paw=False):
    """Larger rings are editable body sections, not joined primitives."""
    vs, fs, weights, indices = [], [], [], []
    for i, (center, r1, r2, skinning) in enumerate(rings):
        center = Vector(center)
        a = Vector(rings[max(i - 1, 0)][0])
        b = Vector(rings[min(i + 1, len(rings) - 1)][0])
        axis = (b - a).normalized()
        u = Vector((0, 1, 0))
        if abs(axis.dot(u)) > .91:
            u = Vector((1, 0, 0))
        u = (u - axis * u.dot(axis)).normalized()
        v = axis.cross(u)
        for j in range(sectors):
            theta = 2*pi*j/sectors
            n = 1 + .021*sin(3*theta + i*.87 + phase) + .012*cos(7*theta - i*.42 + phase)
            vs.append(tuple(center + n*(u*(r1*cos(theta)) + v*(r2*sin(theta)))))
            weights.append(skinning if skinning is not None else {group: 1})
    fs.append(tuple(reversed(range(sectors))))
    indices.append(0)
    for i in range(len(rings) - 1):
        for j in range(sectors):
            n = (j + 1) % sectors
            fs.append((i*sectors+j, i*sectors+n, (i+1)*sectors+n, (i+1)*sectors+j))
            indices.append(pigments(i, 2*pi*(j+.5)/sectors) if pigments else 0)
    fs.append(tuple((len(rings)-1)*sectors+j for j in range(sectors)))
    indices.append(0)
    obj = mesh(name, vs, fs, mats, target, weights, indices)
    if blended_paw:
        field = obj.data.attributes.new("paw_pigment","FLOAT","POINT")
        for vert, item in enumerate(field.data):
            item.value = max(0, min(1, (vert // sectors - 3)/3))
    sub = obj.modifiers.new("Soft form between sculpted loops", "SUBSURF")
    sub.levels = sub.render_levels = 1
    return obj


def lobes(name, specs, mat, parent, target=details):
    """Closed ellipsoids for individual sculpted toe tips and features."""
    vs, fs, weights = [], [], []
    meridians, bands = 16, 10
    for center, extents, angle in specs:
        start = len(vs)
        rotation = Matrix.Rotation(angle, 3, "Z")
        center = Vector(center)
        for i in range(1, bands):
            v = pi*i/bands
            for j in range(meridians):
                u = 2*pi*j/meridians
                loc = Vector((extents[0]*sin(v)*cos(u), extents[1]*sin(v)*sin(u), extents[2]*cos(v)))
                vs.append(tuple(center + rotation@loc))
                weights.append({parent: 1})
        top = len(vs)
        vs.extend((tuple(center + Vector((0, 0, extents[2]))), tuple(center - Vector((0, 0, extents[2])))))
        weights.extend(({parent: 1}, {parent: 1}))
        for j in range(meridians):
            nxt = (j + 1) % meridians
            fs.extend(((top, start+j, start+nxt), (top+1, top-meridians+nxt, top-meridians+j)))
            for i in range(bands-2):
                lo = start + i*meridians
                fs.append((lo+j, lo+meridians+j, lo+meridians+nxt, lo+nxt))
    return mesh(name, vs, fs, [mat], target, weights)


loft("Body · ribcage, hump and belly", [
    ((x,0,z), w,h, None) for x,z,w,h in (
        (-.80,.39,.036,.052), (-.69,.405,.211,.108), (-.55,.423,.295,.197),
        (-.34,.45,.353,.224), (-.08,.443,.372,.237), (.14,.441,.332,.230),
        (.36,.43,.26,.21), (.53,.42,.15,.11), (.61,.41,.033,.042),
    )
], [skin, belly], "body", pigments=lambda i,t: int(sin(t) < -.54))
loft("Head · blunt inquisitive muzzle", [
    ((x,0,z), w,h, None) for x,z,w,h in (
        (.27,.440,.075,.084), (.40,.443,.239,.170), (.53,.439,.254,.156),
        (.65,.410,.214,.120), (.77,.391,.174,.095), (.88,.376,.126,.073),
        (.937,.374,.070,.045), (.953,.374,.022,.021),
    )
], [skin, belly], "head", pigments=lambda i,t: int(sin(t) < -.26))
loft("Tail · muscular hook", [
    ((-.61,.03,.37),.144,.150,{"tail.base":1}), ((-.76,.04,.30),.113,.119,{"tail.base":1}),
    ((-.88,.035,.22),.083,.087,{"tail.base":.50,"tail.tip":.50}),
    ((-.98,-.03,.15),.057,.056,{"tail.tip":1}), ((-1.021,-.118,.123),.024,.030,{"tail.tip":1}),
    ((-.998,-.158,.121),.008,.009,{"tail.tip":1}),
], [skin], "tail.base")

for tag, (names, points) in limbs.items():
    a, b, c, d = points
    fore = tag.startswith("fore")
    near = -1 if tag.endswith(".L") else 1
    u, l, foot = names
    first = (.153,.139,.111,.094) if fore else (.149,.131,.094,.070)
    limb_path = [
        (a-(b-a)*.14, first[0]*.81, first[0]*.82, {u:1}),
        (a.lerp(b,.27), first[0], first[0]*.87, {u:1}),
        (a.lerp(b,.75), first[1], first[1]*.86, {u:.86,l:.14}),
        (b, first[2], first[2]*.90, {u:.44,l:.56}),
        (b.lerp(c,.46), first[2]*.94, first[2]*.83, {l:1}),
        (b.lerp(c,.84), first[3], first[3]*.78, {l:.8,foot:.2}),
        (c+(d-c)*.32, first[3], first[3]*.77, {l:.10,foot:.90}),
        (c.lerp(d,.65), .076 if fore else .050, .035, {foot:1}),
    ]
    loft(f"{tag} · continuous skin", limb_path, [limb_hide], u, phase=1 if near == -1 else 2,
         blended_paw=True)
    span = .123 if fore else .093
    palm_center = c.lerp(d,.60)
    lobes(f"{tag} · flat palm", [(tuple(palm_center),(.157 if fore else .112,span,.061 if fore else .052),0)], paw, foot)
    toe_specs, claw_specs = [], []
    for j in (-1, 0, 1):
        toe_center = Vector((d.x-.012-abs(j)*.03, d.y+j*span*.62, .062 if fore else .051))
        yaw = j*.20
        toe_specs.append((tuple(toe_center),(.087 if fore else .060,.049 if fore else .035,.049 if fore else .038),yaw))
        tip = toe_center + Vector((.059 if fore else .039, j*.011, -.010))
        claw_specs.append((tuple(tip),(.038 if fore else .030,.033 if fore else .027,.030 if fore else .025),yaw))
    lobes(f"{tag} · three spreading toes", toe_specs, paw, foot)
    lobes(f"{tag} · blunt mineral claw tips", claw_specs, nails, foot)


def plate(name, outline, apex, attach, chipped):
    """Three closed, irregular shingle meshes, each with its own pivot."""
    top_ring = [Vector(c) for c in outline]
    apex = Vector(apex)
    n = len(top_ring)
    vs = []
    for fraction, offset in ((.08,.0),(.43,.008),(.86,.0),(1.0,-.012),(1.005,-.045),(.92,-.075)):
        vs.extend(tuple(apex.lerp(pt,fraction) + Vector((0,0,offset))) for pt in top_ring)
    faces = [tuple(range(n))]
    materials = [0]
    for ring in range(5):
        for j in range(n):
            k = (j + 1) % n
            faces.append((ring*n+k, ring*n+j, (ring+1)*n+j, (ring+1)*n+k))
            is_front = (ring == 2 and j in chipped) or (ring == 3 and j in chipped[:-1])
            materials.append(2 if is_front else (1 if ring>=4 else 0))
    faces.append(tuple(reversed([5*n+j for j in range(n)])))
    materials.append(1)
    return mesh(name, vs, faces, [slate, edge, seam], stone, attach, materials, smooth=False)


plate("Shingle 01 · rear apron", [
    (-.823,-.095,.394),(-.730,-.304,.458),(-.557,-.451,.448),(-.419,-.436,.487),
    (-.280,-.303,.636),(-.200,-.135,.692),(-.229,.087,.694),(-.309,.257,.644),
    (-.465,.413,.482),(-.626,.371,.452),(-.767,.237,.415),
    ],(-.48,-.022,.770),"shell.hind",(3,4,5,6))
plate("Shingle 02 · broken shoulder roof", [
    (-.632,-.177,.592),(-.470,-.340,.593),(-.316,-.455,.541),(-.179,-.451,.556),
    (-.105,-.332,.600),(.084,-.211,.721),(.164,-.094,.739),(.130,.104,.725),
    (.018,.272,.692),(-.137,.435,.561),(-.324,.427,.551),(-.501,.328,.570),
    ],(-.275,-.033,.874),"shell.middle",(2,3,4,5,6,7))
plate("Shingle 03 · projecting brow", [
    (-.153,-.187,.676),(.031,-.391,.641),(.264,-.407,.567),(.474,-.345,.549),
    (.693,-.264,.521),(.894,-.168,.525),(.924,-.017,.524),(.858,.116,.550),
    (.696,.245,.527),(.482,.319,.552),(.228,.352,.615),(.063,.260,.691),
],(.261,-.016,.755),"shell.brow",(2,3,4,5,6,7,8))

for side, sign in (("L",-1),("R",1)):
    eye = (.676,sign*.163,.450)
    lobes(f"{side} · lifted lower eyelid", [(eye,(.105,.078,.059),sign*.43)], belly, "head")
    lobes(f"{side} · dark socket", [((.715,sign*.172,.457),(.065,.068,.048),sign*.40)], lip, "head")
    lobes(f"{side} · amber eye", [((.739,sign*.190,.459),(.044,.044,.037),sign*.40)], iris, "head")
    lobes(f"{side} · iris pupil", [((.762,sign*.213,.461),(.018,.020,.027),sign*.46)], pupil, "head")
    lobes(f"{side} · small daylight catch", [((.773,sign*.223,.475),(.008,.007,.008),0)], catch, "head")
    lobes(f"{side} · nostril", [((.896,sign*.066,.407),(.024,.020,.013),sign*.25)], lip, "head")
    mouth = [
        ((.654,sign*.167,.364),.003,.003,None), ((.704,sign*.166,.343),.008,.007,None),
        ((.778,sign*.142,.323),.007,.008,None), ((.846,sign*.111,.321),.006,.007,None),
        ((.904,sign*.078,.337),.003,.003,None),
    ]
    loft(f"{side} · alert closed lip", mouth, [lip], "head", details, 10)


def world_pose(name, rest_to_pose):
    rig.pose.bones[name].matrix = rest_to_pose @ armature.bones[name].matrix_local
    bpy.context.view_layer.update()


def swing(name, start, end):
    ref = armature.bones[name]
    source = (ref.tail_local - ref.head_local).normalized()
    rotate = source.rotation_difference((end-start).normalized()).to_matrix().to_4x4()
    world_pose(name, Matrix.Translation(start) @ rotate @ Matrix.Translation(-ref.head_local))


def pose_limb(names, points, body_motion, paw_target, roll):
    a,b,c,d = points
    aa = body_motion@a
    goal = Vector(paw_target)
    vector = goal-aa
    length1, length2 = (b-a).length, (c-b).length
    axis = vector.normalized()
    distance = min(max(vector.length, abs(length1-length2)+.001), length1+length2-.003)
    goal = aa + axis*distance
    elbow_along = (length1**2 - length2**2 + distance**2) / (2*distance)
    natural = body_motion.to_3x3()@(b-a)
    elbow_axis = (natural - axis*natural.dot(axis)).normalized()
    bend = aa + axis*elbow_along + elbow_axis*sqrt(max(0, length1**2-elbow_along**2))
    swing(names[0], aa, bend)
    swing(names[1], bend, goal)
    world_pose(names[2], Matrix.Translation(goal) @ Matrix.Rotation(roll, 4, "Y") @ Matrix.Translation(-c))


studies = {
    1: ("01  Ready · nosy brace", (.00,.00,.00), 0, 0, {}),
    18: ("02  Move · low scramble", (.025,0,-.028), -.032, 0,
         {"fore.L":(.093,-.015,.070,-.15),"fore.R":(-.035,.005,0,0),
          "hind.R":(.06,.02,.045,-.12),"hind.L":(-.035,-.008,0,0)}),
    35: ("03  Emergence · shoulders tucked", (-.021,0,-.113), .054, 0,
         {"fore.L":(-.098,.025,0,.06),"fore.R":(-.079,-.026,0,.06),
          "hind.L":(.027,.042,0,0),"hind.R":(.040,-.048,0,0)}),
    53: ("04  Close strike · shovel-paw jab", (.062,-.017,-.015), -.10, .030,
         {"fore.L":(.168,-.046,.150,-.38),"fore.R":(.021,.015,0,0),
          "hind.L":(-.031,-.020,0,0),"hind.R":(-.038,.015,0,0)}),
    70: ("05  Defeat · rolled onto flank", (-.031,-.010,-.17), .08, .87,
         {"fore.L":(-.079,.104,.091,.35),"fore.R":(-.057,-.048,.151,-.42),
          "hind.L":(.037,.099,.102,.3),"hind.R":(-.041,.002,.17,-.41)}),
}


def reset_pose():
    for p in rig.pose.bones:
        p.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


def minimum_z():
    graph = bpy.context.evaluated_depsgraph_get()
    return min((mesh_obj.matrix_world@v.co).z
               for original in list(forms.objects)+list(stone.objects)+list(details.objects)
               for mesh_obj in (original.evaluated_get(graph),) for v in mesh_obj.data.vertices)


for frame, (label, shift, pitch, roll, offsets) in studies.items():
    scene.frame_set(frame)
    reset_pose()
    center = Vector((0,0,.43))
    transform = (Matrix.Translation(Vector(shift)+center) @ Matrix.Rotation(pitch,4,"Y")
                 @ Matrix.Rotation(roll,4,"X") @ Matrix.Translation(-center))
    world_pose("body", transform)
    if frame in (35,53,70):
        pivot = armature.bones["head"].head_local
        angle = {35:.104,53:-.090,70:.20}[frame]
        world_pose("head", transform @ Matrix.Translation(pivot) @ Matrix.Rotation(angle,4,"Y") @ Matrix.Translation(-pivot))
    for tag, (names, points) in limbs.items():
        if frame == 1:
            continue
        dx,dy,dz,wrist = offsets.get(tag,(0,0,0,0))
        desired = points[2]+Vector((dx,dy,dz))
        pose_limb(names, points, transform, desired, wrist)
    if frame == 35:
        for name, angle in (("shell.hind",.05),("shell.middle",.066),("shell.brow",.08)):
            rig.pose.bones[name].rotation_quaternion = Quaternion((0,0,1), angle)
    bpy.context.view_layer.update()
    floor_error = minimum_z()
    if floor_error < .008:
        world_pose("ROOT", Matrix.Translation((0,0,.008-floor_error)))
    for p in rig.pose.bones:
        for attr in ("location","rotation_quaternion","scale"):
            p.keyframe_insert(data_path=attr, frame=frame, group=p.name)
    scene.timeline_markers.new(label, frame=frame)

rig.animation_data.action.name = "Vent Creature | editable pose studies, not final animation"
scene.frame_start,scene.frame_end = 1,70
scene.frame_set(1)


def camera(name, euler, focus, ortho):
    data = bpy.data.cameras.new(name)
    obj = bpy.data.objects.new(name,data)
    stage.objects.link(obj)
    data.type = "ORTHO"
    data.ortho_scale = ortho
    obj.rotation_euler = euler
    obj.location = Vector(focus) + obj.rotation_euler.to_matrix()@Vector((0,0,6))
    return obj


scene.camera = camera("Tactical · front three-quarter", (1.150829196,0,.435386419),(0,0,.35),2.50)
camera("Stock rotation · quarter from behind", (1.150829196,0,-.435386419),(0,0,.35),2.50)
camera("Side · plate and limb construction", (1.39,0,0),(0,0,.34),2.43)
camera("Rear three-quarter · opposing legs", (1.09,0,2.45),(0,0,.36),2.48)


def soft_light(name, location, target, angle, energy, color):
    lamp = bpy.data.lights.new(name,"AREA")
    ob = bpy.data.objects.new(name,lamp)
    stage.objects.link(ob)
    ob.location = location
    ob.rotation_euler = (Vector(target) - ob.location).to_track_quat("-Z", "Y").to_euler()
    lamp.energy, lamp.shape, lamp.size, lamp.color = energy,"DISK",angle,color


soft_light("Key · broad warm daylight",(1.7,-2.9,4.2),(0,0,.4),3.0,330,(1,.89,.76))
soft_light("Fill · reflected slate",(-2.8,-.2,2.2),(0,0,.4),3.8,135,(.73,.82,1))
soft_light("Edge · restrained cloud",(-.6,2.2,3.2),(0,0,.43),2.8,240,(.92,.95,1))
mesh("Proof floor · excluded from cast", [(-200,-200,0),(200,-200,0),(200,200,0),(-200,200,0)],
     [(0,1,2,3)],[floor],stage)
scene.world = bpy.data.worlds.new("Proof ambient")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.28,.31,.36,1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = .38
scene.render.engine = "CYCLES"
scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising = "CPU",20,True
scene.render.resolution_x,scene.render.resolution_y = 800,600
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGB"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.film_transparent = False
scene.render.dither_intensity = 0
scene.render.image_settings.color_depth = "8"
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(output))
print(f"BUILT {output} | concept {CONCEPT_HASH} | {len(armature.bones)} bones, {len(rig.children)} mesh parts")
