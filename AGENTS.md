# AGENTS.md (client)

Read `docs/ARCHITECTURE.md` first, then `docs/PLAN.md` for your milestone and `docs/PARITY.md` for what "done"
means. The web edition is at `../majo-no-tabitabi-public` (sibling folder): read its `AGENTS.md`,
`docs/JOURNEY.md` and `docs/api/<system>.md` for the behaviour you port. Port behaviour and numbers, not the three.js
structure.

## Rules

- **Never disturb the maintainer's desktop.** Run Godot only through `tools/godot.sh`, never `/Applications/Godot.app`.
  Tests, imports and scripts run `--headless`. Anything that renders goes through `tools/shot.sh` or passes
  `-- --offscreen [--size=WxH]`: the game renders at full size into its viewport, while the OS window is 1x1 px
  off-screen inside a background agent bundle, with no Dock icon, no focus and no crash dialog. Batch captures in one
  run with `G.sys("debug").capture(name)`. End runs by quitting, not by kill or timeout.
- Work in your own git worktree of this repo (`git worktree add ../majo-client-<name> -b <branch> main`). Commit to
  your branch; the maintainer session merges. Never commit to main yourself.
- Own only the files your brief names. Shared files (`systems.json`, `core/game.gd`, `project.godot`,
  `data/quality.json`, `docs/PARITY.md`): change them only in small, separate commits, and say so in your report.
- Every system: `systems/<name>/<name>.gd` + a row in `systems.json` + a `tests/test_<name>.gd` + a section in
  `docs/systems/<name>.md` (how it works, numbers carried over from the web, what is still missing).
- Cross-system access goes through `G.sys(...)` / `G.emit(...)` and copes with null. No per-frame allocations in
  `_process` / `_physics_process`; nothing walks the whole scene per frame.
- Player-visible text comes from locale keys (`G.t`). New keys go in `data/locales_client.json` (merged over the
  converted web text).
- Keep a `PROGRESS.md` in your scratch folder (`.tmp/<name>/`) and update it as you finish pieces, so a cut-off run
  resumes. Don't delete anything outside your own scratch folder.
- Clean as you go, not only at the end. Once a capture, frame sequence, log or throwaway build has done its job,
  delete it from your scratch folder. When you report, leave only `PROGRESS.md`, the few images your report points
  to, and anything the report names as still needed. The maintainer removes your worktree after the merge.
- **New maps, regions, landmarks, biomes:** start from the most beautiful real places with that landform. Study their
  photos, geology, tree cover by altitude and aspect, flowers, water and settlements, then add the magic on top so it
  follows the real logic. List the reference places (what is borrowed, and why) in the system doc. Inspiration from
  real places is welcome; copying another game's map is not.
- Commits end with "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>". Use the noreply identity (repo
  config). No absolute personal paths, emails or secrets in committed files. Paths to the web repo belong in docs
  and tools only.
