"""Author the right household retainer as a native, ground-rooted rig."""
import argparse
import hashlib
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector as V


HERE = Path(__file__).resolve().parent
CONCEPT_SHA = "60f310f9b62cadc3d8c0b39402e952e194803bebf615cc07d6b4cede999ee2c1"
PALETTE = {
    "Petrol":"30484A", "Seam":"486163", "Deep cloth":"26393B", "Cream":"C9AD83",
    "Iron":"777975", "Iron edge":"A3A298", "Brass":"BC924E", "Leather":"755238",
    "Boot":"49382E", "Ash":"906741", "Wood heart":"62482F", "Skin":"C58D6D",
    "Warm skin":"9C5F4A", "Lip":"8F5150", "Hair":"46352A", "Hair light":"674B35",
    "Sclera":"DFCCAB", "Ink":"30251E", "Linen string":"DCC7A0",
    "Fletch":"A8916B", "Lining":"927759",
}


def linear(k):
    v = int(k, 16)/255
    return ((v+.055)/1.055)**2.4 if v > .04045 else v/12.92


def finish():
    table = {}
    for name, value in PALETTE.items():
        m = bpy.data.materials.new(name)
        rgb = tuple(linear(value[i:i+2]) for i in (0, 2, 4))
        m.diffuse_color = (*rgb, 1)
        m["palette_srgb"] = "#" + value
        m.use_nodes = True
        tree = m.node_tree
        bsdf = tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*rgb, 1)
        metal = name in ("Iron", "Iron edge", "Brass")
        bsdf.inputs["Metallic"].default_value = .39 if metal else 0
        bsdf.inputs["Roughness"].default_value = .62 if name.startswith("Iron") else (.48 if metal else .78)
        if name in ("Petrol", "Cream", "Iron", "Leather", "Boot", "Ash"):
            tex = tree.nodes.new("ShaderNodeTexNoise")
            tex.inputs["Scale"].default_value = 54 if metal else 26
            tex.inputs["Detail"].default_value = 2.5
            ramp = tree.nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.elements[0].color = (*(c*.76 for c in rgb), 1)
            ramp.color_ramp.elements[1].color = (*(c*1.28 for c in rgb), 1)
            tree.links.new(tex.outputs["Fac"], ramp.inputs[0])
            tree.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
        table[name] = m
    return table


class Workshop:
    def __init__(self, scene, rig):
        self.scene, self.rig, self.mat = scene, rig, finish()
        self.bound = []

    def group(self, label):
        self.collection = bpy.data.collections.new(label)
        self.scene.collection.children.link(self.collection)

    def mesh(self, name, vertices, faces, material, bind, smooth=True):
        m = bpy.data.meshes.new(name)
        m.from_pydata(vertices, [], faces)
        m.update()
        bm = bmesh.new()
        bm.from_mesh(m)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(m)
        bm.free()
        o = bpy.data.objects.new(name, m)
        self.collection.objects.link(o)
        m.materials.append(self.mat[material])
        o.parent = self.rig
        for face in m.polygons:
            face.use_smooth = smooth
        for j, p in enumerate(vertices):
            groups = bind(V(p)) if callable(bind) else {bind:1}
            for bone, weight in groups.items():
                if weight > 0:
                    vg = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
                    vg.add([j], weight, "REPLACE")
        arm = o.modifiers.new("Native FK skin", "ARMATURE")
        arm.object = self.rig
        self.bound.append(o)
        return o

    def surface(self, name, rings, material, bind, smooth=True):
        n = len(rings[0])
        rows = len(rings)
        faces = [tuple(range(n-1, -1, -1))]
        faces.extend(tuple((a*n+b, a*n+(b+1)%n, (a+1)*n+(b+1)%n, (a+1)*n+b))
                     for a in range(rows-1) for b in range(n))
        faces.append(tuple(range((rows-1)*n, rows*n)))
        return self.mesh(name, sum(rings, []), faces, material, bind, smooth)

    def loft(self, name, rows, material, bind, count=24):
        rings = []
        for z, rx, ry, *rest in rows:
            cx, cy, fold = (rest+[0,0,0])[:3]
            ring = []
            for j in range(count):
                t = j*2*pi/count
                r = 1+fold*(.7*sin(5*t+z*3)+.3*cos(7*t))
                ring.append((cx+rx*r*sin(t), cy-ry*r*cos(t), z))
            rings.append(ring)
        return self.surface(name, rings, material, bind)

    def ell(self, name, p, radius, material, bind):
        x,y,z = p
        a,b,c = radius
        return self.loft(name, [(z+c*sin(t),a*cos(t),b*cos(t),x,y)
                         for t in (-1.56,-1.21,-.79,-.39,0,.39,.79,1.21,1.56)],
                         material, bind, 20)

    @staticmethod
    def tube_rings(points, radii, count):
        points = list(map(V, points))
        rows = []
        for j,(p,r) in enumerate(zip(points,radii)):
            d = (points[min(j+1,len(points)-1)]-points[max(0,j-1)]).normalized()
            u = V((1,0,0))-d*d.x
            if u.length < .05:
                u = V((0,1,0))-d*d.y
            u.normalize()
            w=d.cross(u)
            a,b = r if isinstance(r, tuple) else (r,r)
            rows.append([p+u*a*cos(k*2*pi/count)+w*b*sin(k*2*pi/count) for k in range(count)])
        return rows

    def tube(self, name, points, radii, material, bind, count=12):
        return self.surface(name, self.tube_rings(points,radii,count),material,bind)

    def along(self, name, a, b, rows, material, bind):
        return self.tube(name,[a.lerp(b,t) for t,x,y in rows],[(x,y) for t,x,y in rows],material,bind,16)

    def loop(self, name, points, radius, mat, bind):
        return self.tube(name,points+[points[0]],[radius]*(len(points)+1),mat,bind,8)


