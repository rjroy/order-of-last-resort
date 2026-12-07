"""Register the approved market painting into independent gridless layers."""

import argparse
import hashlib
import importlib.util
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
GAME = (
    next(p for p in HERE.parents if (p / "games/company-of-unlikely-heroes").is_dir())
    / "games/company-of-unlikely-heroes"
)
ROOT = GAME.parents[1]
SOURCE = (
    ROOT
    / ".lore/work/games/company-of-unlikely-heroes/art/concepts/powder-market/powder-market-connected-shops.png"
)
SOURCE_HASH = "a55c08a72e3bd27409a3b59fb8d0d2f3f0e1f2284b92f99d7e205bb228b2ddbf"
spec = importlib.util.spec_from_file_location(
    "field", GAME / "assets-source/storybook-field/register.py"
)
f = importlib.util.module_from_spec(spec)
spec.loader.exec_module(f)
GROUND = Path("assets/boards/powder_market.png")
SURROUND = Path("assets/storybook-surrounds/powder_market.png")
TAC = Path("assets/underneath-tactical/powder-market")
# Each item is (name, first column, row, width in cells).
SHOPS = [("north-shop", 5, 0, 2), ("south-shop", 5, 4, 2)]
SILL = "exit-sill"
PLACEMENTS = SHOPS + [(SILL, 6, row, 1) for row in (1, 2, 3)]


def grid(h, w):
    y, x = np.mgrid[:h, :w].astype(float) + 0.5
    return x, y


def source_xy(x, y):
    # Registration landmarks are pixel EDGES in reference-page coordinates.
    # Both sides of an architectural join use precisely this lookup,
    # including the roof and return walls outside the grid.
    def curve(t, xs, ys, slopes):
        # Monotone cubic Hermite segments; painting features cross the
        # registration landmarks without breaking their roof or paving lines.
        xs, ys, ms = map(np.asarray, (xs, ys, slopes))
        i = np.searchsorted(xs, t).clip(1, len(xs) - 1) - 1
        d = xs[i + 1] - xs[i]
        u = ((t - xs[i]) / d).clip(0, 1)
        return (
            ((2 * u - 3) * u * u + 1) * ys[i]
            + ((u - 2) * u + 1) * u * d * ms[i]
            + (3 - 2 * u) * u * u * ys[i + 1]
            + (u - 1) * u * u * d * ms[i + 1]
        )

    sx = curve(
        x,
        [0, 790, 873, 1030, 1280],
        [0, 810, 953, 1275, 1567],
        [1, 1.48, 1.98, 1.85, 0.94],
    )
    north = curve(y, [0, f.TOP + f.CELL_H, 820], [0, 329, 1004], [1.1, 1.65, 1.06])
    # The lower frontage straddles the south edge. Give the window, awning,
    # doorway and front masonry their native pitch; put the return to work
    # outside the grid rather than pressing the entire roof into one row.
    south_x = curve(
        x,
        [0, 794, 902, 1092, 1280],
        [0, 760, 953, 1275, 1567],
        [1, 1.42, 1.64, 1.76, 1.20],
    )
    base = 659.3 + 0.108 * (south_x - 985)
    fac_scale = 1.92
    raw = 845 + (y - base) * fac_scale
    # A single oblique projection of the *whole* lower shop. No separate
    # compression of the roof courses or doorway at the G4 boundary.
    sy_low = raw
    sy_at_rim = 845 + (f.BOTTOM - base) * fac_scale
    u = np.clip((y - f.BOTTOM) / (820 - f.BOTTOM), 0, 1)
    remain = np.maximum(1004 - sy_at_rim, 1)
    decay = np.clip(fac_scale * (820 - f.BOTTOM) / remain - 1, 0, 3.5)
    progress = (1 - np.exp(-decay * u)) / np.maximum(1 - np.exp(-decay), 1e-6)
    south = np.where(
        y > f.BOTTOM, sy_at_rim + remain * np.where(decay > 1e-5, progress, u), sy_low
    )
    sx = np.where(y < 400, sx, south_x)
    sy = np.where(y < 400, north, south)
    return sx, sy


def pigment_mask(points, blur, stroke=0):
    points = " ".join(f"{x},{y}" for x, y in points)
    raw = f.magick(
        "-size",
        "1567x1004",
        "xc:black",
        "-fill",
        "white",
        "-stroke",
        "white",
        "-strokewidth",
        str(stroke),
        "-draw",
        "polygon " + points,
        "-blur",
        f"0x{blur}",
        "-depth",
        "8",
        "gray:-",
    )
    return np.frombuffer(raw, np.uint8).reshape(1004, 1567, 1)


def mix(a, b, t):
    return f.round8(a * (1 - t) + b * t)


