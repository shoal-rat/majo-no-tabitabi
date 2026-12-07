# Expansion: chapters 1–3 past five hours of first play

Round 4 part 3. The director's instruction, as relayed:

> 把前三章正常首玩主线路线做到超过 5 小时…再把正篇拆成有实质内容的场景和任务：可在本地重读原文补情节脉络，用原创台词、原创过场和实际玩法改编，不公开原文或近似复制；花海、密林和城镇的变化尽量用交互讲出来。不要加刷取、硬等、故意走回头路来凑时长。先实测当前三章基线，再给各章时长预算与可玩的里程碑，最后用正常首玩、无挂机的分章计时核对 5 小时；AI 自动走通只算路线验收，不能冒充真人时长。

The baseline is in [BASELINE.md](BASELINE.md): today the three chapters take about **68 minutes** of normal first play
(47 low, 98 high). This file lays out the scenes that grow them, their minutes, the order to build them in, and how the
five hours will be checked. One scene is written out in full as a sample of the voice:
[scripts/ep1-01.md](scripts/ep1-01.md).

Contents: 1 rules · 2 counting · 3 shared pieces · 4 chapter one · 5 chapter two · 6 chapter three · 7 budget ·
8 milestones · 9 checks · 10 open decisions · 11 risks.

## 1. Rules every scene follows

1. **Played, not only read.** Every scene has at least one interaction that uses the game's own systems (walking,
   climbing, swimming, the broom, the six elements and their chemistry, the star thread and its knots, the back-light,
   combat, dialogue choices). Reading may be at most 60 % of a scene's minutes; `check_budget.py` enforces it.
2. **No padding.** No grinding, no counters beyond what the story itself counts, no timers to sit through, no trips back
   over ground already covered just to add minutes. Time passes by story cuts (fades, a calendar card, a season change),
   never by waiting. The two returns in the plan are the story's own: going home at the end of chapter one, and the
   second visit to the flower sea in chapter three.
3. **Fail forward.** Every precise task (a bottle that must rattle and not fall, a spider to blow out of a window, a tray
   to fly without spilling) gives a hint after three misses and widens its tolerance after five. Nobody is stuck.
4. **Original words.** The novel supplies plot lines only: who, where, what happens, in which order. Every line of
   dialogue, every cutscene and every activity here is written fresh. Names and short terms are shared; sentences are
   not. `overlap.py` (MIN 10) must report 0 lines for everything under `docs/story/` and every locale file the scenes
   produce.
5. **Change shown by doing.** The flower sea, the deep wood and the hilltop town each have a before and an after. The
   player learns the difference by acting in them (touching, casting, walking, reading a notice, finding a puddle where
   an ice flower stood), not only by watching a different picture.
6. **Fixed points.** Elaina is 14 in chapter one and 15 after it; nothing romantic or adult anywhere. Faces stay as
   shipped. No official anime art or music, and no other game or song is named in any text. The web edition stays the
   episode 1–3 trial: nothing here asks for a web change.
7. **Speed is paid for.** Travel is counted at cruise speed; boost costs mana as it does now. Nothing here shortens
   existing play.

## 2. How minutes are counted

Same model as BASELINE.md. Each card's **Budget** line gives the new text (汉字 and advanced lines), new travel (walk and
broom metres) and the activity minutes (low / mid / high, judged for a first-time player, retries included). The **H**
line is computed from it:

- reading at 450 / 400 / 350 汉字 per minute plus 0.6 / 1.0 / 1.5 s per line;
- travel at 5.5 m/s walking and 15 m/s on the broom, times 1.0 / 1.25 / 1.6;
- plus the activity minutes.

A card that wraps a web step counts only what it adds; the web step's own minutes stay in the baseline. Text budgets are
also the writers' budgets: a scene that comes in much longer in text than its card has to grow its play too, or it
breaks rule 1.

`python3 docs/story/check_budget.py` recomputes every H line, checks the reading share and the interactions, rebuilds the
budget table in §7 and fails if the mid total drops under 300 minutes. Run it after any edit to a card.

## 3. Shared pieces (built once, used across chapters)

These keep the per-scene work to data and words. All of them sit on gd-story's client-owned story layer (`data/story/`,
`G.sys("story")`) and the existing systems.

| id | piece | what it does | used by |
|---|---|---|---|
| K1 | **scene step kinds** | data-driven steps beyond talk / look: `cast_at` (an element at a prop, with a tolerance), `carry_to` and `tie` (the star thread), `rewind` (the back-light on a story prop), `choose` (a choice that writes a story var), `lead` / `follow_trail` (an NPC to lead, footprints to follow), `listen` (stand near two speakers), `deduce` (K3). Each has the fail-forward rule. | every chapter |
| K2 | **precision prop** | a physics prop that reports `rattled` (tilted past a set angle and back upright) or `toppled`; the gust it took is logged for the coach line. | bottles (ep1-06, ep2-12), the jar and the weathervane (ep1-02), the spider (ep1-04), butterflies (ep1-07) |
| K3 | **thinking board** | a journal page 「思路」: clue cards earned by interactions, two to four slots; a wrong card gets Elaina's doubt line and goes back, no penalty. | ep2-14, ep3-07 |
| K4 | **broom companion** | an NPC on a broom who either follows the path she flew a few seconds behind (and bumps softly into an awning if she cut it too fine) or leads along a path and waits when she falls behind. | Fran (ep1-06), the city children (ep2-04, ep2-18), Saya (ep2-10, ep2-18) |
| K5 | **flower sea states** | `bloom` and `grey`: what the heads turn toward (the sun, her, the siblings), and how petals answer wind, water, fire, a touch and footsteps. Builds on `places.flowerSea.setFade` from the web port. | ep3-02, ep3-03, ep3-10 |
| K6 | **choice ledger** | small story vars that later lines read: breakfasts endured, the Nicole volume packed, how she confronts Saya, the lie at the gate, the bouquet kept or burned, the ice flower made. New save fields get defaults; a save that is past a scene reads the default. | all |
| K7 | **story time** | a calendar card (ep1's month), seasons shown by props (the washing line, leaves, frost on a window), the story hours the web already has. No timers. | ep1, ep2 |

New cast are recolours of the journey bodies (`CAST_TINT`), like the web's episode-two and episode-three cast. New
props are small (listed per card). New places are small additions to existing regions (a camp spot, a pool on the
pass, a paper-flower stall, wall lamps); anything larger follows the client's rule of starting from real places with that
landform. Three tiny creatures (geckos, a spider, butterflies that settle on a hat) are the
only new animated models; see §10 Q9.

## 4. Chapter one 「见习魔女伊蕾娜」

Baseline 15 minutes, almost all of it Fran's spar. The novel spends a whole chapter here, plus the childhood that set it
going.

**What the trial skips or compresses**

| plot line (novel) | trial | scene |
|---|---|---|
| A child who had books instead of friends; the travel stories she read until they fell apart; the promise her mother made her | one narration card | ep1-01 |
| Her pride on exam day, and her parents' worry about a girl who has never failed | skipped | ep1-01 |
| Every witch in the country turns her away | one door | ep1-02 |
| The rumour of a strange witch living alone in the forest | skipped | ep1-02, ep1-03 |
| Fran found playing with butterflies; "be my pupil, or go home and bow to them" | a washing line | ep1-03 |
| A month of absurd chores: the breakfast that always ends in yesterday's bread, the geckos, the spider in the bath, gathering greens, no lessons | one line | ep1-04 |
| The drill nobody watches, and Fran saying it is nearly time | skipped | ep1-04 |
| The test in the meadow, the breakdown, Fran's clumsy comforting, the truth that evening (the parents' request; the real flaw is enduring too much) | the storm and one choice | ep1-05 |
| The next breakfast, served differently | skipped | ep1-05 |
| A year of real lessons; the two bottles (an apprentice knocks it over, a witch makes it rattle and stand) | one title card | ep1-06 |
| The naming and the brooch; Fran packing, who she really is, the parting where they first met | the naming only | ep1-07 |
| Breakfast at home: asking to go, the father who objects, the mother who holds him to the promise; three promises; the hat and robe; the spare hat | one farewell talk | ep1-08 |

The three promises are the spine of the first three chapters: run from danger and do not meddle, do not think yourself
special, come home. Chapter two tests the second (without her brooch she is nobody special), chapter three the first.