def mix(a, b, t):
    t = min(1,max(0,t))
    return {a:1-t,b:t}


def build_rig(scene):
    bones = {}
    def bone(name,p,q,parent=None):
        bones[name] = (V(p),V(q),parent)
    bone("root",(0,0,0),(0,.15,0))
    bone("hips",(0,0,.817),(0,0,1.03),"root")
    bone("chest",(0,0,1.03),(0,0,1.438),"hips")
    bone("head",(0,0,1.438),(0,-.013,1.76),"chest")
    for side,i in (("L",1),("R",-1)):
        p=[(i*.191,0,1.383),(i*.446,0,1.383),(i*.681,0,1.383),(i*.779,0,1.383)]
        q=[(i*.102,0,.82),(i*.134,-.030,.476),(i*.148,.006,.11),(i*.153,-.144,.053)]
        for names,pts,parent in ((("upper","fore","hand"),p,"chest"),(("thigh","shin","foot"),q,"hips")):
            for j,b in enumerate(names):
                name=f"{b}.{side}"
                bone(name,pts[j],pts[j+1],parent)
                parent = name
        bone(f"hem.{side}",(i*.11,0,1.006),(i*.143,0,.555),"hips")
    grip=V((.743,0,1.383))
    bone("implement",grip,grip+V((0,0,.17)),"hand.L")
    bone("bow.tip.upper",grip+V((0,.127,.568)),grip+V((0,.127,.650)),"implement")
    bone("bow.tip.lower",grip+V((0,.127,-.568)),grip+V((0,.127,-.650)),"implement")
    bone("bow.nock",grip+V((0,.127,0)),grip+V((0,.21,0)),"implement")
    bone("arrow",(.939,-.45,1.27),(.939,-.627,1.27),"root")
    arm=bpy.data.armatures.new("House ground-rooted FK")
    rig=bpy.data.objects.new("Bow Guard_Rig",arm)
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active=rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name,(p,q,parent) in bones.items():
        b=arm.edit_bones.new(name)
        b.head,b.tail=p,q
        if parent:
            b.parent=arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.display_type="STICK"
    for b in rig.pose.bones:
        b.rotation_mode="QUATERNION"
    return rig,bones,grip


