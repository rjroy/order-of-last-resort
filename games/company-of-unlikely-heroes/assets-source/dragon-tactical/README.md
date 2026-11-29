# Dragon tactical art

The nine files in `native/` are the exact approved opaque concepts for
*The Dragon Who Retired* (`olr-sty`), generated on November 29, 2026 with
native OpenAI `image_gen` via Codex CLI 0.172.0. The tool did not expose a
model or job ID. The [generation records and prompts](provenance/) preserve
source identities, SHA-256 digests, and reference identities. Paths and
review status in those records describe the generation session; they are
not dependencies. Approval covered these concepts and their integration,
not a claim about their legibility in the running game.

In `provenance/candidates.json`, board references are repository-root-relative
copies matching the recorded hashes. The absolute capture paths and generator
output paths are historical session evidence, not source paths. Each retained
`native/<candidate-name>.png` matches its candidate record's SHA-256; the
old `candidates/` paths refer to the review package, not this directory.

The 13 packaged PNGs in [`assets/dragon-tactical/`](../../assets/dragon-tactical/)
are straight-alpha cutouts of those sources. The [registration manifest](art_manifest.json)
records their placements, dimensions, and checksums. Each PNG fills a single
96 × 80 logical tile, except the roost, which is centered on the seam between
E3 and F3 and fills a 192 × 80 logical rectangle. Registration, including the
bell's off-center placement, is baked into the canvases. Paired states share
an alpha mask and registration. The board draws the schedule tabs and the
pressed vent's flanking compression marks separately; neither is in the artwork.

## Rebuild

From the repository root, with Python 3.14.8, NumPy 2.5.4 and ImageMagick
7.1.2-34, use a fresh output path and compare the emitted bytes:

```sh
set -eu
game=games/company-of-unlikely-heroes
source="$game/assets-source/dragon-tactical"
out=$(mktemp -d /tmp/opencode/dragon-tactical-rebuild.XXXXXX)/assets
python3 -B "$source/build_art.py" "$source/native" "$out"
cmp "$out/art_manifest.json" "$source/art_manifest.json"
for png in "$out"/*.png; do
  cmp "$png" "$game/assets/dragon-tactical/${png##*/}"
done
```

The recipe checks all nine input SHA-256 digests. It removes the neutral
background and unblends it from edge pixels. The first state in each family
supplies the shared rim; the alternate art is composited through a registered,
feathered aperture. The recipe reopens every emitted PNG and checks that its
pixels match the generated cutout.

The bell recipe also identifies three enclosed paper apertures around the
posts, beam and hanger. They receive the same background removal and edge
unblending as the exterior instead of being kept as opaque pigment. This
correction preserves the bell's crop, registration and approved native source;
the other twelve runtime PNGs are unchanged.
