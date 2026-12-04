#!/usr/bin/env python3
"""Trace the preserved sheet into a new directory and render inspection proofs."""

import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET


NS = "{http://www.w3.org/2000/svg}"
INK = "#31291f"
SOURCE_SHA = "a77cbaf04843ed65b4e3400a9e72bfdb19de8e485bbc6bae5f9ca6cd5baf1d03"
IDS = """
goblin_slayer bruiser_slayer grunt_slayer archer_slayer harpooner_slayer hookhand_slayer
raider_slayer slayer_of_slayers tall_order no_more_encores shield_complaint_department three_points_of_disagreement
duel_process the_other_company collections_department out_of_office_permanently not_so_bad
""".split()
XS = (0, 295, 590, 885, 1180, 1490, 1774)
YS = (0, 320, 615, 887)


def run(*args, data=None):
    return subprocess.run(args, input=data, check=True, stdout=subprocess.PIPE).stdout


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def trace(source, crop, destination):
    bitmap = run("magick", source, "-crop", crop, "+repage", "-colorspace",
                 "Gray", "-threshold", "50%", "-compress", "none", "pbm:-")
    raw = ET.fromstring(run("potrace", "--svg", "--tight", "--turdsize", "0",
                            "--output", "-", data=bitmap))
    _, _, w, h = map(float, raw.attrib["viewBox"].split())
    g = raw.find(NS + "g")
    if g is None or min(w, h) <= 0 or len(g) == 0:
        raise ValueError(f"Empty trace: {crop}")
    m = re.fullmatch(r"translate\(([-\d.]+),([-\d.]+)\) scale\(0\.100000,-0\.100000\)",
                     g.attrib["transform"])
    if m is None:
        raise ValueError("Unexpected Potrace coordinate transform")
    tx, ty = map(float, m.groups())
    s = 56 / max(w, h)
    left, top = (64 - s*w)/2, (64 - s*h)/2
    affine = f"matrix({s/10:.9f} 0 0 {-s/10:.9f} {left+s*tx:.8f} {top+s*ty:.8f})"
    paths = []
    for node in g:
        if node.tag != NS + "path" or node.attrib.keys() != {"d"}:
            raise ValueError("Expected path-only Potrace output")
        d = " ".join(node.attrib["d"].split())
        if not re.fullmatch(r"[-0-9.MmCcLlZz ]+", d):
            raise ValueError("Unexpected Potrace path data")
        paths.append(f'  <path fill="{INK}" transform="{affine}" d="{d}"/>')
    svg = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">\n'
    svg += "\n".join(paths) + "\n</svg>\n"
    with destination.open("x", encoding="utf-8") as f:
        f.write(svg)
    return left, top, s, tx, ty


def render(svg, size, dest):
    run("rsvg-convert", "--width", str(size), "--height", str(size),
        "--output", dest, svg)