def build_uniform(w,b):
    L=w.loft
    T=w.tube
    E=w.ell
    w.group("01 · Household cloth and leather")
    body=lambda v:mix("hips","chest",(v.z-1.0)/.20)
    L("Fitted petrol tunic",[(.969,.14,.104),(1.02,.162,.116),(1.079,.156,.119),
       (1.171,.169,.131),(1.24,.193,.136),(1.332,.199,.125),(1.395,.196,.113),
       (1.428,.111,.086)],"Petrol",body,32)
    L("Folded upright collar",[(1.392,.105,.09),(1.418,.108,.093),(1.455,.088,.079),
       (1.474,.092,.082),(1.479,.089,.080)],"Deep cloth","chest",28)
    T("Standing collar opening",[(.003,-.082,1.479),(.006,-.095,1.427),(.003,-.134,1.355),
       (.006,-.139,1.255),(.001,-.122,1.06)],[.004]*5,"Seam","chest")
    for side,i in (("L",1),("R",-1)):
        hem=f"hem.{side}"
        weights=lambda v,hem=hem:mix("hips",hem,(1.008-v.z)/.30)
        rings=[]
        for z,rx,ry,gap in ((.555,.280,.195,.117),(.572,.280,.199,.108),
                            (.661,.269,.190,.080),(.804,.240,.173,.047),
                            (.935,.199,.144,.019),(1.014,.155,.107,.008)):
            row=[]
            for k in range(27):
                t=gap+(pi-2*gap)*k/26
                fold=1+.035*cos(10*t+z*1.5)+.012*sin(6*t)
                row.append(V((i*rx*sin(t)*fold,-ry*cos(t)*fold-.008*(1-z),z+.007*cos(6*t)*(1.05-z))))
            rings.append(row+[V((v.x*.974,v.y*.974,v.z)) for v in reversed(row)])
        w.surface("Vented tunic panel "+side,rings,"Petrol",weights)
        T("Turn-back vent seam "+side,[r[0] for r in rings],[.004]*len(rings),"Seam",hem)
        T("Lower hem piping "+side,rings[0][:27],[.0027]*27,"Seam",hem,6)
    L("Layer beneath coat slit",[(.598,.171,.124,0,0,.078),(.706,.184,.122,0,0,.05),
       (.999,.142,.095)],"Lining",lambda v:mix("hips","hem.L" if v.x>=0 else "hem.R",(1.008-v.z)/.34),32)
    L("Worn duty belt",[(.993,.168,.118),(1.001,.174,.126),(1.053,.174,.125),
       (1.062,.168,.121)],"Leather","hips",32)
    w.loop("Squared brass buckle",[(-.057,-.13,1.047),(.001,-.135,1.047),
           (.006,-.135,1.006),(-.057,-.132,1.006)],.0064,"Brass","hips")
    T("Buckle pin",[(-.036,-.137,1.025),(.011,-.139,1.026)],[.004,.004],"Brass","hips")
    for x in (-.13,.083):
        E("Belt loop",(x,-.104,1.025),(.013,.015,.032),"Boot","hips")
    # Harness follows the chest and turns over the right shoulder into quiver.
    strap=[(.149,-.070,1.045),(.114,-.108,1.11),(.042,-.133,1.207),(-.034,-.137,1.29),
           (-.116,-.111,1.366),(-.155,-.062,1.421),(-.157,.009,1.435),
           (-.138,.079,1.402),(-.065,.126,1.31),(.035,.143,1.235),(.109,.118,1.148)]
    rings=[]
    for j,(x,y,z) in enumerate(strap):
        dx,dz=(.022,.017) if j<5 or j>7 else (.022,.006)
        sig=-1 if j<6 else 1
        rings.append([(x-dx,y,z-dz),(x,y+.005*sig,z),(x+dx,y,z+dz),
                      (x+dx,y-.008*sig,z+dz),(x-dx,y-.008*sig,z-dz)])
    w.surface("Crowned quiver sling",rings,"Leather",body)
    for j in range(1,5):
        x,y,z=strap[j]
        E("Harness saddle stitches",(x-.019,y-.004,z-.014),(.004,.002,.003),"Cream","chest")
    for side,i in (("L",1),("R",-1)):
        thigh,shin,foot=(b[f"{n}.{side}"][0] for n in ("thigh","shin","foot"))
        w.along("Gathered field breeches "+side,thigh,shin,[(-.07,.075,.081),(.20,.092,.097),
                (.61,.089,.091),(.88,.093,.085),(.98,.077,.074),(1.045,.062,.060)],"Cream","thigh."+side)
        w.along("Knee tuck "+side,shin,foot,[(-.075,.068,.061),(.05,.073,.069),(.17,.070,.067),
                (.29,.059,.059)],"Cream","shin."+side)
        w.along("Gaiter "+side,shin,foot,[(.17,.069,.070),(.24,.075,.070),(.37,.072,.065),
                (.55,.066,.062),(.79,.057,.054),(1.08,.055,.054)],"Boot","shin."+side)
        for j,t in enumerate((.24,.40,.57,.75,.94)):
            r=(.075,.072,.069,.063,.060)[j]
            w.along("Wrapped leather tie "+side,shin,foot,[(t-.03,r,r*.95),(t,r+.002,r),
                    (t+.027,r-.001,r*.94)],"Leather","shin."+side)
        x=foot.x
        L("Welted boot sole "+side,[(.004,.067,.117,x,-.057),(.012,.073,.124,x,-.056),
          (.031,.073,.124,x,-.055)],"Boot","foot."+side)
        L("Lasted field boot "+side,[(.029,.074,.123,x,-.055),(.061,.074,.119,x,-.055),
          (.089,.067,.109,x,-.049),(.114,.060,.084,x,-.022),(.151,.054,.059,x,.001)],
          "Leather","foot."+side)
    w.group("02 · Sleeves, double cuff tabs and grasp")
    for side,i in (("L",1),("R",-1)):
        up,low,hand=(b[f"{n}.{side}"][0] for n in ("upper","fore","hand"))
        w.along("Dropped livery sleeve "+side,up,low,[(-.19,.052,.053),(-.095,.074,.074),
                (.08,.079,.085),(.37,.077,.082),(.67,.074,.078),(.94,.073,.076)],
                "Petrol","upper."+side)
        w.along("Turned sleeve edge "+side,up,low,[(.84,.076,.079),(.90,.077,.079),
                (.95,.074,.076)],"Deep cloth","upper."+side)
        w.along("Bunched linen "+side,low,hand,[(-.16,.061,.066),(.015,.072,.072),(.18,.068,.079),
                (.34,.072,.069),(.45,.054,.055),(.52,.052,.055),(.92,.040,.042),(1.03,.035,.039)],
                "Cream","fore."+side)
        w.along("House cuff "+side,low,hand,[(.49,.062,.062),(.57,.065,.062),(.88,.057,.056),
                (.958,.050,.051)],"Deep cloth","fore."+side)
        for j,t in enumerate((.60,.818)):
            x=low.lerp(hand,t).x
            y=-(.061 if j==0 else .056)
            T("Paired cuff tab "+side,[(x-.019,y*.97,1.363),(x,y*1.04,1.381),
              (x+.017,y*.99,1.403)],[.009,.011,.008],"Leather","fore."+side,10)
            for o in (-1,1):
                E("Domed brass cuff fastener "+side,(x+.016*o,y*1.05,1.382+.017*o),(.011,.008,.010),
                  "Brass","fore."+side)
        # Index points are distinct for bow grasp, nock pinch and later rigging.
        L("Shaped grasp palm "+side,[(1.349,.042,.027,hand.x+i*.042,0),
          (1.371,.052,.034,hand.x+i*.042,-.003),(1.395,.053,.036,hand.x+i*.041,-.004),
          (1.416,.037,.025,hand.x+i*.035,0)],"Skin","hand."+side,20)
        for j,z in enumerate((1.353,1.372,1.391,1.409)):
            x=hand.x+i*(.067-.003*abs(2-j))
            T("Curled finger "+side,[(x,-.007,z),(x+i*.015,-.021,z),(x+i*.013,-.040,z),
               (x-i*.005,-.040,z)],[.012,.013,.011,.008],"Skin","hand."+side,10)
        T("Opposing thumb "+side,[(hand.x+i*.014,-.014,1.406),
          (hand.x+i*.030,-.034,1.425),(hand.x+i*.055,-.045,1.426)],
          [.016,.015,.008],"Skin","hand."+side)


