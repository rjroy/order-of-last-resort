"""Deterministically extract registered production textures from six exact source PNGs."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess

import numpy as np

CONFIG = json.loads(Path(__file__).with_name("recipe.json").read_text())
ENV = {**os.environ, "MAGICK_THREAD_LIMIT": "2"}
TILE = tuple(CONFIG["tile_size"])
DENSITY = CONFIG["density"]
CANVAS = tuple(x * DENSITY for x in TILE)


def magick(*args, data=None):
    return subprocess.check_output(["magick",*map(str,args)],input=data,env=ENV)


def digest(file):
    return sha256(file.read_bytes()).hexdigest()


def crop_rgb(file, rect):
    x,y,w,h = rect
    return np.frombuffer(magick(file,"-crop",f"{w}x{h}+{x}+{y}","+repage",
                                "-colorspace","sRGB","-alpha","off","-depth",8,"rgb:-"),
                         dtype=np.uint8).reshape(h,w,3)


def rgba_png(file, w, h):
    return np.frombuffer(magick("-regard-warnings",file,"-alpha","set","-depth",8,"rgba:-"),
                         dtype=np.uint8).reshape(h,w,4)


def smooth(x):
    x = np.clip(x,0,1)
    return x*x*(3-2*x)


def matte(rgb, thresholds=(8,36), keep_pigment=True, paper_aperture_seeds=()):
    """Remove neutral paper and its edge tint. Allow only known empty enclosed apertures."""
    edge = np.concatenate((rgb[:5,:5].reshape(-1,3),rgb[:5,-5:].reshape(-1,3),
                           rgb[-5:,:5].reshape(-1,3),rgb[-5:,-5:].reshape(-1,3)))
    paper = np.median(edge,axis=0)
    color = rgb.astype(np.float32)
    difference = np.max(np.abs(color-paper),axis=2)
    lo,hi = thresholds
    score = np.clip((difference-lo)/(hi-lo),0,1)
    a = smooth(score)
    if keep_pigment:
        h,w = score.shape
        raw = ("-size",f"{w}x{h}","-depth",8,"gray:-")
        mask = magick(*raw,"-threshold","32%","-morphology","Close","Disk:2","-fill","white",
                      "-draw","color 0,0 floodfill","-negate","-depth",8,"gray:-",
                      data=np.round(score*255).astype(np.uint8).tobytes())
        for x,y in paper_aperture_seeds:
            mask_before = np.frombuffer(mask,dtype=np.uint8).reshape(h,w)
            assert mask_before[y,x]==255
            mask = magick(*raw,"-fill","black","-draw",f"color {x},{y} floodfill","-depth",8,"gray:-",data=mask)
            removed = mask_before!=np.frombuffer(mask,dtype=np.uint8).reshape(h,w)
            assert np.any(removed) and float(difference[removed].max())<hi
        a[np.frombuffer(mask,dtype=np.uint8).reshape(h,w)>127] = 1
    # Do not divide empty pixels or retain paper color in them.
    alpha = a[...,None]
    fg = np.clip((color-(1-alpha)*paper)/np.maximum(alpha,1/255),0,255)
    result = np.round(np.concatenate((fg,255*alpha),axis=2)).astype(np.uint8)
    result[result[:,:,3]==0] = 0
    return result


def fit(art, size, offset, canvas=CANVAS):
    w,h=canvas
    x,y=offset
    tw,th=size
    assert min(x,y)>=0 and x+tw<=w and y+th<=h
    sh,sw=art.shape[:2]
    raw=magick("-size",f"{sw}x{sh}","-depth",8,"rgba:-","-colorspace","RGB","-filter","Lanczos",
               "-resize",f"{tw}x{th}!","-colorspace","sRGB","-depth",8,"rgba:-",data=art.tobytes())
    result=np.zeros((h,w,4),np.uint8)
    result[y:y+th,x:x+tw]=np.frombuffer(raw,dtype=np.uint8).reshape(th,tw,4)
    result[result[:,:,3]==0]=0
    return result


def interior_mask(w,h,draw,blur):
    data=magick("-size",f"{w}x{h}","xc:black","-fill","white","-stroke","none","-draw",draw,
                "-blur",f"0x{blur}","-depth",8,"gray:-")
    return np.frombuffer(data,dtype=np.uint8).reshape(h,w).astype(np.float32)/255


def ford(file, recipe):
    shared=matte(crop_rgb(file,recipe["dry_crop"]))
    water=matte(crop_rgb(file,recipe["flooded_crop"]))
    h,w=shared.shape[:2]
    portion=interior_mask(w,h,recipe["water_aperture"],recipe["feather_px"])[...,None]
    # One unchanged bank silhouette and register. The water may only replace
    # the channel/crossing interior, not the surrounding rocks and foliage.
    wet=shared.copy()
    wet[:,:,:3]=np.round(shared[:,:,:3]*(1-portion)+water[:,:,:3]*portion).astype(np.uint8)
    dry,wet=(fit(raw,recipe["size"],recipe["offset"]) for raw in (shared,wet))
    n=recipe["end_fade_px"]
    # Endpoints emerge from the existing tile water, whose tint follows the
    # local board beneath. Fading, not painting a substitute adjacent tile,
    # avoids a pale or flat rectangular seam at the D2 and D4 cell boundaries.
    phase=smooth(np.arange(n)/n)
    for plate in (dry,wet):
        plate[:n,:,3]=np.round(plate[:n,:,3]*phase[:,None]).astype(np.uint8)
        plate[-n:,:,3]=np.round(plate[-n:,:,3]*phase[::-1,None]).astype(np.uint8)
        plate[plate[:,:,3]==0]=0
    assert np.array_equal(dry[:,:,3],wet[:,:,3])
    return dry,wet


def vapor(calm, stage, draw, recipe):
    """Separate only warm bright vapor by projection from the registered calm drawing."""
    rgb=calm.astype(np.float32)
    light=np.array(recipe["tint"],np.float32)
    direction=light-rgb
    numerator=np.sum((stage.astype(np.float32)-rgb)*direction,axis=2)
    denom=np.maximum(np.sum(direction**2,axis=2),200)
    signal=np.clip((numerator/denom-.065)*recipe["steam_gain"],0,.91)
    h,w=signal.shape
    opacity=signal*interior_mask(w,h,draw,4)
    pixels=np.zeros((h,w,4),np.uint8)
    pixels[:,:,:3]=light.astype(np.uint8)
    pixels[:,:,3]=np.round(255*opacity).astype(np.uint8)
    pixels[pixels[:,:,3]==0]=0
    return pixels


def all_assets(sources):
    r=CONFIG["shield"]
    yield ("yard_sale_shield",fit(matte(crop_rgb(sources["yard-sale-shield"],r["crop"]),
                 paper_aperture_seeds=r["paper_aperture_seeds"]),r["size"],r["offset"]),
           "yard-sale-shield","slayers_yard_sale",["F3"],"decoration")
    for name,plate in zip(("ford_dry","ford_flooded"),ford(sources["irrigation-ford"],CONFIG["ford"]),strict=True):
        yield name,plate,"irrigation-ford","ditch_right_of_way",["D3"],"terrain_state"
    r=CONFIG["grate"]
    file=sources["roadside-grate-steam"]
    calm=crop_rgb(file,r["calm_crop"])
    yield ("roadside_grate",fit(matte(calm),r["size"],r["offset"]),
           "roadside-grate-steam","knock_before_opening",["G1","G5"],"terrain_decoration")
    for phase,name in [("early","roadside_early_puff"),("steam","roadside_steam")]:
        changed=crop_rgb(file,r[f"{phase}_crop"])
        ink=vapor(calm,changed,r[f"{phase}_region"],r)
        yield (name,fit(ink,r["size"],r["offset"]),
               "roadside-grate-steam","knock_before_opening",["G1","G5"],"scheduled_vapor")
    r=CONFIG["scree"]
    for role,name,cells,layer in (("shelf","scree_shelf",["D2"],"terrain_decoration"),
                                  ("edge","scree_strip_edge",["C3","D3","E3"],"forecast_edge")):
        ink=matte(crop_rgb(sources["scree-shelf-strip"],r[f"{role}_crop"]),
                  thresholds=(8,34),keep_pigment=role=="shelf")
        yield name,fit(ink,r[f"{role}_size"],r[f"{role}_offset"]),"scree-shelf-strip","scree_run",cells,layer
    r=CONFIG["rockfall"]
    for name,rect in zip(("rockfall_spray","rockfall_fall","rockfall_settle"),r["crops"],strict=True):
        ink=matte(crop_rgb(sources["rockfall-drawings"],rect),thresholds=(5,32),keep_pigment=False)
        yield name,fit(ink,r["size"],r["offset"]),"rockfall-drawings","scree_run",["C3","D3","E3"],"resolved_effect"
    r=CONFIG["mark"]
    ink=matte(crop_rgb(sources["enemy-order-mark"],r["crop"]),keep_pigment=False)
    yield ("enemy_order_mark",fit(ink,r["size"],r["offset"],r["canvas"]),
           "enemy-order-mark","make_an_example",[],"one_nominated_hero")


def build(source_path, output):
    sources={key:source_path/f"{key}.png" for key in CONFIG["sources"]}
    for name,file in sources.items():
        assert digest(file)==CONFIG["sources"][name], f"not the exact approved source: {file}"
    output.mkdir(exist_ok=False)
    manifest={"version":1,"logical_tile_px":list(TILE),"tile_texture_px":list(CANVAS),
              "state_aliases":{"ford_pending":"ford_dry"},"art":{}}
    for name,rgba,source,mission,cells,role in all_assets(sources):
        h,w=rgba.shape[:2]
        dest=output/f"{name}.png"
        magick("-size",f"{w}x{h}","-depth",8,"rgba:-","-strip",f"PNG32:{dest}",data=rgba.tobytes())
        reopened=rgba_png(dest,w,h)
        assert np.array_equal(reopened,rgba)
        alpha=rgba[:,:,3]
        y,x=np.nonzero(alpha)
        bounds=[int(x.min()),int(y.min()),int(x.max())+1,int(y.max())+1]
        assert min(bounds[:2])>=2 and bounds[2]<=w-2 and bounds[3]<=h-2, (name,bounds)
        info={"png":dest.name,"texture_px":[w,h],"anchor_px":[w//2,h//2],
              "alpha_bounds_px":bounds,"source":sources[source].name,"source_sha256":CONFIG["sources"][source],
              "mission":mission,"cells":cells,"role":role,"sha256":digest(dest)}
        if role=="one_nominated_hero":
            info["minimum_screen_width"]=CONFIG["mark"]["minimum_screen_width"]
        else:
            info["draw_size_logical"]=list(TILE)
        manifest["art"][name]=info
        print(name,(w,h),bounds,"verified exact straight RGBA reopen",flush=True)
    for name,file in sources.items():
        assert digest(file)==CONFIG["sources"][name]
    (output/"art_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("sources",type=Path,help="directory of the six exact approved PNGs")
    ap.add_argument("output",type=Path,help="new directory for the 12 registered PNGs and manifest")
    args=ap.parse_args()
    build(args.sources.resolve(),args.output.resolve())
