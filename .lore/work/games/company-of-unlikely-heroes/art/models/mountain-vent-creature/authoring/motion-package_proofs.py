"""Build temporal and board-scale art review proofs from read-only Blender renders."""
import json
from pathlib import Path
from shutil import copyfile
from subprocess import check_output, run
import sys
from tempfile import TemporaryDirectory


frames, out = (Path(p).resolve() for p in sys.argv[1:])
assert out.is_dir() and not list(out.iterdir())
meta = json.loads((frames/"mechanical-checks.json").read_text())
actions = meta["actions"]
root = Path.cwd()
terrain = root/"games/company-of-unlikely-heroes/assets/boards"
boards = (terrain/"dragon_empty_mountain_board.png", terrain/"dragon_last_flight_board.png")
font = check_output(["fc-match","-f","%{file}","sans-serif"],text=True)
labels = ["Ready Idle","Move","Emergence","Paw Strike","Hit","Defeat"]
assert list(actions) == labels and Path(font).is_file()


def magick(*args):
    run(["magick", *map(str,args)],check=True)


def name(action):
    return action.lower().replace(" ","-")


def frame_file(action,frame):
    return frames/name(action)/f"F{frame:03}.png"


def board_frame(background,actor,result,compact=False):
    w,h = (108,99) if compact else (288,264)
    # Same proof camera and anchor. This is illustrative slate, not a registered tactical cell.
    magick("(",background,"-crop","570x523+496+276","+repage","-resize",f"{w}x{h}!","-brightness-contrast","-12x-12",")",
           "(",actor,"-resize",f"{w}x{h}!",")","-compose","Over","-composite",result)


def labeled(image,label,width):
    return ["(",image,"(","-size",f"{width}x25","xc:#2d2926","-font",font,
             "-pointsize",12,"-fill","#f6e7cd","-gravity","center","-annotate","+0+0",label,")","-append",")"]


def gif(clip,scratch):
    info = actions[clip]
    samples = info["sample_frames"]
    end = info["range"][1]+(not info["loop"])
    delays = [round((b-1)*100/24)-round((a-1)*100/24)
              for a,b in zip(samples,samples[1:]+[end])]
    assert min(delays)>0
    target = out/f"{name(clip)}.gif"
    command = []
    for (i,frame), delay in zip(enumerate(samples),delays):
        path = scratch/f"clip-{i:03}.png"
        board_frame(boards[0],frame_file(clip,frame),path)
        command.extend(["-delay",delay+(45 if (i==len(samples)-1 and not info["loop"]) else 0),path])
    magick(*command,"-loop",0,target)
    times = check_output(["magick","identify","-format","%T\n",str(target)],text=True)
    expected = delays[:-1]+[delays[-1]+(45 if not info["loop"] else 0)]
    assert [int(t) for t in times.splitlines()] == expected
    print(f"PASS {target.name}: {len(expected)} decoded frames, {sum(delays)} cs source time",flush=True)
    return expected


with TemporaryDirectory(prefix="olr-vent-frame-stage.",dir="/tmp/opencode") as d:
    scratch = Path(d)
    proof_frames = {
        "Ready Idle":(1,17),"Move":(7,19),"Emergence":(1,14),
        "Paw Strike":(8,12),"Hit":(1,5),"Defeat":(19,29),
    }
    gif_details = {clip:gif(clip,scratch) for clip in labels}
    panel_cmd = []
    for row in (labels[:3],labels[3:]):
        panel_cmd.append("(")
        for clip in row:
            panels = []
            for frame in proof_frames[clip]:
                plate = scratch/f"{name(clip)}-{frame}.png"
                board_frame(boards[0],frame_file(clip,frame),plate)
                panels.append(plate)
            panel_cmd += labeled(["(",*panels,"+append",")"],clip,576)
        panel_cmd += ["+append",")"]
    # Flatten nested command fragments (a paired image is a grouped operand).
    panel_cmd = [term for item in panel_cmd for term in (item if isinstance(item,list) else [item])]
    magick(*panel_cmd,"-append","-strip",out/"motion-beats.png")

    compact = []
    for scene,board in zip(("Empty Mountain","One Last Flight"),boards,strict=True):
        compact.append("(")
        for clip,frame in (("Move",1),("Move",7),("Move",19),("Paw Strike",8),("Paw Strike",12),("Paw Strike",14)):
            plate = scratch/f"{scene.replace(' ','-')}-{name(clip)}-{frame}.png"
            board_frame(board,frame_file(clip,frame),plate,True)
            compact += labeled(plate,f"{'scramble' if clip=='Move' else 'strike'} F{frame}",108)
        compact += ["+append",")"]
    magick(*compact,"-append","-strip",out/"scramble-vs-strike-board-size.png")
    copyfile(frames/"mechanical-checks.json",out/"mechanical-checks.json")
    (out/"review-sampling.json").write_text(json.dumps({"delays_cs":gif_details},indent=2)+"\n")
