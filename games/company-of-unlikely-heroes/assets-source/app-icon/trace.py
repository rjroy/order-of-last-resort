"""Convert the preserved launcher bitmap to four stacked Potrace layers."""

import argparse
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET


PALETTE = ("#21191f", "#d29c52", "#873836", "#f7dfad")
LAYERS = ("background", "shield-rim", "shield-face", "open-book")
SVG = "http://www.w3.org/2000/svg"


def run(*args, payload=None):
    return subprocess.run(args, input=payload, stdout=subprocess.PIPE, check=True).stdout


def icon(source):
    width, height = map(
        int, run("magick", str(source), "-format", "%w %h", "info:").split()
    )
    if width != height:
        raise ValueError("Launcher artwork must be square")

    rgb = run(
        "magick", str(source), "-colorspace", "sRGB", "+dither",
        "-remap", "ppm:-", "-depth", "8", "rgb:-",
        payload=f"P6\n4 1\n255\n".encode()
        + b"".join(bytes.fromhex(color[1:]) for color in PALETTE),
    )
    if len(rgb) != width * height * 3:
        raise ValueError("Unexpected decoded pixel count")
    indices = {bytes.fromhex(color[1:]): i for i, color in enumerate(PALETTE)}
    labels = bytes(indices[rgb[i:i + 3]] for i in range(0, len(rgb), 3))
    if set(labels) != set(range(len(PALETTE))):
        raise ValueError("Missing a required color region")

    # Preserve the shape and proportions. Recenter and fit within 81% of the
    # canvas on the longest axis for breathing room at typical launcher sizes.
    shield_points = [divmod(i, width) for i, k in enumerate(labels) if k]
    top = min(y for y, x in shield_points)
    bottom = 1 + max(y for y, x in shield_points)
    left = min(x for y, x in shield_points)
    right = 1 + max(x for y, x in shield_points)
    scale = 0.81 * width / max(bottom - top, right - left)
    x = (width - (left + right) * scale) / 2
    y = (height - (top + bottom) * scale) / 2
    print(f"Shield bitmap bounds {left},{top} to {right},{bottom}; scale {scale:.6f}")

    ET.register_namespace("", SVG)
    root = ET.Element(f"{{{SVG}}}svg", {
        "viewBox": f"0 0 {width} {height}", "width": str(width), "height": str(height)
    })
    ET.SubElement(root, f"{{{SVG}}}title").text = "Barnaby’s Order of Last Resort"
    badge = ET.Element(f"{{{SVG}}}g", {
        "id": "guild-shield", "transform": f"translate({x:.6f} {y:.6f}) scale({scale:.8f})"
    })
    for index, (name, color) in enumerate(zip(LAYERS, PALETTE)):
        # Each rear layer extends underneath the next to prevent hairline gaps.
        mask = labels.translate(bytes(0 if k >= index else 255 for k in range(256)))
        trace = ET.fromstring(run(
            "potrace", "--svg", "--flat", "--turdsize", "48",
            "--alphamax", "1" if index else "0", "--opttolerance", "0.5",
            "--output", "-", "-",
            payload=f"P5\n{width} {height}\n255\n".encode() + mask,
        ))
        layer = trace.find(f"{{{SVG}}}g")
        if layer is None or layer.find(f"{{{SVG}}}path") is None:
            raise ValueError(f"Missing Potrace path for {name}")
        layer.set("id", name)
        layer.set("fill", color)
        (badge if index else root).append(layer)
    root.append(badge)
    ET.indent(root, space="  ")
    return ET.tostring(root, encoding="utf-8", xml_declaration=True) + b"\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    artwork = icon(args.source)
    with args.output.open("xb") as out:
        out.write(artwork)
