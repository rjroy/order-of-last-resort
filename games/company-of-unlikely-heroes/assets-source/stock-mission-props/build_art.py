"""Extract six tight straight-alpha PNGs from the accepted opaque stock atlas."""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import unittest

import numpy as np

SOURCE = Path(__file__).resolve().parent / "native" / "stock-mission-props-atlas.png"
SOURCE_SHA256 = "953020fa219bddebfea2823c93f00c701c5e700feee167546181c67db02ba9bf"
SOURCE_SIZE = (1536, 1024)
# Atlas regions (x, y, width, height), with untouched matte on each side.
REGIONS = {
    "treasure": (95, 117, 335, 292),
    "ritual": (552, 112, 430, 300),
    "village": (1100, 43, 365, 415),
    "pen-rail-horizontal": (20, 700, 260, 146),
    "pen-rail-side": (328, 655, 160, 205),
    "far-shore": (597, 563, 290, 386),
}
PADDING = 3
ENV = {**os.environ, "MAGICK_THREAD_LIMIT": "1"}


def magick(*args, data=None):
    return subprocess.check_output(["magick", *map(str, args)], input=data, env=ENV)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def edge_coverage(alpha, delta, interior):
    """Use the closest intact pigment to resolve paper-colored edge bleed."""
    radius = 7
    padded = np.pad(interior, radius)
    paint = np.pad(delta, ((radius, radius), (radius, radius), (0, 0)))
    h, w = alpha.shape
    unresolved = (alpha > 0) & ~interior
    offsets = sorted((x*x+y*y, y, x)
                     for y in range(-radius, radius+1) for x in range(-radius, radius+1)
                     if 0 < x*x+y*y <= radius*radius)
    for _, y, x in offsets:
        dy, dx = y+radius, x+radius
        has_neighbor = unresolved & padded[dy:dy+h, dx:dx+w]
        if not np.any(has_neighbor):
            continue
        actual = delta[has_neighbor]
        pigment = paint[dy:dy+h, dx:dx+w][has_neighbor]
        dot = np.sum(actual * pigment, axis=1)
        magnitude = np.linalg.norm(pigment, axis=1)
        # Different hues can be real adjacent strands or paint. Do not treat
        # them as mixtures of the nearest color unless the directions agree.
        similar = (magnitude >= 28) & (dot >= .96*np.linalg.norm(actual, axis=1)*magnitude)
        fitted = np.clip(dot / np.maximum(magnitude*magnitude, 1), 0, 1)
        alpha[has_neighbor] = np.where(similar, np.minimum(alpha[has_neighbor], fitted), alpha[has_neighbor])
        unresolved[has_neighbor] = False
    return alpha


def unmatte(rgb):
    """Use local paper color for exterior coverage, preserving enclosed paint."""
    height, width = rgb.shape[:2]
    outer = np.ones((height, width), dtype=bool)
    outer[6:-6, 6:-6] = False
    color = rgb.astype(float)
    matte = np.median(color[outer], axis=0)
    delta = color - matte
    distance = np.max(np.abs(delta), axis=2)
    # Small variations belong to the paper. Darker/more saturated pixels
    # transition smoothly to full coverage. Flood only the outside of the
    # closed high-confidence contour so pale paint inside remains unchanged.
    ramp = np.clip((distance - 6) / (34 - 6), 0, 1)
    raw_mask = ("-size", f"{width}x{height}", "-depth", "8", "gray:-")
    confident = np.where(distance >= 20, 255, 0).astype(np.uint8)
    contour = magick(*raw_mask, "-morphology", "Close", "Disk:2",
                     "-depth", "8", "gray:-", data=confident.tobytes())
    enclosed = magick(
        *raw_mask,
        "-fill", "white", "-draw", "color 0,0 floodfill", "-negate",
        "-depth", "8", "gray:-", data=contour,
    )
    filled = np.frombuffer(contour, np.uint8) | np.frombuffer(enclosed, np.uint8)
    interior = magick(*raw_mask, "-morphology", "Erode", "Disk:3",
                      "-depth", "8", "gray:-", data=filled.tobytes())
    solid = np.frombuffer(interior, np.uint8).reshape(height, width) == 255
    alpha = ramp * ramp * (3 - 2 * ramp)
    alpha[solid] = 1
    alpha = edge_coverage(alpha, delta, solid)

    # Invert the source-over composite at fractional edge pixels. The lower
    # bound keeps the recovered RGB in gamut rather than clipping to a halo.
    gamut_floor = np.max(np.where(delta >= 0, delta / (255 - matte), -delta / matte), axis=2)
    alpha = np.where(alpha > 0, np.maximum(alpha, gamut_floor), 0)
    # Recover RGB with the final quantized coverage, not a float approximation.
    channels = np.round(alpha * 255).astype(np.uint8)
    coverage = channels[..., None].astype(float) / 255
    paint = np.clip(np.round(matte + delta / np.maximum(coverage, 1 / 255)), 0, 255)
    rgba = np.concatenate((paint.astype(np.uint8), channels[..., None]), axis=2)
    rgba[channels == 0] = 0
    if not np.array_equal(rgba[channels == 255, :3], rgb[channels == 255]):
        raise ValueError("Opaque pigment changed")
    return rgba


