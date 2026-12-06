# Preventing a Tragedy: accepted cut-paper vignette art

On 2026-12-06 Ronald approved the exact “You don’t understand” cut-paper style revision: “Preventing a tragedy -- perfect.” Review preview SHA-256 `dee31919766fbd1927f8fcf125f68c3a96643110f5a296fad6b2a37a41305210`, proof `9e0c355e2d1dba5e6ecaabeb04859e1bc60863f7ebb822ab52042a1b2fe67e6d`. The earlier painterly revision was not packaged. Native runtime appearance is a separate check.

`pose-strip.png` is the unchanged result of one native OpenAI edit through Codex CLI 0.174.0 with ChatGPT subscription login. Image model not disclosed. [Exact prompt](prompt.txt). The prior composition input joined the three registered poses without rescaling, SHA-256 `0907c461fbc495f28c83ae3ea5c86b6972c0de259a1ecb1f6907168e2e1153b9`. Style references were the Marta and Edwin runtime rest plate (`e2064ae670ba866f8336b97b2274cdfff170d2f9c26ddc9e280153c5b1711d71`) and the accepted Powder rest plate (`8c7874dd0038bda3a60e3d8715e8610452c3135dfd19c2bfaa30b1fc0c725e6d`). Native receipt: `~/.codex/generated_images/01a24d22-ed5e-7f23-9994-63fb46e4947d/exec-c651453b-d7af-49ea-ae44-0a55ff94d613.png`. [Source hash](source.sha256).

Inset square crops remove panel edges; the first crop stays fixed. The matte covers the Bomber and the immediately exposed background, not Edwin or the Noble. Use 720 × 720 `rest.png`, place `patch-pivot.png` at `(0, 110)` at 3.6 s, then switch to `patch-exit.png` at `(0, 110)` at 4.16 s. Apply just one replacement over rest. Hold the exit until dismissal. [Dialogue](caption.md): Edwin asks from 0–1.5 s, the Bomber replies from 1.5–3.6 s, and captions clear before the pivot.

### Rebuild

Use Bash and ImageMagick 7.1.2-36 Q16-HDRI. From this directory run `bash bake.sh NEW_OUTPUT_DIRECTORY`, using a destination that does not exist. The recipe checks source identity, exact RGB patch reassembly and the [baked bytes](runtime.sha256). The edit references are documented provenance, not build dependencies. It reproduces the exact approved runtime PNGs from the archived native strip and does not regenerate the edit.
