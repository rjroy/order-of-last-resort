"""Extract straight-alpha tactical tiles from the nine hash-pinned originals."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

import numpy as np

HERE = Path(__file__).resolve().parent
CONFIG = json.loads((HERE/"recipe.json").read_text())
ENV = {**os.environ,"MAGICK_THREAD_LIMIT":"2"}


def magick(*args, data=None):
    return subprocess.check_output(["magick",*map(str,args)],input=data,env=ENV)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def unmatte(rgb, paper_aperture_seeds=()):
    """Estimate coverage from the neutral paper and remove its color from edge pixels."""
    paper_samples = np.concatenate((rgb[:5].reshape(-1,3),rgb[-5:].reshape(-1,3),
                                    rgb[:, :5].reshape(-1,3),rgb[:, -5:].reshape(-1,3)))
    paper = np.median(paper_samples,axis=0)
    color = rgb.astype(np.float32)
    difference = np.max(np.abs(color-paper),axis=2)
    lo, hi = CONFIG["matte"]["clear_distance"],CONFIG["matte"]["solid_distance"]
    x = np.clip((difference-lo)/(hi-lo),0,1)
    coverage = x*x*(3-2*x)
    # Keep off-white pigment on the inside of a drawn area opaque (e.g. steam).
    # A closed high-confidence outline, as opposed to an arbitrary tint, supports
    # the inference. Cut-outs connected to the exterior remain transparent.
    h,w = x.shape
    contour = magick("-size",f"{w}x{h}","-depth","8","gray:-","-threshold","32%",
                     "-morphology","Close","Disk:2","-fill","white","-draw","color 0,0 floodfill",
                     "-negate","-depth","8","gray:-",
                     data=np.round(x*255).astype(np.uint8).tobytes())
    # The filled mask above yields only enclosed regions, not outside or contour.
    interior = np.frombuffer(contour,dtype=np.uint8).reshape(h,w)
    if paper_aperture_seeds:
        # Some enclosed regions are actual holes, not highlights. Reclassify
        # only the individually identified paper components. Keep the original
        # color-distance coverage and edge unmatting around each aperture.
        for col,row in paper_aperture_seeds:
            assert 0<=col<w and 0<=row<h and interior[row,col]==255, (col,row)
            edited = magick("-size",f"{w}x{h}","-depth","8","gray:-","-fill","black",
                            "-draw",f"color {col},{row} floodfill","-depth","8","gray:-",data=contour)
            next_interior = np.frombuffer(edited,dtype=np.uint8).reshape(h,w)
            removed = interior!=next_interior
            assert np.any(removed) and float(difference[removed].max()) < hi, (col,row)
            contour,interior = edited,next_interior
    coverage[interior>127] = 1
    a = coverage[...,None]
    foreground = (color-(1-a)*paper)/np.maximum(a,1/255)
    straight = np.concatenate((np.clip(foreground,0,255),a*255),axis=2)
    straight[a[...,0]<1/255] = 0
    return np.round(straight).astype(np.uint8)


def pixels_from_png(path,width,height):
    rgba = magick("-regard-warnings",path,"-alpha","set","-depth","8","rgba:-")
    assert len(rgba)==width*height*4
    return np.frombuffer(rgba,dtype=np.uint8).reshape(height,width,4)


def crop_rgb(path,rect):
    x,y,w,h = rect
    body = magick(path,"-crop",f"{w}x{h}+{x}+{y}","+repage","-alpha","off","-colorspace",
                  "sRGB","-depth","8","rgb:-")
    return np.frombuffer(body,dtype=np.uint8).reshape(h,w,3)


def transition(shared,changed,mask):
    """Retain the exact rim/trim from the first state; replace only through its aperture."""
    assert shared.shape == changed.shape
    h,w,_ = shared.shape
    gray = magick("-size",f"{w}x{h}","xc:black","-fill","white","-stroke","none",
                  "-draw",mask["draw"],"-blur",f"0x{mask['feather']}","-depth","8","gray:-")
    mix = np.frombuffer(gray,dtype=np.uint8).reshape(h,w,1)/255
    # Apertures should remain within solid art. Use the original alpha for the
    # entire assembly, including partly transparent stones on the shared edge.
    rgb = np.round((1-mix)*shared[:,:,:3] + mix*changed[:,:,:3]).astype(np.uint8)
    return np.concatenate((rgb,shared[:,:,3:]),axis=2)


def draw_tile(body,row,canvas,to):
    """Apply the recorded artwork projection once, then place in an image-centered frame."""
    h,w,_ = body.shape
    rw,rh = row["size"]
    x,y = row["offset"]
    deco = []
    if "rotation_deg" in row:
        deco += ["-background","none","-rotate",row["rotation_deg"],"+repage","-trim","+repage"]
    if "chroma" in row:
        deco += ["-modulate",f"100,{100*row['chroma']},100"]
    if "opacity" in row:
        deco += ["-channel","A","-evaluate","multiply",row["opacity"],"+channel"]
    raw = magick("-size",f"{w}x{h}","-depth","8","rgba:-",*deco,
                 "-colorspace","RGB","-filter","Lanczos","-resize",f"{rw}x{rh}!",
                 "-colorspace","sRGB","-depth","8","rgba:-",data=body.tobytes())
    art = np.frombuffer(raw,dtype=np.uint8).reshape(rh,rw,4)
    tw,th = canvas
    assert x>=0 and y>=0 and x+rw<=tw and y+rh<=th
    final = np.zeros((th,tw,4),np.uint8)
    final[y:y+rh,x:x+rw] = art
    final[final[:,:,3]==0] = 0
    magick("-size",f"{tw}x{th}","-depth","8","rgba:-","-strip",f"PNG32:{to}",data=final.tobytes())
    reopen = pixels_from_png(to,tw,th)
    assert np.array_equal(reopen,final), to
    return reopen


def bounds(a):
    y,x = np.nonzero(a)
    assert len(y)>200
    return [int(x.min()),int(y.min()),int(x.max()+1),int(y.max()+1)]


def build(source_dir,out):
    sources = {name:(source_dir/f"{name}.png") for name in CONFIG["sources"]}
    for name,path in sources.items():
        assert digest(path)==CONFIG["sources"][name], f"not the approved exact concept: {path}"
    out.mkdir(exist_ok=False)
    density = CONFIG["density"]
    tw,th = CONFIG["logical_tile_px"]
    manifest = {"version":1,"logical_tile_px":[tw,th],"density":density,"art":{},
                "state_aliases":CONFIG["state_aliases"]}
    for item in CONFIG["art"]:
        name = item["source"]
        span = item.get("span",1)
        canvas = tw*density*span,th*density
        base = None
        plate = None
        for spec in item["frames"]:
            ident = spec["id"]
            subject = unmatte(crop_rgb(sources[name],spec["crop"]),spec.get("paper_aperture_seeds",()))
            if base is None:
                base = subject
            else:
                subject = transition(base,subject,item["mask"])
            output = out/f"{ident}.png"
            final = draw_tile(subject,item,canvas,output)
            alpha = final[:,:,3]
            if plate is None:
                plate = final
            elif "mask" in item:
                assert np.array_equal(alpha,plate[:,:,3]), (ident,"fixed alpha silhouette")
                assert np.count_nonzero(np.any(final!=plate,axis=2)) > 250, (ident,"visible state change")
            box = bounds(alpha)
            assert min(box[:2])>=3 and box[2] <= canvas[0]-3 and box[3] <= canvas[1]-3, (ident,box)
            assert np.count_nonzero((alpha>0)&(alpha<255))>0
            manifest["art"][ident] = {
                "png":output.name,"size_px":list(canvas),"draw_size_logical":[tw*span,th],
                "local_anchor_px":[canvas[0]//2,canvas[1]//2],
                "world_anchor":"pair_midpoint" if span==2 else "cell_center",
                "terrain_layer":"decoration" if item.get("decor") else "objective",
                "cells":item["cells"],"alpha_bounds_px":box,
                "source":sources[name].name,"source_sha256":CONFIG["sources"][name],
                "sha256":digest(output),
            }
            print(f"{ident}: {canvas[0]}×{canvas[1]}, ink {box}, reopened exact",flush=True)
    for name,path in sources.items():
        assert digest(path)==CONFIG["sources"][name]
    (out/"art_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("source_dir",type=Path)
    args.add_argument("output",type=Path)
    opt = args.parse_args()
    build(opt.source_dir.resolve(),opt.output.resolve())