#### ep1-01 · 桔梗胸花 (The bellflower corsage)
- **Purpose:** open the game on Elaina's pride and her parents' worry; teach walking, talking and a gentle wind; plant the promise.
- **Adapts:** the youngest-ever pass and the empty boast at home; the childhood promise, told as a memory, not a flashback with a child model.
- **Place:** the hometown at dusk, from the exam hall square to the family house; her room.
- **Beats:** after the web's book card: she walks home with the corsage → a child asks to see magic → dinner, the boast, a look between her parents → her room: the five battered volumes and an old scorch mark → her mother brings tea and the promise is remembered → the next day's goal.
- **Interactions:** a wind at the child's pinwheel (too strong and it flies off the stick: catch it); dinner choice of boast (three, all smug); look at five room objects; a gust to catch a loose page at the window.
- **Budget:** text 1270 汉字 / 71 lines · walk 160 m · broom 0 m · activity 1.5 / 3 / 5 min
- **H:** 5.5 / 8.0 / 11.2 min (low / mid / high)
- **Needs:** cast mother, father, a child and two townsfolk (recolours); props corsage, pinwheel, five volumes, scorch mark, teacup, loose page; places the house interior, a dinner table; systems K1 (`cast_at`, `choose`, look), K2 (pinwheel spin vs fly-off), K6 (boast choice).
- **Risks:** the house interior may not exist at playable scale in the client (the web staged the book outside). Fallback: the table in the yard, the room through an open window.

#### ep1-02 · 敲不开的门 (Doors that stay shut)
- **Purpose:** turn "every witch refused her" into three short scenes where her skill is the problem; end on the rumour.
- **Adapts:** the refusals, the one-pass-per-sitting exam that made her the cocky kid, the gossip about the forest witch.
- **Place:** hometown: the exam witch's door (web `townWitch`), the herb shop by the market, the weathervane on the clock house, the fountain.
- **Beats:** the web refusal → the herbalist asks for a jar from a high shelf → the clock-house witch sets a test meant to be failed → both send her away → at the fountain two townsfolk gossip about a witch who lives alone in the forest.
- **Interactions:** float the jar down with a gust (K2: smash it and the witch sighs; retry); hold the weathervane against the breeze with a steady counter-gust; `listen` at the fountain (stand close without interrupting).
- **Budget:** text 700 汉字 / 44 lines · walk 120 m · broom 0 m · activity 1.5 / 3 / 5 min
- **H:** 3.9 / 5.9 / 8.7 min (low / mid / high)
- **Needs:** cast two new witches, two gossips (recolours); props shelf + jar, weathervane on a pivot; systems K1 (`cast_at`, `listen`), K2.
- **Risks:** three refusals in a row can feel repetitive; each must be funny in a different way (a polite witch, a nervous one, a jealous one) and short.

#### ep1-03 · 蝴蝶与晾衣绳 (Butterflies and a washing line)
- **Purpose:** meet Fran the way the novel does, keep the trial's washing line, and give her the choice.
- **Adapts:** finding the odd woman playing with butterflies; Fran already knowing who she is; "my pupil, or go home and bow".
- **Place:** Fran's forest from its edge to the cottage (`franDoor`).
- **Beats:** she flies to the forest edge and lands → butterflies drift deeper in → Fran lies in the grass by the washing line, playing with them → she already knows the name and the reputation → the choice → the laundry basket (web `request`).
- **Interactions:** follow the butterflies on foot; approach without scattering them (running, landing a broom or casting near them scatters the cloud a few metres on); the choice (the "go home" answer gets a teasing loop and the question again).
- **Budget:** text 410 汉字 / 21 lines · walk 70 m · broom 100 m · activity 1 / 2.5 / 4.5 min
- **H:** 2.4 / 4.3 / 6.7 min (low / mid / high)
- **Needs:** cast Fran; props a butterfly cloud that reacts to her speed (life small kinds or a story-owned emitter); systems K1 (`follow_trail`, `choose`).
- **Risks:** the scatter rule must read as play, not punishment: the cloud regathers within 5 s and never leaves the path.

#### ep1-04 · 一个月的家务 (A month of chores)
- **Purpose:** the month that the trial gives one line: Fran's character, Elaina's silent endurance, and the client's movement and craft taught by chores.
- **Adapts:** the breakfast talk that always ends in yesterday's bread; catching five geckos for Fran's research; the spider in the bath; gathering greens; the evening question and Fran's yawn; the pointless drill and "nearly time".
- **Place:** the cottage, its stream, its garden and the woods within 60 m.
- **Beats:** six days on Fran's wall calendar, each opened by a short breakfast → day 1 firewood: stack the logs she split (wraps the web woodpile lesson) → day 4 five geckos → day 9 the spider → day 15 greens with Fran's sketchbook → day 22 an evening: back-pounding and the question → day 29 the drill; Fran watches once.
- **Interactions:** each breakfast a small choice (go along with it, or a faint protest), counted in K6; stack and tie logs with the star thread; catch geckos on the cottage wall, the roof, a rock mid-stream and a tree (climb, swim, a slow approach); blow the spider out of the bath window without hurting it (K2 tolerance); pick three greens from look-alikes by the sketchbook's notes; tap along with Fran's humming for the back-pounding (any rhythm is accepted, a good one earns a better line); cut marked branches off a fallen trunk with wind.
- **Budget:** text 1330 汉字 / 86 lines · walk 450 m · broom 0 m · activity 5 / 10 / 17 min
- **H:** 10.2 / 16.5 / 25.1 min (low / mid / high)
- **Needs:** cast Fran; props wall calendar, bath + window, sketchbook, five geckos, a spider, three greens and their look-alikes, a fallen trunk with marks; systems K1, K2, K6, K7, craft (thread, knots, felling).
- **Risks:** gecko and spider models (§10 Q9); five geckos must sit at five different kinds of place so it never reads as collecting.

#### ep1-05 · 草原上的考验 (The test in the meadow)
- **Purpose:** make the storm and the confession the turning point they are in the novel, with the comedy of Fran's comforting.
- **Adapts:** the announced test with a hand-clap; Fran's barrage and taunts; the breakdown; the ice butterfly, the crown of weeds, the funny faces, the hug she hates; the truth that evening; the next breakfast.
- **Place:** the meadow by the trial ground (`franTrial`), then the cottage at dusk, then breakfast.
- **Beats:** Fran announces a test → the web `storm` (her barrage) → the breakdown → Fran tries one thing after another → the hug → the web `honest` choice → that evening by the hearth, the truth (her parents asked for the hardest trial; what Fran found instead; the real flaw) → the next morning Elaina serves breakfast her own way.
- **Interactions:** dodge the crown of weeds (if it lands on her hat she gets a different line); the outburst as two short choices; at breakfast choose to serve weeds or the bread; the confession reads the K6 breakfast count (Fran names how many times she went along without a word).
- **Budget:** text 1200 汉字 / 70 lines · walk 200 m · broom 0 m · activity 1.5 / 2.5 / 4.6 min
- **H:** 5.5 / 7.4 / 10.7 min (low / mid / high)
- **Needs:** cast Fran; props ice butterfly and weed crown (fx), hearth; systems K1, K6; rewrites the web `honest` lines so the parents' motive matches the plot line (a daughter who had never failed).
- **Risks:** the breakdown must stay gentle and short; the comedy carries it.

#### ep1-06 · 四季 (Four seasons)
- **Purpose:** turn the year's title card into lessons that teach control, the client's chemistry and broom handling, before the web's practice and spar.
- **Adapts:** the two bottles; months of sparring and theory; growing level with her teacher. The other lessons are original.
- **Place:** the meadow, the washing line, the stone ring in the woods, the cottage table, the forest canopy.
- **Beats:** spring 「两只瓶子」: knock it over and Fran shows the witch's way → summer 「晾衣绳上的雨」: Fran rains on the clean sheets → autumn 「落叶堆」: burn the leaves and nothing else → winter 「炉边的理论课」 by the hearth, frost on the window → 「追芙兰」 a chase between the trees → the web's practice stars and the spar.
- **Interactions:** make a bottle rattle and stand (K2); keep the sheets dry against a small rain cloud with wind, ice (drops into hail that bounces off) or a push of the cloud; burn a leaf pile inside a stone ring and stop the grass catching (fire, then water or wind); answer Fran's theory questions by casting the right element at the right mark; chase Fran's broom through the trees (K4 leader: dives, a dead stop, a kick-off, the moves she will one day teach Saya).
- **Budget:** text 2639 汉字 / 170 lines · walk 600 m · broom 1500 m · activity 9 / 16 / 27 min
- **H:** 20.0 / 29.8 / 44.4 min (low / mid / high)
- **Needs:** cast Fran; props two bottles, a rain cloud (spell fx), a leaf pile, a stone ring, frost decal, theory marks; systems K1, K2, K4, K7, elements (grass fire, hail, steam), the season look of the washing line.
- **Risks:** seasons need only props and light, not new trees; winter is indoors on purpose. The chase must never fail: Fran waits.

