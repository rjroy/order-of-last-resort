# `.lore/local/` audit and wipe boundary

`.lore/local/` is ignored scratch space for generated captures, reports,
temporary review media, and other disposable task evidence. A clean checkout
may create it empty or omit it entirely. Runtime assets, accepted native art,
recipes, tests, and durable provenance must come from tracked files instead.
Commands may write new outputs there. Prior contents must not be runtime or
build prerequisites; optional comparisons may explicitly consume local inputs,
as described below.

## Scope and method

The `olr-o4d` audit searched tracked text and hidden project files for the
literal `.lore/local` path and common relative Markdown links into `local/`.
Relevant Markdown records, asset-package READMEs, and provenance manifests were
followed to distinguish inputs from outputs and historical evidence. Tracked
symlink modes were checked with `git ls-files -s`; none were present. The audit
did not inventory private scratch, search home credentials, or inspect Git
object/cache contents. Clean-checkout workflow verification is pending, so
operational conclusions below remain conditional until that check completes.

Useful reproducible search commands from the repository root:

```sh
git grep -n -I -E '\.lore/local|../../../../../../local/' -- .
rg -n --hidden --glob '!.git/**' --glob '!.lore/local/**' \
  '\.lore/local|../../../../../../local/' .
```

The `git grep` pass covers tracked text (including hidden tracked files).
`rg` additionally finds untracked, non-ignored repository text but excludes
the scratch contents themselves. Neither follows symlinks by default. For a
complete follow-up, inspect any new matches according to context rather than
rewriting all occurrences mechanically.

## Findings and classification

- **Expected outputs, not dependencies:** documented Web export staging,
  review captures, test screenshots, cast bakes, balance reports, and model
  renders write fresh results under `.lore/local/`. Their parent directories
  can be recreated.
