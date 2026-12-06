# Bringing This to an… Beginning: accepted clench vignette art

On 2026-12-06 Ronald approved the open-hand-to-clench revision (“Beginning -- good”). Review preview SHA-256 `fa6b78e6ad4545a08526d0318c829ff8da5639ef52299d5bf30a0d8f5af59e2b`, proof `28861a49ae1ef6f541446c0dd25bbab2d9c354dfd4abe581a5c69aa43e06800b`. The intact-looking stone risers remain visible in this exact art. Native runtime appearance is a separate check.

`pose-strip.png` preserves the original unchanged native OpenAI strip, produced once through Codex CLI 0.174.0 with ChatGPT subscription login. Image model not disclosed. [Exact prompt](prompt.txt). Native receipt: `~/.codex/generated_images/01a24cec-1eb5-7d31-927f-ec8c9b9c5159/exec-0abc28b1-e8c1-4f68-98bf-748c9b0cb6cb.png`. [Source hash](source.sha256).

The clench revision reverses the two original poses, with no new generation. The recipe takes the original first panel as the final fist pose, then uses the original registration mask in `registration.env` to bake the open hand as rest. It crops the tight difference of the reversed pair to recover the exact accepted patch. Use 887 × 887 `rest.png` and place `patch-final.png` at `(579, 462)` at 1.8 s, held until dismissal. [Caption](caption.txt) stays outside the art.

### Rebuild

Use Bash and ImageMagick 7.1.2-36 Q16-HDRI. From this directory run `bash bake.sh NEW_OUTPUT_DIRECTORY`, using a destination that does not exist. The recipe checks source identity, exact change bounds, exact RGB patch reassembly and the [baked bytes](runtime.sha256). No original-order registered images or previews are needed. The runtime PNGs match the clench revision byte-for-byte; this is not a recipe for generating a new drawing.
