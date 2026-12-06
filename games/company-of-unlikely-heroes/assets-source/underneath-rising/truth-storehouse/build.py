"""Register the approved indoor records room and its one reusable bookcase."""

import argparse
import importlib.util
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[2]
# Reuse the checked PNG writer, Line reflection, pixel-center sampler, and
# aperture constants. No estate artwork, runtime data or proofs are inputs.
spec = importlib.util.spec_from_file_location(
    "estate_tools", HERE.parent / "tragedy-estate/build.py"
)
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)
f = base.f
SOURCE = (
    GAME.parents[1]
    / ".lore/work/games/company-of-unlikely-heroes/art/concepts/truth-records-room/truth-records-room.png"
)
SOURCE_SHA = "cf810678dcb798544b080dd845961f8711fb2012562b1741fb09a35557e79bba"
SURROUND_SOURCE = SOURCE.with_name("truth-records-room-south-cutaway.png")
SURROUND_SHA = "a51a6d707980a09d098147752a1deb228c33af78b266e7792786b0ad9cc5488b"
GROUND = Path("assets/boards/truth_storehouse.png")
SURROUND = Path("assets/storybook-surrounds/truth_storehouse.png")
CASE = Path("assets/underneath-tactical/truth-storehouse/bookcase.png")
OUTPUTS = (GROUND, SURROUND, CASE)


def cubic(t, knots, values, slopes):
    k, v, m = map(np.asarray, (knots, values, slopes))
    i = np.searchsorted(k, t).clip(1, len(k) - 1) - 1
    width = k[i + 1] - k[i]
    u = np.clip((t - k[i]) / width, 0, 1)
    return (
        (2 * u**3 - 3 * u**2 + 1) * v[i]
        + (u**3 - 2 * u**2 + u) * width * m[i]
        + (-2 * u**3 + 3 * u**2) * v[i + 1]
        + (u**3 - u**2) * width * m[i + 1]
    )


def source_xy(x, y):
    # The aperture is just inside all four wall feet. Bend neither the
    # vertical side walls nor the horizontal window, shelf and beam courses.
    sx = cubic(
        x, [0, f.LEFT, f.RIGHT, 1280], [0, 175, 1392, 1566], [0.95, 1.17, 1.17, 0.95]
    )
    sy = cubic(
        y,
        [0, f.TOP, f.TOP + 2.5 * f.CELL_H, f.TOP + 4.5 * f.CELL_H, f.BOTTOM, 820],
        [0, 186, 538, 788, 868, 1005],
        [1.4, 1.40, 1.20, 1.32, 1.25, 0.79],
    )
    return sx, sy


def bare_floor(src):
    # The five cases cast a shared band of shadow. Lift the entire band,
    # including the spaces between the cases, rather than leaving five feet.
    floor = src.copy()
    x0, x1, y0, y1 = 342, 1226, 270, 504
    x, y = base.grid(x1 - x0, y1 - y0)
    x += x0
    y += y0
    donor = f.sample(src, x - 67, 503 + (y - 288) * 1.045)
    orig = src[y0:y1, x0:x1].astype(float)
    # Match the intact light on each side of the band and interpolate it.
    delta = orig - donor
    low = delta[:21].mean(axis=(0, 1))
    high = delta[-21:].mean(axis=(0, 1))
    u = np.clip((y - y0) / (y1 - y0), 0, 1)[..., None]
    donor += low * (1 - u) + high * u
    d = np.maximum.reduce([370 - x, x - 1198, 299 - y, y - 473])
    a = f.smooth(1 - d / 24)[..., None]
    floor[y0:y1, x0:x1] = f.round8(orig * (1 - a) + donor * a)
    return floor


def bookcase(src):
    # Third case, 170x172 native crop at (700,294). The contour follows the
    # projecting top, stiles, lower rail and both feet around the toe space.
    crop = src[294:466, 700:870]
    x, y = base.grid(170, 172)
    path = "M 34,54 Q 34,50 40,50 L 454,50 Q 460,49 462,57 L 470,136 469,154 464,161 461,162 462,388 466,396 466,419 463,423 463,450 459,453 422,453 418,449 418,422 75,422 73,449 69,453 31,453 29,449 30,420 27,419 26,398 30,389 31,161 26,159 24,151 24,134 Z"
    raw = f.magick(
        "-size",
        "510x516",
        "xc:black",
        "-fill",
        "white",
        "-stroke",
        "none",
        "-draw",
        f"path '{path}'",
        "-filter",
        "box",
        "-resize",
        "170x172!",
        "-depth",
        "8",
        "gray:-",
    )
    body = np.frombuffer(raw, np.uint8).reshape(172, 170) / 255.0
    spread = (
        f.smooth((163 - y) / 12)
        * f.smooth((y - 137) / 4)
        * f.smooth((x - 5) / 11)
        * f.smooth((164 - x) / 11)
    )
    shadow = np.clip((118 - crop @ [0.24, 0.62, 0.14]) / 95, 0, 0.60) * spread
    a = body + (1 - body) * shadow
    pigment = crop * body[..., None] + ((1 - body) * shadow)[..., None] * [42, 32, 25]
    x, y = base.grid(288, 240)
    sx = 82 + (x / 3 - 48) * 1.88
    sy = 150 + (y / 3 - 73) * 1.88
    alpha = f.sample(a[..., None], sx, sy)
    rgb = f.sample(pigment, sx, sy) / np.maximum(alpha, 1e-8)
    return f.round8(np.dstack([rgb, alpha * 255]))


