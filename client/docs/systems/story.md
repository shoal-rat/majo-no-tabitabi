# Story: quests, dialogue, cast, scenes, spar, onboarding

### The final gust

The lift target has a clover bed at the original sensor. The swarm spirals
to the animated brim. The teacher holds her height until the answer ends,
even if the reader pauses on the first line. Within 3.6 seconds of the
prompt a wave gets a reply 0.34 seconds later. Otherwise the teacher calls
on her own. Both paths lead to the same turn and 5.86 second departure.
The camera yields to movement. Dialogue clicks belong to the reader.

`glade_goodbye.gd` uses the real pupil and NPC throughout. It reuses the
clasp reach for a look down at the pin without granting another one.
A cancelled flight returns false to the scene and releases the player's
gaze. The beat adds no save fields. `test_glade_farewell.gd` covers late
input, reading, a missed wave, camera takeover and starting over in flight.

### The trial in the clearing

The sound and spark come from the common palm target of `trial_clap.gd`. The
brief glance can yield to movement. Its pose never owns the input lock.
`scenes.gd` drives both the quill in `trial_gust.gd` and the ground dial from
the same time remaining. Leaving the arena clears the pair and restores the
objective marker. Returning starts a fresh windup with the previous tally.

The 1.72 m rim is inclusive. A pupil beyond it is clear. Inside, a raised
barrier or an active dodge also earns one success (test even a dodge too late
to leave the disc). Stationary hits still advance the story's fallback.
Use the normal combat feedback for a guard, parry or dodge, without spawning
an enemy or incrementing a kill count.

The clearing scene uses the existing seven second window to catch the ice
butterfly. Movement stands the pupil up immediately. The ice may also melt
untouched. The grass crown follows the original 2.6 s throw and 1.6 m dodge
rule. Only the original crown result is persisted. Each interaction replaces
the destination pin with its current instruction. The ice lands on a live
palm. Two separate scooping arcs animate the teacher's demonstration and
end when the player advances. Mesh wings hinge at the thorax. Blades and
flowers are woven through the wreath. Neither prop needs a sprite atlas.

`clearing_pair.gd` measures a kneel beside the pupil, allowing the two
actors inside the usual separation distance only until the response. A
steep drop or a missing actor falls back to ordinary dialogue. The physical
player stays on her own mark. The ground skirt uses two live knee angles,
with a separate ankle correction from the breakfast pose. `test_clearing.gd`
checks the final cloth above both knees, the quiet route, a cancelled reach
and the return to ordinary animation. The full route catches and dodges.

### Charcoal on the fallen birch

The four marks face both sides of the timber. A small wind released within 48 cm of
a visible branch solves the ray from the casting hand to that point. Both the lens
and the hand must have a clear path. Bare green branches use the same test. The
ordinary reach (2.5–10 m), splintering at close range and aid after repeated
misses are unchanged. The sideways glance at the treeline yields to input.

`apprentice.vars.charcoalBoughs` is a four-bit mask in left-to-right branch order
(local +X). Only the four marked twigs can be saved. Continuing mid-lesson
reconstructs the fallen transforms from the two terrain samples under each
twig, then arms the lesson at the last casting position. In older saves an
unstarted lesson is empty and a finished one has all four marks down.

### The glass jar on day four

Taking the jar starts a continuous scene. The table pin disappears. On the first page of the journal the
player may ask for an observation, a more precise description and finally one marker, in that order. Ask
at the table for the same advice. The third hint sticks to the moving animal and can be put away. Walking
elsewhere or collecting a different animal does not switch the subject. Five dots keep count.

`apprentice.vars.glassJar` stores distinct site names, bounded fright counts, the open plank, the two
one-off reactions and the current hint. The scene writes on pickup, uncovering, catches and clue requests,
and resumes in place while the step is still current. No recorded jar means the old table interaction.
Older versions kept progress on the call stack, so a save they already wrote cannot tell us which animals
had been caught. Releasing the last animal in dialogue clears the record.

`gecko_garden.gd` holds contact planes measured on visible triangles. Dashes last 235 ms with a 530 ms
calm interval between frights. The little moth and the animal share one opaque surface. A felled tree
sends the animal to the base. The movable cover belongs to craft, with its own knotted handle, and an
uncovered gecko steps off the plank's footprint. `tests/test_gecko_hunt.gd` uses real save and continue
at two catches, at uncovering, and at four catches. The chapter route also takes the plank last.

The table, stools and porch bench have shaped surfaces and physical tops. At the fourth breakfast an
empty jar takes the place of the bread. Once lent, it is absent even on reload. Five display copies of
the caught animals briefly appear when Fran opens the jar. They are never interactive. Leave the line
as early as desired. A chapter transition clears the performance, including the lid and the copies.

`actors/bench_cloth.gd` derives two corrective shapes from the existing retargeted clips and skin weights.
Only the coat, lining, dress and their trim on the seated host opt in. Cache the shapes per source mesh.
Reading from behind a seated speaker does not turn the seat. Resting hands and boots are posed in the
skeleton modifier. `tests/test_tea_table.gd` samples the deformed cloth against the board, the wrists above
the lap and both soles on the hillside during `skeleton_updated`, before the engine restores the input pose.

### Supper in the courtyard

`yard_table.gd` shares the cottage's joinery, linen, crockery and loaf. Its two seats at ±0.78 m
support the family at dinner, packing and homecoming. The lamp turns on with `sky:night`. The father
uses his seat directly, including when mother gets up to the mirror. Seated loops keep the feet
and hips still when watching the visitor or gesturing. Mother's apron and skirt use two cached
bench corrections. Her boot trim stays on the feet. `no_step` on the wood prevents a casual walk
turning into an automatic step up onto the bench. Landings still use the real table and bench tops.

Before these props were solid, a save could put the visitor in the middle of the table. On
restore, test the saved capsule against the local planks, including the first floor snap on
heightless saves. Only an overlap can pick a nearby level position, with full body clearance.
No new save fields. `test_yard_table.gd` follows the reload, walking, dinner and return home.

At an oblique angle, frame a seated answer against the speaker's expected gaze. Candidate views
test both listeners, the foreground and the edges of the picture, once per speaker change.
A listener nearer to the lens than the seated speaker and within 0.6 m of the picture's edge makes a view dearer (`depth < span`):
no hand of theirs hangs into the corner.
A wall can shorten the distance or prevent the shot. The conversation never rotates the seat.

### A sheet beside the line

The two existing interactions after the butterfly trail take place on the objects in the lines. The
first is on the fallen cloth (pick it up or direct wind towards it). The second is under the blue
awning. The basket points out the route but the shelf never waits for the animation. After loading a
save by the house it hovers over the shelf. After delivery it stays there for the remaining lessons.
The summer downpour darkens the same two cloths as they take on water.

To change the blocking of a base `talk` or `object`, `steps.json` accepts a `restage` list. Each row
has `quest, id, anchor, prompt, scene` and an optional `requires`. The client turns that interaction
into an object at the new anchor, leaving its slot, id, advancement and grants intact. Only the two
laundry interactions use this. Test both a new walk through the woods and a save already at the line.
The former includes the low reverse shot across the basket. `tests/test_story_cottage.gd` covers the
old slots, pickup, wind, first delivery and re-entry.

### Following the butterflies

The first line cuts back along the first flight if the player is still. Once the cloud leaves, the
compass and the quest pin follow the group as it moves. No pin is placed at the final clearing.
Moving slowly, scattering, waiting and the six rests still use the same rules. The wings have a dark
rim and a scatter of yellow spots. Each pair folds in a shared mesh. There is one draw surface for
the entire group. `tests/test_butterfly_trail.gd` covers the initial bearing, the mid-flight target
and cancellation before meeting the teacher.

### The loose leaf

After supper the compass leads around either end of the house. The garden scene and
its optional memories need an approach from outside. Packing later uses the indoor
bookshelf, so the two interactions cannot pull the player through the same wall.

At the back window, face the books from the middle or step to either shutter for an optional memory.
The page turns broadside over the yard. Its gold trail, objective and directional hint follow the same
moving point used for the wind test. A successful cast lands a physical sheet under the lamp and opens
the illustrated text in a screen-space margin. J → 手记 → 见闻 reads the same leaf again. The collection
flag is written before the line opens. Saves already past the window also have the leaf. The prop and
the journal echo the same climb. Both reading views reuse the same illustration and line breaks.
See `tests/test_garden_window.gd`.

| Garden window before the change | Same line with the illustrated page held for confirmation |
| --- | --- |
| ![Dialogue facing the garden](../../../docs/images/window-page-before.webp) | ![Landed page and full text](../../../docs/images/window-page-after.webp) |

### The child's pinwheel

