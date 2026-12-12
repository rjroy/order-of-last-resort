"""Rebuild the approved Mixologist runtime assets without previews or Godot."""

import argparse
import json
import math
from pathlib import Path
import subprocess
import tempfile


SOURCE = Path(__file__).resolve().parent
RUNTIME = SOURCE.parent.parent / "assets" / "mixologist-reactions"
MECHANICAL = {
    "hit": ("mechanical-second-native.png", (78, 319, 622, 479), 518),
    "move": ("mechanical-first-native.png", (673, 137, 514, 422), None),
    "heal": ("mechanical-first-native.png", (75, 689, 508, 494), None),
    "knockdown": ("mechanical-second-native.png", (821, 281, 638, 538), 518),
}
NAMES = ("upward-rain", "cork-moon", "fine-bubbles", "spectral-napkin")
FILES = (*(f"{name}.png" for name in MECHANICAL), "cosmetic-landing.png", "cosmetic-landing.json")
CW, CH, COLUMNS = 320, 224, 10
OX, OY = CW // 2, CH // 2


def magick(*args, data=None):
    return subprocess.check_output(["magick", *map(str, args)], input=data)


def rgba(path, rect=None, *, srgb=True):
    if rect is None:
        w, h = map(int, magick("identify", "-format", "%w %h", path).split())
        geom = []
    else:
        x, y, w, h = rect
        geom = ["-crop", f"{w}x{h}+{x}+{y}", "+repage"]
    color = ["-colorspace", "sRGB"] if srgb else []
    data = magick(path, *geom, *color, "-alpha", "on", "-depth", 8, "rgba:-")
    assert len(data) == w * h * 4, path
    return w, h, data


def png(path, w, h, data, *, strip=False):
    magick("-size", f"{w}x{h}", "-depth", 8, "rgba:-", "-set", "colorspace", "sRGB",
           *(("-strip",) if strip else ()), "-define", "png:exclude-chunks=date,time",
           f"PNG32:{path}", data=data)


def crop(w, data, box):
    l, t, r, b = box
    return b"".join(data[4 * (w * y + l):4 * (w * y + r)] for y in range(t, b))


def paste(w, h, art_w, art_h, data, x, y, margin):
    assert min(x, y, w - x - art_w, h - y - art_h) >= margin
    canvas = bytearray(w * h * 4)
    for row in range(art_h):
        dest = ((y + row) * w + x) * 4
        canvas[dest:dest + art_w * 4] = data[row * art_w * 4:(row + 1) * art_w * 4]
    return canvas


