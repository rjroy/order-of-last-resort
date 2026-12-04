"""Compose selected Blender samples and temporal proof. No atlas or runtime files."""
import subprocess, sys, tempfile
from pathlib import Path

actor,scratch,package=sys.argv[1:]
scratch,package=Path(scratch),Path(package)
slayer=actor=="slayer"
title="SLAYER" if slayer else "VALLEY RAIDER"
assert scratch.is_absolute() and package.is_absolute() and package.is_dir()
font="/usr/share/fonts/liberation/LiberationSans-Regular.ttf"
bold="/usr/share/fonts/liberation/LiberationSans-Bold.ttf"
assert Path(font).is_file() and Path(bold).is_file()

def mag(*args,expected=None):
    cp=subprocess.run(["magick",*map(str,args)],check=True,capture_output=True,text=True)
    if expected is not None:assert expected.is_file() and expected.stat().st_size>0
    return cp.stdout

def text(s,x,y,size=12,heavy=False,c="#4D392D"):
    return ("-stroke","none","-fill",c,"-font",bold if heavy else font,"-pointsize",size,
            "-annotate",f"+{x}+{y}",s)

def paste(im,x,y,w):
    return ("(",im,"-filter","LanczosSharp","-resize",f"{w}x{w}",")","-geometry",f"+{x}+{y}","-compose","Over","-composite")

phases={
    "ready":[(1,"Ready"),(19 if slayer else 21,"Weight shifts"),(29 if slayer else 33,"Settles"),(35 if slayer else 39,"Return to ready")],
    "move":[(1,"Lead contact"),(5 if slayer else 7,"First pass"),(10 if slayer else 12,"Second contact"),(15 if slayer else 17,"Second pass")],
    "strike":[(11 if slayer else 6,"Load"),(15 if slayer else 9,"Contact"),(18 if slayer else 11,"Follow through"),(34 if slayer else 24,"Recovered")],
    "hit":[(1,"Ready"),(3,"Recoil"),(6,"Equipment catches up"),(18,"Recovered")],
    "defeat":[(1,"Ready"),(8,"Buckle"),(19,"Ground contact"),(25,"Down hold")],
}
stop={"ready":37 if slayer else 41,"move":19 if slayer else 23,"strike":35 if slayer else 25,"hit":19,"defeat":30}
names={"ready":"Ready / idle","move":"Move / in place","strike":"Mallet strike" if slayer else "Orchard hook cut","hit":"Hit reaction","defeat":"Defeat / held"}

def raw(clip,frame):
    im=scratch/clip/f"{frame:03}.png"
    assert im.is_file()
    return im

for clip,selections in phases.items():
    out=package/(clip+".gif")
    assert not out.exists()
    with tempfile.TemporaryDirectory(dir="/tmp/opencode",prefix="olr-loop-tmp.") as td:
        frames=sorted((scratch/clip).glob("*.png"))
        to_gif=[]
        for i,im in enumerate(frames):
            frame=int(im.stem)
            fnext=int(frames[i+1].stem) if i+1<len(frames) else stop[clip]
            # Keep native timing, plus unhurried repeat padding for a one-shot only.
            delay=round((fnext-1)*100/24)-round((frame-1)*100/24)
            if i+1==len(frames) and clip not in ("ready","move"):delay+=78
            assert delay>0
            dest=Path(td)/f"{frame:03}.png"
            tag=next((mark for f,mark in reversed(selections) if f<=frame),"Approach")
            tag={"Equipment catches up":"Settle","Ground contact":"Land","Return to ready":"Ready",
                 "Lead contact":"Lead plant","Second contact":"Switch","Follow through":"Follow"}.get(tag,tag)
            base=["-size","333x236","xc:#EAE0CA","-fill","#D4C29E","-draw","rectangle 0,0 332,29",
                  "-fill","#E2D4B6","-draw","roundrectangle 8,37 211,222 6,6"]
            m=["-stroke","#BCA781","-fill","none","-strokewidth","1",
               "-draw","rectangle 215,108 229,162 rectangle 229,108 294,162 rectangle 294,108 328,162"]
            mag(*base,*m,*paste(im,8,27,204),*paste(im,216,69,87),
                 *text(title,11,19,13,True),*text(names[clip],180,19,13,True),
                 *text("TACTICAL SIZE",220,62,10,True),*text("27 px per metre",220,177,10),
                 *text(f"F{frame:02}   {tag}",220,194,10),dest,expected=dest)
            to_gif.extend(("-delay",delay,dest))
        mag(*to_gif,"-loop",0,"-layers","Optimize",out,expected=out)
        detail=mag("identify","-format","%s %T %wx%h\n",out)
        assert len(detail.splitlines())==len(frames),(out,detail)
        print(out.name,len(frames),"decoded frames,",sum(int(s.split()[1]) for s in detail.splitlines())/100,"s",flush=True)

out=package/"motion-sheet.png"
assert not out.exists()
cmd=["-size","1120x1118","xc:#EAE0CA","-stroke","none","-fill","#D8C9AA","-draw","rectangle 0,0 1119,86",
     *text(title,29,49,35,True),*text("ANIMATION CANDIDATE / selected frames from the saved Blender file",31,72,14),
     *text("Close studies and 27 px/m tactical insets. Timing and hold are shown in the separate GIFs.",31,109,14)]
for row,(clip,samples) in enumerate(phases.items()):
    y=122+row*195
    cmd.extend(text(names[clip],23,y+28,16,True))
    for j,(f,caption) in enumerate(samples):
        x=156+j*237
        im=raw(clip,f)
        cmd.extend(("-stroke","none","-fill","#E1D1B1","-draw",f"roundrectangle {x},{y} {x+223},{y+167} 6,6"))
        cmd.extend(paste(im,x-1,y-10,177))
        cmd.extend(("-stroke","#BBAB86","-fill","none","-strokewidth","1","-draw",
                    f"rectangle {x+155},{y+91} {x+220},{y+145}"))
        cmd.extend(paste(im,x+143,y+51,87))
        cmd.extend(text(f"F{f:02}   {caption}",x+8,y+155,11,True))
cmd.extend((out,))
mag(*cmd,expected=out)
print(mag("identify","-format","%f %wx%h %[channels]\n",out),end="",flush=True)
