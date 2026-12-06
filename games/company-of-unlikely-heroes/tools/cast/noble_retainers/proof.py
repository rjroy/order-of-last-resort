"""Build board-size contact sheets from shipped atlas rectangles and clip anchors."""
import argparse
import json
import subprocess
import tempfile
from pathlib import Path

BEATS = {
    'noble_spear_guard': [('ready', 1), ('ready', 13), ('advance', 9), ('close_strike', 5), ('close_strike', 10), ('hit', 5), ('defeat', 20)],
    'underneath_noble': [('ready', 1), ('ready', 20), ('advance', 1), ('advance', 13), ('retreat', 13), ('hit', 5), ('defeat', 26)],
    'noble_bow_guard': [('ready', 1), ('advance', 7), ('draw_and_release', 13), ('draw_and_release', 16), ('draw_and_release', 17), ('hit', 4), ('defeat', 27)],
}


def make_proof(assets, out):
    manifest = json.loads((assets / 'manifest.json').read_text())
    scale = manifest['display_scale']
    font = subprocess.check_output(['fc-match', '-f', '%{file}', 'sans'], text=True)
    with tempfile.TemporaryDirectory() as tmp:
        tiles = []
        for role, beats in BEATS.items():
            clips = manifest['actors'][role]['clips']
            for name, beat in beats:
                clip = clips[name]
                frame = next(f for f in clip['frames'] if f['source_frame'] == beat)
                tile = Path(tmp) / f'{len(tiles):03d}.png'
                cmd = ['magick', '-size', '384x320', 'xc:#dfd4c1']
                def apply_crop(source, shot, origin):
                    x, y, w, h = shot['rect']
                    ax, ay = source['anchor']
                    cmd.extend(['(', str(assets / (role+'.png')), '-crop', f'{w}x{h}+{x}+{y}', '+repage', ')',
                                '-geometry', f'{round(origin[0]-ax):+}{round(origin[1]-ay):+}', '-composite'])
                apply_crop(clip, frame, (192,248))
                if name == 'draw_and_release' and beat == 17:
                    release = clip['release']; projectile = clips[release['clip']]
                    dx, dy = release['offset']
                    apply_crop(projectile, projectile['frames'][0], (192+dx,248+dy))
                labels = {'draw_and_release': 'draw' if beat < 17 else 'actor + flight', 'close_strike': 'thrust'}
                cmd.extend(['-resize', f'{scale*100}%', '-gravity', 'south', '-font', font, '-pointsize', '10',
                            '-annotate', '+0+2', f'{labels.get(name,name)} · {beat}', str(tile)])
                subprocess.run(cmd, check=True); tiles.append(tile)
        subprocess.run(['magick','montage',*map(str,tiles),'-tile','7x3','-geometry','+1+1',str(out)],check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    make_proof(args.assets, args.output)
