"""Build registered actor atlases from accepted masters. Run with Python 3."""

import argparse
import hashlib
import json
import math
import os
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
RECIPE = HERE / "cast"
GAME = HERE.parent
sys.path.insert(0, str(RECIPE))
from recipe import (
    SUPPLEMENTS, atlas_limit, capture_config, load_registered, load_supplements, manifest_supplements,
)
from takes import RELEASES, TAKES
SIZE = 320
PADDING = 3
# Frame-local tip relative to the detached prop's root registration, in the
# approved Harpooner F11 projection. This is unaffected by atlas cropping.
PROJECTILE_TIPS = {("harpooner", "harpoon_projectile"): (153.519, -3.439)}


def alpha_bounds(rgba, width):
    """Half-open rectangle of nonzero alpha, including faint contour pixels."""
    alpha = rgba[3::4]
    rows = [alpha[i : i + width] for i in range(0, len(alpha), width)]
    occupied = [(y, row) for y, row in enumerate(rows) if row.strip(b"\0")]
    if not occupied:
        raise ValueError("empty silhouette")
    left = min(width - len(row.lstrip(b"\0")) for _, row in occupied)
    right = max(len(row.rstrip(b"\0")) for _, row in occupied)
    return left, occupied[0][0], right, occupied[-1][0] + 1


def crop(data, box, size=SIZE):
    x, y, r, b = box
    return b"".join(data[(i * size + x) * 4 : (i * size + r) * 4] for i in range(y, b))


def shelf_layout(tiles, limit=None):
    """Preserve the legacy shelves unless an explicit dimension cap needs wider ones."""
    # Stable ties keep draw order within each fixed-size crop.
    ordered = sorted(tiles, key=lambda k: (-k[1], -k[0]))
    width = max(
        max(k[0] for k in ordered),
        math.ceil(math.sqrt(sum(w * h for w, h, _ in ordered)) / 16) * 16,
    )

    def arrange(width):
        positions = {}
        left = top = height = 0
        for key in ordered:
            w, h, _ = key
            if left + w > width:
                left, top, height = 0, top + height, 0
            positions[key] = [left, top, w, h]
            left += w
            height = max(height, h)
        return width, height + top, positions

    layout = arrange(width)
    if limit is None or max(layout[:2]) <= limit:
        return layout
    candidates = (arrange(w) for w in range(math.ceil(width / 16) * 16, limit + 1, 16))
    best = min((p for p in candidates if p[1] <= limit), key=lambda p: p[0] * p[1], default=None)
    if best is None:
        raise ValueError(f"no tall-first shelf layout fits within {limit} px")
    return best


def pack(role, work, dest, master):
    size, _ = capture_config(master)
    clips = json.loads((work / f"{role}.json").read_text())
    used = dict.fromkeys(f["file"] for clip in clips.values() for f in clip["frames"])
    pixels = {
        f: subprocess.check_output(["magick", str(work / f), "-depth", "8", "rgba:-"])
        for f in used
    }
    if any(len(buf) != size * size * 4 for buf in pixels.values()):
        raise ValueError(f"{role}: capture dimensions do not match recipe")
    boxes = {f: alpha_bounds(buf, size) for f, buf in pixels.items()}
    tiles = {}
    to_place = []
    for name, clip in clips.items():
        # Same registration for each drawing in a take, independent of pose extent.
        group = [boxes[f["file"]] for f in clip["frames"]]
        x = min(b[0] for b in group) - PADDING
        y = min(b[1] for b in group) - PADDING
        r = max(b[2] for b in group) + PADDING
        b = max(b[3] for b in group) + PADDING
        if min(x, y) < 0 or max(r, b) > size:
            raise ValueError(
                f"{role}/{name}: insufficient capture margin {(x, y, r, b)}"
            )
        w, h = r - x, b - y
        clip["anchor"] = [round(a - o, 3) for a, o in zip(clip["anchor"], [x, y])]
        tip_offset = master.get("projectile_tip_offsets", {}).get(
            name, PROJECTILE_TIPS.get((role, name))
        )
        if tip_offset is not None:
            if len(tip_offset) != 2 or not all(math.isfinite(v) for v in tip_offset):
                raise ValueError(f"{role}/{name}: invalid projectile tip offset")
            clip["tip"] = [
                round(a + offset, 3)
                for a, offset in zip(clip["anchor"], tip_offset)
            ]
        clip["path"] = f"res://assets/cast/{role}.png"
        for frame in clip["frames"]:
            buf = crop(pixels[frame.pop("file")], (x, y, r, b), size)
            key = (w, h, hashlib.sha256(buf).digest())
            if key not in tiles:
                tiles[key] = buf
            to_place.append((frame, key))
    width, height, positions = shelf_layout(tiles, atlas_limit(master))
    atlas = bytearray(width * height * 4)
    for key, buf in tiles.items():
        x, y, w, h = positions[key]
        for i in range(h):
            p = ((y + i) * width + x) * 4
            atlas[p : p + w * 4] = buf[i * w * 4 : (i + 1) * w * 4]
    for frame, key in to_place:
        frame["rect"] = positions[key]
    path = dest / f"{role}.png"
    encode_atlas(path, width, height, atlas)
    actor = {
        "source": "art/" + master["source"],
        "sha256": master["sha256"],
        "clips": clips,
    }
    if sources := manifest_supplements(master):
        actor["supplements"] = sources
    return actor


def encode_atlas(path, width, height, atlas):
    subprocess.run(
        [
            "magick",
            "-size",
            f"{width}x{height}",
            "-depth",
            "8",
            "rgba:-",
            "-strip",
            f"PNG32:{path}",
        ],
        input=atlas,
        check=True,
    )
    # Verify the delivered PNG, not only the pre-encoding buffer.
    if subprocess.check_output(["magick", str(path), "-depth", "8", "rgba:-"]) != atlas:
        raise ValueError(f"{path}: PNG round trip changed pixels")


