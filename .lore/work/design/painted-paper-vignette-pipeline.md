---
title: Painted-paper vignette pipeline
date: 2026-12-03
status: draft
tags: [vignettes, story-art, limited-animation]
modules: [book-presentation]
---

# Painted-paper vignette pipeline

`olr-3uz`. Ronald chose painted cut paper for a fairy-tale vignette between
Marta and Edwin. The right-hand panel of
`.lore/local/vignettes/olr-3uz/marta-edwin-style-comparison.png` established the
material, not the final pose or composition. This local sheet is not tracked.
Include it in the authoring handoff; if missing, obtain the selected reference
before generating the base plate. The following is a pipeline recommendation,
not authorization to make or integrate the art.

**Motion direction selected:** Ronald chose the left-hand **Hard Cut** version
of `.lore/local/vignettes/olr-3uz/motion-study/playback/output/comparison.gif`.
Use held poses with crisp swaps as the default for this vignette. The three
Codex poses, registered with scripted local masks, kept the page still without
hand drawing. The short blend doubled the armor edge in the comparison.
This records the preview choice, not production or runtime acceptance.

**Production ownership:** The agent handles image generation, masking,
pose edits, export and Godot setup. Ronald directs the look and judges
reviewable playback; no drawing or art-tool operation is expected of him.
If a pose can't be made convincingly with the available tools, simplify the
motion or recommend a held still rather than handing off a manual art task.

## Default: one fixed painting, a few discrete poses

1. **Codex: a full-size hero plate.** Use the chosen concept for material and
   approved hero art for identity. Stage Marta with her chin toward the
   bandage and Edwin already looking at her. Keep the view fixed and leave
   room for readable book text outside the painting. Generate and review one
   intended base image, not a new full image per pose. Independent generations
   tend to redraw exactly the things that should hold still.
2. **Scripted 2D assembly.** Start with the tested route: ask Codex for a
   registered pose strip, extract the poses, and composite changed regions
   onto the first pose with reproducible masks. Keep the script, art inputs,
   and mask coordinates as the editable master. Freeze the base once selected. Keep the
   book illustration and unaffected scenery on a fixed plate; redraw only
   the region that changes. Use registered layers for Marta's eyes and
   Edwin's pauldron. Try the bandage fold only if the eye and shoulder test
   works; it may need a single replacement patch for the overlapping hands,
   bandage, and their shadows. Paint behind any piece that moves enough to
   uncover pixels. Include the affected paper-edge shadow in the replacement
   and feather only where needed to join the unchanged base, not along the
   visible cut edge. Krita is optional for agent-owned retouching, not required.
   Codex can propose a difficult replacement pose if
   separately authorized; composite the useful region by hand rather than
   accepting a regenerated background or face.
3. **Godot: playback, not image creation.** For the review, export complete
   pictures from the same registered master. For shipping, prefer one base PNG
   with small lossless overlays. Give each patch family fixed bounds and an
   integer top-left origin in base-plate pixels. Compose in those coordinates
   and apply one scale and crop to the whole illustration, not separate book
   fitting to each patch. Opaque replacement pixels cover the old pose where
   needed; transparent edges leave the plate alone. A book-local scene and
   one `AnimationPlayer` with discrete keys
   can switch overlay visibility or textures; no skeletal rig, shader, or
   custom timeline is needed. Put dialogue and captions in Godot, not the
   raster. Start at rest, hold a quick sideways look, go back to the bandage,
   then let Edwin's shoulder settle and hold on the final picture. Three or
   four **held pictures** are enough to try; don't interpolate the rest of
   the page, loop the exchange, or pan the camera.

Keep the accepted plate, editable assembly sources, placement/export recipe and
provenance in the game's `assets-source/` structure. Put only needed runtime
textures and their import metadata under `assets/`. Keep experiments and
captures in ignored `.lore/local/`. The game should not need Codex, Krita,
or Blender to play the vignette.

## Alternatives and the first check

- **Flat frame sequence:** Use this for the review and retain it for shipping
  only if overlays prove awkward and the texture cost is acceptable. It gives
  the simplest playback and preserves shadows as authored, but duplicates the
  plate in texture memory. Check the actual browser build if shipping that
  way; don't assume compressed file size is GPU cost.
- **Blender to 2D frames:** Only when a shot needs credible turns, occlusion,
  or reusable motion across scenes that replacement art can't sustain.
  Try textured flat planes and an orthographic camera before building 3D
  characters. Bake back to registered images using the same plate coordinates;
  hold the illustrated look, camera and paper edges. Not needed for this exchange.

**Decision:** Test one fixed shot in a scratch Godot project under ignored
`.lore/local/`, outside the game's export root. Keep both the scene and
candidate textures there until accepted for runtime use. Leave guild unlocks
and persistence alone. Use only the glance and shoulder settle initially.
Watch the flat-frame review at intended book size and ask whether the exchange
reads as reluctant respect rather than concern. Toggle between exported poses
and difference them outside the marked regions at authoring resolution;
untouched pixels should match. If shipping overlays, separately check the
**actual Godot overlay composite** through every pose at the intended book
size and a smaller window to catch registration drift, gaps and shadow seams.
The flat-frame review does not cover runtime patch placement. Keep a readable
held still as the no-motion presentation if the vignette proceeds.
Eligibility, presentation timing, and integration remain separate decisions.
