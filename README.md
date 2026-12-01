# Barnaby's Order of Last Resort

Found a guild, recruit an unlikely company, and lead them through tactical
commissions in this Godot game.

## Play

From this repository's root, using Godot 4.7:

```sh
godot --headless --editor --path games/company-of-unlikely-heroes --import
godot --path games/company-of-unlikely-heroes
```

The [game guide](games/company-of-unlikely-heroes/README.md) covers controls,
standalone missions, saves, content authoring and regression suites. The game
and its production tools do not require a Mind Garage checkout. The original
directory names are retained because tools, art recipes, and historical
records refer to them.

## Make a desktop release

After the release changes are merged, update your local `master` and create an
annotated version tag on the commit you want to release. For example:

```sh
git switch master
git pull --ff-only origin master
git tag -a v0.1.0 -m "Release v0.1.0"
git push origin v0.1.0
```

Use a new `v`-prefixed tag for each release and push only that tag, not all
local tags. The push starts **Desktop release** under GitHub's **Actions** tab.
It exports Linux and Windows x86_64 ZIPs, checks both archives and starts the
packaged Linux game headlessly. The Windows executable is cross-exported, not
run on Windows by this workflow. Pages deployment is separate.

When the run succeeds, open **Releases** on GitHub and review the draft, its
notes and both attachments. Test the downloads on their target systems, then
publish the draft when ready. Windows builds are unsigned and may trigger a
security warning. Extract the entire ZIP before running the executable; the
adjacent PCK file is required on both platforms.

If the build fails, inspect the Actions log and rerun after correcting the
cause. Draft creation and asset upload are separate operations, so a failed
release job may leave a partial draft. The workflow will not replace an
existing release or draft on rerun. Inspect the draft and either finish it
manually with verified bundles from the Actions artifact, or delete only that
unpublished draft before rerunning the failed job. Never delete a published
release to make a rerun work. If the Actions artifact has expired after seven
days, rerun all jobs to rebuild the bundles rather than only the failed job.
Use a new tag for a corrected commit.

## Add a playable class

[Adding a playable class](docs/adding-a-playable-class.md) walks through taking
a hero from a design to a recruit you can equip and play. It covers guild and
battle rules, artwork, animation, sound, and how to check what players actually
see and hear when they commit an action.

## Verify and produce assets

Run the native game and asset-tool automated regressions on Linux from the
repository root with `python3 tools/run_tests.py`. Use `--list` to inventory
them, `--godot PATH` to select Godot, or `--output-dir PATH` to select
persistent logs. Failures and unavailable prerequisites are reported separately
and both produce a nonzero exit. Graphical tests need X11 or `xvfb-run`; the
native F1 check also needs XTEST. Asset checks may need Blender, ImageMagick
(`magick`) and Python NumPy. By default logs are retained under `.lore/local/`.
The separate [Web build and browser smoke](games/company-of-unlikely-heroes/README.md#build-the-browser-game)
requires matching Godot export templates and is not part of this command.

```sh
godot --headless --path games/company-of-unlikely-heroes --script res://tests/journeys/commission_scene_test.gd
python3 games/company-of-unlikely-heroes/tools/cast/test_packing.py
python3 games/company-of-unlikely-heroes/tools/cast/verify_cast.py
```

See the [game guide](games/company-of-unlikely-heroes/README.md#recheck-the-build)
for further checks, and the [actor atlas recipe](games/company-of-unlikely-heroes/tools/cast/README.md)
for Blender, ImageMagick, and asset production requirements. Some visual checks
need a graphical session. Scratch output belongs under `.lore/local/`, which
is ignored and is not a runtime input.

## History

This repository was extracted from Mind Garage at
`64e6289821b912f394e4eaa744ae76e0ce485a3f`. It retains the game's history,
art sources, experiment records and relevant shared procedures; unrelated
games and the original issue database are not included. See
[migration notes](MIGRATION.md) for scope and provenance.
