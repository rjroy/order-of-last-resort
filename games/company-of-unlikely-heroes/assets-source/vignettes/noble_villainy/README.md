# Noble Villainy: accepted first-tread cut-paper vignette art

On 2026-12-06 Ronald approved this exact cut-paper style revision: “Noble Villiany -- looks good.” Review preview SHA-256 `762f9dbc26379935943f895bb63cc97a03734484ab41af46527a312c34819807`, full-page proof `f0e71e1b059ff1a8e264c776074afc92869184f7ce984d60b7f861df50483b02`, contact proof `7522c0f3b94664b204861c659d888e13e8fb99db120c60fd2c1ee7fef1b40727`. Native runtime appearance is a separate check.

`pose-strip.png` is the unchanged native result from one OpenAI attempt through Codex CLI 0.174.0 with ChatGPT subscription login. Image model not disclosed. [Exact prompt](prompt.txt). Native receipt: `~/.codex/generated_images/01a24d22-bcd5-7ec1-a697-5665fb66c185/exec-aec3bc29-a551-4e51-9c7b-40d1ad999a4e.png`. [Source hash](source.sha256). The two prior pose references had hashes `a3ebc2aca29bb6955d4f19f67eff11478a9b2e1f462c41cf0c95bfe76986a640` and `b70586df29231611e952fbb5b7831da236bee7a86173e83f4b583d4ec25ac233`; neither is a build dependency.

Freeze the planted right-hand panel and register only the raised lead leg, nearby hem and shadow from the left. Use the resulting 887 × 887 lift as `rest.png`; place `patch-contact.png` at `(452, 510)` at 1.6 s to restore contact. Hold until dismissal. [Caption](caption.txt) stays outside the art.

### Rebuild

Use Bash and ImageMagick 7.1.2-36 Q16-HDRI. From this directory run `bash bake.sh NEW_OUTPUT_DIRECTORY`, using a destination that does not exist. The recipe checks source identity, exact RGB patch reassembly and the [baked bytes](runtime.sha256). It needs only the packaged native output and recipe, not the intermediate art, references or previews. The shipped textures match the exact approved cut-paper PNGs; the recipe does not regenerate the painting.
