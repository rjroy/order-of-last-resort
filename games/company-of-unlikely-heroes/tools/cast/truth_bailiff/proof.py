"""Proof each actual published drawing at its ground anchor and display scale."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

ROLE = 'underneath_bailiff'
ORDER = ('ready', 'advance', 'close_strike', 'hit', 'defeat')


def magick(*args):
    subprocess.run(['magick', *map(str, args)], check=True)


def proof(assets, output, pins=None):
    manifest = json.loads((assets / 'manifest.json').read_text())
    clips = manifest['actors'][ROLE]['clips']
    assert set(clips) == set(ORDER) and manifest['display_scale'] == .375
    font = subprocess.check_output(['fc-match', '-f', '%{file}', 'sans'], text=True)
    receipts = {}
    with tempfile.TemporaryDirectory() as scratch:
        rows = []
        for name in ORDER:
            clip = clips[name]
            ax, ay = clip['anchor']
            tiles = []
            receipts[name] = {}
            for frame in clip['frames']:
                f = frame['source_frame']
                x, y, w, h = frame['rect']
                tile = Path(scratch) / f'{name}-{f}.png'
                drawing = ['(', str(assets / (ROLE + '.png')), '-crop', f'{w}x{h}+{x}+{y}',
                           '+repage', ')', '-geometry', f'{160-round(ax):+}{248-round(ay):+}', '-composite']
                if pins:
                    raw = subprocess.check_output(['magick', '-size', '320x320', 'xc:none', *drawing,
                                                   '-depth', '8', 'RGBA:-'])
                    receipts[name][f] = hashlib.sha256(raw).hexdigest()
                magick('-size', '320x320', 'xc:#e1d8c6', *drawing, '-resize', '37.5%',
                       '-font', font, '-pointsize', '10', '-fill', '#31291e', '-gravity', 'south',
                       '-annotate', '+0+0', f'{name}  {f}', tile)
                tiles.append(tile)
            row = Path(scratch) / f'{name}.png'
            magick(*tiles, '+append', row)
            rows.append(row)
        magick(*rows, '-background', '#e1d8c6', '-append', output)
    if pins:
        pins.write_text(json.dumps(receipts, indent=2)+'\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--frame-pins', type=Path, help='write per-frame registered RGBA SHA-256s')
    args = parser.parse_args()
    proof(args.assets, args.output, args.frame_pins)