def build(out):
    src = f.decode(SOURCE, "rgb")
    floor = bare_floor(src)
    x, y = base.grid(1536, 1024)
    inv = np.linalg.inv([[184, -28], [18, 146]])
    c = inv[0, 0] * (x - 272) + inv[0, 1] * (y - 176)
    r = inv[1, 0] * (x - 272) + inv[1, 1] * (y - 176)
    px = f.LEFT + (c + 0.5) * f.CELL_W
    py = f.TOP + (r + 0.5) * f.CELL_H
    sx, sy = source_xy(
        base.reflect(px, f.LEFT - 2, f.RIGHT + 2),
        base.reflect(py, f.TOP - 2, f.BOTTOM + 2),
    )
    base.save(out / GROUND, f.round8(f.sample(floor, sx, sy)))
    room = f.decode(SURROUND_SOURCE, "rgb")
    px, py = f.X, f.Y
    sx, sy = source_xy(px, py)
    # Align the repaint's two timber bays with the outer columns. Remap
    # only the south beam and its immediately adjacent pigment, outside
    # the grid. Keep the corner posts fixed and the beam uninterrupted.
    beam_x = np.interp(
        sx,
        [0, 165, 186, 320, 1247, 1381, 1400, 1566],
        [0, 165, 272, 447, 1121, 1295, 1400, 1566],
    )
    beam = f.smooth((sy - 868) / 15) * (1 - f.smooth((sy - 925) / 32))
    base_rgb = f.sample(room, sx, sy)
    beam_rgb = f.sample(room, beam_x, sy)
    rgb = base_rgb + (beam_rgb - base_rgb) * beam[..., None]
    d = np.maximum.reduce([f.LEFT - px, px - f.RIGHT, f.TOP - py, py - f.BOTTOM])
    a = f.round8(255 * f.smooth(d / 3))
    surround = f.round8(np.dstack([rgb, a]))
    surround[a == 0, :3] = 0
    base.save(out / SURROUND, surround)
    base.save(out / CASE, bookcase(src))


def proof(out, dest):
    c = (f.X - f.LEFT) / f.CELL_W
    r = (f.Y - f.TOP) / f.CELL_H
    inside = (c >= 0) & (c < 7) & (r >= 0) & (r < 5)
    s = f.decode(out / SURROUND, "rgba")
    g = f.decode(out / GROUND, "rgb")
    case = f.decode(out / CASE, "rgba")
    assert (
        s.shape == (820, 1280, 4) and not s[inside, 3].any() and s[..., 3].max() == 255
    )
    assert g.shape == (1024, 1536, 3) and case.shape == (240, 288, 4)
    assert not case[[0, -1], :, 3].any() and not case[:, [0, -1], 3].any()
    ground = f.sample(
        g,
        272 + 184 * (c - 0.5) - 28 * (r - 0.5),
        176 + 18 * (c - 0.5) + 146 * (r - 0.5),
    )
    a = s[..., 3:] / 255.0
    paint = f.round8(ground * (1 - a) + s[..., :3] * a)
    base.save(dest / "empty-room.png", paint)
    for col in range(1, 6):
        cell = (c >= col) & (c < col + 1) & (r >= 1) & (r < 2)
        obj = f.sample(case, (c[cell] - col) * 288, (r[cell] - 1) * 240)
        a = obj[:, 3:] / 255.0
        paint[cell] = f.round8(paint[cell] * (1 - a) + obj[:, :3] * a)
    base.save(dest / "assembled-standard.png", paint)
    lines = inside & (
        (np.abs(c - np.rint(c)) * f.CELL_W < 1)
        | (np.abs(r - np.rint(r)) * f.CELL_H < 1)
    )
    a = lines[..., None] * 0.55
    base.save(
        dest / "contacts-standard.png", f.round8(paint * (1 - a) + a * [56, 44, 33])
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


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    m = p.add_mutually_exclusive_group(required=True)
    m.add_argument("--output", type=Path, help="new game-relative output tree")
    m.add_argument("--verify", action="store_true")
    p.add_argument("--proof", type=Path, help="optional disposable review directory")
    args = p.parse_args()
    for source, expected in ((SOURCE, SOURCE_SHA), (SURROUND_SOURCE, SURROUND_SHA)):
        if base.sha(source) != expected:
            raise ValueError(f"Approved source hash mismatch: {source}")
    out = GAME if args.verify else args.output.resolve()
    if not args.verify:
        out.mkdir(parents=True, exist_ok=False)
        build(out)
    inventory = dict(
        line.split("  ")[::-1]
        for line in (HERE / "outputs.sha256").read_text().splitlines()
    )
    for path in OUTPUTS:
        if base.sha(out / path) != inventory[str(path)]:
            raise ValueError(f"Hash mismatch: {path}")
        print("PASS", path, inventory[str(path)])
    if args.proof:
        proof(out, args.proof)
