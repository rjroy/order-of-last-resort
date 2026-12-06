"""Rebuild the exact approved Noble Villainy art from Ronald's source painting."""

import argparse
from hashlib import sha256
import importlib.util
from pathlib import Path

import numpy as np


HERE = Path(__file__).resolve().parent
SOURCE = HERE / "noble-villainy-ronald-polish.png"
SOURCE_SHA = "565f2a00f00ea44d196cf5d61f6d0c81127ff47def90f9ac884ce5dc8684b19a"
FLOOR = Path("assets/boards/noble_stair.png")
SURROUND = Path("assets/storybook-surrounds/noble_stair.png")
FIELD_HELPER = HERE.parents[1] / "storybook-field/register.py"
spec = importlib.util.spec_from_file_location("field", FIELD_HELPER)
f = importlib.util.module_from_spec(spec)
spec.loader.exec_module(f)

# Measured in the stock 1280 × 820 opening. This is a fit for the layer
# split, not a change to the stock board or a snap of the painted stair.
STANDARD_GRID = (232.923110961914, 148.192306518555, 1047.07690429688, 632.807678222656)
LINE_ORIGIN = np.array([272, 176])
LINE_AXES = np.array([[184, -28], [18, 146]])

# Cut around source pigment. The left edge follows the nearer front house;
# the right edge stops beside the stair.
REAR = [
    (131, 122), (162, 114), (211, 71), (244, 70), (245, 45),
    (272, 45), (272, 79), (349, 114), (358, 111), (358, 84),
    (402, 84), (401, 109), (451, 99), (465, 99), (495, 125),
    (628, 129), (630, 84), (676, 86), (677, 119), (780, 84),
    (795, 87), (953, 186), (947, 204), (936, 296), (947, 359),
    (922, 374), (826, 369), (675, 368), (615, 362), (444, 353),
    (354, 353), (257, 353), (171, 344), (151, 330), (154, 304),
    (150, 275), (150, 242), (148, 190), (143, 149),
]


def sha(path):
    return sha256(path.read_bytes()).hexdigest()


def grids(width, height):
    y, x = np.mgrid[:height, :width].astype(float) + 0.5
    return x, y


def blend(a, b, amount):
    return a + (b - a) * amount[..., None]


def signed_polygon(x, y, corners):
    inside = np.zeros(x.shape, dtype=bool)
    near = np.full(x.shape, np.inf)
    for (a, b), (c, d) in zip(corners, corners[1:] + corners[:1]):
        dx, dy = c - a, d - b
        if b != d:
            inside ^= ((y > b) != (y > d)) & (x < a + (y - b) * dx / dy)
        u = (((x - a) * dx + (y - b) * dy) / (dx * dx + dy * dy)).clip(0, 1)
        near = np.minimum(near, (x - a - u * dx) ** 2 + (y - b - u * dy) ** 2)
    return np.where(inside, 1, -1) * np.sqrt(near)


def clear_footing(source):
    x, y = grids(1568, 1003)
    outline = signed_polygon(x, y, REAR)
    near_house = np.interp(y, [0, 100, 125, 180, 270, 294, 326, 355, 500],
                          [124, 145, 139, 147, 148, 151, 153, 175, 196])
    stair_cheek = np.interp(y, [0, 145, 190, 230, 310, 360, 500],
                           [947, 957, 943, 943, 942, 942, 942])
    erase = (f.smooth((outline + 19) / 16) * f.smooth((x - near_house) / 11)
             * f.smooth((stair_cheek - x) / 12))
    rock = f.sample(source, x * .92 + 41, 9 + np.maximum(y - 47, 0) * .247)
    rock *= np.array([.65, .65, .66])
    floor = f.sample(source, x * .89 + 84, y + 385)
    fill = blend(rock, floor, f.smooth((y - 175) / 61))
    restored = blend(source.astype(float), fill, erase)
    # Move the row as one layer with one scale for both axes.
    sx = 135 + (x - 213) / .72
    sy = 350 + (y - 226) / .72
    distance = signed_polygon(sx, sy, REAR)
    result = f.round8(blend(restored, f.sample(source, sx, sy), f.smooth((distance + 2) / 5)))
    assert np.array_equal(result[:, 960:], source[:, 960:]), "stair or east wing changed"
    assert np.array_equal(result[400:], source[400:]), "foreground changed"
    return result


