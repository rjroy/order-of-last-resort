"""Cut and register the approved estate concept. No live game data is required."""

import argparse
import hashlib
import importlib.util
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[2]
SOURCE = (
    GAME.parents[1]
    / ".lore/work/games/company-of-unlikely-heroes/art/concepts/tragedy-estate/tragedy-estate.png"
)
SOURCE_SHA = "34d2b832a33963b9bf4af250b02f0d781386f1d033eaab71c01c8fe9c2e59955"
spec = importlib.util.spec_from_file_location(
    "field", GAME / "assets-source/storybook-field/register.py"
)
f = importlib.util.module_from_spec(spec)
spec.loader.exec_module(f)
GROUND = Path("assets/boards/tragedy_estate.png")
SURROUND = Path("assets/storybook-surrounds/tragedy_estate.png")
WAGON = Path("assets/underneath-tactical/tragedy-estate/wagon.png")
OUTPUTS = (GROUND, SURROUND, WAGON)
WAGON_CELLS = ((4, 0), (2, 2), (6, 3))  # E1, C3, G4
# Bounds include the contact shadows. Donors were chosen from unoccupied
# nearby courses of paving, using error on a 10px collar outside each box.
REPAIRS = [
    (851, 199, 996, 296, -232, 2),
    (575, 433, 707, 530, 180, 13),
    (1142, 547, 1285, 651, 236, -21),
]


def grid(w, h):
    y, x = np.mgrid[:h, :w].astype(float) + 0.5
    return x, y


def source_xy(x, y):
    # One continuous registration for the entire painting. Keep the native
    # top edge (all slate roofs/windows) without bending their straight runs.
    # Let the wide clear forecourt below the hedge absorb the change in scale.
    join, transition = f.TOP, 130.0
    north_scale, court_scale, offset = 1.54, 1.14, 53.0
    u = np.clip((y - join) / transition, 0, 1)
    delta = (north_scale - court_scale) * join - offset
    correction = (
        delta * (1 - u) ** 2 * (1 + 2 * u)
        + (north_scale - court_scale) * transition * u * (1 - u) ** 2
    )
    sy = np.where(y < join, y * north_scale, y * court_scale + offset + correction)
    # Align the center of the gate to A3; below the playable area retain
    # the bottom edge of the approved planted wall, rather than cropping it.
    sy += (1004.0 - 820 * court_scale - offset) * np.clip(
        (y - f.BOTTOM) / (820 - f.BOTTOM), 0, 1
    ) ** 2
    return 1.19 * x + 5, sy


def repair(src):
    clean = src.copy()
    for left, top, right, bottom, dx, dy in REPAIRS:
        feather = 14
        x0, y0, x1, y1 = (
            left - feather,
            top - feather,
            right + feather,
            bottom + feather,
        )
        x, y = grid(x1 - x0, y1 - y0)
        x += x0
        y += y0
        d = np.maximum.reduce([left - x, x - right, top - y, y - bottom])
        origin = src[y0:y1, x0:x1].astype(float)
        donor = src[y0 + dy : y1 + dy, x0 + dx : x1 + dx].astype(float)
        collar = (d > 1) & (d < 11)
        donor += np.mean(origin[collar] - donor[collar], axis=0)
        amount = f.smooth(1 - d / feather)[..., None]
        clean[y0:y1, x0:x1] = f.round8(origin * (1 - amount) + donor * amount)
    return clean


# The west wagon has a crisp chest latch, folded sack, two near wheels and
# an unobstructed shaft. Trace in 3x inspection coordinates relative to the
# native crop (548,416)..(723,551). Do not bring a rectangle of paving along.
OUTLINE = """M 123,136 L 145,119 154,101 178,88 189,75 198,74 239,85
  258,84 Q 286,70 298,91 L 306,107 324,115 342,114 352,121 393,126
  Q 409,126 410,137 L 406,179 Q 433,209 418,242 L 435,252 Q 444,255 439,273
  Q 434,285 425,277 L 419,264 395,257 372,249 343,258
  C 354,284 333,316 310,315 C 277,319 250,294 250,262 Q 250,245 258,231
  L 232,227 227,234 209,231 C 214,252 199,282 177,284
  C 151,288 120,267 114,243 Q 108,218 124,199 L 127,195 121,143 Z"""


def cut_wagon(src):
    native = src[416:551, 548:723]
    raw = f.magick(
        "-size",
        "525x405",
        "xc:black",
        "-fill",
        "white",
        "-stroke",
        "none",
        "-draw",
        f"path '{OUTLINE}'",
        "-filter",
        "box",
        "-resize",
        "175x135!",
        "-depth",
        "8",
        "gray:-",
    )
    body = np.frombuffer(raw, np.uint8).reshape(135, 175) / 255.0
    x, y = grid(175, 135)
    # Recover the native shadow from the loss of luminance at the wheels.
    # A soft envelope excludes unrelated dark grout. Only the shadow density
    # travels with the wagon, not the source pavement seen through it.
    luma = native @ [0.24, 0.62, 0.14]
    envelope = f.smooth((1.06 - ((x - 93) / 66) ** 2 - ((y - 87) / 25) ** 2) / 0.42)
    shadow = np.clip((182 - luma - 8) / 142, 0, 0.66) * envelope
    alpha = body + (1 - body) * shadow
    # Resample premultiplied pigment, then deliver straight RGBA to Godot.
    pigment = body[..., None] * native + ((1 - body) * shadow)[..., None] * np.array(
        [60, 45, 33]
    )
    x, y = grid(288, 240)
    sx = 638 - 548 + (x / 3 - 48) * 1.51
    sy = 505 - 416 + (y / 3 - 55) * 1.51
    a = f.sample(alpha[..., None], sx, sy)
    rgb = f.sample(pigment, sx, sy) / np.maximum(a, 1e-8)
    return f.round8(np.dstack([rgb, 255 * a]))


