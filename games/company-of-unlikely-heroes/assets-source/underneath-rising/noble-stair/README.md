# Noble Villainy: clear-footing artwork

On 2026-12-06 Ronald approved the exact offline clear-footing revision with “that works ... please integrate.” This is acceptance of the artwork shown and authorization to integrate it, not acceptance of its appearance in a running game.

The edit source is Ronald's `Polished Plaza Building Foundations.png`, archived here byte-for-byte as [noble-villainy-ronald-polish.png](noble-villainy-ronald-polish.png), a 1568 × 1003 sRGB PNG with SHA-256 `565f2a00f00ea44d196cf5d61f6d0c81127ff47def90f9ac884ce5dc8684b19a`. The recipe moves the rear village as one layer at 72% of its original scale and uses rock and paving from the same painting to clear its old footprint. The broad staircase and overhead rock retain the approved composition. The D3 objective uses its existing live marker, not the source's painted emblem.

The exact review proofs are local offline composites of the art with native opening-screen ink and cast, under `.lore/local/underneath-rising-art/noble-villainy-board/clear-footing/proof/`. Their identities are:

| Proof | SHA-256 |
| --- | --- |
| `offline-standard-with-native-grid-and-cast.png` (1280 × 820) | `5c030801831221a4c210d90d4b614f2530671927912de652c7fd7232e7d9c943` |
| `offline-compact-with-native-grid-and-cast.png` (960 × 615) | `51274710e128c3a19611f8f53634bdc76c7380462fc8bc42cb92ada1fe84e9b7` |

## Output contract

| Game-relative destination | Format and registration |
| --- | --- |
| `assets/boards/noble_stair.png` | 1536 × 1024 sRGB RGB; 7 × 5 Line registration. A1 center `(272,176)`, column vector `(184,18)`, row vector `(-28,146)` in image pixels. |
| `assets/storybook-surrounds/noble_stair.png` | 1280 × 820 sRGB straight RGBA. Standard authored aperture `(185.538462,126.987179)` to `(1094.461538,668.012821)`; all 491,228 pixel centers inside it are fully transparent. The join feathers outward only. |

Use both layers together behind the live grid, actors and objectives. The grid and actor contacts stay at the existing 96 × 80 logical cell size. The scenery is static: no obstacles, gameplay rules, actors or UI are supplied by these images. The grid's top edge may cross lower façades optically, but the north-row footing and C2 approach read as open paving in both approved proofs.

## Rebuild

Tested with Python 3.14.10, NumPy 2.5.5 and ImageMagick 7.1.2-36. The only shared code dependency is `../../storybook-field/register.py` (SHA-256 `cd86e6413733e9b4d97312cbb64d079d68b172b0116fe7e777f03091e3d82dea` at verification). No native captures, ignored files, generated imports or duplicated runtime exports are inputs. The recipe checks the archived master and [both exact layer hashes](outputs.sha256).

```sh
p=games/company-of-unlikely-heroes/assets-source/underneath-rising/noble-stair
work=$(mktemp -d /tmp/opencode/noble-stair.XXXXXX)
python3 -B "$p/build.py" --output "$work/export"
python3 -B "$p/build.py" --verify "$work/export"
```

`--output` writes to a fresh staging directory, not the game's live asset tree. Fresh builds from the package in place and from a minimal relocated `assets-source` tree both matched the reviewed layers byte for byte. Native integration and in-game appearance are separate checks.