def inputs():
    src = f.decode(SOURCE, "rgb")
    # Masks include a little of the painted contact shadow. Only the parts
    # intersecting the two strip rectangles become on-board tactical pixels.
    north = pigment_mask(
        [
            (935, 145),
            (1145, 32),
            (1165, -5),
            (1568, -5),
            (1568, 135),
            (1310, 303),
            (1277, 320),
            (960, 305),
            (958, 177),
            (936, 169),
        ],
        2.6,
    )
    south = pigment_mask(
        [
            (946, 697),
            (1038, 645),
            (1095, 635),
            (1250, 606),
            (1355, 578),
            (1500, 539),
            (1568, 526),
            (1568, 1005),
            (1335, 1005),
            (1324, 917),
            (1270, 872),
            (962, 855),
            (963, 730),
            (946, 724),
        ],
        2.6,
    )
    sill_masks = []
    for sy in (352, 467, 590):
        sill_masks.append(
            pigment_mask(
                [
                    (1254, sy - 6),
                    (1259, sy - 9),
                    (1296, sy - 9),
                    (1302, sy - 5),
                    (1302, sy + 7),
                    (1298, sy + 10),
                    (1254, sy + 10),
                ],
                1.3,
            )
        )
    x, y = grid(1004, 1567)
    # Duplicate only nearby paving to underpaint the masked areas. The
    # intact square is not a procedural texture or a tiled replacement.
    east = np.maximum(north, south)
    raw = f.magick(
        "-size",
        "1567x1004",
        "-depth",
        "8",
        "gray:-",
        "-morphology",
        "Dilate",
        "Disk:30",
        "-blur",
        "0x11",
        "-depth",
        "8",
        "gray:-",
        data=east.tobytes(),
    )
    fill = np.maximum(east, np.frombuffer(raw, np.uint8).reshape(east.shape)) / 255.0
    donor_x = 909 - np.abs((x - 438) - 909)
    donor_y = y + 80 * f.smooth((620 - donor_x) / 170) * f.smooth((150 - y) / 150)
    pavement = mix(src, f.sample(src, donor_x, donor_y), fill)
    for m in sill_masks:
        raw = f.magick(
            "-size",
            "1567x1004",
            "-depth",
            "8",
            "gray:-",
            "-morphology",
            "Dilate",
            "Disk:8",
            "-blur",
            "0x3",
            "-depth",
            "8",
            "gray:-",
            data=m.tobytes(),
        )
        halo = np.maximum(m, np.frombuffer(raw, np.uint8).reshape(m.shape)) / 255.0
        pavement = mix(pavement, f.sample(src, x - 66, y), halo)
    # Quiet the unplayed west/top and foreground margins of the *ground*
    # plate, behind the opaque buildings and cast shadows of the surround.
    exterior = pigment_mask(
        [(-2, -2), (685, -2), (660, 30), (410, 85), (255, 148), (247, 225), (-2, 360)],
        8,
    )
    corner = pigment_mask([(-2, 871), (100, 889), (320, 1005), (-2, 1005)], 8)
    pavement = mix(
        pavement,
        f.sample(src, 510 + x * 0.5, 225 + y * 0.53),
        np.maximum(exterior, corner) / 255.0,
    )
    return src, pavement, (north, south), sill_masks[-1], np.maximum(exterior, corner)


def write(path, image):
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
        f"PNG{n * 8}:{path}",
        data=image.tobytes(),
    )
    if not np.array_equal(f.decode(path, mode), image):
        raise ValueError(f"PNG roundtrip: {path}")