#### ep1-09 · 守夜星 (The watch star)
- **Purpose:** the night before the trial, one more lesson nobody grades: Fran flies her over the forest in the dark and
  shows her how to find her way by the sky, so the journey has its first tool before it starts. Plays between ep1-06's
  chase and the web's `practice` (the card is numbered after ep1-08 so the other ids stay).
- **Adapts:** nothing; original. It keeps the year's way of teaching: practical, said lightly, and played.
- **Place:** the cottage porch at night, the sky over the old forest, the meadow (`franTrial`) at night.
- **Beats:** she cannot sleep → Fran takes her flying with no lamp → above the canopy the stars come out → they lie on
  the meadow → the watch star, the broom's head, a name for a nameless group of stars, the one light that is not a star
  (the cottage lamp) → morning, and the trial.
- **Interactions:** follow Fran's broom in the dark by her glints (K4 leader); point out stars from Fran's words alone
  (look and point; no marker: the sky is the puzzle; hint after 3 misses, wider after 5); name the little group of
  stars (a choice, K6 `ep1_stars`, read again by ep1-08's star chart); find the light that is not a star.
- **Budget:** text 709 汉字 / 54 lines · walk 80 m · broom 1300 m · activity 2 / 3.5 / 7 min
- **H:** 5.8 / 8.3 / 13.1 min (low / mid / high)
- **Needs:** cast Fran; props a star field and the named stars (stage-built, counts scaled by quality), the cottage
  lamp's glow; systems K1, K4, K6, the sky at night.
- **Risks:** the stars must read on every quality tier and screen size; pointing must work inside the camera's pitch
  range (named stars kept between 15° and 40° up).

#### ep1-07 · 星辰胸针 (The star brooch)
- **Purpose:** the naming (web `invest`) and the parting the trial leaves out.
- **Adapts:** the corsage swapped for the brooch; the name chosen for her hair; Fran packing at once; Fran being somebody important elsewhere and having come to see someone; the parting where they met; tears she does not hold back.
- **Place:** the trial ground, the cottage, the butterfly glade.
- **Beats:** the web naming → walking back → Fran packs in a hurry → who she is, said lightly → the glade → Fran takes off → Elaina sends the butterflies up around her.
- **Interactions:** load Fran's trunk onto her broom with the star thread and tie it so it holds through a turn; a gentle wind that lifts the butterflies around Fran without scattering them (K2 tolerance); wave until she is gone (the camera follows the speck).
- **Budget:** text 900 汉字 / 65 lines · walk 300 m · broom 0 m · activity 2.1 / 3.4 / 5.9 min
- **H:** 5.7 / 7.9 / 11.6 min (low / mid / high)
- **Needs:** cast Fran; props trunk, butterflies that settle on a hat; systems K1, K2, craft (thread, knots on a moving broom).
- **Risks:** the trunk on a flying NPC broom needs a fixed attach after the knot test, not live physics in flight.

#### ep1-08 · 三个约定 (Three promises)
- **Purpose:** the family scene and the departure; set the promises the next chapters test; let the player choose what she carries.
- **Adapts:** asking at breakfast, the father behind his paper, the mother over black tea; three promises counted on her fingers; the father's tears; the hat and robe handed down; the spare hat; leaving from the front door. Wraps the web `promise`.
- **Place:** the family house, then the road out (web `farewell`).
- **Beats:** breakfast → the argument → three promises → packing → the robe and hat at the mirror → the spare hat → the door → townsfolk at the edge of town (web `promise`).
- **Interactions:** argue her case (three choices; any one works, each draws a different reply from her father); answer each promise in her own words (a choice per promise); pack: choose one of the five volumes to take (K6; chapter three's inn scene reads it) and the purse; turn in front of the mirror; the outfit switches to the robe here.
- **Budget:** text 1400 汉字 / 102 lines · walk 300 m · broom 0 m · activity 1.5 / 3 / 5.2 min
- **H:** 6.5 / 9.3 / 13.2 min (low / mid / high)
- **Needs:** cast mother, father, three townsfolk; props newspaper, teacup, mirror, five volumes, purse, spare hat; systems K1, K6, the wardrobe rule (the story sets the robe from here).
- **Risks:** the same interior risk as ep1-01.

## 5. Chapter two 「魔法使之国」

Baseline 35 minutes. The trial already follows the novel's chapter step by step; what it drops is the texture: the city's
rules, the snubs a brooch-less witch meets, the comedy, the days of training and searching, and how Elaina worked out
who had the brooch.

**What the trial skips or compresses**

| plot line (novel) | trial | scene |
|---|---|---|
| The city hidden in barren mountains; her vanity on the way in | the long flight only | ep2-02 |
| Only mages may enter: visitors show their flying to the guard, a brooch waives it | one welcome | ep2-03 |
| The roofscape: hovering talkers, cargo brooms, racing children, hatch launches | four plaques | ep2-04 |
| After the crash: blood she calls sweat, the handkerchief, "you would be in the way", the sulk and the faint, the thanks cut short | the repair | ep2-05 |
| Three snubs she does not yet understand: no discount, "fake" gems, too young for the good inn | three short talks | ep2-06, ep2-17 |
| The front-desk panic and the instant switch to clerk; her own childhood candle accident | the form only | ep2-07 |
| The night search on roofs and in alleys, Saya above and Elaina below; flying home badly | four glints | ep2-08 |
| The exam's form: written test, then a flying free-for-all where the last broom up passes, one per sitting | skipped | ep2-09, ep2-18 |
| Teaching her to curve by shifting weight; the children who laugh; Saya catching up suspiciously fast | the ring course | ep2-10, ep2-11 |
| The bottle that rattles and never falls; wind is finesse | one cast | ep2-12 |
| Days of asking everyone; every answer a shake of the head | three people | ep2-14 |
| Her reasoning: the entry rule, a girl who "could not fly", a crash that felt deliberate | the old witch's tip | ep2-14, ep2-16 |

Original additions: the first night on the road (ep2-01), paying for the inn with morning deliveries (ep2-13), the
jeweller's test once the brooch is back (ep2-17), and a practice exam before she leaves (ep2-18).

#### ep2-01 · 第一夜 (The first night)
- **Purpose:** the first night away from home: make the distance felt and open the travel journal.
- **Adapts:** original. Sets up promise three (come home).
- **Place:** a camp beside the road on the east grassland, after the eclipse over the new lake.
- **Beats:** dusk after the lake → she picks a camp spot → fire, bread, the spare hat on the bedroll → the volume she packed → the stars → the first travel note → dawn.
- **Interactions:** pull dry branches to the fire ring with the star thread; light it with a small fire (too big and the grass catches: put it out); toast the bread on a stick (hold it at the edge of the heat; too close and it burns, any result gets a line); write the first note (choose its first sentence); the K6 volume gives a different memory.
- **Budget:** text 700 汉字 / 35 lines · walk 200 m · broom 0 m · activity 2 / 3.5 / 6 min
- **H:** 4.5 / 6.6 / 9.8 min (low / mid / high)
- **Needs:** props fire ring, branches, bread on a stick, bedroll; places a camp spot by the road (a new data row, or the existing fold wayside); systems K1, K6, story hours (dusk, night, dawn), craft, elements.
- **Risks:** the story clock must hand the sky back to the normal day afterwards.

#### ep2-02 · 山口的风 (Wind at the pass)
- **Purpose:** the approach the novel opens on: a walled city hidden in barren mountains, and Elaina admiring herself.
- **Adapts:** the hot rock country, the wall that seems cut from the cliff, the vanity joke (here: a still pool on the pass).
- **Place:** the high pass on the road west, its gorge and a small pool near the top.
- **Beats:** crosswinds in the gorge → the pool at the top → she admires the witch in the water, then admits it is her → over the ridge, the city's wall rises out of the rock.
- **Interactions:** fly the gorge low between rock pillars where the gusts are weaker (the wind pushes harder higher up); land at the pool and look (a dialogue choice: admit it, or not, the narrator has the last word); the first sight of the city as a camera beat she triggers by cresting the ridge.
- **Budget:** text 400 汉字 / 20 lines · walk 50 m · broom 400 m · activity 1.5 / 3 / 5 min
- **H:** 3.2 / 5.1 / 7.6 min (low / mid / high)
- **Needs:** props a still pool with a clear reflection; systems weather (gorge gusts as a local wind field), camera beat.
- **Risks:** the reflection needs the water system to mirror her clearly at that spot.

#### ep2-03 · 入城测试 (The entry test)
- **Purpose:** state the city's rule out loud, because it is the key to the brooch later.
- **Adapts:** visitors cast for the guard and are refused below a level of flying; the brooch waives it.
- **Place:** in front of the great gate (wraps the web `gate` and `guard`).
- **Beats:** a traveller ahead is being tested and wobbles → the guard turns him away → Elaina's turn → the guard has already watched her come in and sees the brooch.
- **Interactions:** steady the wobbling applicant's broom with a gentle wind (the guard notices, and so can she: the applicant still fails, the rule is the rule); answer the guard (two choices).
- **Budget:** text 700 汉字 / 35 lines · walk 120 m · broom 0 m · activity 1 / 2 / 3.5 min
- **H:** 3.3 / 4.8 / 7.0 min (low / mid / high)
- **Needs:** cast an applicant (a non-mage merchant, recolour) on a borrowed broom; systems K1, K4 (a wobbling broom path).
- **Risks:** none beyond staging at the gate.

#### ep2-04 · 屋顶上的城 (A city on the roofs)
- **Purpose:** show how the city lives in the air before the crash; introduce the children who will laugh at the training.
- **Adapts:** the hovering talkers, cargo brooms, roof plaques, one-person roof hatches with someone shooting out of one, racing children.
- **Place:** the rust-red roofs inside the gate (wraps the web `signs` and `roofs`).
- **Beats:** the two signs (web) → a man shoots out of a roof hatch beside her → three children dare her to a race to the bell tower → the plaques (web) → the crash (web `collision`).
- **Interactions:** the race against three children along their rooftop lane (K4 leaders; win or lose, each gives a line, and they remember it in ep2-10); dodge the hatch launch; find the four plaques (web).
- **Budget:** text 500 汉字 / 25 lines · walk 0 m · broom 900 m · activity 1.5 / 2.5 / 4.5 min
- **H:** 3.9 / 5.4 / 8.2 min (low / mid / high)
- **Needs:** cast three children on brooms (recolours of the city flyers); props a roof hatch that flips; systems K4, life city flyers (lanes), K6 (race result).
- **Risks:** the race lane must stay clear of the crash point so the crash still triggers.

#### ep2-05 · 手帕 (The handkerchief)
- **Purpose:** the comedy and the first glimpse of Saya after the crash, before the repair.
- **Adapts:** "it's sweat"; the handkerchief she never gets back; "you would be in the way"; the sulk on the roof edge and the faint; the thanks cut short.
- **Place:** the crash roof and the street below (wraps the web `repair` and `heal`).
- **Beats:** Saya frets about the tiles → the sweat joke → the handkerchief → Saya tries to help and is waved off twice → the tile that smashed in the street → the web repair and heal → Elaina leaves before the thanks.
- **Interactions:** hand over the handkerchief (it leaves her inventory for good: K6); fly down and rewind the shattered tile from the street back onto the roof with the back-light (a story prop with a long arc); two short "in the way" choices.
- **Budget:** text 600 汉字 / 35 lines · walk 40 m · broom 60 m · activity 1 / 1.5 / 2.5 min
- **H:** 2.9 / 3.8 / 5.4 min (low / mid / high)
- **Needs:** cast Saya; props handkerchief, a tile that shatters in the street; systems craft back-light (a rewind with a long path), K6.
- **Risks:** the back-light's first use is the web `repair`; this must come right after it so the lesson stays in one place.

#### ep2-06 · 三次冷遇 (Three snubs)
- **Purpose:** let the player feel what the missing brooch costs before anyone says it.
- **Adapts:** no witch discount at the diner; the jeweller calling her gems fake; the good inn turning away a child (wraps web `inquire`, `jeweller`, `grandInn`).
- **Place:** the diner, the jeweller's, the grand inn.
- **Beats:** each place as in the web, plus a moment where the other person's eyes go to her chest and back.
- **Interactions:** read the diner's price board and order (choice); lay her gems on the jeweller's scale; at the grand inn try the front door, then the roof hatch (locked); after the third, a "something is off" thought she can open in the journal (the first K3 card).
- **Budget:** text 500 汉字 / 25 lines · walk 150 m · broom 0 m · activity 0.8 / 1.5 / 2.5 min
- **H:** 2.6 / 3.7 / 5.3 min (low / mid / high)
- **Needs:** cast as web; props price board, scale, locked hatch; systems K3 (first card).
- **Risks:** none.

#### ep2-07 · 前台的少女 (The girl at the desk)
- **Purpose:** the inn's comedy and the form as play (wraps the web `roofWindow` and `lodge`).
- **Adapts:** the heavy landing off the ladder; the clerk is the crash girl and thinks it is revenge; the instant switch to clerk; the form; her own childhood candle accident.
- **Place:** the cheap inn's front desk.
- **Beats:** the web ladder → Saya's panic → calm her → the form → the witch box → no brooch (web).
- **Interactions:** ring the desk bell (Saya hides under the counter); calm her with one of three lines; fill the form herself (nights, name, the box); the candle memory plays if she saw the scorch mark in ep1-01 (K6).
- **Budget:** text 300 汉字 / 20 lines · walk 0 m · broom 0 m · activity 0.5 / 0.9 / 1.4 min
- **H:** 1.4 / 2.0 / 2.8 min (low / mid / high)
- **Needs:** cast Saya; props desk bell, the form as a small UI; systems K1, K6.
- **Risks:** the form UI must work on a phone layout and a gamepad.

#### ep2-08 · 月下屋顶 (Roofs under the moon)
- **Purpose:** a real search instead of four glints, and the first clue: the brooch did not fall to the street.
- **Adapts:** searching roofs and alleys, Saya above and Elaina below; "nothing"; flying home badly (wraps web `search` and `searchEnd`).
- **Place:** the crash roof, its gutter, the alley below, the drainpipe, a yard of crates.
- **Beats:** rewind the crash site with the back-light: the tiles' paths show, and a clean patch in the moss where something small lay → Saya calls from above → gutter, drainpipe, crates → a cat with something shiny (a bottle cap) → the web glints → home, wobbling.
- **Interactions:** the back-light on the crash site (the K3 card "it stayed on the roof"); climb the drainpipe; move crates with the star thread; follow the cat; the flight home with heavy, sad handling (cosmetic only, never a fail).
- **Budget:** text 700 汉字 / 40 lines · walk 200 m · broom 400 m · activity 2 / 3.5 / 6 min
- **H:** 5.0 / 7.2 / 10.7 min (low / mid / high)
- **Needs:** cast Saya, a cat (life ambient cats); props the moss patch, crates, a bottle cap; systems craft back-light on a story site, K3, story hour night.
- **Risks:** the clean patch has to be readable at night; give it a faint moonlit edge.

#### ep2-09 · 餐厅里的传闻 (Talk at dinner)
- **Purpose:** the exam's form, told by the guests at dinner instead of a narrator; a quiet beat after the search.
- **Adapts:** the written test and the flying free-for-all; one pass per sitting; unlimited retakes.
- **Place:** the inn's dining room, before the web `room`.
- **Beats:** she eats in a daze → three tables of guests → the exam notice on the wall.
- **Interactions:** walk between three tables and `listen` (an old mage who failed eleven times, two rival apprentices, a worried parent); read the notice; choose her dish (a stingy or a hungry choice).
- **Budget:** text 500 汉字 / 30 lines · walk 50 m · broom 0 m · activity 0.8 / 1.5 / 2.5 min
- **H:** 2.4 / 3.4 / 4.9 min (low / mid / high)
- **Needs:** cast five guests (recolours); props notice board, tables; systems K1 (`listen`).
- **Risks:** none.

#### ep2-10 · 跟着我飞 (Fly after me)
- **Purpose:** Elaina as the teacher: she flies, Saya follows; the lesson is flying well enough for someone behind you.
- **Adapts:** curving by shifting weight; the children who jeer (wraps web `teach`, before `course`).
- **Place:** the street canyons and sky lanes near the practice field.
- **Beats:** the web `teach` → Elaina flies a route through the canyon and Saya copies it → the children from ep2-04 jeer from a balcony → Saya improves → on to the web ring course.
- **Interactions:** fly a route through four bends; Saya follows a few seconds behind (K4); cut a corner too fine and she bumps into an awning (comic, she recovers); answer the children (K6 remembers the race).
- **Budget:** text 700 汉字 / 40 lines · walk 0 m · broom 1500 m · activity 2 / 4 / 7 min
- **H:** 5.6 / 8.5 / 12.7 min (low / mid / high)
- **Needs:** cast Saya, the three children; props awnings that give; systems K4 follower, life city lanes kept clear.
- **Risks:** the follower must not clip through buildings; it replays her path, so it can only go where she went.

#### ep2-11 · 黎明的屋顶 (The roof at dawn)
- **Purpose:** a clue the player sees with their own eyes.
- **Adapts:** the suspicion that Saya's bad flying was not real.
- **Place:** the inn roof at first light, the morning after ep2-10.
- **Beats:** Elaina wakes early → on the roof, a figure flies laps over the canyon, clean and fast → it lands on the inn's back balcony: Saya → she says nothing.
- **Interactions:** climb out through the roof hatch; watch (a look that earns the K3 card "she flies well alone"); choose whether to mention it at breakfast (Saya laughs it off either way).
- **Budget:** text 300 汉字 / 15 lines · walk 30 m · broom 100 m · activity 0.5 / 1 / 2 min
- **H:** 1.5 / 2.3 / 3.6 min (low / mid / high)
- **Needs:** cast Saya on a broom path; systems K3, story hour dawn.
- **Risks:** none.

#### ep2-12 · 不倒的瓶子 (The bottle that stays up)
- **Purpose:** Fran's lesson passed on (wraps web `bottle` and `wrists`).
- **Adapts:** wind is finesse; the bottle that rattles and never falls; Saya over, then too weak, then wide; the wrists.
- **Place:** the shed ridge by the practice field.
- **Beats:** Elaina shows how → Saya tries → the web `wrists`.
- **Interactions:** demonstrate: make the bottle rattle and stand (K2, the same test as ep1-06); then coach Saya's attempts by choosing what to tell her; her results follow the advice.
- **Budget:** text 400 汉字 / 20 lines · walk 0 m · broom 0 m · activity 1 / 2 / 3.5 min
- **H:** 2.1 / 3.3 / 5.1 min (low / mid / high)
- **Needs:** cast Saya; systems K2 (shared with ep1-06).
- **Risks:** none.

#### ep2-13 · 抵房钱 (Working off the bill)
- **Purpose:** the price of the lost brooch, made into flying: no discount, so she works mornings for the innkeeper.
- **Adapts:** original, from the witch-only discount and the bill Saya might waive.
- **Place:** the inn's kitchen hatch and three customers at three heights: a canyon-street window, a balcony hung with laundry, the grand inn's roof terrace.
- **Beats:** the innkeeper's offer (half the bill for three deliveries) → Elaina haggles and accepts → three trays → the grand inn's terrace, where she was turned away.
- **Interactions:** carry a tray with a teapot and cups on the star thread; hard turns slide the cups (real physics; a fallen cup is caught by the thread or replaced at the hatch); each delivery has its own approach (under laundry lines, up the canyon, onto a windy terrace).
- **Budget:** text 600 汉字 / 35 lines · walk 0 m · broom 1200 m · activity 2 / 4 / 7 min
- **H:** 5.0 / 7.8 / 11.7 min (low / mid / high)
- **Needs:** cast innkeeper, three customers; props tray, teapot, cups (craft parts), laundry lines; systems craft thread with a carried assembly.
- **Risks:** physics cups on a thread need a calm mode (damped) so it feels fair; tune with the human checkpoint.

#### ep2-14 · 打听 (Asking around)
- **Purpose:** the multi-day search as a small investigation that ends in Elaina's own reasoning.
- **Adapts:** afternoons of asking everyone; the entry rule; a girl who could not fly; a crash that felt deliberate (wraps web `residents`).
- **Place:** the market (web), a sweeper's street, a tile mender's roof, the gate.
- **Beats:** the web market residents → the sweeper: only tiles came down → the tile mender: someone went back up to that roof after the witch left → the gate guard repeats the rule → that night, the thinking board.
- **Interactions:** find each witness (a street, a roof reached by climbing, the gate); every talk earns a card; place cards on the board (what fell; who went back; can she fly; what the rule says); the board does not name Saya, it leaves Elaina one question for the old witch.
- **Budget:** text 1400 汉字 / 80 lines · walk 300 m · broom 1500 m · activity 4 / 7 / 11 min
- **H:** 10.5 / 15.1 / 21.1 min (low / mid / high)
- **Needs:** cast sweeper, tile mender (recolours), gate guard; systems K3, K1.
- **Risks:** the board must not solve the mystery before the old witch; the last slot stays "?" until ep2-15.

#### ep2-15 · 一枚金币 (One gold coin)
- **Purpose:** the old witch's price (wraps web `clue`).
- **Adapts:** the crone with a battered old brooch, the open palm, a gold coin; the answer held back.
- **Place:** the old witch's corner.
- **Beats:** she has seen it → the palm → the coin → she whispers; the player does not hear it yet.
- **Interactions:** haggle or pay (either way, one coin); look at the old witch's brooch (a name worn off its back); the last K3 slot fills.
- **Budget:** text 300 汉字 / 15 lines · walk 30 m · broom 0 m · activity 0.5 / 0.8 / 1.3 min
- **H:** 1.4 / 1.9 / 2.7 min (low / mid / high)
- **Needs:** cast old witch (web); props her brooch; systems K3.
- **Risks:** none.

#### ep2-16 · 摊牌之夜 (The night it comes out)
- **Purpose:** the confrontation (wraps web `return`, `hat`, `lastNight`), with the player choosing how Elaina opens it.
- **Adapts:** the shared bed, the asked-for brooch, the reasoning, "I am not your sister", the flick, the matching hats.
- **Place:** Elaina's room at night.
- **Beats:** as in the web, after an opening choice.
- **Interactions:** open gently or directly (K6; changes four lines); conjure the hat as a cast, not a cut (a small circle, then the hat); put it on Saya.
- **Budget:** text 400 汉字 / 25 lines · walk 0 m · broom 0 m · activity 0.6 / 1.2 / 1.8 min
- **H:** 1.7 / 2.6 / 3.6 min (low / mid / high)
- **Needs:** cast Saya; systems K6, fx (conjure).
- **Risks:** keep it a friendship scene, as the web does.

#### ep2-17 · 真假宝石 (Real stones)
- **Purpose:** promise two made concrete: with the brooch back, the same jeweller treats her differently, and she notices.
- **Adapts:** the gems he called fake on the first day. The test is original.
- **Place:** the jeweller's, the morning she leaves.
- **Beats:** the jeweller sees the brooch and is all courtesy → she asks for a proper test → three stones on his tray: hers, one from his window, one he swears by → the test → he apologises, to the brooch more than to her.
- **Interactions:** test the stones with the elements (heat then cold water cracks glass; a true stone stays clear; a wind-dried stone shows its colour); find out which stone on his own tray is glass; choose what she says when he apologises.
- **Budget:** text 600 汉字 / 35 lines · walk 100 m · broom 0 m · activity 1.5 / 3 / 5 min
- **H:** 3.5 / 5.5 / 8.1 min (low / mid / high)
- **Needs:** cast jeweller (web); props a tray of three stones with glass/stone rules, a water bowl; systems K1 (`cast_at` with a test outcome per prop).
- **Risks:** the element test must follow the element system's own rules (heat, then water, makes glass crack), not a scripted key.

#### ep2-18 · 模拟考试 (A practice exam)
- **Purpose:** a farewell gift and a real fight in the air: the exam's free-for-all, played once.
- **Adapts:** the exam's form; Saya's wind that kept getting worse. Original scene.
- **Place:** over the practice field at dawn, before the web `depart`.
- **Beats:** Elaina proposes a mock exam → the three children join → everyone knocks everyone off brooms with wind → the last two up are Elaina and Saya → Saya finally lands a clean gust → the gate (web).
- **Interactions:** an airborne free-for-all: wind knocks a rider off (the same rule as the bandit riders); fallen riders recall their brooms (the let-go lesson) and are out; if Elaina falls she recalls hers and rejoins once; the last exchange with Saya.
- **Budget:** text 600 汉字 / 35 lines · walk 0 m · broom 800 m · activity 3 / 5 / 8 min
- **H:** 5.6 / 8.2 / 12.0 min (low / mid / high)
- **Needs:** cast Saya, three children; systems combat (rider knock-off, non-lethal), K4, magic.
- **Risks:** the children must be soft targets; the scene must end even if the player only dodges (after 3 minutes Saya knocks the last child off herself).

## 6. Chapter three 「如花般的少女」

Baseline 18 minutes, the least play of the three. The novel's chapter is short and leaves gaps on purpose: the country
is never shown, the girls' talk is not given, the young guard's evening departure happens off the page. The expansion
fills those gaps with original scenes and puts the two visits side by side so the player feels the change.

**What the trial skips or compresses**

| plot line (novel) | trial | scene |
|---|---|---|
| Lost under a closed canopy; too deep to turn back; the wood is thick with magic | four light shafts | ep3-01 |
| The field nobody tends; every bloom facing the sun; the girl who never stands | a reveal and a talk | ep3-02, ep3-03 |
| The happy talk the novel only mentions; "won't you leave too?" | skipped | ep3-03 |
| The gate: the young guard's alarm, the senior, the ban (poison to non-mages, a lure, food for the field), the missing sister, her lie | a snatch and an explanation | ep3-04 |
| The country itself (never shown in the novel) | three tour stops | ep3-05, ep3-06 |
| The young guard leaving that evening | off the page | ep3-06 |
| Her theory at night: magic that grew a mind of its own | a ceiling and a memory | ep3-07 |
| Dawn: her fib about the tour; the junior not back; she turns back | a talk | ep3-08 |
| The way back, cold and grey | a flight | ep3-09 |
| Dry petals that break underfoot, the scent still sweet; the siblings; she leaves without acting | a look and a talk | ep3-10 |
| The walker with a bouquet | a pass | ep3-11 |

Choices the novel leaves open are kept open: whether the girl on the first day is herself or the field speaking through
her, and whether the young guard recognised the wrap or was drawn by it. No scene answers either.

#### ep3-01 · 无天之林 (The wood with no sky)
- **Purpose:** the deep wood as a place to find your way by light, and as a place thick with magic (wraps web `canopy` and `snag`).
- **Adapts:** flying low under a closed roof of leaves, too far in to climb out; the wood's magic. The navigation and the strong gust are original.
- **Place:** the deep wood's lane (web `DEEPWOOD.lane`).
- **Beats:** under the canopy → a fork where only one lane has bluebells (they grow where light gets in) → a curtain of hanging moss → a fallen trunk → the web snag → a gust that comes out far stronger than she meant.
- **Interactions:** choose the lane by the light and the bluebells (the dark lane bends back to the fork within 40 m, so a wrong turn costs seconds, not a trip back); part the moss with wind; lift the trunk with the star thread or fly under it low; under the canopy her mana refills faster and her wind reaches further (a visible effect she remarks on).
- **Budget:** text 358 汉字 / 18 lines · walk 100 m · broom 400 m · activity 3 / 5 / 8 min
- **H:** 4.7 / 7.1 / 10.7 min (low / mid / high)
- **Needs:** props moss curtain, fallen trunk (craft part), bluebell patches by the light gaps; systems magic (a mana and range factor under the canopy, a region flag), K1.
- **Risks:** the soft ceiling (11 m) and the lane must keep the broom readable; test with the human checkpoint.

#### ep3-02 · 花海 (The flower sea)
- **Purpose:** the first visit to the flower sea as a joy to play in, with a small wrongness the player can notice (wraps web `meadow`).
- **Adapts:** the sea of red, blue and yellow with every head turned to the sun; petals lifted by the broom.
- **Place:** the flower sea and its three colour bands.
- **Beats:** the reveal (web) → petals answer her magic → she gathers a crown of three colours on the way to the girl.
- **Interactions:** wind lifts a coloured whirl of petals, water makes heads lift and shine, a flame makes them curl away from it (they never burn; K5 `bloom`), ice frosts a patch white and bowed, then the frost goes from the rim inward and leaves no water, the heads brighter (they drank it; a second cast turns them to her); pick one flower from each colour band, from a low hover; the heads near her turn a few degrees toward her, which she can notice by circling a patch (a line, nothing more).
- **Budget:** text 249 汉字 / 15 lines · walk 150 m · broom 500 m · activity 2.6 / 4.4 / 7.2 min
- **H:** 4.3 / 6.5 / 9.9 min (low / mid / high)
- **Needs:** props a crown; places the three bands; systems K5, K1.
- **Risks:** the turning heads must be subtle on day one (a few degrees, only near her).

#### ep3-03 · 少女与花环 (The girl and the wreath)
- **Purpose:** the girl as a person the player likes, and the gifts that make day two hurt (wraps web `girl`).
- **Adapts:** the girl who says nobody tends the field; the bouquet wrapped in her own top; her outsized relief; the happy talk the novel only mentions; "won't you leave too?". The wreath is original.
- **Place:** the girl's spot (`flowerGirl`).
- **Beats:** the crown, given → her favourite flower, guessed → talk of the countries Elaina has seen → she weaves a wreath "for someone at home" → the bouquet (web) → leaving, and the question.
- **Interactions:** guess her favourite flower twice from her hints, by finding it in the field; tell her about the hometown, Fran's forest or the City of Magic (choices that read ep2's K6 vars); hold the wreath's two ends steady while she ties it (hold the input, ease off when she says); notice that she never stands (a look at the flowers round her waist earns a line, and nothing more).
- **Budget:** text 1148 汉字 / 63 lines · walk 150 m · broom 0 m · activity 2.5 / 4.5 / 7 min
- **H:** 6.1 / 9.0 / 12.6 min (low / mid / high)
- **Needs:** cast flowerGirl (web); props bouquet (web), the wreath (fresh on day one, grey on day two, on the brother's head); systems K1, K6.
- **Risks:** the girl's warmth carries the chapter; her lines need the most care of any in ep3.

#### ep3-04 · 关卡 (The checkpoint)
- **Purpose:** the gate as a scene with a queue and a rule in action (wraps web `crown`, `stopped`, `contraband`).
- **Adapts:** the young guard's alarm; the senior; the ban and its reason, known only secondhand; the missing sister; the lie about the wrap. The farmer and the brazier are original.
- **Place:** the north gate of the hilltop country.
- **Beats:** a short queue; bags checked; a brazier where flowers taken at the gate are burned → a farmer in the queue drifts toward her bouquet → the young guard pulls him back, sees the bouquet and snatches it (web) → she draws her wand → the senior (web) → the ban, the sister, the cut-off question → her answer → the bouquet's fate.
- **Interactions:** step away and the farmer follows her a few steps; hold the bouquet behind her cloak and he stops, puzzled; the wand: the player may cast a gust at the guard or not (the senior steps in sooner if she does); answer the senior (lie that she picked it herself and the cloth is hers, or say nothing; K6); then hand the bouquet over or keep it (K6; both are allowed: a witch cannot be harmed by it, and the senior does not force it).
- **Budget:** text 838 汉字 / 48 lines · walk 120 m · broom 0 m · activity 1.5 / 2.5 / 4 min
- **H:** 4.2 / 5.8 / 8.2 min (low / mid / high)
- **Needs:** cast farmer and two queue travellers (recolours), the guards (web); props brazier, bag-check table; systems K1, K6.
- **Risks:** the web hands the bouquet over; the keep branch needs a hidden-bouquet prop state and two changed lines later on.

#### ep3-05 · 没有花的国家 (A country without flowers)
- **Purpose:** the country the novel never shows, built to show the ban by interaction; gives the trial's tour a reason (wraps web `tour`).
- **Adapts:** original, from the ban and the missing sister.
- **Place:** the plaza with the well, the belfry, a paper-flower stall (the trial's three stops; the wall walk moves to ep3-06).
- **Beats:** window boxes full of herbs, shutters painted with flowers → a child sells paper flowers → the missing-person notice on the belfry board → the well, where old folk talk about the sea → the belfry top: a red smudge far off.
- **Interactions:** buy a paper flower (a copper coin); the child has never seen a real one: make her an ice flower on the windowsill (an ice cast at a sill, K6); water the dry herbs in her window box (a bud shows and she pinches it off: even herbs may not flower here); compare the cloth drawn on the notice with the bouquet's wrap (or, if she handed it over, remember it; the K3 card either way); `listen` at the well (staring at the old folk from close by, running at them, a cast or landing beside them makes them change the subject; turning the windlass is her cover); climb the belfry and find the red speck from the top yourself (a thought after 25 s, the camera after 45 s).
- **Budget:** text 1006 汉字 / 55 lines · walk 800 m · broom 150 m · activity 4.7 / 8 / 12.8 min
- **H:** 10.1 / 14.7 / 21.2 min (low / mid / high)
- **Needs:** cast paper-flower child, two old folk, townsfolk (recolours); props paper flowers, notice, sill, painted shutters, herb boxes (a bud), the well's windlass and bucket, a haze of red petals over the sea (seen from the belfry: the trees hide the sea itself); places the stall; systems K1, K3, K6, ice and water on story props.
- **Risks:** the town is small (a 40 m ring); the stops must not crowd each other. The notice must not draw the girl's face, only the cloth.

#### ep3-06 · 火盆与城墙的灯 (The brazier and the wall lamps)
- **Purpose:** the senior guard's side of the story, Elaina's part in the ban, and the young guard leaving, seen from the wall.
- **Adapts:** the young guard leaves in the evening (off the page in the novel); the rest is original, from the senior's secondhand knowledge and the sister.
- **Place:** the north gate at dusk, then the wall walk round the town.
- **Beats:** the day's confiscated flowers are burned at dusk → the senior's flint is damp and he asks the witch for a light → he is short-handed tonight, the junior is off duty, and asks her to light the wall lamps → he talks about the siblings: a girl who grew up in a country with no flowers → on the north side of the wall, over the gate, a lantern on the road to the forest: the young guard, out of uniform.
- **Interactions:** light the brazier with fire (she can refuse; he lights it slowly himself and the talk is shorter); if she handed the bouquet over, it is in the pile, and she can watch the smoke or look away; if she kept it, keep it under the cloak while he talks (one line notices the scent, and he lets it go); fly the wall's circuit lighting its lamps (a lamp lit too hard scorches the wall; it can be put out and lit again); at the last lamp over the north gate, call to the young guard (he does not turn) and choose to let him go.
- **Budget:** text 541 汉字 / 32 lines · walk 150 m · broom 300 m · activity 2.5 / 4.5 / 7 min
- **H:** 4.8 / 7.4 / 10.6 min (low / mid / high)
- **Needs:** cast senior guard and brother (web, out of uniform, with a lantern on the north road); props brazier with flowers, flint, about ten wall lamps; systems K1, K6, story hour dusk → night, elements (fire at lamps).
- **Risks:** the brother must be seen at a fixed moment; stage it as a beat she triggers at the last lamp, over the north gate (the wood and the sea lie north-west of the town).

#### ep3-07 · 天花板上的木纹 (The grain in the ceiling)
- **Purpose:** her theory, built by the player (wraps web `inn`).
- **Adapts:** staring at the ceiling; a story from the travel books about a plant that soaked up magic and grew a mind; her guess that the wood's magic turned the field into a sweet lure; she is not sleepy, she says.
- **Place:** the inn room at night.
- **Beats:** the bed and the ceiling (web) → the volume she packed (K6: if it holds the plant story she rereads it; otherwise she half remembers it) → the thinking board → sleep.
- **Interactions:** take the volume from her bag and read the page (the story is told in the game's own words); place four cards: the wood thick with magic, heads that follow, the farmer, the girl who never stood; the board ends on a question she cannot answer, not on a verdict.
- **Budget:** text 521 汉字 / 17 lines · walk 30 m · broom 0 m · activity 1.5 / 2.5 / 4 min
- **H:** 2.9 / 4.2 / 6.1 min (low / mid / high)
- **Needs:** props the packed volume; systems K3, K6.
- **Risks:** the Nicole story must be newly written; nothing from the novel's account of it.

#### ep3-08 · 清晨的岗哨 (The post at dawn)
- **Purpose:** the town after one night, shown by what changed (wraps web `dawnGate`).
- **Adapts:** her fib about the tour; the junior left last evening and is not back; she leaves early with somewhere to go first.
- **Place:** the plaza, the child's window, the north gate.
- **Beats:** the ice flower is a puddle on the sill and the child is cross, then laughs → the old folk at the well again, talking about last night at the north gate → the brazier is cold → the junior's helmet on its peg → the senior → her fib → she leaves north and turns back behind the first hill (web).
- **Interactions:** look at the sill (the line depends on K6); `listen` at the well again, by ep3-05's rules (one line only if she called after him from the wall, K6); touch the ash (if the bouquet burned, grey petal flakes); take or leave the helmet's strap that hangs loose (look only); the fib or the truth about the tour (choice).
- **Budget:** text 626 汉字 / 43 lines · walk 350 m · broom 0 m · activity 1.1 / 2 / 3.4 min
- **H:** 4.0 / 5.6 / 8.0 min (low / mid / high)
- **Needs:** cast the two old folk (ep3-05); props puddle, cold ash, helmet on a peg; systems K1, K6, story hour dawn, weather `heavy`.
- **Risks:** none.

#### ep3-09 · 灰色的林道 (The grey lane)
- **Purpose:** the wood changed, felt by the player on the way to the field.
- **Adapts:** the cold grey return; the young guard's way to the field (original: his footprints).
- **Place:** from the south road into the east end of the deep wood's lane, out to the field.
- **Beats:** boot prints off the road → into the trees → no light shafts, no birds, closed bluebells → vines across the lane that were not there yesterday → out onto the grey field (web `grey`).
- **Interactions:** follow the prints (K1 `follow_trail`); vines: wind does not move them, fire scorches them but they creep back behind her (they are alive, so she goes round or under, never back); the gust that was too strong yesterday now comes out ordinary (the wood's magic has gone somewhere); the soft ceiling is lower.
- **Budget:** text 187 汉字 / 11 lines · walk 250 m · broom 250 m · activity 2.5 / 4.5 / 7.5 min
- **H:** 4.1 / 6.4 / 10.0 min (low / mid / high)
- **Needs:** props boot prints, regrowing vines; places the lane's east end in its grey state; systems K1, magic (the canopy factor off), life (small life off in the region), weather `lead`.
- **Risks:** regrowing vines must never close the way forward.

#### ep3-10 · 灰色的花海 (The grey sea)
- **Purpose:** the turn of the chapter: the field changed, and Elaina trying what a witch can try before she leaves (wraps web `field`).
- **Adapts:** the dull field; petals that break underfoot with the scent still sweet; the siblings; his one-sided talk and his plan to bring the whole country; she leaves without acting.
- **Place:** the grey flower sea.
- **Beats:** she walks in: every step crunches → the heads all turn toward the siblings now → the siblings (web, nothing graphic) → she tries what she can → she chooses to go; promise one comes back to her in her mother's voice.
- **Interactions:** wind lifts grey flakes like ash; water runs off, the flowers do not drink; the back-light on the girl: fallen petals rise back onto the bloom and nothing else moves, because growth is not damage; the star thread at the vines on his legs slides off and he asks her, kindly, to stop; talk to him (he answers someone she cannot hear); the wreath from day one sits grey on his head, and a touch breaks a petal off it; if she kept the bouquet, lay it down in the field (K6).
- **Budget:** text 538 汉字 / 29 lines · walk 300 m · broom 0 m · activity 3 / 5 / 8 min
- **H:** 5.4 / 8.0 / 11.7 min (low / mid / high)
- **Needs:** cast flowerGirl and brother (web grey dress); systems K5 `grey`, craft back-light on a non-damage target (a special rewind that only returns petals), craft thread on vines (refused), K6.
- **Risks:** the hardest scene to get right in tone. Every attempt is optional; leaving is always open. The back-light rule ("growth is not damage") should be said once, by her.

#### ep3-11 · 雨前的路 (The road before the rain)
- **Purpose:** the walker, and her not stopping (wraps web `rain`).
- **Adapts:** a stranger carrying a bouquet; she passes without slowing.
- **Place:** the plain under lead cloud.
- **Beats:** the plain → a figure → the bouquet held carefully → she flies on.
- **Interactions:** the camera blurs everything but the bouquet as she nears; she may slow or land (the walker does not look up, and she gets on her broom again); flying on is the only way the step ends.
- **Budget:** text 120 汉字 / 7 lines · walk 0 m · broom 300 m · activity 0.5 / 1 / 2 min
- **H:** 1.2 / 1.8 / 3.1 min (low / mid / high)
- **Needs:** cast walker (web); systems camera focus, weather `downpour` arriving.
- **Risks:** none.

#### ep3-12 · 半年后 (Half a year later)
- **Purpose:** close the trial's three chapters on Saya's news (wraps web `paper`).
- **Adapts:** the monthly paper of the Magic Integration Association for one copper coin; Saya's entry.
- **Place:** the bookstall (web).
- **Beats:** the bookseller will not let her read for free → the coin → Saya's entry → the epilogue and the credits (web).
- **Interactions:** pay or try to read standing (he takes it back, she pays); read the paper's page yourself (a page UI, not a dialogue); her line depends on K6 (the handkerchief, the race with the children).
- **Budget:** text 233 汉字 / 14 lines · walk 60 m · broom 0 m · activity 0.5 / 1 / 1.5 min
- **H:** 1.3 / 2.0 / 2.8 min (low / mid / high)
- **Needs:** cast bookseller (web); props the paper as a page; systems K6.
- **Risks:** none.

## 7. Budget

Minutes of normal first play on the main route, by chapter: the baseline (web steps kept as they are), plus the new
scenes above. Generated by `check_budget.py`; do not edit by hand.

<!-- budget:begin -->
| chapter | baseline (web steps kept) | new scenes | scenes | total low | total mid | total high |
|---|---:|---:|---:|---:|---:|---:|
| ep1 | 15.3 | 97.3 | 9 | 75 | **113** | 169 |
| ep2 | 34.5 | 97.2 | 18 | 91 | **132** | 192 |
| ep3 | 17.9 | 78.6 | 12 | 67 | **97** | 139 |
| **all** | 67.7 | 273.1 | 39 | 232 | **341** | 500 |
<!-- budget:end -->

**Per chapter targets** (mid; the human check passes a chapter at 90 % of it):

| chapter | target | floor for the human check | why this size |
|---|---:|---:|---|
| one | 111 | 100 | the most novel material for the trial's thinnest chapter; teaches most systems |
| two | 132 | 119 | the novel's chapter is the richest in incident; the city carries the most play |
| three | 99 | 89 | the shortest chapter in the novel; grown with the country it never shows |
| **all** | **342** | **308** | five hours plus margin |

**Reserve.** Designed in outline and held back, to be built only if the human checks come in short. Each is real play
and fits the rules above; none is padding.

| id | chapter | scene | adds (mid) |
|---|---|---|---|
| R1 | one | 「母亲的魔法课」 a remembered lesson with her mother, the quietly strong mage (wind and water at the yard pump) | ~6 min |
| R2 | one | 「集市采买」 shopping in the hometown market on Fran's absurd list (held back: it returns to the town) | ~5 min |
| R3 | two | 「沙耶的家书」 helping Saya write to her sister: choose what to say, deliver it to the post roof | ~5 min |
| R4 | three | 「夹在手记里的花瓣」 she presses a petal from the sea into her travel notes on day one; at dawn on day two the page holds a grey one (a look, then she closes the book) | ~4 min |
| | | **reserve total** | **~20 min** |

## 8. Milestones

Each milestone is a playable slice: it ships on its own, it has a route test (AI, real inputs, the route only) and a
human timing checkpoint (a first-time player, normal play, no idling, timed with the play clock). Order follows the
story so each slice is played in context. Shared pieces arrive with the first slice that needs them.

| # | slice | scenes | shared pieces first used | route test (AI) | human checkpoint |
|---|---|---|---|---|---|
| M0 | foundation | — | play clock (gd-story), K1 step kinds, K6 ledger | the existing chapters 1–3 still run to the credits in the client | one human times the current port of chapters 1–3 (calibrates BASELINE.md; ~1 h) |
| M1 | chapter one, first half | ep1-01 … ep1-04 | K2, K7 | new game → the storm step | ep1 from the title to the storm; expect ~51 min mid (about 6 of baseline + 45 new) |
| M2 | chapter one, second half | ep1-05 … ep1-08 | K4 (leader) | the storm → the road out | the rest of ep1; the chapter must reach 100 min |
| M3 | chapter two, arrival | ep2-01 … ep2-09 | K3 | the lake → dinner on day one | ep2 to the end of day one |
| M4 | chapter two, the days | ep2-10 … ep2-18 | K4 (follower) | the first lesson → depart | the rest of ep2; the chapter must reach 119 min |
| M5 | chapter three, day one | ep3-01 … ep3-07 | K5 `bloom` | the wood → the inn | ep3 to the inn |
| M6 | chapter three, day two | ep3-08 … ep3-12 | K5 `grey` | dawn → the credits | the rest of ep3; the chapter must reach 89 min |
| M7 | whole run | all | — | new game → credits, plus a save/load at every scene boundary | 2–3 first-time players, chapters 1–3 in one save, per chapter; pass = every chapter at or over its floor and the total over 300 min for each player |

If a checkpoint comes in more than 10 % under its share, the reserve scenes for that chapter are built next, before the
following milestone. If it comes in long, nothing is cut until the whole run (M7) has been timed.

## 9. Checks

**The play clock** (gd-story builds it; this is what the checks need from it):
- counts active time per chapter and per step / scene id;
- pauses when there is no input for 20 s outside dialogue and cutscenes, and in the pause menu; counts dialogue,
  cutscenes, the journal and the map;
- tags time spent inside optional content (errands, page trials, ring courses, landmark puzzles, the shop, the wardrobe,
  the recollection spar) apart from the main route, so the five hours are main-route time;
- writes a per-chapter report the tester can export from the save (JSON: chapter, scene, active seconds, off-route
  seconds, idle seconds dropped, skips used).

**Human timing (the final check).** A first-time player (has not seen the slice, not a developer of it) plays normally:
reads what they want to read, explores as they would, does not idle, does not skip dialogue. No coaching. The clock's
report is the result; the tester adds a line on anything that stalled them. The director's five hours are met when M7
passes. Each tester plays a slice only once: a second play is not a first play.

**AI runs are route acceptance only.** The client's story route test must drive every new step with real inputs (casts
at the props, the thread, the board, the choices) from a new save to the credits, with save/load round trips. Its times
are reported, labelled as route timings, and never added to or compared with the human numbers. gd-story's
`docs/story/BASELINE-route.md` is the first of these.

**Text checks.** For every scene's locale file and for `docs/story/**`:
`overlap.py` against the novel → 0 lines (MIN 10); the client's i18n check; no player-visible text in code.

## 10. Open decisions for the director

**Decided by the maintainer (2026-12-06)**, as craft calls under the director's standing grant:
- **Q1:** the build target is the mid estimate (342 min planned, at least 300 at mid). The estimate is not the test. The
  human timings in §8 pass or fail it. If a checkpoint falls short, the reserve scenes come next.
- **Q3–Q10:** taken as proposed (main route only, optional content clocked apart; the parents' secret waits for ep1-05;
  the cottage stays; the town tour stays with story reasons; the bouquet is a choice; the client's element order stays;
  three small creature models approved, with the fallbacks named; Saya's fluster stays light comedy).
- **Q2 stays with the director:** who plays the human checkpoints (M0–M6) and the 2–3 first-time players for M7.
  Until someone is named, AI route tests run for every slice and the human checkpoints are recorded as pending.

- **Q1 Which estimate must clear five hours?** The plan comes to 342 min at the mid estimate; the low estimate (a fast
  reader who never looks around) lands at 235. Clearing five hours at the low estimate too would need about 440 min
  mid. Proposed: mid, confirmed by the human check.
- **Q2 Who plays the human checks?** Each slice needs a first-time player; M7 needs two or three who have seen none of
  it. Proposed: recruit testers per slice and keep the M7 players away from earlier slices.
- **Q3 Main-route time only?** Proposed: yes; optional content is clocked apart and reported, not counted.
- **Q4 The parents' secret.** Proposed: kept hidden until the evening of ep1-05, as in the novel (showing it early takes
  the twist away).
- **Q5 Treehouse or cottage.** The novel's Fran squats in an abandoned treehouse; the client has a cottage. Proposed:
  keep the cottage (a new set piece costs more than it gives).
- **Q6 The town tour.** The novel has Elaina skip sightseeing; the trial added a tour. Proposed: keep it and give it a
  reason (ep3-05 and ep3-06: the ban, the notice, the brother leaving).
- **Q7 The bouquet.** Proposed: allow keeping it (a witch is immune) or handing it over, as a choice with small payoffs.
- **Q8 Element order.** The novel's chores drill uses wind, fire and water; the client grants water, fire and ice only
  after the confession. Proposed: keep the client's order (the drill uses wind only).
- **Q9 Three small creature models** (geckos, a spider, butterflies that settle on a hat). Proposed: approve them as
  small new assets; the fallback is glowing beetles for the geckos and a moth for the spider.
- **Q10 Saya's flustered wrists.** Proposed: keep it as light comedy only (red ears, worse aim), nothing more, as in the
  trial.

## 11. Risks

- **Estimates are not timings.** The model's mid could be off by 20 %. M0's human timing of the current port calibrates
  it before most of the building; the reserve (~20 min) and a rebalanced activity budget cover a short fall.
- **Interiors.** ep1-01 and ep1-08 want the family house inside at playable scale; the web staged its beats outdoors.
  Each card names an outdoor fallback.
- **Cast count.** About 30 new recoloured cast across the three chapters. All are recolours of existing bodies; none
  needs a new face.
- **Tone in ep3-10.** The grey field is the hardest scene; it must stay quiet, not graphic, and must let the player try
  and fail without it reading as a puzzle with a hidden solution.
- **Physics fairness.** The tray (ep2-13), the bottles (ep1-06, ep2-12) and the trunk (ep1-07) depend on physics that
  must feel fair; each has the fail-forward rule and is a first thing to tune at its human checkpoint.
- **Ports land first.** Everything here wraps steps gd-story is porting now (ep2's 30 steps, ep3's 15). The design
  assumes those steps keep their ids; if a port renames one, the card's "wraps" line changes with it.
