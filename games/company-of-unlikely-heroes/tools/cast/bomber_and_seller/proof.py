"""Re-register actual cast atlas drawings at their scene anchors and board scale."""
import argparse
import json
import subprocess
import tempfile
from pathlib import Path

BEATS = {
    'underneath_bomber': [('ready',1), ('ready',23), ('move',1), ('move',13), ('close_strike',9), ('hit',5), ('defeat',23)],
    'underneath_seller': [('ready',1), ('ready',23), ('move',1), ('move',13), ('hit',5), ('defeat',14), ('defeat',24)],
}


def proof(assets, out):
    manifest = json.loads((assets / 'manifest.json').read_text())
    font = subprocess.check_output(['fc-match','-f','%{file}','sans'],text=True)
    with tempfile.TemporaryDirectory() as stage:
        tiles = []
        for role, beats in BEATS.items():
            for take, beat in beats:
                clip = manifest['actors'][role]['clips'][take]
                frame = next(f for f in clip['frames'] if f['source_frame'] == beat)
                x, y, w, h = frame['rect']
                ax, ay = clip['anchor']
                tile = Path(stage) / f'{len(tiles)}.png'
                subprocess.run(['magick','-size','320x320','xc:#dfd4c1','(', str(assets / (role+'.png')), '-crop',f'{w}x{h}+{x}+{y}','+repage',')','-geometry',f'{160-round(ax):+}{248-round(ay):+}','-composite','-resize',f'{100*manifest["display_scale"]}%','-font',font,'-fill','#31291e','-pointsize','10','-gravity','south','-annotate','+0+0',f'{take} · {beat}',str(tile)],check=True)
                tiles.append(tile)
        subprocess.run(['magick','montage',*map(str,tiles),'-tile','7x2','-geometry','+1+1',str(out)],check=True)

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets',type=Path)
    parser.add_argument('output',type=Path)
    args=parser.parse_args()
    proof(args.assets,args.output)