def build_portrait(w):
    L,E,T=w.loft,w.ell,w.tube
    h="head"
    w.group("03 · Open-faced helmet, tied hair and portrait")
    L("Neck under wool collar",[(1.39,.060,.058),(1.459,.064,.060),(1.525,.068,.066)],"Skin",h)
    L("Cheek planes, jaw and cranium",[(1.493,.042,.052,0,-.029),
      (1.508,.065,.069,0,-.026),(1.532,.084,.083,0,-.015),(1.554,.096,.094,0,-.006),
      (1.584,.101,.102,0,-.001),(1.612,.101,.101,0,.003),(1.633,.096,.096,0,.006),
      (1.668,.102,.097,0,.009),(1.706,.101,.100,0,.013),(1.742,.077,.084,0,.022)],
      "Skin",h,40)
    for i in (-1,1):
        E("Pinna",(i*.099,.002,1.582),(.023,.019,.032),"Skin",h)
        E("Ear fold",(i*.115,-.012,1.585),(.010,.010,.018),"Warm skin",h)
        # The eye plane wraps with the cheek rather than sitting on the nose.
        p=[(i*.019,-.098,1.616),(i*.034,-.100,1.628),(i*.053,-.093,1.630),
           (i*.074,-.075,1.623),(i*.056,-.090,1.613),(i*.038,-.099,1.611)]
        w.surface("Shaped almond eye",[p,[(x,y+.006,z) for x,y,z in p]],"Sclera",h)
        E("Hazel iris",(i*.042,-.099,1.622),(.010,.004,.009),"Hair",h)
        E("Pupil",(i*.042,-.102,1.622),(.005,.003,.006),"Ink",h)
        T("Top lid",p[:4],[.0024,.003,.003,.0017],"Warm skin",h)
        T("Angled brow",[(i*.014,-.094,1.645),(i*.033,-.097,1.651),
          (i*.055,-.086,1.653),(i*.080,-.066,1.643)],[.003,.008,.007,.002],"Hair",h)
        T("Loose temple strand",[(i*.088,-.053,1.691),(i*.104,-.033,1.663),
          (i*.095,-.051,1.637),(i*.108,-.020,1.613),(i*.108,-.033,1.589)],
          [.012,.017,.011,.009,.003],"Hair",h)
    L("Nasal bridge and tip",[(1.567,.013,.013,0,-.101),(1.578,.021,.018,0,-.113),
      (1.584,.019,.022,0,-.116),(1.596,.012,.018,0,-.110),(1.628,.010,.009,0,-.098)],
      "Skin",h,18)
    T("Upper lip",[(-.024,-.091,1.546),(-.010,-.103,1.547),(0,-.106,1.546),
      (.011,-.103,1.547),(.025,-.091,1.548)],[.0018,.004,.004,.004,.0017],"Lip",h,10)
    T("Lower lip",[(-.017,-.099,1.544),(0,-.106,1.541),(.017,-.099,1.544)],
      [.0018,.0031,.0018],"Warm skin",h,10)
    L("Hair beneath the sallet",[(1.541,.075,.055,0,.057),(1.570,.104,.073,0,.036),
      (1.62,.106,.087,0,.025),(1.686,.107,.096,0,.015),(1.739,.073,.054,0,.028)],
      "Hair",h,32)
    E("Tied knot at nape",(-.016,.113,1.516),(.054,.055,.049),"Hair",h)
    T("Tied coil ribbon",[(-.058,.115,1.521),(-.041,.157,1.54),(-.012,.166,1.53),
      (.017,.148,1.501),(.029,.119,1.503)],[.007,.009,.009,.006,.003],"Hair light",h)
    T("Nape tie",[(-.042,.104,1.533),(-.034,.142,1.546),(-.009,.155,1.541),
      (.015,.132,1.528)],[.004,.006,.006,.003],"Boot",h)
    # Shared household sallet proportions, slightly closer around this skull.
    rows=[]
    for rx,ry,z,dip in ((.107,.102,1.656,.010),(.154,.143,1.65,.019),(.162,.148,1.653,.021),
                        (.165,.151,1.660,.022),(.158,.145,1.666,.021),
                        (.115,.110,1.688,.008),(.108,.104,1.694,.007)):
        rows.append([(rx*sin(t),-ry*cos(t)+.009,z+dip*cos(t)) for t in
                     [2*pi*k/48 for k in range(48)]])
    w.surface("Sloping kettle helmet brim",rows,"Iron",h)
    w.loop("Rolled helmet lip",rows[3],.004,"Iron edge",h)
    L("Rounded iron skull",[(1.666,.113,.107,0,.008),(1.699,.116,.111,0,.009),
      (1.727,.103,.105,0,.010),(1.756,.087,.087,0,.014),(1.782,.060,.065,0,.018),
      (1.798,.023,.029,0,.019),(1.800,.007,.012,0,.019)],"Iron",h,40)
    L("Riveted helmet band",[(1.682,.117,.113,0,.009),(1.695,.119,.115,0,.009),
      (1.703,.116,.111,0,.009)],"Iron",h,36)
    T("Raised skull seam",[(0,-.101,1.692),(0,-.091,1.725),(0,-.071,1.756),
      (0,-.047,1.782),(0,-.006,1.799),(0,.023,1.801),(0,.059,1.790),
      (0,.091,1.772),(0,.118,1.730),(0,.124,1.693)],[.004]*10,"Iron edge",h,8)
    for j in range(10):
        a=2*pi*(j+.5)/10
        E("Helmet rivet",(.117*sin(a),.009-.114*cos(a),1.693),(.0054,.0054,.0054),"Iron edge",h)


