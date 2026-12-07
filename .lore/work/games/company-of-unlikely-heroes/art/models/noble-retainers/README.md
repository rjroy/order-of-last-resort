# Noble and house guards: approved native models

Ronald accepted the reviewed models on 2026-12-05 (“works for ... be sure to save the models and concept art”) and requested sprite sheets and integration. The approval identifies the exact native sources below, including the Noble’s composed Ready pose. It does not establish acceptance of future sheets or the in-game appearance. The [approved lineup, prompt and concept decision](../../concepts/noble-retainers/README.md) remain in the concept archive. The lineup SHA-256 is `60f310f9b62cadc3d8c0b39402e952e194803bebf615cc07d6b4cede999ee2c1`.

| Editable source | Bytes | SHA-256 |
| --- | ---: | --- |
| [Spear guard](spear-guard.blend) | 398,583 | `f5c7ba814135504cd70c1eb77b3f49d3871064efd73c2d3fad433b39de86fe50` |
| [Noble, composed](noble-composed.blend) | 445,201 | `efdeefa2583001216bcbad9a008f3940c370a1e8b65bc41bc257c05f307b23b9` |
| [Bow guard](bow-guard-model.blend) | 498,467 | `56cb93aa1c91742fc393fc6957806021451ea21bab2fa51be642e1801d13a7c5` |

The three archives were independently hashed and match the reviewed local Blender files byte-for-byte with `cmp`. All three exact sources were previously opened and rendered in Blender 5.2.2 LTS (`d13f752e3b9c`); this archival copy did not launch Blender. The prior local review records are under `.lore/local/underneath-rising-art/noble-retainers-models/`, respectively `spear-guard/inspect.log` and `sampled.log`, `noble/reopen-composed.log` and `ready-refinement.log`, and `bow-guard/review-model.log` and `review-model/clearance.json`. Those logs and local review images are evidence, not source dependencies.

## Native handoff

All three use ground-rooted rigs, `+Z` up, `−Y` forward, anatomical left at `+X`, 24 fps, a true T bind and Ready saved at frame 1. The weapons and livery identify the house without heraldry; the Noble remains unarmed. Do not apply this livery to unaffiliated guards.

- `Spear Guard_Rig`: `Spear Guard | Ready`, `March study`, `Close thrust study`, `Recoil study`, and `Fall study`. The spear is skinned to its `implement` bone beneath `hand.R`.
- `Noble_Rig`: `Noble | Ready`, `Walk`, `Retreat`, `Hit`, and `Fall`. The exact approved file contains the composed Ready stance, not the earlier `noble-tailored.blend` stance. The Ready-only refinement checked 94 unchanged pose samples from the other actions.
- `Bow Guard_Rig`: `Bow Guard | Ready`, `Advance`, `Draw and Release`, and `Defeat`. The `draw` property flexes the stave; the string has tip and nock bones. The independent `arrow` channel is usable for the release study. Prior clearance found no tested prop/body intersections in 115 integer frames. The drop is diagnostic, not a floor-settle or proof about subframe contact.

The original [authoring and inspection scripts](authoring/) are kept separately from the masters. Run them only from private writable copies, not next to the accepted files: the spear builder writes its default filename beside itself; the bow builder requires a fresh output beside its script and the exact concept. The Noble’s builder creates the pre-refinement stage; the small refinement script documents the precise final edit but intentionally requires the earlier `noble-tailored.blend` with SHA-256 `093d80127b6420b85df01a5ad11558f37cad237fbdf97a636dcd94e7aa731ca6`, preserved in the original local work. That superseded intermediate is not an archive, bake or runtime dependency. The inspection scripts for the spear and Noble locate the existing project camera helper; they do not bake any cast art. No byte-identical regeneration is claimed.

`sha256sum -c SHA256SUMS` from this directory verifies the native archive and the exact retained scripts without opening Blender.
