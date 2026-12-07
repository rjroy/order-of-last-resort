# Bomber and Seller: approved Blender models

Ronald accepted the exact reviewed pair and authorized integration on 2026-12-05: “These work for me.. finish up the integration”. This is acceptance of the native models, not of future sprite sheets or their in-game appearance.

| Editable source | Bytes | SHA-256 |
| --- | ---: | --- |
| [Bomber, nose refinement](bomber-nose.blend) | 582,065 | `0707752925d6ee70f12fa4af7d0164383d6b2c456869854709f82e0970f06ed1` |
| [Seller, v5](seller-v5.blend) | 510,799 | `169e995c9b4b51ba9f1aa6ae9e6a316eb2a6b59b347d2a444d26bb8299143105` |

Sources: [approved paired concept and prompt](../../concepts/bomber-and-seller/README.md) and [approved Underneath species reference](../../concepts/underneath-bat-folk/README.md). Both archived `.blend` files are byte-for-byte copies of the exact reviewed files. Run `sha256sum -c SHA256SUMS` from this directory to verify them without launching Blender.

## Rig handoff

The native files were authored and independently reopened in Blender 5.2.2 LTS (`d13f752e3b9c`). Both use metres, a ground-rooted rig, `+Z` up, `−Y` forward, anatomical left at `+X`, 24 fps, `Neutral T` bind and `Ready` saved at frame 1. Materials are procedural. The approved images and local review files are provenance, not files the models need to open. The prior board-size proofs used the project's cast camera registration helper.

- `Bomber_Rig`: `Bomber | Neutral T`, `Ready`, `Pursuit`, `Close reach`, `Hit`, `Fall`. The closed shoulder bag is part of the costume. `Fall` is a deformation study, not a floor-settled defeat clip; fingers are editable geometry, not separately rigged.
- `Seller_Rig`: `Seller | Neutral T`, `Ready`, `Escape step`, `Hit`. Parcel follows `fore.R`, purse follows `hand.L`. No attack study.
- Folded arm-to-side membranes use arm-driven ribs. The prior checks sampled all 83 integer study frames for Bomber and all 40 for Seller. They found no tested non-neighbor wing self-overlap or coat crossings beyond the intentional root strip. This does not certify subframes, new retargeted poses, all cloth contacts, or flight.

The read-only reopen and render evidence for these exact hashes remains in `.lore/local/underneath-rising-art/bomber-and-seller-models/`: Bomber `bomber/nose-review.log`, `bomber/audit-nose.json`, `bomber/wings-nose.json`; Seller `seller/review-v5.log`, `seller/proof-v5/audit.json`, `seller/wings-v5.json`. Both prior review logs record unchanged source hashes; the corresponding `.exit` files record status 0. This archival pass did not relaunch Blender. Earlier masters, local authoring scripts, logs, and captures are not archive dependencies; no byte-identical procedural regeneration is claimed.