def arrow(w, name, nock, tip, radius, bind, flight=False):
    nock,tip=V(nock),V(tip)
    d=(tip-nock).normalized()
    length=(tip-nock).length
    w.tube(name+" · ash shaft",[nock,nock+d*(length-.045)],[radius,radius*.86],"Ash",bind,8)
    w.tube(name+" · iron head",[tip-d*.063,tip-d*.045,tip-d*.019,tip],
           [radius*.78,radius*1.38,radius*1.49,.0006],"Iron edge",bind,6)
    i=V((1,0,0))-d*d.x
    if i.length<.01:
        i=V((0,1,0))-d*d.y
    i.normalize()
    j=d.cross(i)
    for k in range(3):
        r=i*cos(k*2*pi/3)+j*sin(k*2*pi/3)
        w.tube(name+" · fletching",[nock+d*.018+r*.008,nock+d*.037+r*.018,
          nock+d*.063+r*.016,nock+d*.091+r*.007],[(.002,.010),(.002,.012),
          (.002,.010),(.001,.005)],"Fletch",bind,6)


def build_props(w,b,grip):
    w.group("04 · Quiver attached to costume")
    base=V((.061,.159,.94))
    lip=V((-.153,.206,1.484))
    d=(lip-base).normalized()
    w.tube("Capped leather quiver",[base-d*.016,base,base.lerp(lip,.38),base.lerp(lip,.92),lip],
           [(.035,.031),(.048,.041),(.055,.043),(.056,.046),(.055,.046)],"Leather","chest",20)
    w.tube("Shadowed quiver throat",[lip-d*.002,lip+d*.002],[.042,.043],"Ink","chest",18)
    for t in (.08,.31,.91,.976):
        p=base.lerp(lip,t)
        w.tube("Quiver binding",[p-d*.012,p,p+d*.011],[.057,.061,.057],"Boot","chest",18)
    for j,ox in enumerate((-.035,-.012,.011,.032)):
        p=lip+V((ox,(-1)**j*.016,0))
        n=p+d*(.170+.025*(j%3))+V((ox*.45,.002,0))
        arrow(w,"Stored arrow",n,p-d*.14,.0042,"chest")

    w.group("05 · Detachable bow, attributed linen string and loose flight arrow")
    # Wood bends toward the nock, with the same tip coordinates on the string.
    contour=[(-.568,.127,.007),(-.552,.100,.012),(-.519,.066,.016),(-.454,.040,.019),
             (-.360,.012,.022),(-.194,-.007,.026),(-.085,-.012,.031),
             (.0,0,.032),(.085,-.012,.031),(.194,-.007,.026),(.360,.012,.022),
             (.454,.040,.019),(.519,.066,.016),(.552,.100,.012),(.568,.127,.007)]
    r=[(v*.60,v*.49) for _,_,v in contour]
    vertices=lambda t:[grip+V((0,y+t*.074*(abs(z)/.568)**1.55,
                     z-t*.048*(abs(z)/.568)**1.6*(1 if z>0 else -1))) for z,y,_ in contour]
    bow=w.tube("Ash stave, continuous bent limbs",vertices(0),r,"Ash","implement",16)
    bow.shape_key_add(name="Unstrung limb shape")
    key=bow.shape_key_add(name="Draw tension")
    flat=sum(w.tube_rings(vertices(1),r,16),[])
    for v,p in zip(key.data,flat):
        v.co=p
    drv=key.driver_add("value").driver
    v=drv.variables.new()
    v.name="draw"
    v.targets[0].id=w.rig
    v.targets[0].data_path='["draw"]'
    drv.expression="draw"
    w.along("Leather bow grip",grip+V((0,0,-.10)),grip+V((0,0,.10)),
            [(0,.014,.019),(.12,.018,.022),(.50,.019,.023),(.86,.016,.021),(1,.014,.018)],
            "Leather","implement")
    for i in range(5):
        z=(i-2)*.032
        w.tube("Grip binding",[grip+V((0,0,z-.004)),grip+V((0,0,z+.004))],
               [(.019,.023),(.019,.023)],"Boot","implement")
    for name,z in (("bow.tip.lower",-.568),("bow.tip.upper",.568)):
        tip=grip+V((0,.127,z))
        nock=grip+V((0,.127,0))
        w.tube("Linen string · "+name.split(".")[-1],[nock,tip],[.0030,.0025],
               "Linen string",lambda a,name=name,z=z:mix("bow.nock",name,(a.z-grip.z)/z),10)
        w.ell("String loop at limb tip",tip,(.0057,.005,.0057),"Linen string",name)
    a=b["arrow"][0]
    arrow(w,"Release arrow",a,a+V((0,-.70,0)),.0046,"arrow",True)


XYZ={"X":V((1,0,0)),"Y":V((0,1,0)),"Z":V((0,0,1))}


