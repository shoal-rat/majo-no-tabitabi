# Old-save fixtures (story)

Saves written by the client's `main` code from before the round-4 story port (episode two in its old 14 steps, no
episode three, no step ids in `quests.*`). They were made by jumping to the step with `Q.debug_skip_to` and saving with
`S.save()`; the player's height was set to the ground at home, since the jump does not move her.

| file | old state | the port must |
| --- | --- | --- |
| `old-ep1-done.json` | episode one done, `mages` step 0 (lake) | continue at `lake` |
| `old-ep2-lodge.json` | `mages` step 6 (lodge) | continue at `lodge` (step id kept, index moved) |
| `old-ep2-course.json` | `mages` step 8 (course), 2 rings flown | continue at `course` with 2 rings |
| `old-ep2-clue.json` | `mages` step 10 (clue) | continue at `clue` and play on to the end |
| `old-ep2-done.json` | `mages` done, `majo_finished` | offer episode three (`flowers` at `woods`) |

`tests/test_story_old.gd` loads each one as the save and continues.