def reflect(p, lo, hi):
    # Extend ONLY the unused margin of the ground using adjacent open paving;
    # the surround, not this underlayer, owns all houses, posts and planting.
    width = hi - lo
    return lo + width - np.abs((p - lo) % (2 * width) - width)


def save(path, image):
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, n = image.shape
    mode = {3: "rgb", 4: "rgba"}[n]
    f.magick(
        "-size",
        f"{w}x{h}",
        "-depth",
        "8",
        mode + ":-",
        "-set",
        "colorspace",
        "sRGB",
        "-define",
        "png:exclude-chunks=date,time",
        f"PNG{8 * n}:{path}",
        data=image.tobytes(),
    )
    if not np.array_equal(f.decode(path, mode), image):
        raise ValueError(f"PNG round-trip mismatch: {path}")


def build(out):
    src = f.decode(SOURCE, "rgb")
    clean = repair(src)
    x, y = grid(1536, 1024)
    inv = np.linalg.inv([[184, -28], [18, 146]])
    col = inv[0, 0] * (x - 272) + inv[0, 1] * (y - 176)
    row = inv[1, 0] * (x - 272) + inv[1, 1] * (y - 176)
    px = f.LEFT + (col + 0.5) * f.CELL_W
    py = f.TOP + (row + 0.5) * f.CELL_H
    sx, sy = source_xy(
        reflect(px, f.LEFT - 2, f.RIGHT + 2), reflect(py, f.TOP - 2, f.BOTTOM + 2)
    )
    save(out / GROUND, f.round8(f.sample(clean, sx, sy)))
    px, py = f.X, f.Y
    sx, sy = source_xy(px, py)
    dist = np.maximum.reduce([f.LEFT - px, px - f.RIGHT, f.TOP - py, py - f.BOTTOM])
    # Only soften outward; the full live opening is alpha zero. The same
    # registration on both sides aligns the courses behind the narrow join.
    alpha = f.round8(255 * f.smooth(dist / 3))
    surround = f.round8(np.dstack([f.sample(clean, sx, sy), alpha]))
    surround[alpha == 0, :3] = 0
    save(out / SURROUND, surround)
    save(out / WAGON, cut_wagon(src))


def proof(out, dest):
    c = (f.X - f.LEFT) / f.CELL_W
    r = (f.Y - f.TOP) / f.CELL_H
    inside = (c >= 0) & (c < 7) & (r >= 0) & (r < 5)
    ground = f.decode(out / GROUND, "rgb")
    s = f.decode(out / SURROUND, "rgba")
    wagon = f.decode(out / WAGON, "rgba")
    assert ground.shape == (1024, 1536, 3) and s.shape == (820, 1280, 4)
    assert not np.any(s[inside, 3]) and np.max(s[..., 3]) == 255
    assert wagon.shape == (240, 288, 4) and wagon[..., 3].max() == 255
    assert not (wagon[[0, -1], :, 3].any() or wagon[:, [0, -1], 3].any())
    paint = f.sample(
        ground,
        272 + 184 * (c - 0.5) - 28 * (r - 0.5),
        176 + 18 * (c - 0.5) + 146 * (r - 0.5),
    )
    a = s[..., 3:] / 255.0
    paint = f.round8(paint * (1 - a) + s[..., :3] * a)
    save(dest / "empty-court.png", paint)
    for col, row in WAGON_CELLS:
        cell = (c >= col) & (c < col + 1) & (r >= row) & (r < row + 1)
        obj = f.sample(wagon, (c[cell] - col) * 288, (r[cell] - row) * 240)
        a = obj[:, 3:] / 255.0
        paint[cell] = f.round8(paint[cell] * (1 - a) + obj[:, :3] * a)
    save(dest / "assembled-standard.png", paint)
    lines = inside & (
        (np.abs(c - np.rint(c)) * f.CELL_W < 1)
        | (np.abs(r - np.rint(r)) * f.CELL_H < 1)
    )
    opacity = lines[..., None] * 0.55
    save(
        dest / "contacts-standard.png",
        f.round8(paint * (1 - opacity) + [56, 44, 33] * opacity),
    )
    for family in ("assembled", "contacts"):
        f.magick(
            dest / (family + "-standard.png"),
            "-resize",
            "768x492!",
            "-define",
            "png:exclude-chunks=date,time",
            dest / (family + "-compact.png"),
        )


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--output", type=Path, help="new game-relative export directory")
    mode.add_argument("--verify", action="store_true", help="verify installed PNGs")
    parser.add_argument(
        "--proof", type=Path, help="optional disposable offline evidence"
    )
    args = parser.parse_args()
    if sha(SOURCE) != SOURCE_SHA:
        raise ValueError("Source is not the approved concept")
    out = GAME if args.verify else args.output.resolve()
    if not args.verify:
        out.mkdir(parents=True, exist_ok=False)
        build(out)
    inventory = dict(
        line.split("  ")[::-1]
        for line in (HERE / "outputs.sha256").read_text().splitlines()
    )
    for path in OUTPUTS:
        if sha(out / path) != inventory[str(path)]:
            raise ValueError(f"Hash mismatch: {path}")
        print("PASS", path, inventory[str(path)])
    if args.proof:
        proof(out, args.proof)
