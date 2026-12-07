# Learning the Truth: accepted vignette art

On 2026-12-06 Ronald approved the exact offline artwork and motion (“Learning the Truth -- good”). Review preview SHA-256 `d7da51c8f4da00adfb164860df6e5bcf408352e096577c2655dd6953490a0adf`, proof `88c959a0edd61a42b357bec7308dee4bd220f85c4ea2ad418003619a6230c274`. Native runtime appearance is a separate check.

`pose-strip.png` is the unchanged native OpenAI output from one attempt through Codex CLI 0.174.0 with ChatGPT subscription login. Image model not disclosed. [Exact prompt](prompt.txt). Native receipt: `~/.codex/generated_images/01a24cec-1eb5-7413-a96e-34d88c021bf6/exec-7a02475b-497d-40ee-93fa-7f7f9c6697f4.png`. [Source hash](source.sha256).

The recipe locks the first square and takes only the thumb, corner of the paper, cuff fold and immediate contact area from the second. `registration.env` contains the reviewed alignment and matte. Use 887 × 887 `rest.png` and place `patch-final.png` at `(333, 492)` at 1.8 s, held until dismissal. The report contains no readable text; its meaning is in the separate [caption](caption.txt).

### Rebuild

Use Bash and ImageMagick 7.1.2-36 Q16-HDRI. From this directory run `bash bake.sh NEW_OUTPUT_DIRECTORY`, using a destination that does not exist. The recipe checks source identity, exact change bounds, exact RGB patch reassembly and the [baked bytes](runtime.sha256). The runtime PNGs match the reviewed assets byte-for-byte. It does not rerun generation and needs no local review files.