def check(svg, raster, source, crop, crop_width, crop_height, geometry):
    root = ET.parse(svg).getroot()
    assert root.tag == NS + "svg"
    assert root.attrib == {"viewBox": "0 0 64 64", "width": "64", "height": "64"}
    assert len(root) > 0
    for path in root:
        assert path.tag == NS + "path" and not len(path)
        assert path.attrib.keys() == {"fill", "transform", "d"} and path.get("fill") == INK
    assert b"<!" not in svg.read_bytes()  # No DTD, entities, or external refs.

    n = 256
    rgba = run("magick", raster, "-depth", "8", "rgba:-")
    assert len(rgba) == 4*n*n
    alpha = rgba[3::4]
    assert 0 in alpha and 255 in alpha
    assert all(rgba[i-3:i] == bytes((49, 41, 31)) for i in range(3, len(rgba), 4)
               if rgba[i] == 255)
    ink_pixels = [i for i, a in enumerate(alpha) if a]
    margins = (min(i % n for i in ink_pixels), min(i // n for i in ink_pixels),
               n-1-max(i % n for i in ink_pixels), n-1-max(i // n for i in ink_pixels))
    assert min(margins) >= 15, (svg, margins)

    # Compare a 256 px vector render against the matching locations in the
    # pre-trace source, not a separately redrawn or resized visual baseline.
    gray = run("magick", source, "-crop", crop, "+repage", "-colorspace", "Gray",
               "-threshold", "50%", "-depth", "8", "gray:-")
    assert len(gray) == crop_width * crop_height
    left, top, s, tx, ty = geometry
    shared = either = 0
    for i, opacity in enumerate(alpha):
        x = int(((i % n + 0.5)/4 - left)/s - tx)
        y = int(((i // n + 0.5)/4 - top)/s + crop_height - ty)
        dark = 0 <= x < crop_width and 0 <= y < crop_height and gray[y*crop_width+x] == 0
        vector = opacity >= 128
        shared += dark and vector
        either += dark or vector
    overlap = shared / either
    assert overlap >= 0.96, (svg, overlap)
    return {"file": str(svg.name), "crop": crop, "file_sha256": sha(svg),
            "ink_margins_px_at_256": margins, "source_mask_iou": round(overlap, 4)}


def composite(image, x, y):
    return ["(", image, ")", "-geometry", f"+{x}+{y}", "-composite"]


def label(message, x, y, points, font="Liberation-Sans"):
    return ["-font", font, "-pointsize", str(points), "-fill", INK, "-stroke", "none",
            "-annotate", f"+{x}+{y}", message]


def proof(svg, transparent, tile, scratch, icon, ranked):
    args = ["magick", "-size", "218x213", "xc:#f6ead1", "-fill", "#80654e",
            "-stroke", "none", "-draw", "rectangle 111,0 217,101"]
    for x in (9, 121):
        args += ["(", transparent, "-resize", "88x88", ")",
                 "-geometry", f"+{x}+7", "-composite"]
    args += label(icon, 10, 124, 12, "Liberation-Mono")
    for x, side, use_rank in ((14, 24, ranked), (58, 28, ranked), (102, 36, ranked),
                              (155, 42, False)):
        y = 145
        mark = min(side-8, side//2-6 if use_rank else side-6)
        stamp = scratch / f"{icon}-{side}.png"
        render(svg, mark, stamp)
        a = run("magick", stamp, "-alpha", "extract", "-depth", "8", "gray:-")
        assert len(a) == mark**2 and min(a) == 0 and max(a) >= 128, (icon, side)
        args += ["-fill", "none", "-stroke", "#a28562", "-strokewidth", "1", "-draw",
                 f"rectangle {x+1},{y+1} {x+side-2},{y+side-2}"]
        args += composite(stamp, x+(side-mark)//2, y+3+(0 if use_rank else (side-6-mark)//2))
        if use_rank:
            args += label("II", x+side//2-4, y+round(side*.69+4), max(12, round(side*.35)),
                          "Liberation-Serif")
        args += label(str(side), x+side//2-6, 203, 11)
    run(*args, tile)


def main():
    source = Path(sys.argv[1]).resolve()
    out = Path(sys.argv[2]).resolve()
    assert sha(source) == SOURCE_SHA
    assert run("magick", "identify", "-format", "%wx%h %[colorspace] %[opaque]", source) == (
        b"1774x887 sRGB True")
    out.mkdir()  # Refuse to overwrite. Source copying is a separate operation.
    motifs = out / "motifs"
    motifs.mkdir()
    results = []
    sheet = ["magick", "-size", "1432x802", "xc:#e6d5b5"]
    sheet += label("Guild achievement stamps  /  Candidate 01", 24, 39, 29, "Liberation-Serif")
    sheet += label("88 px on parchment and dark brown  |  24 toast  /  28 list  /  36 rank detail  /  42 entry detail",
                   25, 68, 15)
    sheet += label("Comparison proofs from the candidate SVGs, not game captures. Rank II is shown for the first eight families.",
                   25, 90, 14)
    with tempfile.TemporaryDirectory(prefix="stamp-proof-", dir="/tmp/opencode") as temp:
        scratch = Path(temp)
        for i in range(18):
            col, row = i % 6, i // 6
            x, y = XS[col], YS[row]
            w, h = XS[col+1]-x, YS[row+1]-y
            crop = f"{w}x{h}+{x}+{y}"
            if i == 17:
                blank = run("magick", source, "-crop", crop, "+repage", "-colorspace", "Gray",
                            "-threshold", "50%", "-depth", "8", "gray:-")
                assert len(blank) == w*h and min(blank) == 255
                break
            icon = IDS[i]
            svg, rgba, tile = motifs / f"{icon}.svg", scratch / f"{icon}.png", scratch / f"{icon}-proof.png"
            geometry = trace(source, crop, svg)
            render(svg, 256, rgba)
            results.append(check(svg, rgba, source, crop, w, h, geometry))
            proof(svg, rgba, tile, scratch, icon, ranked=i < 8)
            sheet += composite(tile, 24+234*col, 112+227*row)
        sheet += label("18  /  empty source cell", 1194, 570+28, 14)
        run(*sheet, out / "contact.png")
    manifest = {"source_sha256": SOURCE_SHA, "source_dimensions_px": [1774, 887],
                "source_colorspace": "sRGB", "blank_cell": crop, "viewBox": [0, 0, 64, 64],
                "contact_sha256": sha(out / "contact.png"), "motifs": results}
    with (out / "manifest.json").open("x", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    print(f"Verified and built {len(results)} path-only SVGs and one contact sheet: {out}")


if __name__ == "__main__":
    main()
