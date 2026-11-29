"""Check registered RGBA and produce offline terrain and aperture proofs."""
import argparse
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

import numpy as np

from build_art import CONFIG, digest, magick, rgba_png


FIELD, VALLEY, SLATE = "frontier_field", "road_irrigation_board", "dragon_empty_mountain_board"
DARK, CREAM = "#263331", "#eee2cc"
SANS = subprocess.check_output(["fc-match","-f","%{file}","Liberation Sans"],text=True)
SERIF = subprocess.check_output(["fc-match","-f","%{file}","Liberation Serif"],text=True)


def label(s,x,y,n=14,c=DARK,font=SANS):
    return ["-font",font,"-fill",c,"-pointsize",n,"-annotate",f"+{x}+{y}",s]


def include(p,x,y):
    return [p,"-geometry",f"{x:+}{y:+}","-compose","Over","-composite"]


def recorded_size(p):
    return tuple(int(v) for v in magick(p,"-format","%w %h","info:").split())


def verify(assets,sources):
    manifest=json.loads((assets/"art_manifest.json").read_text())
    rows=manifest["art"]
    assert len(rows)==12 and manifest["state_aliases"]=={"ford_pending":"ford_dry"}
    for name,want in CONFIG["sources"].items():
        assert digest(sources/f"{name}.png")==want
    frames={}
    for name,m in rows.items():
        source=assets/m["png"]
        assert digest(source)==m["sha256"]
        w,h=m["texture_px"]
        assert m["anchor_px"]==[w//2,h//2]
        frame=rgba_png(source,w,h)
        a=frame[:,:,3]
        assert (a==0).any() and ((a>0)&(a<255)).any()
        assert np.all(frame[a==0]==0) and not np.any(a[[0,1,-2,-1],:]) and not np.any(a[:,[0,1,-2,-1]])
        frames[name]=frame
    shield=frames["yard_sale_shield"]
    assert np.all(shield[79,79]==0) and shield[120,100,3]>240
    mark=frames["enemy_order_mark"]
    assert np.all(mark[8:32,71:73]==0) and mark[:,:70,3].max()>240 and mark[:,74:,3].max()>240
    dry,wetted=frames["ford_dry"],frames["ford_flooded"]
    assert np.array_equal(dry[:,:,3],wetted[:,:,3])
    assert int(np.any(dry!=wetted,axis=2).sum())>7000
    assert not np.any(wetted[[0,-1],:,:])
    calm=frames["roadside_grate"]
    assert np.all(calm[90,146]==0)
    for x in (115,145,170):
        assert calm[167,x,3]==255 and np.all(calm[167,x,:3]<100)
    early=frames["roadside_early_puff"][:,:,3]
    steam=frames["roadside_steam"][:,:,3]
    assert (steam>25).sum()>(early>25).sum() and not np.any(steam[152:]) and not np.any(early[152:])
    for part in ("spray","fall","settle"):
        a=rows[f"rockfall_{part}"]["alpha_bounds_px"]
        assert min(a[:2])>=14 and a[2]<=264 and a[3]<=222
    return {
        "filenames_verified":list(rows),"sources_verified":len(CONFIG["sources"]),
        "ford_identical_alpha_hold":True,"ford_seam_edge_alpha_zero":True,
        "transparent_shield_rope_aperture_xy":[79,79],"transparent_order_mark_gap_columns":[71,72],
        "grate_bar_gaps_are_drawn_shadow_not_paper":True,"steam_is_separate_overlay":True,
        "stone_effects_stay_inside_one_tile":True,
    }


class Proof:
    def __init__(self,game,assets,temp):
        self.game=game
        self.assets=assets
        self.temp=temp
        self.plates={}
        board=game/"assets/boards"
        records=json.loads((board/"manifest.json").read_text())["boards"]
        for key in (FIELD,VALLEY,SLATE):
            src=records[key]
            assert digest(board/src["file"])==src["sha256"]
            fit=src["registration"]
            a=fit["a1_center_px"]
            b=[x+y for x,y in zip(a,fit["column_px"])]
            c=[x+y for x,y in zip(a,fit["row_px"])]
            trans=f"{a[0]},{a[1]} 58,48 {b[0]},{b[1]} 174,48 {c[0]},{c[1]} 58,144"
            target=temp/f"{key}.png"
            magick(board/src["file"],"-virtual-pixel","edge","-define","distort:viewport=812x480+0+0",
                   "-distort","Affine",trans,"+repage",target)
            self.plates[key]=target

    def ground(self,key,col,row,w,h,above):
        out=self.temp/f"ground-{key}-{col}-{row}-{w}-{h}-{above}.png"
        magick(self.plates[key],"-crop",f"{w*116}x{h*96+above}+{col*116}+{row*96-above}","+repage",out)
        return out

    def png(self,stem,w=116,h=96):
        out=self.temp/f"{stem}-{w}x{h}.png"
        if not out.exists():
            magick(self.assets/f"{stem}.png","-filter","Triangle","-resize",f"{w}x{h}!",out)
        return out

    def sprite(self,role,x,y):
        cast=self.game/"assets/cast"
        manifest=json.loads((cast/"manifest.json").read_text())
        actor=manifest["actors"][role]
        clip=actor["clips"]["ready"]
        l,t,w,h=clip["frames"][0]["rect"]
        ax,ay=clip["anchor"]
        f=clip.get("display_scale",actor.get("display_scale",manifest["display_scale"]))*1.2
        cropped=self.temp/f"sprite-{role}.png"
        magick(cast/f"{role}.png","-crop",f"{w}x{h}+{l}+{t}","+repage","-resize",f"{100*f}%",cropped)
        return include(cropped,round(x-ax*f),round(y-ay*f))

    def water(self,ground,dst,wet):
        # Proof-only duplicate of the stock water fill colors. It is shorthand for
        # the existing live D2/D4 water and D3 underlay, not a new texture or layout.
        args=[ground]
        for t in (0,96,192):
            if t==96 and not wet:
                continue
            args += ["-fill","#2d6075de","-stroke","none","-draw",f"rectangle 0,{t} 115,{t+95}",
                     "-fill","#173e4c6b","-draw",f"rectangle 0,{t} 5,{t+95} rectangle 110,{t} 115,{t+95}"]
            args += ["-fill","none","-stroke","#b8dedb9a","-strokewidth",1.1,
                     "-draw",f"polyline 24,{t+26} 45,{t+24} 57,{t+26} 72,{t+24} "
                             f"polyline 41,{t+48} 55,{t+46} 78,{t+48} 92,{t+46} "
                             f"polyline 15,{t+67} 32,{t+65} 47,{t+67} 66,{t+65}"]
        magick(*args,dst)
        return dst

    def scene(self,name,key,cell,grid,art,cast=(),top=0,ford=None,order=False):
        w,h=grid
        ground=self.ground(key,*cell,w,h,top)
        if ford is not None:
            ground=self.water(ground,self.temp/f"{name}-water.png",ford)
        cmd=[ground]
        for stem,j,i in art:
            cmd+=include(self.png(stem),j*116,top+i*96)
        for role,x,y in cast:
            cmd+=self.sprite(role,x,y+top)
        lines=[f"rectangle 0,{top} {116*w-1},{96*h+top-1}"]
        lines.extend(f"line 0,{top+96*i} {116*w-1},{top+96*i}" for i in range(1,h))
        lines.extend(f"line {116*j},{top} {116*j},{96*h+top-1}" for j in range(1,w))
        cmd+=["-fill","none","-stroke","#23272472","-strokewidth",1,"-draw"," ".join(lines)]
        full=self.temp/f"{name}-116.png"
        compact=self.temp/f"{name}-65.png"
        if not order:
            magick(*cmd,full)
            magick(full,"-filter","Lanczos","-resize",f"{65*w}x{54*h+round(top*.5625)}!",compact)
        else:
            reference=self.temp/f"{name}-unmarked.png"
            magick(*cmd,reference)
            magick(reference,*include(self.png("enemy_order_mark",26,7),17,top+23),full)
            magick(reference,"-filter","Lanczos","-resize",f"{65*w}x{54*h+round(top*.5625)}!",
                   *include(self.png("enemy_order_mark",24,7),5,round((top+22)*.5625)),compact)
        return full,compact

    def display(self,out):
        s=self.scene
        a=[[("scree_shelf",1,0)]+[("scree_strip_edge",x,1) for x in range(3)]]
        stages=(("spray","First spray"),("fall","Falling slate"),("settle","Settling dust"))
        groups=[
            ("Yard sale",[(s("shield",FIELD,(4,1),(2,3),[("yard_sale_shield",1,1)],
                              (("dragon_slayer",59,74),("archer",59,170),("dragon_slayer",59,266)),top=24),
                           "Decorative shield at F3")]),
            ("The ford at D3",[
                (s("dry",VALLEY,(3,1),(1,3),[("ford_dry",0,1)],ford=False),"Dry / pending"),
                (s("wet",VALLEY,(3,1),(1,3),[("ford_flooded",0,1)],ford=True),"Flooded over stock blue")]),
            ("Roadside grates",[
                (s("calm",SLATE,(6,0),(1,1),[("roadside_grate",0,0)]),"Permanent base"),
                (s("puff",SLATE,(6,0),(1,1),[("roadside_grate",0,0),("roadside_early_puff",0,0)]),"Early breath"),
                (s("steam",SLATE,(6,4),(1,1),[("roadside_grate",0,0),("roadside_steam",0,0)]),"Full wisp")]),
            ("Scree shelf and projected strip",[(s("shelf",SLATE,(2,1),(3,2),a[0]),
                                                 "Shelf D2; repeated edge on C3–E3")]),
            ("Rockfall on the strip",[(s(f"effect-{part}",SLATE,(2+i,2),(1,1),[(f"rockfall_{part}",0,0)]),name)
                                      for i,(part,name) in enumerate(stages)]),
            ("The nominated hero",[(s("order",FIELD,(1,2),(1,1),[],(("healer",59,74),),top=24,order=True),
                                    "One shoulder mark with a compact size floor")]),
        ]
        width=884
        head=self.temp/"head.png"
        magick("-size",f"{width}x88",f"xc:{DARK}",
               *label("Dragon side-road production art",25,39,29,CREAM,SERIF),
               *label("Offline compositing on shipped terrain, 116 px and 65 px tile widths",26,65,14,"#d9bd89"),head)
        strips=[head]
        for i,(title,views) in enumerate(groups):
            hh=max(recorded_size(large)[1] for (large,small),_ in views)
            row=["-size",f"{width}x{hh+89}",f"xc:{CREAM}",*label(title,25,32,22,DARK,SERIF)]
            x=24
            for (large,small),caption in views:
                w,h=recorded_size(large)
                cw,ch=recorded_size(small)
                row+=include(large,x,46+hh-h)+include(small,x+w+9,46+hh-ch)+label(caption,x,hh+67,13)
                x+=w+cw+37
            dst=self.temp/f"production-strip-{i}.png"
            magick(*row,dst)
            strips.append(dst)
        magick(*strips,"-append","-strip",out)


def contrast(assets,temp,out):
    ids=tuple(json.loads((assets/"art_manifest.json").read_text())["art"])
    rows=[]
    header=temp/"alpha-title.png"
    magick("-size","1008x79",f"xc:{DARK}",*label("Straight alpha over light and dark",19,34,26,CREAM,SERIF),
           *label("The shield tie gap and paired pennant split are clear; grate bays retain their painted depth.",20,57,13,"#d9bd89"),header)
    for start in range(0,len(ids),4):
        cmd=["-size","1008x128",f"xc:{CREAM}"]
        for i,stem in enumerate(ids[start:start+4]):
            x=11+i*252
            cmd+=label(stem.replace("_"," "),x,21,13)
            for j,c in enumerate(("#f8ecd5","#202c31")):
                p=temp/f"edge-{stem}-{j}.png"
                box="88x25" if stem=="enemy_order_mark" else "116x96"
                magick("-size","116x96",f"xc:{c}","(",assets/f"{stem}.png","-filter","Triangle",
                       "-resize",f"{box}!",")","-gravity","center","-compose","Over","-composite",p)
                cmd+=include(p,x+j*119,28)
        dst=temp/f"contrast-{start}.png"
        magick(*cmd,dst)
        rows.append(dst)
    magick(header,*rows,"-append","-strip",out)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("game",type=Path)
    p.add_argument("assets",type=Path)
    p.add_argument("sources",type=Path)
    p.add_argument("output",type=Path)
    args=p.parse_args()
    checks=verify(args.assets,args.sources)
    args.output.mkdir(exist_ok=False)
    with TemporaryDirectory(prefix="side-road-production-") as work:
        temp=Path(work)
        Proof(args.game,args.assets,temp).display(args.output/"terrain-production.png")
        contrast(args.assets,temp,args.output/"alpha-contrasts.png")
    for p in sorted(args.output.glob("*.png")):
        print(p.name,magick("-regard-warnings",p,"-format","%m %wx%h","info:").decode())
    (args.output/"checks.json").write_text(json.dumps(checks,indent=2)+"\n")
    print(json.dumps(checks,indent=2))


if __name__=="__main__":
    main()
