# Weathered road company

Ronald approved the exact [company concept](weathered-road-company.png), then accepted the three rigged models (“love it”) and authorized full integration for **Make an Example**, `olr-cys`. These `.blend` files are the editable sources. Their rig and action names intentionally retain the donor names. The concept PNG has SHA-256 `4ae0aec708cafb24180847b4b679483cab50bf5e39760a1dfd72dbf2c59cac53`.

| Runtime key / source | Accepted SHA-256 | Donor and rig | Atlas / samples |
|---|---|---|---|
| `example_caller` / [caller.blend](caller.blend) | `f23285dffc373e67de12b833991a605e474e6bec58a282c6a5785fd58d19dfef` | [Captain](../captain/README.md), `Captain_Rig` | 1056 × 1302 / 43 |
| `example_flanker_north` / [north.blend](north.blend) | `f8dc38dc146a18de013364b372fb987ac23162ea164aa7478fc7de7b1a1237ea` | [Grunt](../grunt/README.md), `Grunt_Rig` | 864 × 1033 / 34 |
| `example_flanker_south` / [south.blend](south.blend) | `1cbf1ee251fbb6c2f9146cdd9eb22fe9c7402a4b0abb1e1e72286fe0be52559f` | [Valley Raider](../valley-raider/valley-raider-animation.blend), `Valley Raider_Rig` | 1152 × 1249 / 47 |

The company was tailored on copies of the Captain (`9b0b921dd1d914965832df32dc6f1960c5acaa467008da37d05ff8476f7d1f9b`), Grunt (`3dcf176a63e749f5ca8f5e9038765323a40afce0f31f4299ac55ebf529f706b9`) and Valley Raider (`3c04dd62ac200ed41cca56669b34f841589ec9a1254dc039d65ec33985245e60`). Blue-green wool, pale canvas yokes and bare hands replace the original loadouts. The Caller has a tall collar and open signalling hand, North a square hood, and South a brimless wrapped cap and crossed yoke. Body axes are −Y forward and +Z up. The grounded rigs retain their original animation families, with adapted Ready poses. South's 0.93 uniform rig scale is part of the accepted source; the atlas does not rescale individual characters.

The [authoring archive](authoring/README.md) preserves the original concept
prompt, exact image reference, and Blender tailoring recipe. It is not an
input to the atlas build.

## Reproduce the three atlases

From repository root with Blender 5.2.2 LTS (`d13f752e3b9c`), ImageMagick 7.1.2-34 and Python 3:

```bash
tools=games/company-of-unlikely-heroes/tools/cast
work=$(mktemp -d); mkdir "$work/tmp"
export TMPDIR="$work/tmp" MAGICK_TEMPORARY_PATH="$work/tmp" MAGICK_THREAD_LIMIT=1
roles=(example_caller example_flanker_north example_flanker_south)
python3 -B "$tools/bake_subset.py" "$work/stage" "${roles[@]}" --threads 6
python3 -B "$tools/verify_cast.py" --assets "$work/stage" "${roles[@]}"
python3 -B "$tools/proof_sheet.py" "$work/proof.png" --assets "$work/stage"
```

Each `tools/cast/actors/<runtime key>.json` pins its master, native action names and exact samples. Rendering uses the common cast projection, ink shader and 24 fps source timing; register drawings by each clip's own anchor at the manifest display scale of 0.375. Do not replace the complete runtime manifest with the three-role staging manifest.

- **Caller:** `ready`, `advance`, `fallback_strike`, `back_away`, `hit`, `defeat`. Fallback samples include the load, native Impact at F11 (417 ms), and recoil. His striking right fist is foreshortened; the load and body check carry the beat. The backward palm and lean distinguish retreat.
- **North:** `ready`, `advance`, `grunt_strike`, `hit`, `defeat`. `grunt_strike` uses `Grunt | Close Strike`, not an action named `Grunt Strike`. Its native Impact is F10 (375 ms); F13 (500 ms) is also packed for the previous feedback contract. The fist remains extended but has begun to drop by F13.
- **South:** `ready`, `move`, `strike`, `hit`, `defeat`. The strike samples include the F6 load, F9 contact (333 ms) and F11 follow-through.

The subset verifier checked all 124 samples, source hashes, nonzero alpha, three clear border pixels on all four sides, bounds, clip registration fields and timing. The registered Ready lineup and full strike/retreat strips were also inspected at native board scale. The bake does not change combat reach or timing rules, or establish in-game acceptance.

A second clean subset build reproduced all three PNGs and the three-entry staging manifest byte-for-byte.
