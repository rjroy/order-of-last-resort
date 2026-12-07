"""Verify the approved hillside textures or rebuild them into a new directory."""
import argparse
import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

import register
import cutout


PACKAGE = register.PACKAGE
GAME = register.GAME
field = register.field
ART = json.loads((PACKAGE / "art_manifest.json").read_text())
GROUND = "assets/boards/beginning_stair.png"
SURROUND = "assets/storybook-surrounds/beginning_stair.png"
TACTICAL = "assets/underneath-tactical/beginning-stair"


def check_hash(path, expected):
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != expected:
        raise ValueError(f"{path}: expected {expected}, found {actual}")


def check_inputs():
    check_hash(PACKAGE / "provenance/approved-offline.sha256", ART["approved_offline_manifest_sha256"])
    for relative, digest in ART["source_hashes"].items():
        check_hash(PACKAGE / relative, digest)
    for relative, digest in ART["game_reference_hashes"].items():
        check_hash(GAME / relative, digest)


def verify(root):
    for relative, details in ART["outputs"].items():
        path = root / relative
        check_hash(path, details["sha256"])
        channels = details["channels"]
        # PNG color type 2 = RGB, 6 = RGBA. Validate format before decode so
        # RGB is never mistaken for transparent RGBA padded by the decoder.
        with path.open("rb") as image:
            header = image.read(26)
        if (header[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
                or header[24] != 8 or header[25] != (2 if channels == 3 else 6)):
            raise ValueError(f"Unexpected PNG type/depth: {path}")
        pixels = field.decode(path, "rgb" if channels == 3 else "rgba")
        if pixels.shape != (*reversed(details["size"]), channels):
            raise ValueError(f"Wrong dimensions: {path}")
        if channels == 4:
            alpha = pixels[..., 3]
            # The exact reviewed Forecast cue is slightly translucent (max 253).
            peak = 253 if relative == f"{TACTICAL}/forecast.png" else 255
            if not np.any(alpha == 0) or alpha.max() != peak:
                raise ValueError(f"Unexpected alpha range: {path}")
        print(f"PASS {relative} {details['sha256']}")
    approved = field.decode(register.APERTURE_REFERENCE, "rgba")[..., 3]
    installed = field.decode(root / SURROUND, "rgba")[..., 3]
    if not np.array_equal(approved, installed) or installed[register.inside].any():
        raise ValueError("Surround does not match the tested 35-cell alpha aperture")
    for letter in "abc":
        pair = [field.decode(root / TACTICAL / f"{letter}-{state}.png", "rgba")
                for state in ("intact", "collapsed")]
        if (not np.array_equal(pair[0][..., 3], pair[1][..., 3])
                or not np.array_equal(pair[0][:, :12], pair[1][:, :12])
                or not np.array_equal(pair[0][:, -12:], pair[1][:, -12:])):
            raise ValueError(f"Tread {letter.upper()} no longer shares its rim and alpha")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--verify", action="store_true", help="check the packaged runtime copy")
    group.add_argument("--output", type=Path, help="fresh output folder, never modifies runtime")
    args = parser.parse_args()
    check_inputs()
    if args.verify:
        verify(GAME)
        return
    out = args.output.resolve()
    # Always use a new root; never overwrite an existing package.
    out.mkdir()
    for directory in ((out / GROUND).parent, (out / SURROUND).parent, out / TACTICAL):
        directory.mkdir(parents=True, exist_ok=False)
    register.build(out / GROUND, out / SURROUND)
    with TemporaryDirectory(dir=out) as scratch:
        intermediate = Path(scratch) / "stair-sheet-extracted.png"
        cutout.build(out / TACTICAL, intermediate)
        check_hash(intermediate, ART["intermediate_sha256"])
    verify(out)


if __name__ == "__main__":
    main()