class PoseBook:
    def __init__(self,scene,rig,bones,grip):
        self.scene,self.rig,self.bones,self.grip=scene,rig,bones,grip

    def update(self):
        bpy.context.view_layer.update()

    def place(self,name,origin,rotation=None,scale=1):
        """Assign explicit armature-space transforms without editing stock rigs."""
        b=self.rig.pose.bones[name]
        rest=b.bone.matrix_local
        # `rotation` maps neutral world axes into posed axes; bone roll stays
        # that of the true T bind. Sprite heading remains the ground root's.
        basis=rest.to_3x3() if rotation is None else rotation @ rest.to_3x3()
        desired=(basis*scale).to_4x4()
        desired.translation=V(origin)
        local=(rest.inverted() @ desired if b.parent is None else
               rest.inverted() @ b.parent.bone.matrix_local @ b.parent.matrix.inverted() @ desired)
        b.matrix_basis=local
        self.update()

    def rotate(self,name,axis,degrees):
        p=self.rig.pose.bones[name]
        q=p.bone.matrix_local.to_quaternion()
        from mathutils import Quaternion
        b=Quaternion(q.inverted()@XYZ[axis], degrees*pi/180)
        p.rotation_quaternion=p.rotation_quaternion @ b

    def arm(self,side,target,pole,nock=False,direction=None):
        """Solve a two-segment reach, with deliberate elbow plane and wrist twist."""
        i=1 if side=="L" else -1
        u,a,h=(f"{n}.{side}" for n in ("upper","fore","hand"))
        p=self.rig.pose.bones[u].head.copy()
        target=V(target)
        offset=V((i*(.069 if direction is not None else .062),-.011 if nock else 0,0))
        rest=V((i,0,0))
        direction=(target-p).normalized() if direction is None else V(direction).normalized()
        hand_q=rest.rotation_difference(direction)
        wrist=target-hand_q@offset
        v=wrist-p
        distance=v.length
        lengths=[(self.bones[n][1]-self.bones[n][0]).length for n in (u,a)]
        if distance > sum(lengths)+.001:
            raise ValueError(f"Unreachable {side} wrist: {distance:.3f} m")
        forward=v.normalized()
        off=V(pole)-p
        off=(off-forward*off.dot(forward)).normalized()
        A,B=lengths
        along=(distance**2+A**2-B**2)/(2*max(distance,.001))
        elbow=p+forward*along+off*max(0,A*A-along*along)**.5
        self.place(u,p,rest.rotation_difference((elbow-p).normalized()).to_matrix())
        self.place(a,elbow,rest.rotation_difference((wrist-elbow).normalized()).to_matrix())
        self.place(h,wrist,hand_q.to_matrix())

    def ground(self):
        self.update()
        low=min((self.rig.pose.bones[n].matrix @ self.rig.data.bones[n].matrix_local.inverted()
                 @ V((self.bones[n][0].x+dx,y,.004))).z
                for n in ("foot.L","foot.R") for dx in (-.055,.055) for y in (-.16,.054))
        hips=self.rig.pose.bones["hips"]
        hips.location+=hips.bone.matrix_local.to_quaternion().inverted()@V((0,0,.004-low))
        self.update()

    def set(self,plan):
        for p in self.rig.pose.bones:
            p.matrix_basis=Matrix.Identity(4)
        if plan is None:  # Neutral T is a real identity bind.
            self.rig["draw"]=0.0
            self.update()
            return
        for n,ax,d in plan.get("body",()):
            self.rotate(n,ax,d)
        self.ground()
        grip=V(plan["grip"])
        axis=V(plan.get("aim",(0,-1,0))).normalized()
        side=V((0,0,1)).cross(axis).normalized()
        up=axis.cross(side)
        tilt=plan.get("tilt",0)*pi/180
        up=up*cos(tilt)+side*sin(tilt)
        side=up.cross(axis).normalized()
        rot=Matrix((side,-axis,up)).transposed()
        draw=plan.get("draw",0.)
        self.rig["draw"]=float(draw)
        nock=grip-axis*(.127+.294*draw)
        left=V(plan.get("left",grip))
        arm_side = 1 if side.dot(self.rig.pose.bones["upper.L"].head-left)>0 else -1
        arm_heading=plan.get("wrist")
        if arm_heading is None and plan.get("cross_grip"):
            arm_heading=-side*arm_side
        self.arm("L",left,plan.get("elbow.L",(.53,.055,1.19)),direction=arm_heading)
        right=V(plan.get("right",nock if plan.get("nock") else (-.273,-.041,.968)))
        self.arm("R",right,plan.get("elbow.R",(-.55,.025,1.26)),plan.get("nock",False))
        self.place("implement",grip,rot)
        for name,sign in (("bow.tip.upper",1),("bow.tip.lower",-1)):
            self.place(name,grip-axis*(.127+.074*draw)+up*sign*(.568-.048*draw),rot)
        self.place("bow.nock",nock,rot)
        is_arrow=plan.get("arrow",False)
        # The nock has a separate edit channel. The small lateral offset puts
        # the shaft on the side of the grip rather than through its center.
        seat=nock+up*.018
        fwd=(grip-side*arm_side*.043+up*.055-seat).normalized()
        flight_side=up.cross(fwd).normalized()
        flight_up=fwd.cross(flight_side).normalized()
        q=seat+fwd*plan.get("flight",0)
        arrow_rot=Matrix((flight_side,-fwd,flight_up)).transposed()
        self.place("arrow",q,arrow_rot,1 if is_arrow else .0003)

    def action(self,name,poses):
        action=bpy.data.actions.new("Bow Guard | "+name)
        action.use_fake_user=True
        self.rig.animation_data_create()
        self.rig.animation_data.action=action
        for frame,plan in poses:
            self.scene.frame_set(frame)
            self.set(plan)
            if name == "Draw and Release":
                # Set measured grip pivots on un-nocked carry/recovery frames.
                # The implement's children keep both tip and nock attachment.
                pitch,yaw={3:(-8,0),4:(-16,0),5:(-30,0),23:(8,0),24:(8,0),
                           25:(-28,-16),26:(-22,0),27:(-16,0),28:(-9,0),
                           29:(-7,0)}.get(frame,(0,0))
                if pitch or yaw:
                    implement=self.rig.pose.bones["implement"]
                    old=implement.matrix.copy()
                    turn=Matrix.Rotation(yaw*pi/180,4,"Z")@Matrix.Rotation(pitch*pi/180,4,"X")
                    pivot=turn@old
                    pivot.translation=old.translation
                    implement.matrix=pivot
                    self.update()
            for p in self.rig.pose.bones:
                for prop in ("location","rotation_quaternion","scale"):
                    p.keyframe_insert(data_path=prop,frame=frame,group=p.name)
            self.rig.keyframe_insert(data_path='["draw"]',frame=frame,group="Bow tension")
        # Linear interpolation limits overshoot from the diagnostic FK keys.
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for fc in bag.fcurves:
                        for point in fc.keyframe_points:
                            point.interpolation="LINEAR"
        return action


