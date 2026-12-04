# Guild book art review

## First-launch cover

The first-launch cover, `assets/guild-book/order-of-last-resort-cover.webp`, is
the original WebP supplied by Ronald Roy for the guild naming page. It is
packaged unchanged.

`order-of-last-resort-cover-transparent.webp` is a separate, lossless derivative.
Its alpha mask follows only the pale background connected to the four rounded
corners, so the cloth can show through. The straight edges remain opaque. The
leather spine and gold border stay intact, and all decoded RGB values and the
1086 × 1448 dimensions are preserved.

From the repository root, regenerate with Python 3 (verified with 3.14.8) and
libwebp 1.6.0. The recipe verifies the source fingerprint and the encoded RGBA
pixels, and refuses to overwrite an existing file.

```sh
art=games/company-of-unlikely-heroes/assets/guild-book
recipe=games/company-of-unlikely-heroes/assets-source/guild-book/transparent_cover.py
mkdir -p .lore/local/guild-book-review
output=.lore/local/guild-book-review/cover-rebuilt.webp  # Choose a fresh path.
python3 "$recipe" "$art/order-of-last-resort-cover.webp" "$output"
cmp "$output" "$art/order-of-last-resort-cover-transparent.webp"
```

## Review sheets

This developer-only tool reads the packaged PNGs in `assets/guild-book`, the
authored catalog, and the presentation portrait labels. It does not copy or
approve artwork. ImageMagick 7 (`magick`) and an installed ImageMagick-listed
font are needed.

From the repository root, after packaging the artwork:

```sh
python3 games/company-of-unlikely-heroes/tools/review_guild_book.py \
  --output .lore/local/guild-book-review/overview --overview
```

Open the generated `index.md` for counts, missing or unexpected IDs, and links
to sheets grouped by type and, for upgrades, hero. Captions show both IDs and
authored names. The optional overview is a large image intended for zooming.
The output directory must be new or empty, and inside `.lore/local` or the
system temporary directory. Use a different directory for another run; generated
images are disposable and must not be committed. A coverage mismatch returns
exit status 1 but still writes the available sheets and index. Rendering errors
return status 2 and can leave a partial output directory.

For a graphical capture of the non-battle journey, use a fresh output directory:

```sh
godot --path games/company-of-unlikely-heroes --script res://tools/capture_guild_book.gd \
  -- --output="$PWD/.lore/local/guild-book-review/<new-directory>"
```

This requires a graphical renderer. The tool uses an isolated profile, captures
a controlled commission defeat, then plays a seeded stock commission with a
forecast-based test driver. The driver may fail to win, in which case the tool
reports the failure rather than manufacturing a victory.
The played commission uses board seed `6`, the first offer and first road at
each fork, with Unwelcome Guest as its destination. Reward seed `12345` fixes
the offers; the driver chooses the first available founder reward.
Captures document technical behavior and layout, not player enjoyment or
approval of the candidate artwork. For a human review, launch the game normally
and inspect the art in context as well as the generated sheets.

Run the controlled tool checks with:

```sh
python3 games/company-of-unlikely-heroes/tools/review_guild_book.py --self-test
```
