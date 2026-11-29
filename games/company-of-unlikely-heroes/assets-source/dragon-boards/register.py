"""Rebuild the four approved dragon surrounds into a new output directory."""
import argparse
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

package = Path(__file__).resolve().parent
game = package.parents[1]
field_path = package.parent / "storybook-field/register.py"
spec = importlib.util.spec_from_file_location("field_registration", field_path)
field = importlib.util.module_from_spec(spec)
spec.loader.exec_module(field)

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", type=Path, help="new output directory")
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=False)
boards = {
    "unreasonable_eviction": "dragon_eviction_board",
    "modest_retirement": "dragon_retirement_board",
    "empty_mountain": "dragon_empty_mountain_board",
    "one_last_flight": "dragon_last_flight_board",
}

x, y = field.X, field.Y
left, top, right, bottom = field.LEFT, field.TOP, field.RIGHT, field.BOTTOM
inside = (left <= x) & (x < right) & (top <= y) & (y < bottom)
col = (x - left) / field.CELL_W - .5
row = (y - top) / field.CELL_H - .5
px = 272 + 184 * col - 28 * row
py = 176 + 18 * col + 146 * row
distance = np.hypot(np.maximum(np.maximum(left - x, x - right), 0),
                    np.maximum(np.maximum(top - y, y - bottom), 0)) / 54
phase_x = ((x - left) / (right - left)).clip(0, 1)
phase_y = ((y - top) / (bottom - top)).clip(0, 1)
horizontal = np.maximum(np.maximum(left - x, 0) / 54,
                        np.maximum(x - right, 0) / (112 + 28 * np.sin(np.pi * phase_y)))
vertical = np.maximum(np.maximum(top - y, 0) / 68,
                      np.maximum(y - bottom, 0) / (94 + 29 * np.sin(np.pi * phase_x)))

with TemporaryDirectory(prefix="dragon-surround-") as scratch:
    for mission, board in boards.items():
        baseline, aperture = field.register_surround(
            package / "native" / f"{mission}.png", Path(scratch) / f"{mission}.png")
        assert np.array_equal(inside, aperture)
        ground = field.sample(field.decode(game / "assets/boards" / f"{board}.png", "rgb"), px, py)
        grade_distance = np.hypot(horizontal, vertical) if mission == "one_last_flight" else distance
        grade = np.where(inside, 0, 1 - field.smooth(grade_distance))[..., None]
        data = baseline.copy()
        data[..., :3] = field.round8((1 - grade) * baseline[..., :3] + grade * ground)
        output = args.output / f"{board}.png"
        field.encode(output, data)
        reopened = field.decode(output, "rgba")
        assert np.array_equal(reopened, data)
        assert np.array_equal(reopened[..., 3], baseline[..., 3])
        assert not np.any(reopened[..., 3][inside])
        print(f"PASS {output}")