def append_shelves(destination, stock, supplemental, direction="below"):
    """Extend below or right, without changing any stock crop or origin."""
    if direction not in ("below", "right"):
        raise ValueError(f"invalid shelf direction: {direction}")
    a, b = (struct.unpack(">II", path.read_bytes()[16:24]) for path in (stock, supplemental))
    width = max(a[0], b[0]) if direction == "below" else a[0] + b[0]
    height = a[1] + b[1] if direction == "below" else max(a[1], b[1])
    rgba = bytearray(width * height * 4)
    offset = (0, a[1]) if direction == "below" else (a[0], 0)
    for path, (w, h), (offset_x, offset_y) in ((stock, a, (0, 0)), (supplemental, b, offset)):
        pixels = subprocess.check_output(["magick", str(path), "-depth", "8", "rgba:-"])
        assert len(pixels) == w * h * 4
        for y in range(h):
            start = ((offset_y + y) * width + offset_x) * 4
            rgba[start:start + w * 4] = pixels[y * w * 4:(y + 1) * w * 4]
    encode_atlas(destination, width, height, rgba)
    return a[1] if direction == "below" else a[0]


def render_role(role, work, threads, fragment=None):
    command = [
        "blender", "-b", "-t", str(threads), "--python-exit-code", "1",
        "-P", str(RECIPE / "bake_actor.py"), "--", role,
    ]
    recipe_args = ["--recipe", str(fragment.resolve())] if fragment else []
    env = {**os.environ, "MAGICK_THREAD_LIMIT": "1"}
    subprocess.run([*command, str(work), *recipe_args], check=True, env=env)
    if (SUPPLEMENTS / f"{role}.json").is_file():
        spec = json.loads((SUPPLEMENTS / f"{role}.json").read_text())
        for index in range(1 + len(spec.get("additional_shelves", []))):
            shelf = work / ("supplement" if index == 0 else f"supplement-{index}")
            shelf.mkdir(exist_ok=True)
            subprocess.run([*command, str(shelf), *recipe_args, "--supplement",
                            "--shelf-index", str(index)], check=True, env=env)


def prepare_seams(role, overlay_dir, capture, previous_png, previous_clips):
    """Register prior shelf samples at named source frames without changing the captures."""
    seams = capture.get("seams", {})
    if not seams:
        return
    size, anchor = capture_config(capture)
    data_path = overlay_dir / f"{role}.json"
    data = json.loads(data_path.read_text())
    for name, seam in seams.items():
        source = previous_clips[seam["clip"]]
        x, y, w, h = source["frames"][0]["rect"]
        ax, ay = source["anchor"]
        endpoint = overlay_dir / f"{name}-seam.png"
        subprocess.run([
            "magick", "-size", f"{size}x{size}", "xc:none", "(", str(previous_png),
            "-crop", f"{w}x{h}+{x}+{y}", "+repage", ")", "-geometry",
            f"+{anchor[0] - round(ax)}+{anchor[1] - round(ay)}",
            "-composite", "-strip", f"PNG32:{endpoint}",
        ], check=True)
        for frame in data[name]["frames"]:
            if frame["source_frame"] in seam["frames"]:
                frame["file"] = endpoint.name
    data_path.write_text(json.dumps(data))


def pack_role(role, work, dest, master, stock_takes):
    layers = load_supplements(role, master, stock_takes)
    if not layers:
        return pack(role, work, dest, master)
    stock_dir = work / "packed-stock"
    stock_dir.mkdir(exist_ok=True)
    stock = pack(role, work, stock_dir, master)
    name = f"{role}.png"
    previous = stock_dir / name
    sources = []
    for index, (overlay, _, _, libraries) in enumerate(layers):
        overlay_dir = work / ("supplement" if index == 0 else f"supplement-{index}")
        prepare_seams(role, overlay_dir, overlay, previous, stock["clips"])
        extra = pack(role, overlay_dir, overlay_dir, overlay)
        combined = dest / name if index == len(layers) - 1 else overlay_dir / f"{role}-combined.png"
        direction = overlay.get("direction", "below")
        offset = append_shelves(combined, previous, overlay_dir / name, direction)
        for clip in extra["clips"].values():
            # Rect arrays may be shared by duplicate samples.
            for frame in clip["frames"]:
                x, y, w, h = frame["rect"]
                frame["rect"] = [x + (offset if direction == "right" else 0),
                                 y + (offset if direction == "below" else 0), w, h]
        stock["clips"].update(extra["clips"])
        sources.extend(libraries or [overlay])
        previous = combined
    stock["supplements"] = manifest_supplements(master, sources)
    return stock


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--threads", type=int, default=6)
    parser.add_argument("--output", type=Path, default=GAME / "assets/cast")
    args = parser.parse_args()
    masters, takes, _ = load_registered(
        RECIPE / "actors", json.loads((RECIPE / "masters.json").read_text()), TAKES, RELEASES
    )
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)

        def render(role):
            render_role(role, work, args.threads)

        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            list(pool.map(render, masters))
        publish(work, args.output, masters, takes)


def publish(work, dest, masters, takes):
    meta = {
        "version": 1,
        "display_scale": 0.375,
        "source_root": ".lore/work/games/company-of-unlikely-heroes",
        "pixels_per_metre": 256 / 2.44,
        "camera_euler_xyz": [1.150829196, 0, -0.435386419],
        "actors": {r: pack_role(r, work, dest, m, takes[r]) for r, m in masters.items()},
    }
    (dest / "manifest.json").write_text(json.dumps(meta, indent=2) + "\n")


if __name__ == "__main__":
    main()
