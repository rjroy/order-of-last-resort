"""Reduce the approved story-arc reward sources without recropping or altering them."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
import subprocess


HERE = Path(__file__).resolve().parent


def require_opaque_png(file, size):
    width, height = size
    actual = subprocess.check_output(
        ["magick", "-regard-warnings", str(file), "-format", "%m %wx%h %z %[colorspace] %[opaque]", "info:"],
        text=True,
    )
    if actual != f"PNG {width}x{height} 8 sRGB True":
        raise ValueError(f"{file}: expected opaque 8-bit sRGB PNG at {width}x{height}, found {actual}")


def prepare(output):
    register = json.loads((HERE / "registration.json").read_text())
    if register["version"] != 1 or register["scope"] != "story_arc_reward_road_only":
        raise ValueError("Expected the version 1 story-arc reward source register")
    native_size = register["native_size_px"]
    prepared_size = register["prepared_size_px"]
    if native_size != [2 * value for value in prepared_size]:
        raise ValueError("The source is prepared at exactly half size without recropping")

    sources = {}
    for mission, record in register["reports"].items():
        if not mission.isascii() or not mission.replace("_", "").isalnum():
            raise ValueError(f"Invalid report ID: {mission!r}")
        if record["native"] != f"native/{mission}.png":
            raise ValueError(f"Source path does not match report ID: {mission}")
        source = HERE / record["native"]
        if sha256(source.read_bytes()).hexdigest() != record["sha256"]:
            raise ValueError(f"Source does not match the approved SHA-256: {source}")
        require_opaque_png(source, native_size)
        sources[mission] = source

    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        raise ValueError(f"Output directory must be empty: {output}")
    width, height = prepared_size
    for mission, source in sources.items():
        destination = output / f"{mission}.png"
        subprocess.run(
            ["magick", "-regard-warnings", str(source), "-colorspace", "sRGB",
             "-filter", register["prepare"]["filter"], "-resize", f"{width}x{height}",
             "-depth", "8", "-alpha", "off", "-strip", f"PNG24:{destination}"],
            check=True,
        )
        require_opaque_png(destination, prepared_size)
        print(f"{mission}: {width}x{height}, opaque 8-bit sRGB")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new or empty directory for prepared PNGs")
    args = parser.parse_args()
    prepare(args.output)