def painted_frame(source, x, y):
    sx, sy = x * (1568 / 1280), y * (1568 / 1280)
    painting = f.sample(source, sx, sy)
    # The objective uses a separate D3 cue. Replace the source emblem
    # with stone from the same image, without adding a second visual control.
    dist = np.hypot((sx - 784) / 56, (sy - 527) / 30)
    feather = 1 - f.smooth((dist - .72) / .28)
    return blend(painting, f.sample(source, sx - 103, sy + 3), feather)


def line_page(x, y):
    col, row = np.einsum("ij,j...->i...", np.linalg.inv(LINE_AXES),
                         np.stack((x - LINE_ORIGIN[0], y - LINE_ORIGIN[1])))
    return f.LEFT + (col + .5) * f.CELL_W, f.TOP + (row + .5) * f.CELL_H


def png(path, image):
    height, width, channels = image.shape
    mode = {3: "rgb", 4: "rgba"}[channels]
    path.parent.mkdir(parents=True, exist_ok=True)
    f.magick("-size", f"{width}x{height}", "-depth", "8", f"{mode}:-",
             "-set", "colorspace", "sRGB", "-define", "png:exclude-chunks=date,time",
             f"PNG{8 * channels}:{path}", data=image.tobytes())


def build(destination):
    runtime_assets = HERE.parents[2] / "assets"
    if destination.resolve().is_relative_to(runtime_assets):
        raise ValueError("Use a fresh staging path outside the game's assets directory.")
    source = clear_footing(load_source())
    destination.mkdir(parents=True, exist_ok=False)
    l, t, r, b = STANDARD_GRID
    x, y = line_page(*grids(1536, 1024))
    nx = l + (x - f.LEFT) * (r - l) / (f.RIGHT - f.LEFT)
    ny = t + (y - f.TOP) * (b - t) / (f.BOTTOM - f.TOP)
    png(destination / FLOOR, f.round8(painted_frame(source, nx, ny)))

    x, y = grids(1280, 820)
    nx = np.interp(x, [0, f.LEFT, f.RIGHT, 1280], [0, l, r, 1280])
    ny = np.interp(y, [0, f.TOP, f.BOTTOM, 820], [0, t, b, 820])
    dx = np.maximum.reduce([f.LEFT - x, x - f.RIGHT, np.zeros_like(x)])
    dy = np.maximum.reduce([f.TOP - y, y - f.BOTTOM, np.zeros_like(y)])
    alpha = f.round8(255 * f.smooth(np.maximum(dx, dy) / 7))
    png(destination / SURROUND, np.dstack((f.round8(painted_frame(source, nx, ny)), alpha)))


def load_source():
    if sha(SOURCE) != SOURCE_SHA:
        raise ValueError(f"Source hash mismatch: {SOURCE}")
    source = f.decode(SOURCE, "rgb")
    if source.shape != (1003, 1568, 3):
        raise ValueError(f"Wrong source dimensions: {SOURCE}")
    return source


def verify(destination):
    for line in (HERE / "outputs.sha256").read_text().splitlines():
        expected, path = line.split("  ", 1)
        if sha(destination / path) != expected:
            raise ValueError(f"Approved layer hash mismatch: {destination / path}")
    ground = f.decode(destination / FLOOR, "rgb")
    surround = f.decode(destination / SURROUND, "rgba")
    if ground.shape != (1024, 1536, 3) or surround.shape != (820, 1280, 4):
        raise ValueError("Wrong format or dimensions in output")
    x, y = grids(1280, 820)
    mask = (x >= f.LEFT) & (x < f.RIGHT) & (y >= f.TOP) & (y < f.BOTTOM)
    alpha = surround[..., 3]
    if mask.sum() != 491228 or np.any(alpha[mask]) or not np.any((0 < alpha) & (alpha < 255)):
        raise ValueError("Surround aperture or feather failed")
    print(f"Verified both approved layer hashes and the 491,228-pixel transparent aperture: {destination}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_mutually_exclusive_group(required=True)
    commands.add_argument("--output", type=Path, help="build the two layers into a fresh staging directory")
    commands.add_argument("--verify", type=Path, help="check both layer hashes and alpha without writing")
    args = parser.parse_args()
    if args.output:
        build(args.output)
        verify(args.output)
    else:
        load_source()
        verify(args.verify)


if __name__ == "__main__":
    main()
