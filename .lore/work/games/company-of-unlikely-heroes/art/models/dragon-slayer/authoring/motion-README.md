# Humanoid motion derivative recipe

The editable files in `slayer/review/` and `valley-raider/motion-review/` are the candidates. The recipes here are not external dependencies of either `.blend`. They derive Actions only from the exact hash-pinned sources. Do not rerun over the candidates.

Run from the repository root. Change `r` to `valley-raider` for that actor. The commands used Blender 5.2.2 LTS (`d13f752e3b9c`), Python 3 and ImageMagick 7 with locally installed Liberation Sans. Keep the exact authoring and verification evidence separate from any later cast atlas recipe.

```bash
set -eu
r=slayer
root="$PWD/.lore/local/dragon-cast-animation"
p="$root/slayer/tools"
base="$PWD/.lore/local/dragon-cast-models/$r/refined/$r.blend"
e=$(mktemp -d "$root/$r/repro.XXXXXX")
f=$(mktemp -d "/tmp/opencode/olr-$r-frames.XXXXXX")
d="$e/$r-animation.blend"
sha256sum "$base" > "$e/approved-source.before"
timeout 90 blender -b -t 4 "$base" --python-exit-code 1 \
  -P "$p/animate.py" -- "$d" > "$e/build.log" 2>&1
sha256sum "$d" > "$e/animation.before"
timeout 45 blender -b -t 4 "$base" --python-exit-code 1 \
  -P "$p/review.py" -- fingerprint "$e/model.json" > "$e/fingerprint.log" 2>&1
timeout 90 blender -b -t 4 "$d" --python-exit-code 1 \
  -P "$p/review.py" -- verify "$e/model.json" > "$e/check.log" 2>&1
timeout 180 blender -b -t 5 "$d" --python-exit-code 1 \
  -P "$p/review.py" -- render "$e/model.json" "$f" > "$e/render.log" 2>&1
MAGICK_THREAD_LIMIT=2 timeout 55 python3 -B "$p/proof.py" "$r" "$f" "$e" > "$e/proof.log" 2>&1
sha256sum -c "$e/approved-source.before" "$e/animation.before"
```

The verifier compares mesh positions and polygon/material assignments, weights, attachment structure, rest bones and material graph fingerprint with the approved files. It reopens and samples all native frames, covering distinct poses, end holds, loop closure, registered root, tool and shield parenting, simultaneous hand contact, and evaluated bounds. It also samples between native frames for grip contact. This checks rig and presentation contracts and does not establish general collision freedom or gameplay intent. The proofs are 12-sample CPU Cycles stills with additional timing landmarks, fixed orthographic registration and no external art.
