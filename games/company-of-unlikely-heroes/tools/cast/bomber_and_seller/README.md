# Underneath Bomber and Seller: cast bake

These two mission-specific roles use the exact accepted [editable sources](../../../../../.lore/work/games/company-of-unlikely-heroes/art/models/bomber-and-seller/) and an actions-only [performance library](../../../../../.lore/work/games/company-of-unlikely-heroes/art/production/bomber-and-seller/performances.blend). The role and supplement JSON files in the neighboring `actors/` and `supplements/` directories pin every input. No master is changed, no substitute scene is rendered, and the game loads no `.blend`. Stock actors, renderer and atlas packer are unchanged.

## Rebuild from the repository root

Blender 5.2.2 LTS `d13f752e3b9c`, Python 3.14.8 and ImageMagick 7.1.2-34 were used. The optional proof uses Fontconfig for labels. Use a fresh writable stage; do not point a partial bake at runtime assets.

```bash
set -eu
tools=games/company-of-unlikely-heroes/tools/cast
roles=(underneath_bomber underneath_seller)
stage=$(mktemp -d)
export TMPDIR="$stage" MAGICK_TEMPORARY_PATH="$stage" MAGICK_THREAD_LIMIT=1 PYTHONDONTWRITEBYTECODE=1
for pass in first repeat; do
  timeout 300 python3 -B "$tools/bake_subset.py" "$stage/$pass" "${roles[@]}" --threads 4
  python3 -B "$tools/verify_cast.py" --assets "$stage/$pass" "${roles[@]}"
done
for file in manifest.json underneath_bomber.png underneath_seller.png; do
  cmp "$stage/first/$file" "$stage/repeat/$file"
done
python3 -B "$tools/bomber_and_seller/proof.py" "$stage/first" "$stage/board.png"
```

A partial build emits two role-named PNGs plus `manifest.json`. Publish just these PNGs and merge just the two `.actors` entries, never the whole manifest. Global `bomber` and `ferryman` continue to mean their original actors. Godot import, native review and mission bindings are separate from this recipe.

| New sheet | Size | SHA-256 |
|---|---:|---|
| `underneath_bomber.png` | 912 × 1819 | `a5babfe9de321da7aa26c3abd5cd718ef1b9c285d44e1f7ddb2a470db62cda20` |
| `underneath_seller.png` | 672 × 1535 | `c1dcb0d78a096b98c37dcd754a690ee306b99678e00edcaeec195f825aa31730` |

**Capture.** Common orthographic projection: 320², ground anchor `[160,248]`, 104.918 px/m, 0.375 display scale. All nine clips retain their own fixed cropped anchor, common view and one-cell registration. The packer rejects a capture without room for its three-pixel alpha margin; verification reads back the encoded rectangles, their transparent margins and 24 fps sample times. Ink uses the stock geometry-normal ramp, retains linked Base Color pigments (13 of 22 Bomber materials, 12 of 15 Seller materials), and adds the usual contour. It does not reproduce studio lighting or the native Bump socket. The upright ears, parcel silhouette and open hand carry better at board size than individual nostrils or stitches. Folded wings stay attached, not spread for the camera.

**Clips.** Bomber (38 sampled drawings): gently turning worried idle, in-place pursuit, unarmed close reach, flinch, native fall. Bind `close_strike` contact to source **9**, 333 ms into its 833 ms clip. No weapon, payload, projectile or blast. Seller (29 samples): watchful idle, in-place escape, flinch, side fall holding parcel and purse. No Seller attack. Each idle lasts two seconds and loops to the accepted F1 stance. Both models use FK and weighted ribs: the Bomber has 20 pose-bone constraints; the Seller's rib orientations are keyed. Neither source has shape keys or object, mesh or key drivers to bypass. Source actions, props and the rest of the mesh remain intact.

**Supplement.** `build_actions.py` samples the native Ready bones for two restrained head turns and the Seller's loss of footing. The Seller rotates across the hips while legs gather; the packet and purse stay in their authored grip. Floor correction uses the actual evaluated surface. The small `.blend` contains three actions only. The scope includes a defeat visual, not new combat logic. To re-author the library into a *new* path for inspection, without touching the maintained input:

```bash
timeout 90 blender -b -t 3 --python-exit-code 1 \
  -P "$PWD/$tools/bomber_and_seller/build_actions.py" -- "$stage/new-performances.blend"
```

Blender containers need not be byte-identical when re-authored; the checked-in library is the pinned production input. Both tested atlas bakes used that exact library. Their PNGs and complete partial manifest matched byte for byte; partial manifest SHA-256 `6ab368ab6c4de9a598e73157d0f2606e1bebec44401d04350fb1a4b976090013`. Local execution evidence: `.lore/local/underneath-rising-art/bomber-and-seller-bake/`. `board.png` reconstructs the actual shipped samples and anchor, not a model mock-up or Godot screenshot. `geometry.json` checks sampled ground and the two cargo attachments: Ready begins within 1.1 micrometres of the full evaluated master; the Bomber's floor is at zero within 0.2 micrometres, the Seller's within 0.2 micrometres of the native 2 mm baseline; cargo deviates by less than 1.4 micrometres from its owning bone at any sampled drawing. This is not a blanket clearance claim about future poses, or acceptance of the runtime appearance.
