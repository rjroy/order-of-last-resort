# Dragon destination board artwork

The four approved terrain natives are stored once, unchanged, as
`assets/boards/dragon_*_board.png`. The board manifest maps them to their
missions with the existing Line registration. The opaque surround generation
originals are in `native/`; the transparent runtime PNGs are distinct
derivatives in `assets/storybook-surrounds/`.

The `provenance/terrain` and `provenance/surround` records and prompts preserve
the original generation evidence. Their historical staging paths, candidate
status and proof references describe the review at that time, not present
runtime dependencies. The selected Flight derivative is the wide-join
refinement, not the initial candidate. The user directed integration after
review; this does not establish acceptance of its in-game appearance.
In the surround records, prompt, ground and native-copy paths are repository
root relative and identify preserved bytes by their recorded hashes. They were
originally staged under `.lore/local/dragon-board-surrounds/review.bZhe5J/`
and `.lore/local/dragon-board-concepts/terrain-plates.aVkOmn/`. Candidate and
proof paths describe the former review package, not this source directory.

Rebuild from the repository root with Python 3.14.8, NumPy 2.5.4 and
ImageMagick 7.1.2-34. The destination must not already exist:

```sh
out=$(mktemp -d /tmp/opencode/dragon-rebuild.XXXXXX)/output
python3 -B games/company-of-unlikely-heroes/assets-source/dragon-boards/register.py "$out"
for board in dragon_eviction_board dragon_retirement_board dragon_empty_mountain_board dragon_last_flight_board; do
  cmp "$out/$board.png" "games/company-of-unlikely-heroes/assets/storybook-surrounds/$board.png"
done
```

The recipe reuses `storybook-field/register.py` for the aperture and alpha.
It samples the exact corresponding ground and blends RGB outward over 54 page
pixels; Flight uses the wider variable right and bottom join recorded in its
refinement provenance. The opening's alpha and the terrain bytes are unchanged.
The historical Field composite used as a generation framing reference can be
recreated with `assets-source/storybook-field/register.py` for inspection, but
the result is not claimed to be byte-identical to the historical reference.
Neither is an input to the derivative or gameplay.
