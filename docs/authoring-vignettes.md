# Authoring character vignettes

Vignettes are short stories about how the heroes change around each other.
Default to one illustrated page per scene. Add a page only when a new picture
earns the turn, not just to reveal another line of dialogue. The first scene,
Marta and Edwin, unlocks as **Not So Bad** in [Guild honors][preview] after
three recorded commission wins with both heroes. The command-line preview
remains independent of the guild save.

## Make the page move

1. **Choose the beat.** Decide what each pose tells the player. Marta's eyes
   flick sideways, she looks back down, and Edwin's shoulder settles. Keep the
   camera, page, and scenery still. Write the caption separately from the art.
2. **Draw the poses with Codex.** Supply the accepted character references and
   painted cut-paper style, then request aligned key poses in a single strip.
   Keep the framing fixed and ask for specific changes, not interpolated
   motion. Inspect the saved strip before making derivatives.
3. **Register the changes with ImageMagick.** Use the first pose as the fixed
   base. Mask in only the areas that change, including the relevant shadow
   or newly uncovered background. Compare the whole poses before cropping
   small replacement PNGs. Keep patch origins in integer pixels relative to
   the base image's top-left corner. The agent handles the prep; Ronald
   directs the look and reviews playback.
4. **Play the cuts in Godot.** Draw the base and the current patch together
   with one aspect-preserving transform. Hold each pose, switch with a hard
   cut, and hold the last pose rather than looping. The slight change in the
   cut edge is part of the look. Broad blends can double paper edges. Keep
   dialogue as UI text, not pixels.

Krita and Blender are not required for this pipeline. Try a simpler pose
change before introducing manual paint work or a rig.

## Keep and verify

- Keep the accepted source strip, reproducible bake, and review receipt under
  the game's `assets-source/vignettes/<id>/`. Put the packaged textures and
  import metadata under `assets/vignettes/<id>/`. Keep scratch comparisons
  and captures in ignored `.lore/local/`; the game and the source-only bake
  must not need them.
- Reassemble each pose to verify that the patch matches the intended pixels
  and leaves the rest of the plate untouched. Then inspect the actual Godot
  page at normal and smaller sizes. Look for seams, patch drift on resize,
  legible caption text, and whether the gesture reads at book size.
- Use the [Marta and Edwin asset recipe][recipe] as the worked example. It
  records exact inputs, offsets, commands, and pixel checks. The
  [vignette design record][design] explains the choices and alternatives.

[preview]: ../games/company-of-unlikely-heroes/README.md#play-a-vignette
[recipe]: ../games/company-of-unlikely-heroes/assets-source/vignettes/marta-edwin/README.md
[design]: ../.lore/work/design/painted-paper-vignette-pipeline.md