- **Optional comparison inputs:** `games/company-of-unlikely-heroes/tools/build_polish_review.py`
  requires explicit `--before` and `--after` capture roots. This is not a game
  or build prerequisite, but the optional comparison needs both input sets.
  The [polish capture runbook](../games/company-of-unlikely-heroes/tools/POLISH_CAPTURE.md#build-a-local-comparison)
  documents the expected `before/ordinary`, `before/gaps`, `after/ordinary`,
  and `after/gaps` capture sets. After a wipe, an operator must generate
  comparable capture sets again. To make a true historical comparison, capture
  the `before` set from the pre-polish revision; otherwise supply an explicitly
  retained copy of that baseline. The exact old captures are lost on wipe and
  cannot be reconstructed from the current implementation alone. The capture
  runbook creates the output parent directory; generated captures are new
  evidence, not a restoration of the original pixels.
- **Tracked durable sources:** accepted native art, Blender models, recipes,
  manifests, packaged runtime assets, and their durable records are retained
  under `games/company-of-unlikely-heroes/assets-source/`,
  `games/company-of-unlikely-heroes/assets/`, and
  `.lore/work/games/company-of-unlikely-heroes/art/`. In particular, accepted
  story destination masters and crops are in
  `games/company-of-unlikely-heroes/assets-source/guild-book/destinations/`;
  dragon terrain and surround inputs are in
  `games/company-of-unlikely-heroes/assets-source/dragon-boards/`. The
  [dragon tactical package](../games/company-of-unlikely-heroes/assets-source/dragon-tactical/README.md),
  [storybook surround recipe](../games/company-of-unlikely-heroes/assets-source/storybook-surrounds/README.md),
  [destination package](../games/company-of-unlikely-heroes/assets-source/guild-book/destinations/README.md),
  [petition package](../games/company-of-unlikely-heroes/assets-source/guild-book/petitions/README.md),
  and [cast verification runbook](../games/company-of-unlikely-heroes/tools/cast/verify_stock_scenes.md)
  document reproducible targeted source/build checks.
- **Historical evidence:** old capture paths in work notes and art/model
  READMEs refer to rendered sheets, movies, screenshots, logs, or audio
  captures. Their disappearance removes direct access to those observations,
  not the accepted source or normal game workflow. Where acceptance relies on
  a local review image, durable text should preserve the approval statement,
  date, artifact hash when available, and distinction between concept/model
  approval and runtime acceptance; do not promote disposable bulk captures.
- **Stale provenance:** some tracked manifests retain original local staging
  paths. They are not used by asset recipes, but should either point to the
  equivalent tracked source or explicitly identify the local path as historical
  provenance. Preserve original hashes and review context.
- **Design handoffs:** the earlier commission-painting handoff in
  `.lore/work/design/destination-story-chains.md` described packaging and
  integration as future work. The durable destination package now records
  that work; the old scratch candidate path is historical only.

No unique approved master was identified that existed only in `.lore/local/`.
The audited game and art sources have no operational prerequisite on prior
local contents; the optional polish comparison requires newly generated or
explicitly retained input sets. The audit did not validate every historical
linked capture or establish that all old provenance paths resolve.

## Practical boundary

Deleting all contents of `.lore/local/` removes generated outputs, ephemeral
evidence, and any locally retained inputs to optional comparison workflows.
Do not substitute local captures for tracked accepted art or treat local
staging as a source package. The wipe breaks access to old screenshots, pose
sheets, render proofs, logs, and the exact historical polish-comparison
captures. Regenerate comparison inputs as described above or provide an
explicitly retained baseline; this does not change the game or build inputs.
The intended boundary is that tracked sources remain intact and gameplay and
ordinary source workflows do not rely on old local contents. Clean-checkout
verification is recorded below.

## Clean-checkout verification

The isolated check started from original commit `60f0431` plus the settled
tracked overlay. `.lore/local/` was absent before and after. Tracked art inputs
were byte-compared between the scratch and clean trees. The check ran Godot
editor import, `dragon_tactical_scene_test.gd` (hover), the story commission
scene test, and `commission_board_layout_test.gd`; the final story/layout pass
had no `SCRIPT ERROR`. Targeted art/cast/legacy coverage included 13 tactical
PNGs and their manifest, four surrounds, 16 destination paintings, nine
petition hash entries, both older Bard/Healer crops, the full cast verifier,
and a new destination proof. The portable builder unittest passed all three
cases with a nested non-default `TMPDIR`; the explicit-root CLI and `--help`
were also verified. This was targeted coverage, not a rerun of the entire game
test suite.

Reproduce the scene and builder checks from the repository root in a fresh
settled checkout. This creates isolated Godot data/config/cache directories
and puts temporary test files under a nested, non-default temporary root:

```sh
cd /path/to/fresh/settled-checkout
tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/olr-o4d-parent.XXXXXX")
mkdir -p "$tmp_root/nested/tmp"
export TMPDIR="$tmp_root/nested/tmp"
export XDG_DATA_HOME="$tmp_root/xdg/data"
export XDG_CONFIG_HOME="$tmp_root/xdg/config"
export XDG_CACHE_HOME="$tmp_root/xdg/cache"
export OLR_TEST_SANDBOX="$XDG_DATA_HOME"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
test ! -e .lore/local
godot --headless --editor --path games/company-of-unlikely-heroes --import
godot --headless --path games/company-of-unlikely-heroes \
  --script res://tests/presentation/dragon_tactical_scene_test.gd
godot --headless --path games/company-of-unlikely-heroes \
  --script res://tests/journeys/story_commission_scene_test.gd
godot --headless --path games/company-of-unlikely-heroes \
  --script res://tests/presentation/commission_board_layout_test.gd
python3 -m unittest discover \
  -s games/company-of-unlikely-heroes/tools -p test_build_polish_review.py
python3 games/company-of-unlikely-heroes/tools/build_polish_review.py --help
test ! -e .lore/local
```

The original story-journey attempt emitted script errors and is superseded by
the final successful story/layout pass; it is not a passing result. The
story fixture guards against mutable saved guild data; the clean test used its
isolated test setup rather than relying on local captures. The original visual
captures were not regenerated: targeted checks reproduce source artifacts, but
not the historical screen pixels.
