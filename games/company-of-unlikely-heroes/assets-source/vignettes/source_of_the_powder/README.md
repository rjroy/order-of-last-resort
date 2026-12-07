# The Source of the Powder: accepted vignette art

Ronald approved the exact offline playback on 2026-12-06 (“looks great”) and confirmed “Source of the Powder -- good.” Review preview SHA-256 `ee351e61dd5ed5c156ab77e8ccec0dbf2618e8a09bc5ad971a399613cc27610b`, proof `a5bfb49b5216cfb69ebc6d93d1b785ff1766d9033a83979367655b733b6fb00c`. Native runtime appearance is a separate check.

`pose-strip.png` is the unchanged native OpenAI output, produced by the authorized absolute-path attempt through Codex CLI 0.174.0 with ChatGPT subscription login. Image model not disclosed. [Exact prompt](prompt.txt). Native receipt: `~/.codex/generated_images/01a24ce0-c391-7401-8646-40bc523fc2cd/exec-1f986d1a-2dc0-42fb-b9bf-dc2b6e3f7e2d.png`. [Source hash](source.sha256).

The bake holds the first sheet still, samples only the release from panel two, then adds the look from panel three without changing the release. Coordinates are in the 724 × 724 rest image. Apply only the current replacement over rest; the look patch already contains the released hand. Start without a patch, place `patch-release.png` at `(100, 435)` at 1.8 s, and switch to `patch-look.png` at `(100, 196)` at 3.0 s. Hold it until dismissal. [Seller caption](caption.txt) is separate from the pixels.

### Rebuild

Use Bash and ImageMagick 7.1.2-36 Q16-HDRI. From this directory run `bash bake.sh NEW_OUTPUT_DIRECTORY`, using a destination that does not exist. The recipe checks the original source digest, reassembles both registered poses for exact RGB comparison, and checks the [baked bytes](runtime.sha256). It needs no staged review files or generator. The shipped textures are byte-identical to the reviewed rest and patch PNGs. The recipe does not regenerate the painting.