The paper turns independently of the stick. The right hand drives the handle at the end of the skeleton
update. A close gust detaches the folded head, tries clear lanes across the cobbles, then shifts the active
objective and the pin to the actual landing. Pick it up to refit it. After five seconds on the ground the
child also offers a recall. Both routes return to the same wind band (2.5–7 m along the spell) and the
same assistance after repeated attempts. A reload restarts the exchange with an intact toy. There is no
persistent loose physics object. See `tests/test_pinwheel.gd` and the street pickup in `test_story_x_ep1`.

### The apothecary

The high shelf beside the old door is a sightline and a physical target. The exchange cuts to the
caddy when the shopkeeper names it. Wind must still pass within one metre of it. Measure the 3–8 m
strength band (2–12 m with assistance) to a stable point 1.2 m above the caster's feet, both when
showing advice and when the spell leaves the moving wand. The counter and dresser block movement and
the camera. A broken jar tumbles clear of the caster, then the next jar appears after the exchange.
For a good cast follow its arc to the felt dish, releasing the camera on the first look or step.
The passed quest step puts it back on the dish after a reload. See `tests/test_market_lesson.gd`.

### The clock-house

The painted dial shares the town's minute updates. The rooster's tapering copper neck, raised wings
and curved tail take their cues from [Olde Hope's weathercock](https://oldehope.com/american-antique-rooster-weathervane/)
and the [curved vanes and arrow on a bantam spinner](https://www.greatoutdoorgoods.co.uk/products/bantam-rooster-copper-verdigris-farmhouse-weathervane).
From street level the weights would disappear behind the gable. The boot is on the first ridge tile
and the north star faces the player. The shaft and brass centre have collision. Only the bird turns.

`weathercock.gd` owns the wind lesson. In a 3 m radius and within 30 m, a gust sets the bearing
for 1.1 seconds. Then the west breeze takes over. A damped presentation angle preserves the original
0.42-radian tolerance and the five continuous seconds. The lights, notes and count advance together.
The third reset offers timing advice. The fifth widens the target to 0.75 radians and lowers the
requirement to three, without counting the same departing gust again. The examiner says the right
count in both cases. The lights stay on across later visits. The orbit returns to the street toward
the fountain unless the player is moving. `tests/test_market_lesson.gd` checks the bearing, count,
wind resets at the assistance threshold and completion on real spells.

### The neighbours' fountain

The low rose stone basin and plantings draw on [Eguisheim](https://monumentum.fr/monument-historique/pa00085418/eguisheim-fontaine-datee-de-1557-situee-devant-lecole-des-filles).
The ring courses, metal fittings and compact footprint follow the [Fontaine de la Sinne in Riquewihr](https://monumentum.fr/monument-historique/pa00085602/riquewihr-fontaine-de-la-sinne).
Our swallows bring back a letter. Four curved jets narrow as they fall, and their highlights,
foam, expanding rings and spray share the same impact points. The hollow octagon has an interior
floor just below the water, a collidable lip and a central post. The stone and water each occupy
one draw before shadows. One spatial ambience fades on the 18 m street and releases its voice
outside it. Rose bushes flank the scene, without covering the view from the clock-house.

The baker and gardener stay together from the clock-house visit to the forest edge.
`fountain_listening.gd` runs their conversation in play, including eyelines, handover and
the occasional speaking accent. Getting too close (under 3 m) or making noise interrupts
once. A three-second quiet interval can start only beyond 3.12 m and within earshot (7 m).
Leaving quietly stores the line index, not its half-elapsed timer. Captions, lips and gaze
are restored together and released on interruption or cancellation. The old 2.93 m loop,
a second spell and actually proceeding to the forest are in `tests/test_market_lesson.gd`.

## Finding a missed destination

`systems/quests/search_help.gd` runs on the quest tracker's half-second
clock. It uses movement, held movement input, camera turns and the closest
3D distance seen for this goal. Progress of 5% (bounded to 2.8–8 m), arrival,
a different objective or a new search area cancels the visible clue.
A teleport, respawn or new game starts a fresh search. Idling for six
seconds clears accumulated effort. Heading off on a detour stays quiet.

A fruitless circuit takes 17 s nearby or 29 s farther away. Searching in
place takes 28 or 48 s. Nine seconds of sustained movement input against
an obstacle also counts. The first card lasts 10 s. It uses a contextual
landmark or the objective and a compass direction. A floor difference of
at least 5 m is called out immediately. After at least 26 more seconds of
unsuccessful searching the card gives a measured bearing and highlights
the relevant coin. Further cues wait 90 s.

A followed byway speaks for itself, and gives nothing away where it asks her to look around.
Use the current wind route, ferry state, personal bearing and tracked
errand before looking up the remaining story targets. The opening arch
keeps its name and precise location hidden. The collection errand only
suggests uncollected stars within 105 m. A solved mechanism can point to its
visible, unclaimed chest within 36 m. A player bearing or errand keeps
its own marker. No clue changes a quest, reveals the map or writes a save.
The hints setting, lessons switch, dialogue, menus, races, combat and
tutorial cards take precedence. `tests/test_search_help.gd` exercises
detection, state transitions and the HUD.

Port of the web journey's three chapters (round 2: episodes one and two at web 2.1.0; round 4: episode two retold
in 30 steps, episode three 「如花般的少女」 and free travel, web 079f11a: `src/story/*`, `src/core/interact.js`,
`src/gameplay/onboarding.js`, the eclipse clock of `src/world/journey-weather.js`). Same steps, guards, numbers and
locale text as the web; the web stays a three-chapter trial, the client is the full game: it has no trial end card
and no download entries, and the story goes on in the client's own story layer (below). `tests/test_story.gd` plays
the three chapters through to free travel.

| System | Script | What |
|---|---|---|
| `interact` | `systems/interact/interact.gd` | the "press E" registry (web `core/interact.js`): nearest hotspot in reach, HUD prompt, fires on interact |
| `cast` | `systems/cast/cast.gd` | the story people (web `episode-cast.js`): homes per step, streaming, facing, brooms, accessories |
| `quests` | `systems/quests/quests.gd` | the quest engine (web `quests.js`); step logic in `questdefs.gd` |
| `story` | `systems/story/story.gd` | the episodes (web `story.js`, the S): beats, outfits, providers, hotspots, update order |
| `onboarding` | `systems/onboarding/onboarding.gd` | the journal's notes: first-use coach cards (web `gameplay/onboarding.js`) |

Story helpers (children of the story node): `dialogue.gd` (web `dialogue.js`), `scenes.gd` (`episode-scenes.js`),
`spar.gd` + `spar_lessons.gd` (`fran-spar.js`, `spar-lessons.js`), `meteor.gd` (`fran-meteor.js`), `eclipse.gd`
(the eclipse clock), `stubs.gd` (stand-ins for combat and magic, see below).

Quest data (step ids, npc, anchor, action, prompt, grant) is the web's, converted: `data/gen/quests.json`. Text:
`story.*` keys of `data/gen/locales/zh_CN.json`.

## Update order

The story system's `_process` (only while `save.started`): `cast.tick` → `scenes.tick` → `spar.tick` →
`finale.tick` → `eclipse.tick` → `quests.tick` (the web's story update). Quest checks poll 4× a second in play.

## API — `G.sys("story")` (the web's S)

- `current()` → the tracked quest's step (Dictionary) or null; `current_id()`; `vars()` → its counters (saved);
  `chapter()` → 0 | 1 | 2 (the first chapter quest not done, `data/story/chapters.json` order) | 3 (free travel, with
  three chapters); `debug()`.
- `beats` (episode two, `mages_beats.gd`), `flowers` (episode three, `flowers_beats.gd`), `layer` (client story
  layer, `layer.gd`), `clock` (play clock, `play_clock.gd`).
- `finish_journey(skipped)` — the last chapter is over: 1.2 s later the epilogue and the credits (`run_epilogue`),
  then the banner and `free_travel()` (flag `story_free`, event `story:free`, saved). `skipped` (a test jump): no credits.
- `anchor(id) -> Vector3`, `near(p, r)` (horizontal), `ground(x, z, y_top?)` (the surface she would stand on),
  `target(step)` (stars / hoops / the NPC's spot / the anchor), `grant({spells, abilities, flags})` (never lowers a
  spell), `save()` (writes when a journey runs), `state()`, `flags()`, `story_state()` (`state.story`).
- `busy` (a beat is playing), `session` (bumped by each `start()`; awaits from an older journey bail out).
- `story_outfit()` / `sync_outfit()` — until `majo_finished` the story picks her clothes (`Wardrobe.story_outfit`): on
  load, at her naming and before every beat. While episode three runs it is `elaina` again (web `storyOutfit`); her
  own choice waits in `state.story.ownOutfit` and is worn again on `quest:completed flowers`
  (`restore_own_outfit()`). `--outfit=` wins. After the journey a loaded save wears her own choice.
- `begin_eclipse()` — the weather system's when it exists (`begin_eclipse()`), else `eclipse.gd`.
- `dialogue.play(id | lines, {npc, vars, cam, keep_cam, insert, narration, skippable, skip_all})` → awaitable `{id, result, choice,
  skipped}`. Scripts are locale arrays `story.dlg.main.<id>` / `story.dlg.side.<id>` of `{who, text, expr?, act?,
  choices?, do?, if?, goto?, label?}`; `dialogue.hook(id, fn(arg, ctx))`, `dialogue.cond(id, fn(arg, ctx) -> bool)`.
  Mode `talk` while it runs (back to `play` after), the camera tries an establishing two-shot before cutting
  to a portrait on a change of speaker. A distant reply or a seated actor facing away can go straight
  to a solo shot. `narration` may supply an insert on the narrator's own line. `camera/conversation.gd` uses each actor's head height, the near-plane
  sweep, alternate sides and foreground clearance. At each new cut, nearby non-participating actors
  also contribute their actual eye positions. A head immediately behind a portrait steers composition
  to a cleaner bearing if one is free. A crowd cannot suppress the last safe angle.
  The listener is wholly in the picture or out of it: a shot whose edge runs through her face, or that shows her body
  with the eyes over its upper edge, costs more than a nearer one or one from higher up (beside somebody on a seat the
  lens stands back and rises until both heads fit). Whoever hangs in the air on a broom counts with skirts and boots.
  A shot goes along with the one it films once she is 0.12 m from her mark: down with a landing, and never more than
  0.3 m behind a rider who still has way on her.
  A non-solid prop can register a marker at face height in
  `dialogue_foreground`. Checked shots hold through consecutive lines. Cuts and the return to play do not
  interpolate through walls or change the player's orbit. The opening narration has a shot of the atlas.
  A first-line `insert` ({eye, aim, fov}) can frame a prop. The normal conversation takes over if the lens
  would intersect the world or the player's head. For example, both pinwheel scenes cut to the child's hand.
  In the canteen the narrator's words show the small table from the side (`X.TABLE_VIEW`).
  A narrator's cut to a stationary object (`object_only`) can exclude the rider layer
  from that camera, for example when reading the plate above the lighthouse knocker at arm's length.
  The world sweep stays active. On the next shot, release, cancellation or skip, the original layer
  returns. A hidden reader cannot pull focus from the object. Physical focus is disabled on Compatibility.
  `actors/line_reading.gd` articulates the actual filled text on the speaker's five mouth morphs. The optional
  macOS vocabulary refresh is documented in `tools/look/reading.swift`. The shipped lookup is tiny, offline
  and approximate for polyphonic words. No speech synthesis, player recording or change to reading speed.
  Clause pauses, a brief down-glance and each other actor's head height inform the eyes. A tap to reveal,
  choices, cancellation, narration or a cut all release the contribution. Authored vowel targets take precedence.
  Events `dialogue:start {id}`, `dialogue:end {id, result}`.
- `scenes.star_pos(i)`, `scenes.hoop_pos(i)`, `scenes.burst(pos, color, scale)`, `scenes.shake(amp, dur)`.
- `spar.active`, `spar.memory` (the recollection), `spar.stats`, `spar.last`, `spar.lessons` (`.active`, `.state`),
  `spar.start(story: bool)`. `finale.active`, `finale.time`.
- `ui.providers` set by `start()`: `journal` (quests), `map_markers` (quest targets + `travel_notes` / `wilds` /
  `errands` `markers()` when those systems exist), `lore` (the journal notes of `JOURNAL_NOTES` flags).

Hotspots (interact): the current talk / object step (radius 3.5, priority 8, also from the broom), the recollection
at the trial ground once the journey is done (radius 4, priority 5), idle talks with mother / Fran / Saya after it.

## Chapters and free travel

`data/story/chapters.json` lists the chapter quests in order (today `apprentice`, `mages`, `flowers`); `layer.merge`
links each to the next (`next` / `prev`), so finishing one starts the next. Episode two's end grants `majo_finished`
and shows the ep2 banner; episode three's end grants `majo_paper` and, while it is the last listed chapter, runs
`finish_journey()`: the credits, then free travel. In free travel nothing is gated on an unfinished chapter (trials,
encounters and pages opened earlier stay open), the journal leads with the free-travel entry (`layer.journal_extra()`,
text `story.quests.free.*`) and the note `story.notes.story_free.*`. A later chapter added to `chapters.json` moves
the credits to its end: the quest before it then ends with the `story.ui.end` / `story.ui.road` banner instead.

## Client story layer — `S.layer` (`systems/story/layer.gd`, data in `data/story/`)

How the client adds its own story without the web repo: whole chapters, steps between the web's steps, places, people,
weather cues and journal notes, as data, with the text in `data/locales_client.json`. All files are optional.

| file | shape | what |
|---|---|---|
| `chapters.json` | `{chapters: [{n, quest}]}` | chapter order; the last one ends in the credits and free travel |
| `quests.json` | `{<quest>: {main, chapter, prev, next?, steps: [step]}}` | whole client chapters or side quests |
| `steps.json` | `inserts` of `{quest, after \| before, requires?, steps: [step]}` or `restage` as above | insert client steps or move a base interaction |
| `places.json` | `{<id>: {x, z, y?, face?}}` | anchors the bake does not have (`y` absent = the ground) |
| `cast.json` | `{<id>: {asset, tint?, hair?, set?, flyer?, homes: {"quest.step" \| "quest" \| "*": anchor}}}` | client people |
| `cues.json` | `{<step id>: [cue name \| {cover, rain, warmth, wind}, x, z, radius]}` | the story's weather by step |
| `notes.json` | `{notes: [flag]}` | journal notes (`story.notes.<flag>.title/.text`) |

A step: `{id, kind, anchor?, npc?, prompt?, dlg?, scene?, r?, broom?, points?, flag?, hour?, travel?, grant?}`.
Kinds: `talk` (interact by `npc` at `anchor` → dialogue `story.dlg.client.<dlg | id>` or `scene`), `object` (interact
at `anchor`, prompt `story.prompt.<prompt>`), `reach` (within `r` m, default 12, and with `dy` no more than that far above or below: an arrival on foot; `broom: true` = on the broom), `visit`
(within `r` m of each of `points`, counted), `flag` (a save flag set elsewhere); the story kit adds ten more
(`cast_at`, `combo`, `carry_to`, `tie`, `rewind`, `choose`, `lead`, `follow_trail`, `listen`, `deduce`: "Story kit" below).
`scene`: `res://…gd` or a name under `res://systems/story/client/`, a script with `static func play(S, step, ok) -> void`. `requires`: `param:<name>`
(`--<name>` on the command line, or `layer.force[name] = true` in tests) or `flag:<name>`. Client step ids start with
`c_` (never a web id); the objective is `story.quests.<quest>.steps.<id>`.

API: `L.handles(step)` · `await L.play(step, ok)` · `L.module(dir)` · `L.anchor(id)` (INF when unknown) · `L.face(id)` ·
`L.weather_cue(step_id)` (the weather system asks it before its own table) · `L.chapter_index()` · `L.is_last(q)` ·
`L.next_quest(q)` · `L.notes()` · `L.journal_extra()` · `static L.force` · `static Layer.merge(defs, order, logic)`
(called at the end of `quests._build()`). `quests.rebuild()` rebuilds the definitions (after a switch changes).

Chapter modules (a chapter's own runtime, the shape of `S.flowers` / `S.beats` for web steps): for every folder
`data/story/<dir>/` (`Layer.chapter_dirs()`), `systems/story/client/<dir>_stage.gd`, when it exists, is built once at
the first start (`new(S)`) as a child of the layer; no file = nothing happens. The layer drives it:
- `reset(step_id, restore)` on the first tick after every start (`restore` = a load, so props are up before the
  step's interact and survive a load) and on every step change (`restore` false); `step_id` "" = no step.
- `tick(dt)` every frame, and only the layer's: it sets `driven = true` when the module has that var (a module that
  ticks itself before the layer loads it stops then); a Node module without `driven` has its own `_process` switched
  off once it is ready.
- optional `targets(c)` → [Vector3]: the step's map / journal markers before the step's own (null / [] = its own).
- optional `handles(step_id)` → bool and `await play(step, ok)`: it plays a client talk / object step instead of the
  layer's scene / dialogue (the grant and the quest's advance stay the story's).
- `L.module(dir)` → the module | null (web-step staging can ask a chapter: e.g. who holds the bouquet) ·
  `L.modules` {dir: module} · `L.module_targets(c)`.
- Sample: `systems/story/client/kit_sample_stage.gd` (the kit sample's, a no-op while the sample is off).
- Fires a chapter places (ep1's fire bowl and leaf pile, ep2's camp fire and inn candle, ep3's brazier and inn candle)
  are `systems/fx/hearth.gd` nodes under their props (`docs/systems/fx.md`, Hearths): the ground fire's flame cards,
  smoke, embers and light, one shared draw; the prop's `visible` lights and puts them out, `heat` dims them (the bowl's
  embers .35, the leaf pile burning down). Lamps and lanterns stay glowing glass.

Saves keep the step id (`state.quests[q].sid`) next to its index. On load the index is found again by id
(`quests.remap_steps()`); a saved step that no longer exists (a client step switched off, removed or renamed)
resumes at the step its insert row named (`after` → the step after it, `before` → that step).

Sample (the layer's proof): `c_sampleRest`, an `object` step after episode three's `meadow` — a rest on a stone at
the flower sea's edge (place `c_sampleStone`, prompt `story.prompt.c_sit`, two lines `story.dlg.client.c_sampleRest`).
It is off unless `--story_sample` is given; `tests/test_story_layer.gd` switches it on.


## Shared street and travel scenes

The return bell on East Post Hill is part of the second chapter's journey from the camp to the wilds. See [Return bells](windbells.md) for the bearing on the lake and the four optional ascents.

`systems/cast/inn_street.gd` keeps the baker, inn host and porter under their own actor IDs. The shepherd uses the same cast and dialogue interfaces. Stage changes leave them in place. A single model request per path feeds all residents using that asset. Headless checks load the same scenes synchronously.

- `systems/cast/bakery.gd` makes the bracket, twisted loaf, awning, shutter lights, willow baskets and supper from local shapes. The projecting trade signs of [Alsace](https://jalladeauj.fr/enseignesalsace/styled/index.html) inform the silhouette from the gate. Sweep simple solids for the counter, moving tray, canopy and seats, with auto-climbing off. `test_inn_lane.gd` walks up from the west and checks both parked baskets, the talking distance and floor contacts.
- The baker lifts two baskets from the street into the awning when rain exceeds 0.20 and sets them back out below 0.08. The separate thresholds prevent shuffling in drizzle. The baker turns first and takes the crossbar with both hands. Three pairs of side steps and the load share a reversible phase. The motion holds in conversations and releases both wrists and feet on arrival, including a time skip. Independent blouse, skirt, collar and sash colours leave the shoes and buckles intact.
- Lamps switch on from 17:45 to 05:45. The porter passes through the door in about eight seconds and sits by the supper bowl. The host steps indoors. Arriving after a time skip reconstructs the current arrangement.
- Conversations pause the street transition. Site dialogue takes lower priority than story interactions. Listeners keep relaxed hands and turn their eyes, neck and standing posture toward the speaker in sequence. Short answers are quiet by default. Eligible longer clauses alternate with quiet lines. The dialogue box delivers at most one accent during normal text reveal, respecting punctuation delays. Completing the line instantly skips that accent. Authored actions take precedence. End and skip release the shared pose controls. See [movement and timing](motion.md#movement-and-timing).
- Group flight offsets use the authored leg as their lateral axis so the two outside riders cannot circle a waypoint at low frame rates. `test_story_kit.gd` checks both lanes at 20, 30 and 60 Hz. `test_inn_street.gd` checks weather, the clock, resident identity, speech and cleanup.

## Story kit — `S.layer.kit` (`systems/story/kit/`, EXPANSION §3 K1–K4, K6, K7)

The shared pieces the expansion's scenes are written with, so a scene is data and words: ten more step kinds (K1),
the precision prop (K2), the thinking board (K3), the broom companion (K4), the choice ledger (K6) and story time (K7).
K5 (the flower sea's states) is episode three's own. Nothing in the kit names a chapter's ids or text; chapters add
content only in their own folders (`data/story/<epN>/`, `data/locales_client/story_<epN>.json`). This contract is
fixed: later changes only add fields.

### Data (per chapter folder, merged like the layer's other files; an id two folders both define is warned)

| file | shape | what |
|---|---|---|
| `props.json` | `{<prop>: prop}` | story props, shown while their step runs (below) |
| `ledger.json` | `{<var>: default}` | K6 story vars; name them `<epN>_<name>` (vars are global across chapters) |
| `boards.json` | `{<board>: board}` | K3 thinking boards |

A prop: `{at: anchor, y?: m above the anchor, yaw?: rad, during: ["quest.step" | "quest" | "*"], shape?: "bottle" |
"jar" | "box" | "cylinder" | "sphere", size?: [x, y, z] m, tint?: "#hex", model?: "res://….glb", part?: <craft part
type> (a real `craft.spawn` part: the thread, knots and the rewind work on it), broken?: bool (a part: lies broken
when shown, for `rewind`), collide?: bool (true), precision?: {…} (K2), seasons?: {<season>: {hide?: bool, tint?}}}`.
The kit puts a prop up when the tracked step matches a `during` row and takes it down after; a part that was moved
stays where it was left while it is still `during`.

### Fields every layer step may carry (any kind, the layer's own kinds included)

- `set: {var: value}` and `add: {var: n}`: ledger writes when the step is done. `clue: card | [cards]`: board cards
  earned when it is done.
- `card: {day, of?: days, season?, text?: key}`: the K7 calendar card when the step begins (not on a load).
  `season: "spring" | "summer" | "autumn" | "winter"`: the story season from this step on (saved; props follow).
  `hour` (already the layer's): the story hour at the step (`S.beats.hour`, faded).
- `lines: {<event>: dlg}`: a short script (`story.dlg.client.<dlg>`) played on a kit event of the step: `done`
  (before the step advances), `miss`, `rattled`, `toppled`, `bump`, `interrupt`, `wrong`. A miss line plays at most
  once per 6 s of the journey's kit clock (a new journey or a load starts that gap afresh).
- Fail-forward (rule 3) for every precise kind: `hint` (dlg id; default `<step id>_hint` when that script exists, else
  the kit's coach card `story.kit.hint.<kind>`), `hint_after` (3 misses), `widen_after` (5 misses), `widen` (1.6: the
  tolerance factor). Counters live in the step's vars: `miss`, `hinted`, `wide`. Events `kit:miss {step, kind, n,
  why}`, `kit:hint {step}`, `kit:widen {step}`. No kind can fail outright; the worst case is the wider tolerance.

### Step kinds (K1)

| kind | fields (defaults) | done when | a miss | widened |
|---|---|---|---|---|
| `cast_at` | `anchor` \| `prop`, `element` (any) \| [..], `r` 1.5 m, `times` 1, `range` 40 m, `want` "hit" (a precision prop: "rattled") | `times` hits: her cast of a listed element passes within `r` of the target (the line from her hand) or lands within `r` (`element:applied`, its radius added); with a precision prop, its `want` event | a cast of hers within `range` that has not hit 1.5 s later; the prop's other event (`toppled` when `rattled` is wanted) | `r` × widen; the prop's tolerance (K2) |
| `combo` | `anchor`, `element: [a, b, …]` (in the order she sends them), `lies: [field, r]` (one half lies there already: `icesheet`), `ids: [combo]` (names of `systems/elements/consts.gd`), `hint_card` (key after `story.kit.hint.`), `r` 8 m, `range` 40 m | her elements meet within `r` of the anchor as one of `ids` (`element:combo`) | 7 s after one of them nothing has met it, or another element is sent there | one of them, sent toward the spot, is enough |
| `carry_to` | `prop` (a part), `anchor`, `r` 2 m | the prop (or its tied assembly) rests, let go, within `r` (horizontal, \|dy\| ≤ 2.5 m) | a let-go of it outside `r` | `r` × widen |
| `tie` | `props: [a, b]` (parts) | a and b are one assembly (`craft.assembly_of`) | a let-go holding a or b that ties nothing between them | a let-go with a within 1.5 m × widen of b ties them |
| `rewind` | `prop` \| `anchor`, `r` 3 m; `offer` (true \| a kind), `npc`, `offer_r` 0.8 m, `offer_h` 1.7 m | 「溯光」 restores something within `r` (`craft:restored`); with `offer` or no prop: its own target (craft `rewind.offer`, at the npc or the anchor, withdrawn when the step ends), only that one | a rewind run whose target is elsewhere | `r` × widen |
| `choose` | `npc`?, `anchor`, `prompt`?, `dlg`, `var`, `values`? | interact (a talk with `npc`, else an object) → the script; the choice taken last writes `values[choice]` to `var` (a `do: "set:…"` in the script does the same) | — (a choice is never wrong) | — |
| `lead` | `npc`, `anchor`, `r` 6 m, `broom` false, `points`? [anchor], `delay` 2.5 s, `gap` 2.5 m, `bumps`? [anchor], `bump_r` 1.6 m | she passed each of `points` (in order, `r`) and she and the npc are within `r` of `anchor` | a bump (her line within `bump_r` of a `bumps` anchor: the follower bumps there) | `bump_r` ÷ widen |
| `follow_trail` | `points` [anchor \| {at, stop?: s, speed?: m/s}], `r` 4 m, `npc`? id \| [ids], `broom` false, `trail` "steps" \| "glints" \| "none", `lost` 30 m, `wait` 22 m, `race` false, `var`? | she reaches the last point (reaching a later point counts the ones before it; a point at a place the way has been before, within 2 `r`, counts in its turn or once the leader has passed it) | going `lost` m from the next point (once per excursion) | `r`, `lost` × widen |
| `listen` | `anchor` \| `npcs: [a, b]`, `r` 7 m, `dlg` | every line of the script was heard | interrupting them (a cast, landing the broom, or running within 2 m of a speaker) | `r` × widen; interrupts only pause |
| `deduce` | `board`, `anchor`?, `prompt`? | every slot of the board holds its card | a wrong card | the right card for the chosen slot is marked; the slot's hint shows from `hint_after` |

- `cast_at`, `carry_to`, `tie`, `rewind` need no interact; their target is marked on the map and the tracker counts
  (`progress`). `choose` is a talk / object step (the story's hotspot). `deduce` has its own hotspot (the kit's): at
  `anchor`, or wherever she is when the step has none (prompt `story.prompt.<prompt>`, default `story.kit.board.open`).
- `lead` and `follow_trail` with `npc` are K4: the npc must be staged for the step (`cast.json` homes; `flyer: true`
  for the broom). Neither fails: a follower catches up, a leader waits.
- `follow_trail` without `npc`: marks show the next three points (footprints on foot, star glints on the broom).
  With `race: true` the npcs do not wait (each its `speed`, default 13 m/s) and `var` gets "won" | "lost".
- `listen`: the lines are overheard as subtitles (speaker and line, no dialogue box; she keeps control), 2.4 s +
  0.12 s per character each, paused while she is beyond `r` or on the broom. `if` / `do` work as in dialogue; no
  choices. Interrupted: a glance (`lines.interrupt`, else `story.kit.listen.interrupt`), the line again 3 s later.

### K2 — precision prop (`precision` on a prop)

`{mode: "tilt" | "window", elements: ["wind"], rattle: 4°, topple: from the shape (atan of half base / half height:
the sample bottle 0.09 × 0.28 m ≈ 18°), soft: 4, hard: 10 m/s (window mode), reset: 1.6 s, breaks: false}`.
Built as `systems/story/kit/precision.gd`: `PR = kit.props.precise(id)` → `PR.push(s, dir, element?, dist?)` (a gust of
s m/s along dir; scenes and tests) → verdict · `PR.verdict(s)` · `PR.state` ("still" | "tilting" | "down") ·
`PR.rattle_deg()` · `PR.topple_deg()` · `PR.set_wide(on)` · `PR.log_rows()`. Idle it does no per-frame work.
- A gust: her cast of a listed element reaching the prop. Its strength is the push there in m/s (wind: the spell's own
  cone, 19 × power × (1 − d / 14) inside 0.62 rad or within 1.5 m; a projectile landing within 1 m: 5; the wind's
  own 6.5 m landing only lends its power to the cast). Every gust is logged:
  `kit.props.gusts(id)` → the last 8 `{t, element, strength, dist, verdict: "soft" | "good" | "hard"}`.
- `tilt`: a rigid body pivoting on its base edge under gravity (the kit integrates it; same inputs, same result). A
  gust gives it 0.01 J/kg of tilt energy per m/s; past `rattle` and back upright → `prop:rattled`; past `topple` →
  `prop:toppled`: it falls, then stands again after `reset` s (`breaks`: it shatters and a fresh one is set there).
  The sample bottle rattles from ~2.7 m/s and topples from ~6.9 m/s: a wind cast from ~9–12 m rattles it, closer
  knocks it over. A soft gust's miss has `why` "soft".
- `window`: no tilt; under `soft` nothing (logged "soft"), `soft`..`hard` → `prop:rattled`, over `hard` →
  `prop:toppled` (the scene shows what that means: the spider blown out or hurt, the butterflies lifted or scattered).
- Events `prop:rattled {id, peak, gust}`, `prop:toppled {id, peak, gust}`, `prop:reset {id}` (`peak` in degrees).
- Widened (the step's fail-forward): `topple` × 1.5 (≤ 40°) and `rattle` × 0.6; window: `soft` × 0.6, `hard` × 1.5.
- Dialogue cond `gust:soft` | `gust:good` | `gust:hard`: the last gust on the current step's prop (coach lines).

### K3 — thinking board (a journal-style page 「思路」, `ui/screens/board.gd`; logic `systems/story/kit/board.gd`)

A board: `{slots: [{id, card, doubt?: dlg}], doubt?: dlg, done?: dlg}`. Text: `story.board.<board>.title`,
`story.board.<board>.<slot>` (the slot's question), `story.board.<board>.<slot>.hint`, `story.board.<board>.end`
(the question the board leaves her with, shown when it is solved); cards `story.clue.<card>.title` / `.text`.
- Cards are earned by a step's `clue`, the dialogue hook `do: "clue:<card>"` or `kit.board.give(card)`; earned
  cards also show among the journal's notes (`layer.notes()`). A `deduce` step gives the cards its board needs and
  she lacks (a save past their scenes).
- The page: earned cards in a row, the slots beside. ←/→ pick a card, ↑/↓ pick a slot, Enter / E places it, Esc
  closes (placed cards stay). A wrong card: the slot's `doubt` → the board's → `story.kit.board.doubt`, then it goes
  back; no penalty. Solved: the `end` question, then `done`.
- The page opens from the deduce step's hotspot (or `kit.board.open` in a scene); the journal's own tabs are not
  changed. Clue notes have ids `clue_<card>`. Page text `story.kit.board.cards`, `story.kit.board.keys {pick, slot,
  put, close}`, `story.kit.board.open`, `story.kit.board.doubt`. Opened outside a deduce step: no hints, no marks. A journey that
  starts or loads under an open page puts it away (`board.drop()`: no fade, menu mode left, its opener let go).
- Events `clue:earned {card}`, `board:placed {board, slot, card, ok}`, `board:solved {board}`.
- API `kit.board.give(card)` · `has(card)` · `cards()` · `await kit.board.open(board)` → solved: bool ·
  `place(board, slot, card)` → ok · `solved(board)`.

### K4 — broom companion (`kit.companions`)

- Leader (`follow_trail` + `npc`): the npc goes the points ahead (flying when `broom`), stops `stop` s where a point
  says so, waits (hovers, turns to her) while she is more than `wait` m behind and goes on when she is within
  0.6 × `wait`. Cruise 14 m/s on the broom, 4.2 on foot, or the point's `speed`.
- Follower (`lead` + `npc`): on foot the npc walks `gap` m behind her (runs, 6.5 m/s, while more than `gap` + 8 m
  behind, e.g. from where the cast stood her); on the broom she flies the path Elaina flew
  `delay` s later, 1.4 m to the side, and catches up at up to 1.4 × her speed when she falls further behind. Where
  Elaina's line passed within `bump_r` of a `bumps` anchor (an awning), the follower bumps there: a 0.9 s stop with a
  wobble, `kit:bump {npc, at}`, `lines.bump`, vars `bumps`.
- An npc staged more than 60 m from her joins beside her (6 m ahead of a leader, 3 m behind a follower). When she is
  more than 150 m from the first point as the step begins (a journey continued in another country), a leader waits for
  her at that point instead, several side by side; a race does not wait. A broom leader flies 2.2 m over ground points
  (a point's `y` sets its own). With an npc leading there are no marks unless the step's `trail` asks. Built as
  `systems/story/kit/companions.gd`.
- API for scene scripts: `kit.companions.leader(npc, points, {broom, wait, speed, race})` · `follower(npc, {broom, delay,
  gap, bumps, bump_r})` · `stop(npc)` · `state(npc)` → {mode, waiting, done, bumps}. The kit moves the npc through
  `cast.air_pose` / `walk_pose` (a ring buffer of her path; nothing allocated per frame).

### K6 — choice ledger (`kit.ledger`)

- Vars and defaults: `data/story/<epN>/ledger.json` `{var: default}`. Values: number, string or bool.
- Saved in `state.story.ledger` (only vars that were written). A read is the saved value, else the default: old
  saves and saves already past a scene read the default; nothing is migrated.
- API `get(var)` · `set(var, v)` · `add(var, n = 1)` · `all()` (defaults with the saved values over them) ·
  `defaults()`. Event `ledger:set {var, value}`.
- Dialogue reads it: `if: "var:<v>"` (truthy), `"var:<v>=<value>"`, `"var:<v>!=<value>"`, `"var:<v>>=<n>"` (also
  `>`, `<=`, `<`); with the existing `!` (not) and `&` (and). Writes: `do: "set:<v>=<value>"`, `"add:<v>"`,
  `"add:<v>=<n>"`, `"clue:<card>"`. Text: `{<v>}` in a line shows the value (layer steps and `kit.say(id, opts)`;
  a scene script calling `S.dialogue.play` passes `{vars: kit.ledger.all()}`).

### K7 — story time (`kit.time`, card `ui/screens/calendar.gd`)

- `await kit.time.card({day, of, season, text})`: a story cut, not a timer: the screen fades to a calendar page (the
  day large, the days before it crossed out, the season's mark, an optional line), Enter / E / a click after 0.8 s
  or 4 s on its own, then fades back. Text `story.kit.cal.day {day}`, `story.kit.cal.of {day, of}`,
  `story.kit.cal.season.<s>`, `story.kit.cal.close {key}`; `text` is any locale key. Called by a scene (its own day
  cut) it shows at once; a step's `card` waits for the journey to be up and the scene before it (`S.busy`, play
  mode; ≤ 20 s); no step completes under it; a journey that starts or loads under an open card puts it away
  (`calendar.drop()`), and a card still waiting when its journey ends is let go. `kit.time.showing` · `shown`.
- `kit.time.season` · `set_season(s)` (saved `state.story.kit.season`; "" = the world's own) · event
  `story:season {season}`; props with `seasons` rows hide, show or tint, and the land round Fran's glade turns to
  winter or autumn while quest `apprentice` is active (the look's seasons: docs/systems/look.md §Seasons; a 3 s fade,
  at once on a load).
- Hours stay the layer's `hour` field (`S.beats.hour`: dusk, night, morning, afternoon, dawn).

### Handmade things — `systems/story/kit/handwork.gd` and the files on top of it

What a story camera holds close is modelled in code, no image and no file of its own: one `ArrayMesh` a piece, built once
on the main thread at its first use and shared (`posy.gd` `_once`), 0.2–6.5 k triangles, 1–25 ms. One piece = one draw
in the atelier's paint material + one for its ink line (`render/prop_ink.gdshader`, [look.md](look.md)).

- `handwork.gd` extends the atelier's shapes (`systems/world/atelier_mesh.gd`) by `sheet(rows, tones, kind, closed)` (a
  curved sheet, soft normals: petals, cloth, paper), `turn(at, profile, tone, sides)` (a turned piece), `board(at, size,
  tone, basis, bevel)` (planed edges), `plate(…)` (a board let into a wall: no back), `cord(points, r, tone)`; `shade(from, fn)` paints the shade of the corners into the
  vertex colours, `place(from, xf)` moves what was made since point `from`, `unlined(from)` keeps the ink off it.
  `build()` → mesh · `stand(parent | null, mesh, name, inked)` → `MeshInstance3D` (null parent: for `Actor.attach`).
- `posy.gd`: the flower sea's flowers one by one (poppy, cornflower, marigold, buttercup, buds, ears, fern) ·
  `bouquet()` (in the girl's embroidered shawl) · `ring(…)` (the wreath, the crown).
- `wares.gd`: the town of 塔冠之国: `brazier` on its flagstones, `pyre` (the day's flowers in it at dusk), `basket`,
  `gate_table`, `stall`, `window` (`herbs`, `herb_bud`, `ice_flower`, `pane`), `notice`, `desk`, `bag`, lamps, `helmet`.
- `bloom.gd`: the grey field: the red flower (`cup`), the shoots on its people (`shoot(limb)`), the snagging `bough` ·
  the grey lane's walls of vines (`vines(sag)`, strung on a `trunk`), a thicket's thorny `canes` ·
  `thicket.gd`: thickets and hanging boughs in the leaves of the streamed woods (`clumps`, MultiMesh of `tree_kit.gd`'s
  bushes) ·
  `bookstall.gd` `model()` · `keepsakes.gd`: chapter one's last morning and the camp (`newspaper`, `mirror`, `purse`,
  `bakery`, `row_box`, `row_flower(k)`, `bedroll`, `hat`) · `counter.gd`: the jeweller's `cabinet`, his balance in parts
  (`foot`, `arm`, `pan`: `ep2_hands.gd` swings them), the canteen's `price_board`, the inn's kitchen `hatch` · `shed.gd`:
  the wind lesson's shed, the `bottle` on its ridge ·
  `roof_patch.gd`: the roof of chapter two's accident (`scenes.gd` `_roof`): `open()` boards, battens and a torn rim from the
  crash until it is mended, `whole(chunk, at)` the tiles before and after, cut out of the same roof four courses further
  north and painted as they were there (`paint_from` of `render/toon.gdshader`); the bake's own shards are cut away
  (`data/world_fixes.json` `cuts`).

The stages place them; a model's origin is where the box it replaced had its own, so words, steps and cameras stay.

### Save fields (all new, all defaulted; old saves load unchanged)

`state.story.ledger {var: value}` · `state.story.kit {season, clues: {card: 1}, boards: {<board>: {placed: {slot:
card}, solved: 1}}}` · a step's progress in its quest vars (`hits`, `miss`, `hinted`, `wide`, `next`, `heard`,
`bumps`, `result`).

### Sample — `data/story/kit_sample/` (`--kit_sample`, or `layer.force.kit_sample` in tests)

A side quest `c_kitSample` near the journey's start with one step of every kind and each K2–K7 piece; text in
`data/locales_client/kit_sample.json`. `tests/test_story_kit.gd` plays it with real inputs. A second quest `c_kitWays`
(reach, visit, talk, flag; the test starts it) gives the route driver the layer's own kinds.

### Route driver — `tests/story/kit_route.gd` (K0, for the chapter route tests)

`await KitRoute.step(R, step_def, opts = {})` plays one client step with real inputs on the helpers of
`tests/story/route.gd` (`R`): every kit kind and the layer's own (talk / object: `R.talk`; reach / visit / flag: travel,
then read). `step_def` is the tracked step's id or its Dictionary; `opts.pick` picks a choose step's choice (default the
step's `route_pick`, else 1). It plays the step right the first time: a cast from the distance a precise prop's model
calls good (`want: toppled` → hard), the thread holding a part over its place or on the other part, the back-light at
the prop's place, the points in order (behind a guide; ahead of a follower in hops it can keep up with, round the
step's bumps, then to its anchor), standing in
earshot, the board's cards by its slots. It reads the lines, puts a calendar card away and checks the step moved on.
Misses and fail-forward stay with the kit's own tests. A board page a chapter's own beat opens
(`kit.board.open(board)` in a scene) is solved by `await KitRoute.board(R)` (reads the lines up to it, waits out the
page's 0.3 s key guard, sets the cards, closes it; returns solved). A chapter's route driver (hook B:
`tests/test_story_x_<dir>.gd`, `static func route_step(R, id)`, reached through `R.has_client_route(dir)` /
`R.client_step(dir, id)`) plays its own beats and hands every other step to `await KitRoute.step(R, id)` (the `_:` arm
of its match).

## Play clock — `S.clock` (`systems/story/play_clock.gd`)

Active play time per chapter in the save: `state.story.clock = {<chapter quest> | "free": seconds}`. It counts only
while a journey is played (mode `play` / `talk` / `cutscene`, tree not paused) with an input in the last 60 s (keys,
mouse beyond 2 px, pad, touch, the input system's virtual presses and stick). Title, boot, menus, the credits, a
paused tree and a minute without input are not counted. The time is frame time (time scale 1 in play).
At each chapter's end: one log line `[clock] chapter <n> <quest>: <s> s active`, and `state.story.clockEnd[quest]`.
Debug: F8 prints every chapter's time; `--playclock` also prints it every minute and shows it as a toast on F8 (text
`story.clock.debug`). Nothing shows a number to the player otherwise.
API: `K.seconds(q)` · `K.table()` · `K.key()` (the chapter counting now) · `K.active` · `K.poke()` · `K.report()` ·
`K.idle_limit` (60 s).

## Old saves

Saves from before the round-4 port (episode two in its old 14 steps, no step ids) are moved once
(`state.story.novelEdition`): `migrate_steps()` maps the old index through the old list (`OLD_MAGES`, web
`story.js`) to the same step id in today's 30 steps, keeping the counters. A save with episode two done is offered
episode three on load (journal + toast `story.ui.ep3`); nothing is replayed. Fixtures written by `main`'s own code:
`tests/fixtures/story/` (see its README).

## Episode two — `S.beats` (`systems/story/mages_beats.gd`, web `mages-beats.js`)

Quest `mages`, 30 steps (lake, wilds, gate, guard, signs, roofs, collision, repair, heal, inquire, jeweller, grandInn,
roofWindow, lodge, search, searchEnd, room, teach, course, stopStart, letGo, praise, bottle, wrists, residents, clue,
return, hat, lastNight, depart). `build()` puts up the city's props once, within 700 m of `CITY`: the two signs inside
the gate, shop plaques on the roofs, roof hatches, the cheap inn's hatch and ladder, the field shed with its bottle, the
night's glints, Saya's lantern and the old witch's coin (the web's moon billboard is the sky's own Moon here,
`docs/systems/sky.md`). The lessons are played, not shown: stop dead inside the ring and kick off again (`STOP_RING`), let go of the broom at least
`LETGO_MIN` m up and call it back before the ground (twice), and the wind spell at the bottle. Progress goes into the
step's vars (`signs{id}`, `spots{id}`, `asked{id}`, `stops`, `drops`, `rattled`); the quest engine advances on its
checks (`questdefs.gd` `mages.*`). The flight course is the five rings from data (`scenes.gd`).

API: `reset(id, restore)` · `tick(dt)` · `targets(c)` → points or null · `count(map)` · `await heal()` · `await
ladder()` · `hour(name, fade)` → false when it is that hour already (dusk, night, morning, afternoon, dawn; sets the
flag `journey_sun_offset` and `sky.clock_offset`) · `await relight()` when a scene begins (story.gd `interact()`, ep3's
`say` with `still` or `opens`): she has slept by a fire or been about since the step began and the light is plainly another one (`FITS`) →
the story's hour again under a black cut, as after a load; an evening two hours on goes on · `stop_ring()` · `bottle()` ·
`built` · `plaques` · `glints` · `lesson`. Dialogue hooks: `coin`, `glow:who`, `pose:who=clip`. Numbers come from `data/gen/story.mages-beats.json`
(`ROOF_SIGNS`, `SEARCH_SPOTS`, `RESIDENTS`, `STOP_RING`, `LETGO_MIN`, `HOURS`), with the web's values as fallback.
One hour differs from the web on purpose: `dusk` (`DUSK` in `mages_beats.gd`, at 3.05, band 2.98-3.27 on the journey
angle). The web's 2.9 stands the sun 6.5 degrees up at 17.1 h (sky.gd's arc: (cos a, .5 sin a, .42)), so every dusk
step played in afternoon light; here dusk starts with the sun low on the hills (17.65 h, 2.4 degrees up: warm light,
pink clouds) and the band runs into the blue hour after sunset (18.5 h). Every chapter's dusk steps share it (ep1
dinner, day22, hearth, glade; ep2 camp, roof hatch, desk bell; ep3 brazier and lamps; the web steps grandInn,
roofWindow, lodge). Her own regen counts daylight only, so at this dusk ten fire casts round ep3's wall would run her
dry; the chapter's lit lamps and brazier feed her mana as the web's lit lanterns do (`_lamp_mana` in `ep3_town.gd`).
The ladder ends 1.2 m below the hatch, so she climbs out instead of into the roof (the web clips).

### Saya's three laps (ep2-10)

In `c_e2_lesson` the next unflown hoop is the sole target of the chapter module, HUD and save.
The first two laps finish 14 m **above** the practice field, the last at ground level. Include
the final point when rendering, even though it has no successor. The first target lines the rider up
outside the south arch before entering the street. A diagonal from the practice field
to the inside would cross the west pier. The city exit clears the gate
towers before the turn. The return from the bell keep clears the eave before descent.
On the second lap the climb cue appears at the fourth bend, before the high lane is visible.
The flight back from the high lane passes between the southwest towers. The third climb and return
use separate high anchors so the line clears the dome without changing the earlier chase. Two seconds
of wall contact on a street bend suggest a sidestep toward the centre of the street.
A miss keeps the current hoop and shows a height or remount hint after nine seconds without
progress. There is no timeout or automatic credit for returning to the takeoff site.
The journal bookmark uses the live objective and target while flying. The meeting, the
briefing and the subsequent five-hoop exercise each have a separate entry.

`quests.mages.vars.sayaFlight` stores zero-based `lap` and `next`, never scene nodes or positions.
Normal saves capture each change, with explicit writes at lap starts, the high-lane climb and field returns. Continue
restores this lesson on the first play frame. An older save without counters uses the original
conversation. The subsequent timed `course` uses a different set of hoops and rules.

The words before the third lesson (`letGo`) fall in the air, right after the second one: `scenes.gd` keeps Saya on her
broom beside her, facing her, until the talk is over. At dinner and breakfast in the canteen `ep2_lib.gd` `seated(ok,
seat, play)` sits the heroine on a stool of the stage while the words run and gets her up behind a blink (a route has to
wait for that before it walks on); Saya's breakfast stool stands opposite hers. On the tray errands `draw_up(ok, who, seat,
turn)` glides her on her broom to a free place two metres before whoever takes the tray, eye to eye, over a parapet if it
must be. The roof children gather beside their leader while she is still coming up.

## Episode three — `S.flowers` (`systems/story/flowers_beats.gd`, web `flowers-beats.js`)

Quest `flowers`, 15 steps (woods, canopy, snag, meadow, girl, crown, stopped, contraband, tour, inn, dawnGate, grey,
field, rain, paper). The deep wood flown under its canopy (light shafts to follow, a soft ceiling at 11 m, the branch
that hooks her hat), the flower sea opening out (a wake of petals behind the broom), the girl and her bouquet, the
guards of 塔冠之国 (the bouquet snatched, handed back, given up), the walk round the walls, the night at the inn, the
grey field half a day later, the walker in the rain, and half a year on the bookstall and the 魔法统合协会 paper
(`ui.show_newspaper()`, `ui/screens/newspaper.gd`). Progress goes into the step's vars; the quest engine advances on
its checks (`questdefs.gd` `flowers.*`). The story dresses her in the witch's clothes for the episode and gives her own
choice back after it (`story_outfit` / `ownOutfit`).

API: `PLAYED` (the talk / look steps `play()` handles) · `guard_left` · `grey` (0..1, the grey grade) · `fade` (-1
unset, 0 bright, 1 faded) · `glints` · `tour` · `snag` · `wake` · `reset(id, restore)` · `tick(dt)` · `targets(c)` ·
`handles(id)` · `await play(step, ok)` · `enter_wood()` · `dress(npc, recolor)` (the cast calls it per spawn) ·
`bouquet()` (who holds it: in the crook of the left arm, the other hand at its paper, standing, walking and on the broom;
measures in `kit/bunch.gd`; a gesture of the free hand leaves it lying there) · dialogue hooks `pick`, `give`, `snatch`, `wand`, `senior`, `leave`, `return`, `handover`,
`paperCoin`.
World and sky hooks it added: `world.set_fade(source, k, how)` / `fade_of(source)` (the baked flower-sea heads and
stems dulled and drooped, rewritten once per change and on chunk load, never per frame) and `sky.set_custom_grade(grade,
k)` (the web's storyGrey eased over the day grade; a forced `set_grade` still wins). The weather per step comes from
`data/story/cues.json` (the layer), not from the beats. As on the web, the flower sea stays faded after the episode.

## Interact — `G.sys("interact")`

`add({get_pos: Callable(out) -> Vector3 | null, pos, radius = 2.6, priority = 0, broom = false, enabled: Callable,
prompt: String | Callable, on_interact: Callable}) -> handle` (`handle.remove()`), `remove(h)`, `current`, `trigger()`.
The nearest enabled hotspot within its radius (|dy| ≤ 3.2) wins, minus `priority × 100` m²; only in play, not dead,
not from the broom unless `broom`. The HUD prompt reads `"<key>  <verb>"`. Runs at physics priority 50.

## Cast — `G.sys("cast")`

`get_npc(id)` → `{id, pos, anchor, air, yaw, actor, holder, broom}`, `actor(id)`, `is_present(id)` (loaded),
`pos_of(id)`, `name_of(id)` (roadside travellers via `errands`), `stage(force)`, `air_pose(id, pos, yaw, airborne)`,
`stand_point(id, anchor)`, `gesture(id, state)`, `accessories()`, `homes(step)`; static `set_accessory(actor,
joint, on)` / `accessory_scale(actor, joint)`; round 4: `walk_pose(id, pos, yaw)` (moved by a beat, faces where it
walks; the legs go with it only while the row's `pose` is `walk`: `set_pose(id, "walk")` for the way, null at its end), `set_pose(id, pose)` (a full-body loop: sit, sit_ground, carry, kneel …), `respawn(id)`, `saya_hat()`,
`end_talk()`, static `set_colour(actor, material_regex, hex)` (per-actor material copies). The roster is the web's
`journey-cast` (CAST_ASSETS, CAST_TINT multiply, CAST_HAIR / CAST_SET set outright, CAST_FLYERS on brooms) plus
`data/story/cast.json`: episode one's family, Fran and the examiner; episode two's Saya, the guards, the clerk, the
jeweller, the old witch, three residents; episode three's flower girl, her brother, the crown town's guards and the
bookseller (models `assets/web/models/journey/*.glb`). Homes per step follow the web (`homes(step)`), with client
rows keyed `quest.step` | `quest` | `*`. Loads threaded within 140 m of her, freed beyond 165 m, faces her within 7 m.
Accessories are joints of the models: `Journey_Brooch` (hers, flag `majo_brooch`), `Journey_ApprenticeHat` (Saya's,
flag `majo_saya_hat`), scaled to 1 or 1e-5.

## Quests — `G.sys("quests")`

`start(id, {silent, track})`, `advance(id, to)`, `complete(id, opts, skipped)`, `is_done`, `is_active`, `active()`,
`step_id`, `step_index`, `passed`, `at`, `tracked_id()`, `tracker()`, `targets(id)`, `journal()`, `refresh()`,
`restore_all()`, `debug_skip_to(id, step)`, `defs`, `rebuild()`, `index_of(id, step_id)`, `remap_steps()`.
State: `state.quests[id] = {state, step, sid, vars}` (`sid` = the step's id, round 4; saves without it load).
The tracker card and the pins are drawn here for everybody, in this order: a lesson, a followed [byway](byways.md)
(`byways.pinned()`; the main quest's pins turn pale meanwhile), a wind bell's detour, an errand near by or followed, the
main quest. `tracked_id()` speaks of quests only and does not change while something else is followed.
Events `quest:started`, `quest:updated`, `quest:completed`. A step's logic (questdefs.gd) may have `check(c)`,
`progress(c) -> [n, max]`, `target(c)`, `done(c)`, `enter(c)`, `exit(c)`, `after()`, `on {event: fn(payload, c)}`.

## Onboarding — `G.sys("onboarding")`

The web's beats (sprint, broom call / climb / boost / dive / land, heal, respawn, wheel, element tips, map, journal,
pages, rings, shop, wardrobe, touch look), one card at a time, ≥ 20 s apart (`--tipGap=`), never while busy (story
beat, dialogue, menu, lessons, duel, the card of a new [knot](knots.md)); a card that was cut short comes back for the
rest of its time (at least 4 s); the words about steering the broom go when she gets off it. When
somebody else speaks on the card (a call in a chase, a task) the note and its key give way and wait. Done flags `tip_<id>`. Other systems queue their own:
`add({id, ctx(s), check?(s), ev?: "name" | ["name", filter], max, after?, shown_only?, calm?, key?, flag?})`.
Event `onboarding:tip {id, how}`. The settings key `hints = false` turns them off.

**The page 补记** (`systems/onboarding/addenda.gd`, `ui/screens/menu/addenda.gd`, words `addenda.*`). A journal from before
the land grew opens by itself, once, 4 s into the first quiet moment after a load: not in a talk, a scene, a fight, near
danger, while a card is up, or before she has left home. It says what is new in seven entries: the nine lands, the wind on
the slopes, the birds' columns, the wayside fires, the knots, the two boards with small jobs, the camps. Each entry has a
pen drawing and names the place of its kind that is nearest to her now (the lands she has not seen, the knot she has not
got, a camp that is not quiet); Enter or the button rings it on the map. The page stays the first of 手记 → 见闻.
`flags.addenda`: absent = an older journal, not shown yet; 1 = shown; -1 = the journey began with all of it there, no page.

## Events the story emits / listens to

Emits: `journey:trial-impact {x, z}`, `spar:phase {phase}`, `spar:broken {pattern}`, `spar:tumble`, `spar:end
{result, story, phase}`, `spar:lesson {id, how}`, `flag:set`, `dialogue:start/end`, `quest:*`, `spell:cast` (stand-in).
Listens: `spell:cast {caster: "player", spell, pos, dir}` (the practice stars, attempts), `spell:clash {result:
"block" | "reflect", defender, pos}`, `player:dodge`, `player:outfit`, `enemy:stagger/read/killed` (lessons).

## What the story needs from combat and magic (until then: `stubs.gd`)

`systems/story/stubs.gd` switches itself off when the real system is registered:
- no `magic` / `spells`: {attack} throws a small charm bolt, {cast} the selected spell, el1–el6 pick an element, both
  emit `spell:cast {caster: "player", spell, pos, dir, form: ""}`; {guard} held raises her guard.
- no `combat`: Fran's spar runs on `spar.gd`'s own movement engine (the web's phases, windups, openings, budgets,
  answers, tumble, outcomes) with stand-in bolts and ground marks; her raised guard blocks / reflects them and emits
  `spell:clash`. No counter-casts, shields, beams, 对波, fusions; the wolf lessons are skipped.

When combat lands, `spar.gd` calls `await combat.start_spar({mode: "story" | "recall", fran: Actor, pos, log,
lessons, hold})` and keeps only the outcome (franResult / practiceBouts / toast), the lessons and the boss-bar-free
bookkeeping. Combat's spar should, for the lessons (`spar_lessons.gd`): call `lessons.on_hit(open)` on her hits on
Fran, ask `lessons.allows(phase)` before a new movement, clamp Fran's hp to `lessons.min_hp(duel)` (duel = `{phase,
M: {last, phaseAt}}`), keep Fran in her rest while `lessons.holds`; expose `lock_extras` / `lock_target` (lock
lesson), `spawn("wolf", …)`, `despawn(foe)` and the `enemy:*` events; offer `stop_spar()`; NOT write franResult.
Magic: `spell:cast {caster: "player", spell, pos, dir}` for every cast, the guard via `player.play_action("guard")`.
Weather: `begin_eclipse()` and the `journey_eclipse_*` flags (then `eclipse.gd` only forwards).

## Tests

- `tests/test_story.gd` — the three chapters through to free travel, one journey: chapter routes
  `tests/story/route_ep1.gd` … `route_ep3.gd` on the helpers of `tests/story/route.gd`; each chapter saves and
  continues from the title at three points or more; the credits, free travel kept by a save; then the recollection
  rematch and the yield → investHeld branch. Saves in `user://test_story/`; leaves the lake and her place as it found them.
- `tests/test_story_ep2.gd`, `tests/test_story_ep3.gd` — each chapter on its own, from its first step.
- `tests/test_story_old.gd` — the old-save fixtures continue (step ids, counters, episode three offered, her own
  outfit back after it, an old save in episode two played on to its end).
- `tests/test_story_layer.gd` — chapters and links, the sample step (place, prompt, text, a save on it, its removal),
  weather cues, the free-travel journal entry and note.
- `tests/test_story_kit.gd` — the story kit: the ledger on its own, then the kit sample `c_kitSample` with real inputs
  (a choice, wind casts at a post and a precision bottle, the star thread, knots, 「溯光」, footprints, overheard talk,
  the calendar cards and seasons), fail-forward hints and widening, a save and continue mid-step, the chapter-module hook
  on `systems/story/client/kit_sample_stage.gd`; then the route driver: `c_kitWays` and the whole sample again from a new
  journey, every step by `tests/story/kit_route.gd` alone, no misses. `user://test_story_kit/`.
- `tests/test_story_hands.gd` — what no route does: a scene left in the middle and gone on with (a breakfast, the crown, the
  brazier, the girl's favourite, the flower of ice, the night at the inn), an hour away from the lesson, the way of a flight
  that leads back over its own marks, a gust that arrives twice, a flower brought on the broom, ice before anybody has asked
  for it, a branch flung down the road, a tray of cups through a frame that takes long, hours slept away before a scene of
  the night, bodies of what is hidden. Nothing is written.
- `tests/test_story_clock.gd` — counts in play, not idle / menus / credits / paused / title; chapter ends; saved.
- `tests/test_story_assets.gd` — every speaker's portrait and name, cast models, `do` hooks, gestures, step places,
  client places, weather cues, sound ids and scene scripts named by the story resolve.
- `tests/test_story_route.gd` — the route mode's autopilot (one flown leg in CI); with `--story_route` the route
  baseline of the three chapters (`docs/story/BASELINE-route.md`).
- `tests/test_interact.gd` — reach, priority, height, enabled, prompt text, the key fires once, removal, play only.
- `tests/test_addenda.gd` — the page 补记 on the old journals of `tests/fixtures/story/`: opens once, waits for quiet, its
  places and the ring on the map; none in a new journey.
- `tests/test_onboarding.gd` — a journey of its own (`user://test_onboarding/`, nothing written headless): when a card
  shows, busy hides it, done / skip / known, the gap between cards, `after`, `hints = false`. Resets the save state after.
- `tests/test_save.gd` — see `docs/systems/save.md`.

## Not yet

- Fran's spar visuals beyond the chalk ring and the stand-in bolts (combat's).