def build(out):
    src, pavement, masks, sill_mask, arch = inputs()
    x, y = grid(1024, 1536)
    inv = np.linalg.inv([[184, -28], [18, 146]])
    col = inv[0, 0] * (x - 272) + inv[0, 1] * (y - 176)
    row = inv[1, 0] * (x - 272) + inv[1, 1] * (y - 176)

    def base_xy(px, py):
        # Only the western masonry needs an inset from the A1 corner.
        return px * 1567 / 1280 + 46 * np.exp(
            -(((px - f.LEFT) / 185) ** 2)
        ), py * 1004 / 820

    bx, by = base_xy(f.LEFT + (col + 0.5) * f.CELL_W, f.TOP + (row + 0.5) * f.CELL_H)
    write(out / GROUND, f.round8(f.sample(pavement, bx, by)))
    x, y = f.X, f.Y
    bx, by = base_xy(x, y)
    sx, sy = source_xy(x, y)
    sw = (
        np.maximum(
            f.sample(masks[0], sx, sy) * (y < 400)[..., None],
            f.sample(masks[1], sx, sy) * (y >= 400)[..., None],
        )
        / 255.0
    )
    # Retain the west/background edge of the concept, not the hidden quiet
    # underpaint. Reassemble east architecture on independently registered
    # floor pigment; do not drag or squeeze the cobbles to fit the shops.
    west = f.sample(arch, bx, by) / 255.0
    background = mix(f.sample(pavement, bx, by), f.sample(src, bx, by), west)
    surround = mix(background, f.sample(src, sx, sy), sw)
    dist = np.maximum.reduce([f.LEFT - x, x - f.RIGHT, f.TOP - y, y - f.BOTTOM])
    alpha = (
        (dist > 0) * np.maximum(f.smooth(dist / 15), np.maximum(sw, west)[..., 0]) * 255
    )
    write(out / SURROUND, f.round8(np.dstack([surround, alpha])))

    def write_layer(name, rgb, alpha):
        rgba = f.round8(np.dstack([rgb, alpha]))
        rgba[rgba[..., 3] == 0, :3] = 0
        write(out / TAC / (name + ".png"), rgba)

    for (name, c, r, w), mask in zip(SHOPS, masks, strict=True):
        x, y = grid(240, 288 * w)
        sx, sy = source_xy(
            f.LEFT + (c + x / 288) * f.CELL_W, f.TOP + (r + y / 240) * f.CELL_H
        )
        write_layer(name, f.sample(src, sx, sy), f.sample(mask, sx, sy)[..., 0])

    # All three painted marks are removed from the ground in inputs(). Only
    # the higher-contrast G4 crop is exported, once, for all three exits.
    x, y = grid(240, 288)
    sx = 1278 + (x / 3 - 56) * 1.22
    sy = 590 + (y / 3 - 52) * 1.25
    rgb = (f.sample(src, sx, sy) - [183, 139, 98]) * 1.23 + [188, 143, 100]
    write_layer(SILL, rgb, f.sample(sill_mask, sx, sy)[..., 0])


def proof(out, dest):
    # Re-open actual packaged PNGs and apply the declared draw rectangles.
    x, y = f.X, f.Y
    c, r = (x - f.LEFT) / f.CELL_W, (y - f.TOP) / f.CELL_H
    inside = (c >= 0) & (c < 7) & (r >= 0) & (r < 5)
    plate = f.decode(out / GROUND, "rgb")
    paint = f.sample(
        plate,
        272 + 184 * (c - 0.5) - 28 * (r - 0.5),
        176 + 18 * (c - 0.5) + 146 * (r - 0.5),
    )
    surround = f.decode(out / SURROUND, "rgba")
    assert not surround[inside, 3].any() and surround[..., 3].max() == 255
    paint = mix(paint, surround[..., :3], surround[..., 3:] / 255.0)
    layers = {
        name: f.decode(out / TAC / (name + ".png"), "rgba")
        for name in {item[0] for item in PLACEMENTS}
    }
    for name, col, row, w in PLACEMENTS:
        image = layers[name]
        assert (
            image.shape == (240, 288 * w, 4)
            and image[..., 3].min() == 0
            and image[..., 3].max() == 255
        )
        clip = (c >= col) & (c < col + w) & (r >= row) & (r < row + 1)
        s = f.sample(image, (c[clip] - col) * 288, (r[clip] - row) * 240)
        paint[clip] = mix(paint[clip], s[:, :3], s[:, 3:] / 255.0)
    dest.mkdir(parents=True, exist_ok=True)
    write(dest / "assembled-standard.png", paint)
    f.magick(
        dest / "assembled-standard.png",
        "-resize",
        "768x492!",
        "-define",
        "png:exclude-chunks=date,time",
        dest / "assembled-compact.png",
    )
    gridline = inside & (
        (np.abs(c - np.rint(c)) * f.CELL_W < 0.8)
        | (np.abs(r - np.rint(r)) * f.CELL_H < 0.8)
    )
    write(
        dest / "contacts-standard.png",
        mix(paint, np.array([56, 44, 33]), gridline[..., None] * 0.55),
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "--output", type=Path, help="build into a NEW game-relative output tree"
    )
    mode.add_argument(
        "--verify", action="store_true", help="verify runtime sha256 inventory"
    )
    parser.add_argument(
        "--proof", type=Path, help="optional disposable offline composites"
    )
    args = parser.parse_args()
    out = GAME if args.verify else args.output.resolve()
    if hashlib.sha256(SOURCE.read_bytes()).hexdigest() != SOURCE_HASH:
        raise ValueError("Approved connected-shop source changed")
    if not args.verify:
        out.mkdir(parents=True, exist_ok=False)
        build(out)
    for line in (HERE / "outputs.sha256").read_text().splitlines():
        expected, path = line.split("  ")
        if hashlib.sha256((out / path).read_bytes()).hexdigest() != expected:
            raise ValueError(f"Runtime hash mismatch: {path}")
    print("Verified source and five runtime PNG hashes.")
    if args.proof:
        proof(out, args.proof)