def frame_plans(keys):
    """Interpolate risky prop transitions in world space before solving FK."""
    def standard(p):
        p=dict(p)
        p.setdefault("aim",(0,-1,0))
        p.setdefault("tilt",0)
        p.setdefault("draw",0.)
        p.setdefault("flight",0.)
        p.setdefault("left",p["grip"])
        p.setdefault("elbow.L",(.53,.055,1.19))
        p.setdefault("elbow.R",(-.55,.025,1.26))
        q=V(p["grip"])-V(p["aim"]).normalized()*(.127+.294*p["draw"])
        p.setdefault("right",tuple(q) if p.get("nock") else (-.273,-.041,.968))
        return p

    for (first,a),(last,b) in zip(keys,keys[1:]):
        a,b=standard(a),standard(b)
        for frame in range(first,last):
            t=(frame-first)/(last-first)
            pick=a if t<.5 else b
            plan={k:pick.get(k,False) for k in ("cross_grip","nock")}
            plan["arrow"]=a.get("arrow",False)
            for v in ("tilt","draw","flight"):
                plan[v]=a[v]*(1-t)+b[v]*t
            for v in ("grip","aim","left","right","elbow.L","elbow.R"):
                plan[v]=V(a[v]).lerp(V(b[v]),t)
            if "wrist" in a and "wrist" in b:
                plan["wrist"]=V(a["wrist"]).lerp(V(b["wrist"]),t)
            b0={(n,ax):d for n,ax,d in a.get("body",())}
            b1={(n,ax):d for n,ax,d in b.get("body",())}
            plan["body"]=[(n,ax,b0.get((n,ax),0)*(1-t)+b1.get((n,ax),0)*t)
                          for n,ax in sorted(b0.keys()|b1.keys())]
            yield frame,plan
    yield keys[-1]


def make_actions(scene,rig,bones,grip):
    poses=PoseBook(scene,rig,bones,grip)
    ready={"grip":(.345,-.295,1.023),"tilt":70}
    breathe={**ready,"grip":(.352,-.298,1.051),"tilt":68,"body":[("head","Z",4),("chest","X",-1.5)]}
    walk_a={**ready,"grip":(.344,-.323,1.10),"tilt":86,"right":(-.263,.034,1.015),
            "cross_grip":True,
            "body":[("thigh.L","X",-22),("shin.L","X",14),("foot.L","X",8),
                    ("thigh.R","X",17),("shin.R","X",17),("foot.R","X",-23),
                    ("hem.L","X",-13),("hem.R","X",14),("chest","Z",-5)]}
    walk_b={**walk_a,"grip":(.362,-.332,1.077),"right":(-.296,-.154,1.036),
            "body":[(n.replace(".L",".T").replace(".R",".L").replace(".T",".R") if "." in n else n,
                     ax,d if "." in n else -d) for n,ax,d in walk_a["body"]]}
    raise_bow={"grip":(.384,-.452,1.333),"aim":(.61,-.790,.03),"tilt":17,"cross_grip":True,
              "elbow.L":(.62,-.05,1.14),"body":[("chest","Z",-12),("head","Z",13)],
              "nock":True,"draw":.38,"arrow":False}
    hold={"grip":(.389,-.441,1.526),"aim":(.78,-.625,.01),"tilt":-6,"draw":1.0,
          "nock":True,"arrow":True,"elbow.L":(.68,-.08,1.28),"elbow.R":(-.49,.16,1.46),"cross_grip":True,
          "body":[("chest","Z",-16),("head","Z",20),("thigh.L","Y",-4),("thigh.R","Y",5),
                  ("hem.L","Y",-4),("hem.R","Y",5)]}
    release={**hold,"grip":(.385,-.431,1.498),"draw":.06,"nock":False,
             "right":(-.066,.041,1.535),"flight":.19}
    lower={**hold,"grip":(.398,-.455,1.30),"tilt":34,"draw":0.,"nock":False,
           "arrow":False,"right":(-.272,-.082,1.064),"elbow.L":(.67,-.08,1.15),
           "body":[("chest","Z",-12),("head","Z",9)]}
    settle={**ready,"grip":(.363,-.380,1.18),"tilt":83,"cross_grip":True}
    falling={**ready,"grip":(.812,-.56,.76),"left":(.366,-.163,.990),
             "tilt":84,"right":(-.29,-.11,.934),
             "body":[("hips","X",-21),("chest","X",10),("head","X",15),("thigh.L","X",-29),
                     ("shin.L","X",53),("thigh.R","X",-9),("shin.R","X",65),("hem.L","X",-27),("hem.R","X",-9)]}
    down={"grip":(.91,-.50,.090),"left":(.34,-.127,.80),"tilt":89,"right":(-.27,-.142,.83),
          "body":[("hips","X",-29),("chest","X",29),("head","X",18),("thigh.L","X",-54),("shin.L","X",93),
                  ("foot.L","X",-24),("thigh.R","X",-25),("shin.R","X",106),("foot.R","X",-47),
                  ("hem.L","X",-49),("hem.R","X",-25)]}
    poses.action("Neutral T",[(1,None)])
    look=poses.action("Ready",[(1,ready),(13,breathe),(25,ready)])
    poses.action("Advance",[(1,ready),(7,walk_a),(13,ready),(19,walk_b),(25,ready)])
    ready_wrist=(.32,-.61,-.72)
    prepare={**ready,"grip":(.38,-.38,1.13),"tilt":67,"wrist":(.13,-.89,-.42),
             "elbow.L":(.41,-.08,1.05)}
    raise_wrist=(-.76,-.63,-.15)
    hold_wrist=(-.62,-.78,.05)
    lift={**raise_bow,"wrist":raise_wrist}
    anchor={**hold,"wrist":hold_wrist}
    loose={**release,"wrist":hold_wrist}
    lower={**lower,"wrist":(-.58,-.77,-.20),"right":(-.36,.026,1.035)}
    gather={**settle,"wrist":(.24,-.78,-.57),"tilt":79,
            "elbow.L":(.43,-.06,1.05),"grip":(.368,-.40,1.165)}
    fire=poses.action("Draw and Release", frame_plans([(1,{**ready,"wrist":ready_wrist}),(4,prepare),(7,lift),
                       (13,anchor),(16,anchor),
                       (17,loose),(18,{**loose,"flight":.48}),(20,{**loose,"arrow":False}),
                       (23,lower),(27,gather),(33,{**ready,"wrist":ready_wrist})]))
    fire.pose_markers.new("Full draw").frame=13
    fire.pose_markers.new("Release diagnostic").frame=17
    drop={**down,"grip":(.89,-.51,.38),"tilt":84}
    slips={**ready,"grip":(.615,-.56,1.015),"tilt":80,"left":(.345,-.295,1.023)}
    poses.action("Defeat",frame_plans([(1,ready),(4,slips),(10,falling),(17,falling),
                                       (21,drop),(27,down),(31,down)]))
    rig.animation_data.action=look
    scene.frame_start=1
    scene.frame_end=33
    scene.frame_set(1)