def trim(rgba):
    yy, xx = np.nonzero(rgba[:, :, 3])
    if not len(xx):
        raise ValueError("No painted pixels in atlas region")
    left, top, right, bottom = xx.min(), yy.min(), xx.max() + 1, yy.max() + 1
    height, width = rgba.shape[:2]
    if min(left, top, width-right, height-bottom) < PADDING:
        raise ValueError("Artwork touches the region edge")
    cropped = rgba[top-PADDING:bottom+PADDING, left-PADDING:right+PADDING]
    return cropped, (int(left), int(top), int(right), int(bottom))


def build(output):
    if digest(SOURCE) != SOURCE_SHA256:
        raise ValueError("Atlas does not match the approved original")
    width, height = SOURCE_SIZE
    if magick("identify", "-format", "%m %w %h %[opaque]", SOURCE).decode() != f"PNG {width} {height} True":
        raise ValueError("Unexpected atlas mode or geometry")
    atlas = np.frombuffer(magick("-regard-warnings", SOURCE, "-colorspace", "sRGB", "-depth", 8, "rgb:-"),
                          np.uint8).reshape(height, width, 3)
    output.mkdir(exist_ok=False)
    for name, (x, y, width, height) in REGIONS.items():
        body = atlas[y:y+height, x:x+width]
        if body.shape != (height, width, 3):
            raise ValueError(f"Out-of-bounds region: {name}")
        art, (left, top, right, bottom) = trim(unmatte(body))
        alpha = art[:, :, 3]
        if not np.any(alpha == 255) or not np.any((alpha > 0) & (alpha < 255)):
            raise ValueError(f"Missing solid or edge pixels: {name}")
        h, w = artsize = art.shape[:2]
        target = output / f"{name}.png"
        magick("-size", f"{w}x{h}", "-depth", 8, "rgba:-",
               "-strip", "-define", "png:exclude-chunk=date,time", f"PNG32:{target}", data=art.tobytes())
        reopened = magick("-regard-warnings", target, "-depth", 8, "rgba:-")
        if reopened != art.tobytes() or artsize != (bottom-top+2*PADDING, right-left+2*PADDING):
            raise ValueError(f"Reopened PNG differs from extracted pixels: {name}")
        counts = np.bincount(alpha.ravel(), minlength=256)
        print(f"{target.name:25} {w:3}x{h:<3} ink atlas "
              f"({x+left},{y+top})..({x+right},{y+bottom}) "
              f"alpha clear/edge/solid {counts[0]}/{counts[1:255].sum()}/{counts[255]}  {digest(target)}")
    if digest(SOURCE) != SOURCE_SHA256:
        raise ValueError("Atlas changed during extraction")


class ExtractionChecks(unittest.TestCase):
    def test_unmatte_preserves_pale_paint_and_zeros_background(self):
        rgb = np.full((50, 56, 3), (218, 209, 192), dtype=np.uint8)
        rgb[13:37, 18:39] = (100, 70, 45)
        rgb[17:33, 22:35] = (218, 209, 192)
        rgb[20, 26] = (192, 183, 166)
        rgb[12, 22:32] = (202, 193, 176)
        art = unmatte(rgb)
        self.assertEqual(art[0, 0].tolist(), [0, 0, 0, 0])
        self.assertEqual(art[20, 25].tolist(), [218, 209, 192, 255])
        self.assertEqual(art[20, 26].tolist(), [192, 183, 166, 255])
        self.assertEqual(art[17, 19].tolist(), [100, 70, 45, 255])
        self.assertTrue(0 < art[12, 24, 3] < 255)
        matte = rgb[0, 0].astype(float)
        alpha = art[12, 24, 3] / 255
        composite = np.round(alpha * art[12, 24, :3] + (1-alpha) * matte)
        np.testing.assert_array_equal(composite, rgb[12, 24])

    def test_trim_and_reject_clipped_art(self):
        rgba = np.zeros((23, 25, 4), dtype=np.uint8)
        rgba[8:12, 10:18, 3] = 255
        crop, bounds = trim(rgba)
        self.assertEqual(bounds, (10, 8, 18, 12))
        self.assertEqual(crop.shape, (10, 14, 4))
        rgba[0, 0, 3] = 255
        with self.assertRaisesRegex(ValueError, "region edge"):
            trim(rgba)

    def test_closest_similar_pigment_limits_edge_alpha(self):
        alpha = np.zeros((16, 16))
        alpha[8, 7:10] = 1
        delta = np.zeros((16, 16, 3))
        delta[8, 7] = [-40, -50, -60]
        delta[8, 8] = [-80, -100, -120]
        delta[8, 9] = [40, 15, -60]
        inside = np.zeros((16, 16), dtype=bool)
        inside[8, 8] = True
        result = edge_coverage(alpha, delta, inside)
        np.testing.assert_allclose(result[8, 7:10], [.5, 1, 1])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path)
    parser.add_argument("--self-test", action="store_true")
    options = parser.parse_args()
    if options.self_test and options.output is None:
        unittest.main(argv=[__file__])
    elif options.output is not None and not options.self_test:
        build(options.output)
    else:
        parser.error("supply a fresh output path or --self-test")