def art_box(w, data, threshold):
    indices = [i for i, alpha in enumerate(data[3::4]) if alpha >= threshold]
    if not indices:
        return None
    return (min(i % w for i in indices), min(i // w for i in indices),
            max(i % w for i in indices) + 1, max(i // w for i in indices) + 1)


def mechanical(out):
    for name, (master, (x, y, w, h), longest_side) in MECHANICAL.items():
        src_w, _, raw = rgba(SOURCE / master, srgb=False)
        art = crop(src_w, raw, (x, y, x + w, y + h))
        if longest_side:
            sw, sh = (round(longest_side * w / max(w, h)), round(longest_side * h / max(w, h)))
            art = magick("-size", f"{w}x{h}", "-depth", 8, "rgba:-",
                         "-filter", "Lanczos", "-resize", f"{sw}x{sh}!", "-depth", 8,
                         "rgba:-", data=art)
            w, h = sw, sh
        image = paste(576, 576, w, h, art, (576 - w) // 2, (576 - h) // 2, 8)
        png(out / f"{name}.png", 576, 576, image, strip=True)


def extract(master, rect, output, fixed=None):
    w, h, data = rgba(master, rect)
    box = art_box(w, data, 2)
    assert box is not None and min(box[0], box[1], w - box[2], h - box[3]) > 0, (master, rect)
    # Discard only gutter noise outside the pose support, not RGB or alpha inside it.
    l, t, r, b = fixed or box
    assert l <= box[0] and t <= box[1] and r >= box[2] and b >= box[3]
    png(output, r - l, b - t, crop(w, data, (l, t, r, b)))


def make_cel(source, width, center, degrees, dest):
    scaled = dest.with_name("scaled.png")
    magick(source, "-filter", "Triangle", "-resize", f"{width * 2}x",
           "-background", "none", "-rotate", degrees, "+repage", f"PNG32:{scaled}")
    w, h, art = rgba(scaled)
    cx, cy = center
    data = paste(CW, CH, w, h, art, OX + cx * 2 - w // 2, OY + cy * 2 - h // 2, 16)
    png(dest, CW, CH, data)


def pose_rows(work):
    prior = SOURCE / "cosmetic-first-native.png"
    rain = [work / f"rain-{i}.png" for i in range(5)]
    fine = [work / f"fine-{i}.png" for i in range(5)]
    cloth = [work / f"napkin-{i}.png" for i in range(3)]
    cork = work / "cork.png"
    for i in range(5):
        extract(prior, (i * 256, 0, 256, 256), rain[i])
        extract(prior, (i * 256, 512, 256, 256), fine[i], (18, 54, 242, 132))
    extract(prior, (256, 256, 256, 256), cork)
    for i, path in enumerate(cloth):
        extract(SOURCE / "napkin-native.png", (i * 512, 0, 512, 1024), path)

    # Each cel specifies source pose, projected width, head-relative center,
    # rotation in degrees, and duration in ms. Sizes and offsets are board px at 1280x820.
    rain_cels = [
        (rain[i], w, (x, y), 0, ms) for i, (w, x, y, ms) in enumerate([
            (22, 24, 31, 65), (32, 25, 27, 65), (24, 26, 22, 62), (24, 27, 18, 55),
            (20, 29, 5, 48),
        ])
    ]
    angles = [i * -2 * math.pi / 9 for i in range(9)]
    cork_cels = [(cork, 15, (round(25 * math.cos(a)), 11 + round(6 * math.sin(a))), 0, 49)
                 for a in angles]
    fine_cels = [(fine[i], 61, (-37, 14 - i), 0, ms)
                 for i, ms in enumerate((295, 82, 82, 82, 60))]
    cloth_cels = [(cloth[i], w, (x, y), degrees, ms) for i, w, x, y, degrees, ms in [
        (0, 20, 29, 20, 7, 90), (0, 23, 31, 16, -8, 60),
        (1, 33, 32, 15, -13, 86), (2, 41, 35, 17, -7, 120),
        (2, 36, 38, 15, 8, 78), (2, 25, 39, 13, 15, 53),
    ]]
    return rain_cels, cork_cels, fine_cels, cloth_cels


def cosmetics(out, work):
    blank = work / "blank.png"
    png(blank, CW, CH, bytes(CW * CH * 4))
    rows, timing = [], {}
    for row, (name, cels) in enumerate(zip(NAMES, pose_rows(work))):
        images = []
        for col, (source, width, center, degrees, _) in enumerate(cels):
            dest = work / f"cel-{row}-{col}.png"
            make_cel(source, width, center, degrees, dest)
            images.append(dest)
        line = work / f"row-{row}.png"
        magick(*images, *[blank] * (COLUMNS - len(images)), "+append", line)
        rows.append(line)
        timing[name] = {
            "row": row,
            "frame_durations_ms": [cel[-1] for cel in cels] + [750],
            "last_frame_is_blank": True,
        }
    magick(*rows, "-append", "-define", "png:exclude-chunks=date,time",
           f"PNG32:{out / 'cosmetic-landing.png'}")
    manifest = {
        "cell_px": [CW, CH],
        "columns": COLUMNS,
        "rows": len(rows),
        "head_anchor_px": [OX, OY],
        "sequences": timing,
    }
    (out / "cosmetic-landing.json").write_text(json.dumps(manifest, indent=2) + "\n",
                                               encoding="utf-8")


def build(out, work):
    out.mkdir()
    work.mkdir()
    mechanical(out)
    cosmetics(out, work)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        help="write to a new directory; otherwise verify without replacing runtime files")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="mixologist-rebuild-") as scratch:
        scratch = Path(scratch)
        out = args.output if args.output is not None else scratch / "output"
        build(out, scratch / "work")
        if args.output is None:
            for name in FILES:
                if (out / name).read_bytes() != (RUNTIME / name).read_bytes():
                    raise SystemExit(f"Rebuild differs from approved runtime asset: {name}")
                print(f"{name}: byte-identical")


if __name__ == "__main__":
    main()
