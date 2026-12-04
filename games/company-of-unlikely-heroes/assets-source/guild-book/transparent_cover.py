"""Build the corner-alpha derivative of Ronald Roy's original cover."""

from collections import deque
from hashlib import sha256
from pathlib import Path
import subprocess
import sys


def run(*command, data=None):
    return subprocess.run(command, input=data, stdout=subprocess.PIPE, check=True).stdout


source, output = map(Path, sys.argv[1:])
original = source.read_bytes()
if sha256(original).hexdigest() != "a082ee32e5b027f77d768c48609b8604897cef1ef89265b12da3ada332d8684c":
    raise SystemExit("The source is not the supplied guild cover.")

header, rgb = run("dwebp", "-quiet", "-ppm", "-o", "-", "--", "-", data=original).split(b"\n255\n", 1)
w, h = map(int, header.split()[1:])
pam_header = f"P7\nWIDTH {w}\nHEIGHT {h}\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n".encode()
rgba = bytearray(b"\xff" * (w * h * 4))
for channel in range(3):
    rgba[channel::4] = rgb[channel::3]

# Bound the mask to the four rounded turns. Flood from each outermost
# corner so no pale detail inside the book can be selected.
corners = ((0, 0, 1, 1, 88, 64), (w - 1, 0, -1, 1, 48, 108),
           (0, h - 1, 1, -1, 62, 56), (w - 1, h - 1, -1, -1, 67, 68))
for ox, oy, dx, dy, width, height in corners:
    queue = deque([(0, 0)])
    seen = set()
    while queue:
        x, y = queue.popleft()
        if not (0 <= x < width and 0 <= y < height) or (x, y) in seen:
            continue
        seen.add((x, y))
        i = ((oy + dy * y) * w + ox + dx * x) * 4
        pixel = rgba[i:i + 3]
        # Feather mixed pixels and fade into the untouched straight edges.
        strength = min(1, (min(pixel) - 135) / 35, (55 - max(pixel) + min(pixel)) / 20)
        if strength > 0:
            rgba[i + 3] = 255 - round(255 * strength * min(1, (width - x) / 12, (height - y) / 12))
            queue.extend(((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))

expected = pam_header + rgba
encoded = run("cwebp", "-quiet", "-z", "9", "-exact", "-o", "-", "--", "-", data=expected)
decoded = run("dwebp", "-quiet", "-pam", "-o", "-", "--", "-", data=encoded)
if decoded != expected:
    raise SystemExit("Lossless RGBA round-trip check failed.")
with output.open("xb") as file:
    file.write(encoded)
