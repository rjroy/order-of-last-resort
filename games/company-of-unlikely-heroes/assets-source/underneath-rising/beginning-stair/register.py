"""Rebuild the approved fixed hillside terrain and its independent surround."""
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np


PACKAGE = Path(__file__).resolve().parent
GAME = PACKAGE.parents[2]
FIELD_PATH = GAME / "assets-source/storybook-field/register.py"
APERTURE_REFERENCE = GAME / "assets/storybook-surrounds/dragon_empty_mountain_board.png"
spec = importlib.util.spec_from_file_location("field_registration", FIELD_PATH)
field = importlib.util.module_from_spec(spec)
spec.loader.exec_module(field)

# Frozen from the reviewed Line registration and twelve-cell hillside layout.
# No gameplay JSON, cast data, environment, or review capture is a build input.
origin, dc, dr = [np.asarray(v) for v in ((272, 176), (184, 18), (-28, 146))]
inverse = np.linalg.inv(np.column_stack((dc, dr)))
x, y = field.X, field.Y
col = (x - field.LEFT) / field.CELL_W - .5
row = (y - field.TOP) / field.CELL_H - .5
inside = (field.LEFT <= x) & (x < field.RIGHT) & (field.TOP <= y) & (y < field.BOTTOM)
hillside = {(c, r) for c in range(3) for r in (0, 1, 3, 4)}


def cellmask(cells):
    return np.logical_or.reduce([(c - .5 <= col) & (col < c + .5) &
                                 (r - .5 <= row) & (row < r + .5) for c, r in cells])


def map_ground(terrain):
    return field.sample(terrain, origin[0] + dc[0] * col + dr[0] * row,
                        origin[1] + dc[1] * col + dr[1] * row)


def blend(background, foreground, factor):
    a = factor[..., None]
    return field.round8((1 - a) * background + a * foreground)


def encode_size(path, image):
    h, w, channels = image.shape
    mode = {3: "rgb", 4: "rgba"}[channels]
    field.magick("-size", f"{w}x{h}", "-depth", "8", f"{mode}:-",
                 "-set", "colorspace", "sRGB", "-define", "png:exclude-chunks=date,time",
                 f"PNG{channels * 8}:{path}", data=image.tobytes())
    if not np.array_equal(field.decode(path, mode), image):
        raise ValueError(f"PNG round-trip differs: {path}")


def native_sample(site, px, py, adjust):
    h, w = site.shape[:2]
    if adjust:
        # Tighten only the mouth corner to clear A3 and the aperture feather.
        px = px + 92 * field.smooth((px - 3) / 147) * field.smooth((390 - px) / 240) * (
            1 - field.smooth((np.abs(py - 390) - 118) / 80))
    return field.sample(site, px * w / field.WIDTH, py * h / field.HEIGHT)


def terrain_banks(native, site):
    sy, sx = np.mgrid[:native.shape[0], :native.shape[1]].astype(float) + .5
    px, py = sx - origin[0], sy - origin[1]
    u = inverse[0, 0] * px + inverse[0, 1] * py
    v = inverse[1, 0] * px + inverse[1, 1] * py
    page_x = field.LEFT + (u + .5) * field.CELL_W
    page_y = field.TOP + (v + .5) * field.CELL_H
    east = field.LEFT + 3 * field.CELL_W
    north_toe = field.TOP + 2 * field.CELL_H
    south_toe = field.TOP + 3 * field.CELL_H
    trim = 10 + 8 * np.sin(page_y / 31) + 4 * np.cos(page_y / 13)
    distance = np.minimum(east - page_x - trim,
                          np.maximum(north_toe - page_y, page_y - south_toe))
    # The 3 px inset protects the adjacent cell during bilinear sampling.
    factor = field.smooth((distance - 3) / 26)
    sampled = native_sample(site, page_x, page_y, True)
    # Only known flat clearing pigment is sampled for the walkable east.
    trail_x = 796 + (page_x - east) * ((field.RIGHT - 796) / (field.RIGHT - east))
    trail_x = trail_x.clip(705, field.WIDTH)
    trail_y = page_y.clip(96, 725)
    authored_gravel = native_sample(site, trail_x, trail_y, False)
    keep = .78 * field.smooth((page_x - 467) / 170)
    walking = blend(native, authored_gravel, keep)
    return blend(walking, sampled, factor), walking


def build(ground_dest, surround_dest):
    source = PACKAGE / "native/site.png"
    native = field.decode(PACKAGE / "native/ground.png", "rgb")
    site = field.decode(source, "rgb")
    terrain, walking = terrain_banks(native, site)
    encode_size(ground_dest, terrain)
    a, b = map_ground(walking), map_ground(terrain)
    changed = (field.round8(a) != field.round8(b)).any(axis=-1)
    if not changed.any() or np.any(changed & inside & ~cellmask(hillside)):
        raise ValueError("Bank contribution must remain inside the twelve hillside cells")
    for cell in hillside:
        mask = cellmask({cell})
        if (mask & changed).sum() / mask.sum() <= .65:
            raise ValueError(f"Bank coverage too small in {cell}")

    with TemporaryDirectory(dir=surround_dest.parent) as scratch:
        rgba, aperture = field.register_surround(source, Path(scratch) / "baseline.png")
    if not np.array_equal(aperture, inside):
        raise ValueError("Aperture disagrees with board registration")
    rgba = rgba.copy()
    rgba[..., :3] = field.round8(native_sample(site, x, y, True))
    d = np.hypot(np.maximum(np.maximum(field.LEFT - x, x - field.RIGHT), 0),
                 np.maximum(np.maximum(field.TOP - y, y - field.BOTTOM), 0)) / 54
    amount = np.where(inside, 0, 1 - field.smooth(d))
    rgba[..., :3] = blend(rgba[..., :3], b, amount)
    encode_size(surround_dest, rgba)
