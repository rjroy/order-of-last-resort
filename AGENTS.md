# Working on Barnaby's Order of Last Resort

Read the [game guide](games/company-of-unlikely-heroes/README.md) and relevant
game records under `.lore/work/games/company-of-unlikely-heroes/` before
changing the game. This is a standalone extraction of the Mind Garage game.
Preserve the existing paths: asset recipes and regression tools depend on them.
See the [project layout guide](docs/project-layout.md) for directory ownership,
historical exceptions, and live versus archival commands.

- This is an ongoing game. Do not label the product a playtest or proof of
  concept; release versions signal readiness.
- Keep accepted artwork, native models, recipes and their provenance in source
  control. Place generated captures, logs and temporary evidence in ignored
  `.lore/local/`, never as a required runtime input.
- Commit Godot-generated `.uid` sidecars alongside their source files, including
  test scripts. Move or rename the sidecar with its source so the resource keeps
  its ID. After adding scripts or shaders, run a headless editor import and
  check `git status` for new sidecars. Do not commit the `.godot/` import cache.
- Verify gameplay changes with reproducible checks and retain relevant tests.
  Automated checks do not establish human enjoyment.
- Test the game in native Godot, not in a browser. Use a browser only when
  explicitly testing browser-specific behavior. This is a rare exception, not
  part of routine gameplay verification.
- Preserve experiment records, claims, approvals and human contributions.
  Player feedback is evidence from Ronald, not a representative sample.
- To add a recruitable hero, start with [Adding a playable class](docs/adding-a-playable-class.md).
  Follow it from class design through recruitment, combat, art, sound and
  verification in the running game. The [model-a-class skill](.agents/skills/model-a-class/SKILL.md)
  covers concept and model review. Concept approval starts the build. Final
  approval of an asset for the game means integrate it immediately and verify it
  in native Godot. Record the approval without a separate acknowledgment and
  show the runtime evidence without asking again for permission or seeking
  routine acceptance. Respect explicit standalone or limited requests and raise
  consequential blockers.
- Use the retained discovery and mechanic skills for new mechanics. Shared
  research under `.lore/work/shared/` is context, not authorization to build.
- For encounter balance, use [road mission design](docs/designing-road-missions.md)
  at commission forks and [finale design](docs/designing-commission-finales.md)
  at named destinations. The finale balance pass is tracked in `olr-yfl`.
- For scripted road baselines and carryover scorecards, use the
  [road-playtest skill](.agents/skills/road-playtest/SKILL.md).
- Do not overwrite accepted originals or treat disposable captures as source.
  Record how to reproduce evidence and distinguish design proposals from work
  the user has approved.

The historical records may mention Mind Garage issue IDs and old source commit
IDs. They are provenance, not a live issue tracker in this repository. See
[MIGRATION.md](MIGRATION.md).
