# Graphical screen-polish captures

Run these from the repository root with Godot 4 and a working graphical display.
The two scripts render live scenes at 1280×820 and fail nonzero if a required
state or capture is unavailable. Use new, empty output directories; do not
point them at an existing guild profile. The following commands start a fresh
after-run and retain its paths in this shell for the comparison below:

```sh
set -eu
mkdir -p "$PWD/.lore/local/release-polish" "$PWD/.lore/local/guild-book-review"
run=$(mktemp -d "$PWD/.lore/local/release-polish/run.XXXXXXXX")
full=$(mktemp -d "$PWD/.lore/local/guild-book-review/polish.XXXXXXXX")
after="$run/after"
godot --headless --editor --path games/company-of-unlikely-heroes --import
godot --path games/company-of-unlikely-heroes \
  --script res://tools/capture_guild_book.gd -- \
  --output="$full"
godot --path games/company-of-unlikely-heroes \
  --script res://tools/capture_polish_gaps.gd -- \
  --output="$run/gaps-capture"
mkdir -p "$after/ordinary" "$after/gaps"
cp "$full"/*.png "$after/ordinary/"
cp "$run/gaps-capture"/*.png "$after/gaps/"
printf 'After capture root: %s\n' "$after"
```

The full guild-book capture's output path must be below `.lore/local/guild-book-review`.
The supplement accepts paths below `.lore/local`.
Both reject symbolic-link components. Do not copy a disposable profile
into another run. Both scripts skip the Founders’ Drill after guild creation
to capture the commission board. The first full-run board and the long-name
commission screenshot use the game's random board. Subsequent stock outings
use board seed 6; the full driver also fixes its reward RNG.

## Coverage

* `capture_guild_book.gd`: creation, commissions, selected commission, empty
  recruitment, full/reordered deployment, field reports, battle entry, a
  deliberately induced defeat and return, four road victories with
  reward selection, played victory and return. The defeat is not ordinary
  play: the driver explicitly sets party HP to zero.
* `capture_polish_gaps.gd`: corrupt-profile recovery, invalid mission launch,
  empty-name disabled validation, long name on creation and commissions,
  empty/full recruitment, battle move targeting, staged move forecast,
  committed resolution, forfeit confirmation and result. It creates a corrupt
  disposable profile, deletes it, creates a guild, then renews its board with
  seed 6 before deployment. The long name is injected into the field; battle
  action selection uses the test driver's visible ability button. Other
  navigation uses the existing capture driver's input helpers.
The retired practice-only no-reward debrief is not part of commission flow.
Commission road victories with no reward continue without that page.

The scripts assert state transitions and PNG writes, not visual quality.
Inspect every image for clipping, missing content, and other presentation
regressions; a zero exit is not a visual approval. A missing or changed
interaction must fail rather than silently omit a capture.

## Build a local comparison

The builder requires these matching paths under both explicit capture roots:

```text
ordinary/                              Full guild-book capture PNGs
gaps/                                  Supplemental capture PNGs
```

The after-run above copies only PNGs, leaving disposable profiles and catalogs
out of the comparison. Obtain a before-run from the corresponding pre-polish
revision, using compatible capture scripts and the same `ordinary/` and `gaps/`
layout. If that revision or its captures are unavailable locally, request the
baseline rather than silently capturing the current implementation as before.
A new capture of an old revision is a new baseline, not the exact original
pixels unless those original captures were retained. Record its revision and
capture root alongside the after revision and root.

In the same shell as the after-run, enter the absolute before root and its
source revision when prompted. Record both roots and revisions before building
the comparison. If the after-run includes uncommitted changes, record those
alongside this file as well:

```sh
read -r -p "Absolute before capture root: " before
read -r -p "Before source revision: " before_revision
case "$before" in /*) ;; *) echo "Before root must be absolute" >&2; exit 1 ;; esac
test -d "$before/ordinary" && test -d "$before/gaps"
after_revision=$(git rev-parse HEAD)
printf 'Before revision: %s\nBefore root: %s\nAfter revision: %s\nAfter root: %s\n' \
  "$before_revision" "$before" "$after_revision" "$after" | tee "$run/capture-roots.txt"
python3 games/company-of-unlikely-heroes/tools/build_polish_review.py \
  --before "$before" --after "$after" --output "$run/review.html"
```

Open the resulting HTML locally. It groups all ten beads and their alternate
states, with before/after images and the exact approved concept. Images are
linked in place, never copied into runtime assets. The builder checks every
required PNG container and each approved concept's recorded SHA-256 before
writing anything. It fails if any final capture is missing or damaged, if a
concept differs, or if the output already exists. Choose a new output filename
for another run. The output must be under `.lore/local/`.

Both `--before` and `--after` are required; `--concepts` optionally overrides
the approved concept root. For a technical smoke test without a baseline,
copy the current after-run into two separate demo roots:

```sh
demo=$(mktemp -d "$PWD/.lore/local/release-polish/demo.XXXXXXXX")
mkdir -p "$demo/before" "$demo/after"
cp -R "$after/ordinary" "$after/gaps" "$demo/before/"
cp -R "$after/ordinary" "$after/gaps" "$demo/after/"
python3 games/company-of-unlikely-heroes/tools/build_polish_review.py \
  --before "$demo/before" --after "$demo/after" \
  --output "$demo/technical-demo.html" --technical-demo
```

Both demo sides are copies of the current after-run, not a historical before
and after. The page is labeled **not a candidate**; it is not evidence of a
change. The approved concept describes direction, not acceptance, and the
generated page does not judge visual quality.
