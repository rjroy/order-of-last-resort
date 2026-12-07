# Story-arc reward scout reports

**THIS IS NOT A REFERENCE FOR NORMAL MISSIONS.** The loose teenage colored-pencil style is for scout reports on optional roads unlocked by winning story chapters. Ordinary road reports retain their established child-crayon style. Commission destination paintings are separate and unchanged. Do not use this package as a style reference for either.

## Accepted artwork

### The Dragon Who Retired

| Exact mission ID | The scout's one clue |
|---|---|
| `slayers_yard_sale` | A blank sale tag dangles from an oversized shield. |
| `ditch_right_of_way` | Blue irrigation water reaches over the nearest ford stone. |
| `knock_before_opening` | One roadside grate puffs while the other stays still. |
| `scree_run` | Slate chips have loosened at the edge of a low shelf. |
| `make_an_example` | Two scarfed rivals pursue the same anonymous traveler. This is the chase revision, not the rejected pointing-hands sketch. |

The user approved the second Yard Sale pilot, asked for the other sketches in that style, then approved the revised chase and asked to integrate the five. The [Dragon generation record](provenance/generation.json) preserves the original briefs, native identities, and approval history.

### The Underneath Rising

| Exact mission ID | The scout's one clue |
|---|---|
| `one_sack_left` | A squat sack sits between two pairs of boots. |
| `a_toll_for_your_own_good` | Two spear-bearing hirelings stand close around a red-coated Captain. |
| `the_long_way_round` | Two figures watch the hillside cart bend. |
| `who_sent_the_collectors` | A pair of hands buckles borrowed armor onto a companion. |
| `bread_at_first_bell` | A Hookhand's hook juts beside loose chips on a rocky ledge. |

The user approved the five Underneath drawings shown on the two-size contact sheet and requested integration. The [Underneath generation record](provenance/underneath-generation.json) records the approval and exact prompts. The approved Yard Sale drawing was the only style reference submitted for the later drawings in both sets.

[Registration](registration.json) pins the exact accepted native PNGs. All ten are retained byte-for-byte in `native/`; `.gdignore` excludes this authoring package from Godot import.

## Rebuild the game textures

[Prepared PNGs](../../assets/story-arc-reward-scout-reports/) use the exact mission name and are kept outside the normal Guild Book artwork directories. The prep step scales the full 1536 × 1024 canvas to 768 × 512, without cropping, expanding, recoloring or painting the original. It uses a Lanczos reduction and writes opaque 8-bit sRGB PNGs. No generation service, game registry, validation capture, or local staging file is needed.

From this directory, verified with Python 3.14.10 and ImageMagick 7.1.2-36:

```sh
out=$(mktemp -d)
python3 -B prepare.py "$out/prepared"
for file in "$out"/prepared/*.png; do
  cmp "$file" "../../assets/story-arc-reward-scout-reports/${file##*/}" || exit 1
done
sha256sum -c SHA256SUMS
```

A fresh rebuild matched all ten prepared PNGs byte-for-byte. The original Dragon set was first verified with Python 3.14.8 and ImageMagick 7.1.2-34. The prepared artwork was inspected offline at 404 × 238 and 267 × 168, using the same centered cover framing and one-pixel inset as the game. The clues remain uncropped and recognizable.

Compared with the full-size originals at those footprints, the largest mean absolute difference on the 8-bit RGB scale was 0.242 at normal size and 0.115 at compact size for the Dragon set, and 0.141 and 0.085 for the Underneath set. These are preparation checks, not live game appearance approval.
