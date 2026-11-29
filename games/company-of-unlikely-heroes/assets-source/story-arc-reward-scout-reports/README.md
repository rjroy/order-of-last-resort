# Story-arc reward scout reports

**THIS IS NOT A REFERENCE FOR NORMAL MISSIONS.** The loose teenage colored-pencil style is for scout reports on optional roads unlocked by winning story chapters. Ordinary road reports retain their established child-crayon style. Commission destination paintings are separate and unchanged. Do not use this package as a style reference for either.

## Accepted artwork

| Exact mission ID | The scout's one clue |
|---|---|
| `slayers_yard_sale` | A blank sale tag dangles from an oversized shield. |
| `ditch_right_of_way` | Blue irrigation water reaches over the nearest ford stone. |
| `knock_before_opening` | One roadside grate puffs while the other stays still. |
| `scree_run` | Slate chips have loosened at the edge of a low shelf. |
| `make_an_example` | Two scarfed rivals pursue the same anonymous traveler. This is the chase revision, not the rejected pointing-hands sketch. |

The user approved the second Yard Sale pilot, asked for the other sketches in that style, then approved the revised chase and asked to integrate the five. [Registration](registration.json) pins the exact accepted native PNGs. [Generation provenance](provenance/generation.json) records the original briefs, native identities, and approval history. Only the accepted Yard Sale art was used as a style reference for the other four. The five native sources are retained byte-for-byte in `native/`; `.gdignore` excludes this authoring package from Godot import.

## Rebuild the game textures

[Prepared PNGs](../../assets/story-arc-reward-scout-reports/) use the exact mission name and are kept outside the normal Guild Book artwork directories. The prep step scales the full 1536 × 1024 canvas to 768 × 512, without cropping, expanding, recoloring or painting the original. It uses a Lanczos reduction and writes opaque 8-bit sRGB PNGs. No generation service, game registry, validation capture, or local staging file is needed.

From this directory, with Python 3.14.8 and ImageMagick 7.1.2-34:

```sh
out=$(mktemp -d)
python3 -B prepare.py "$out/prepared"
for id in slayers_yard_sale ditch_right_of_way knock_before_opening scree_run make_an_example; do
  cmp "$out/prepared/$id.png" "../../assets/story-arc-reward-scout-reports/$id.png" || exit 1
done
sha256sum -c SHA256SUMS
```

A fresh rebuild matched all five prepared PNGs byte-for-byte. The prepared set was inspected offline at the report's 404 × 238 and 267 × 168 footprints, using the same centered cover framing and one-pixel inset as the game. All five clues remained uncropped and recognizable. Relative to the approved full-size sources at those footprints, the largest mean absolute difference across the five plates was 0.242 on the 8-bit RGB scale at normal size and 0.115 at compact size. These are preparation checks, not live game appearance approval.
