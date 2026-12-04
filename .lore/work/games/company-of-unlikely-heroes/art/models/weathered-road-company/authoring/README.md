# Historical authoring sources

The accepted concept and editable masters are [one directory up](../README.md).
The files here record how they were made. The original scripts were preserved
byte-for-byte and refer to the former scratch layout; do not run them as-is.

- [Concept command and prompt](native-command.historical.sh) and [generation
  record](native-run.jsonl): one authorized generation on November 29, 2026,
  through Codex CLI 0.172.0 with native OpenAI ImageGen. The backend model was
  not reported. [Stderr](native-run.stderr) and [exit status](native-exit-status.txt)
  are included. This is a record, not authorization to generate again.
- [Make an Example opening](references/make_an_example.png): the exact image
  attached to the prompt for stock figure proportions and projection, not for
  costume design. SHA-256:
  `1884af3ae9188bb5ccb6209d55bc4630ebb5f62503e5e58ab38fc4d58fe906dc`.
- [Tailoring script](build.py) and [original wrapper](run.historical.sh):
  Blender 5.2.2 LTS (`d13f752e3b9c`) modified copies of the three pinned
  [donor models](input.sha256). The construction stages were `outline` and
  `finish`. The wrapper also invoked separate scratch-only review tools that
  are not needed to run the tailoring script.

To inspect the final construction operation separately, the wrapper used the
following invocation, with `role` set to `caller`, `north`, or `south`, `donor`
set to the matching pinned donor, and `output` set to a new scratch file:

```sh
blender -b "$donor" -t 3 --python-exit-code 1 -P "$archive/build.py" \
  -- "$role" finish "$output"
```

Set `archive` to the absolute path of this `authoring` directory. The archive
does not claim a fresh rebuild is byte-identical. Do not overwrite the
accepted masters.
