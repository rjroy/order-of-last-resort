"""Assemble the connected sheep fence from the exact accepted oak rail art."""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import unittest

import numpy as np

PARTS = Path(__file__).resolve().parents[2] / "assets" / "stock-mission-props" / "pen-rail-horizontal.png"
PARTS_SHA256 = "22f641b78aedff22a732ea7a652947a2f84d85fd5b29622aa6877b58b1eb0a86"
DENSITY = 3
OFFSET = (-8, -19)
SIZE = (126, 439)
RAIL = "112x43+67+32"
POST = "39x103+180+5"
EAST = (8, 73, 137, 203, 270, 336, 402)
ENV = {**os.environ, "MAGICK_THREAD_LIMIT": "1"}


def magick(*args, data=None):
    return subprocess.check_output(["magick", *map(str, args)], input=data, env=ENV)


def scaled_rect(x, y, width, height):
    """Round endpoints consistently for adjoining spans."""
    left = round(DENSITY * (x - OFFSET[0]))
    top = round(DENSITY * (y - OFFSET[1]))
    right = round(DENSITY * (x + width - OFFSET[0]))
    bottom = round(DENSITY * (y + height - OFFSET[1]))
    return f"{right-left}x{bottom-top}!", f"+{left}+{top}"


def layer(crop, rect, *effects):
    size, position = scaled_rect(*rect)
    return ("(", PARTS, "-crop", crop, "+repage", *effects, "-filter", "Lanczos",
            "-resize", size, ")", "-geometry", position, "-composite")


def draw():
    """Draw rails first so each shared corner post covers its two joins."""
    w, h = (value * DENSITY for value in SIZE)
    layers = ["-size", f"{w}x{h}", "xc:none"]
    # Facing short runs: two boards with visible front grain. The center
    # stays open west of the east edge; neither short run enters F.
    for y, spans in ((EAST[0], ((10, 96),)), (EAST[-1], ((10, 51), (51, 96)))):
        for left, right in spans:
            layers += layer(RAIL, (left, y - 8, right-left, 5),
                            "-flop", "-modulate", "92,96,100")
            layers += layer(RAIL, (left, y - 15, right-left, 6))
    # Reproject the longitudinal grain along the outer edge. The second
    # board is largely hidden at this angle; a narrow darker edge shows it.
    for index, (above, below) in enumerate(zip(EAST[:-1], EAST[1:], strict=True)):
        flip = ("-flop",) if index % 2 else ()
        layers += layer(RAIL, (94.2, above - 8, 5.8, below-above + 1),
                        *flip, "-rotate", "-90", "+repage", "-modulate", "82,91,100")
        layers += layer(RAIL, (92.4, above - 11, 6.5, below-above + 1),
                        *flip, "-rotate", "-90", "+repage")
    # Three-dimensional-looking caps and posts are reused from the oak
    # original. Each corner has one cap, shared by both of its runs.
    posts = [(96, y) for y in EAST] + [(10, EAST[0]), (10, EAST[-1]), (51, EAST[-1])]
    for index, (x, y) in enumerate(sorted(posts, key=lambda post: post[1])):
        height = (18.5, 19.5, 17.5)[index % 3]
        width = (9, 9.5, 8.5)[index % 3]
        facing = ("-flop",) if index % 3 == 1 else ()
        layers += layer(POST, (x - width/2, y - height, width, height),
                        *facing)
    return magick(*layers, "-strip", "-depth", 8, "rgba:-")


def validate(alpha):
    """Check open west, unbroken east, padding and both returns."""
    if alpha.shape != (SIZE[1] * DENSITY, SIZE[0] * DENSITY):
        raise ValueError("Incorrect fence canvas")
    if np.any(alpha[[0, -1], :]) or np.any(alpha[:, [0, -1]]):
        raise ValueError("Fence clips against the canvas")
    xs = OFFSET[0] + (np.arange(alpha.shape[1]) + 0.5) / DENSITY
    ys = OFFSET[1] + (np.arange(alpha.shape[0]) + 0.5) / DENSITY
    if np.any(alpha[:, xs < 4]) or np.any(alpha[np.ix_((ys > 13) & (ys < 380), xs < 91)]):
        raise ValueError("Fence obscures the west entrance or interior")
    east = alpha[np.ix_((ys >= 0) & (ys < 387), (xs >= 92) & (xs <= 100))]
    if not np.all((east > 160).any(axis=1)):
        raise ValueError("East run has a gap")
    for top, bottom in ((-9, 7), (385, 403)):
        rail = alpha[np.ix_((ys >= top) & (ys < bottom), (xs >= 10) & (xs < 96))]
        if not np.all((rail > 160).any(axis=0)):
            raise ValueError("North or south return has a gap")
    if not np.any((alpha > 0) & (alpha < 255)):
        raise ValueError("Missing antialiased edges")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(output):
    if output.exists():
        raise ValueError(f"New output path required: {output}")
    if digest(PARTS) != PARTS_SHA256:
        raise ValueError("Source part does not match the approved cutout")
    w, h = (value * DENSITY for value in SIZE)
    rgba = np.frombuffer(draw(), np.uint8).reshape(h, w, 4).copy()
    alpha = rgba[:, :, 3]
    validate(alpha)
    rgba[alpha == 0] = 0
    magick("-size", f"{w}x{h}", "-depth", 8, "rgba:-", "-strip",
           "-define", "png:exclude-chunk=date,time", f"PNG32:{output}", data=rgba.tobytes())
    if magick("-regard-warnings", output, "-depth", 8, "rgba:-") != rgba.tobytes():
        raise ValueError("Reopened fence pixels differ")
    if digest(PARTS) != PARTS_SHA256:
        raise ValueError("Source part changed during assembly")
    counts = np.bincount(alpha.ravel(), minlength=256)
    print(f"{output.name}: {w}x{h}; alpha clear/edge/solid "
          f"{counts[0]}/{counts[1:255].sum()}/{counts[255]}; {digest(output)}")


class FenceChecks(unittest.TestCase):
    def fixture(self):
        w, h = (value * DENSITY for value in SIZE)
        alpha = np.zeros((h, w), np.uint8)
        # Three independent solid paint runs and one antialiased edge.
        alpha[38:1260, 304:319] = 255
        alpha[38:61, 53:310] = 255
        alpha[1214:1260, 53:310] = 255
        alpha[38, 53] = 128
        return alpha

    def test_u_shape_and_clear_west(self):
        alpha = self.fixture()
        validate(alpha)
        alpha[400, 100] = 255
        with self.assertRaisesRegex(ValueError, "entrance"):
            validate(alpha)

    def test_reject_broken_east_run(self):
        alpha = self.fixture()
        alpha[400, :] = 0
        with self.assertRaisesRegex(ValueError, "gap"):
            validate(alpha)

    def test_origin_and_projected_size(self):
        self.assertEqual(scaled_rect(-8, -19, 126, 439), ("378x1317!", "+0+0"))
        self.assertEqual(scaled_rect(0, 0, 96, 80), ("288x240!", "+24+57"))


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
        parser.error("supply a new output path or --self-test")