def studio(scene,w):
    w.group("06 · Review studio, not part of actor")
    world=bpy.data.worlds.new("Neutral studio")
    world.use_nodes=True
    world.node_tree.nodes["Background"].inputs[0].default_value=(.32,.32,.32,1)
    world.node_tree.nodes["Background"].inputs[1].default_value=.28
    scene.world=world

    def aim(obj,to):
        obj.rotation_euler=(V(to)-obj.location).to_track_quat("-Z","Y").to_euler()

    data=bpy.data.cameras.new("Evidence ortho")
    data.type="ORTHO"
    data.ortho_scale=2.24
    cam=bpy.data.objects.new("Evidence camera",data)
    w.collection.objects.link(cam)
    cam.location=(2.15,-6,2.49)
    aim(cam,(0,0,.91))
    scene.camera=cam
    for n,p,power,scale in (("Window",(-3,-4,5),515,4),("Bounce",(3,-2,3),255,3),
                             ("Rim",(1,3,4),365,3)):
        data=bpy.data.lights.new(n,"AREA")
        data.energy=power
        data.shape="DISK"
        data.size=scale
        obj=bpy.data.objects.new(n,data)
        w.collection.objects.link(obj)
        obj.location=p
        aim(obj,(0,0,1))
    scene.render.engine="CYCLES"
    scene.cycles.samples=12
    scene.cycles.use_denoising=True
    scene.render.film_transparent=True
    scene.render.image_settings.color_mode="RGBA"
    scene.render.resolution_x=480
    scene.render.resolution_y=480
    scene.render.resolution_percentage=100
    scene.view_settings.view_transform="AgX"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                space=area.spaces.active
                space.region_3d.view_rotation=cam.rotation_euler.to_quaternion()
                space.region_3d.view_location=(0,0,.93)
                space.region_3d.view_distance=3
                space.region_3d.view_perspective="ORTHO"
                space.shading.color_type="MATERIAL"


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--concept",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    assert hashlib.sha256(args.concept.read_bytes()).hexdigest()==CONCEPT_SHA
    assert args.output.parent.resolve()==HERE and not args.output.exists()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    scene.render.fps=24
    rig,bones,grip=build_rig(scene)
    rig["draw"]=0.0
    rig.id_properties_ui("draw").update(min=0.,max=1.,description="Draw deflection, timed with string bones")
    w=Workshop(scene,rig)
    build_uniform(w,bones)
    build_portrait(w)
    build_props(w,bones,grip)
    make_actions(scene,rig,bones,grip)
    studio(scene,w)
    scene["Concept SHA-256"]=CONCEPT_SHA
    scene["Status"]="Bow Guard only | native candidate | not approved"
    scene["Coordinate contract"]="Z up, -Y forward, +X left, origin at ground"
    rig.show_in_front=False
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output))
    print(f"Saved {args.output}; {len(w.bound)} skinned meshes, {len(bones)} bones")


if __name__=="__main__":
    main()
