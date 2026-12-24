# Knots for the handle of the broom

System `knots` (`systems/knots/`). Ten cords, each tied in its own way by somebody she has met on the road. Up to three hang
on the tail of her broom, and each of them changes how one thing is done. None makes a number bigger and stops there.

| knot | what it changes | sign that it works |
|---|---|---|
| 回风结 `return_wind` | after a perfect dodge the next wind spell costs nothing (8 s) | a breath round her, the wind chip on the HUD |
| 落雁结 `goose` | letting go of the broom at 12 m/s or more, 1.6 to 15 m up, brings her down like a goose: 26 earth, 4 m round, light foes thrown; the ground stays as it is (`no_heave`: a column's blow would lift it over her). 10 mana | feathers, a ring, the ground shakes |
| 白鹭结 `heron` | she stands still for 1.5 s and nobody sees her, until she casts, is hit, or has walked on for 1.4 s | reeds come up round her and sink again |
| 借火结 `borrowed_flame` | a bolt thrown back by the ward leaves its element on her next three charms | the charms fly in its colour |
| 掠水结 `skimmer` | 3 s just over water or grass, and 3 s of the next boost cost 60 %; then the cord dries for 20 s | drops along the broom, the sign runs down |
| 薄冰结 `thin_ice` | walking into water freezes a floe under every step; it thaws after 7 s. 4 mana a second, and none comes back until she is off the ice | the floes, a crack under each step |
| 缝线结 `stitch` | {thread} on a light foe sews it to its neighbour (9 m) for 5 s: 40 % of what one feels the other feels. 12 mana | a golden thread between the two |
| 回声结 `echo` | the second of two different mixtures within 4 s sounds once more, at half its strength | a second ring in the same place |
| 长夜结 `long_night` | on her feet mana comes back at 4 a second by night and 4.5 by day (else 1.6 and 6); on the broom nothing changes | a small moon at dusk |
| 空钱袋结 `empty_purse` | below 20 mana the charms fly twice as fast, until it is over 26 | the purse on the HUD |

The numbers are in `rules.gd`, together with the clocks (`Skim`, `Still`, `Echo`) which know nothing of the world.

## Loops

One when she has her name (`majo_named`), one at the end of the second story (`majo_finished`), one for two pages won from
guardians. A knot is tied and untied only at a fire ([campfire](campfire.md)) or before Toby's counter; a new one is tied where
she stands if there is a loop free. The page (`ui/screens/knots.gd`) shows the handle with its loops, the ten knots, what the
chosen one does and how it is used; of one she does not have it says who has been seen with it. The same words are in the
spell book, for reading.

## Where they come from

`data/knots.json`, `from`: a region set right (`region:<id>`), a foe with a name (`named:<foe>`), the end of a byway
(`byway:<id>`), 10, 20 and 29 kinds of mixture known (`combos:<n>`), and the first three
[chains](wilds.md#chains) she opens. Whoever gives one she already has gives the next one she lacks. Toby sells one she lacks
for 90, another one every day, once there is a loop for it. A save from before the knots finds those she has already earned
at the bottom of her satchel, in one line.

A new one shows itself on a card in the lower third of the picture (`ui/screens/knot_card.gd`, 6.6 s, no key). It waits until
nobody talks, fights or speaks on the coach's slip, which has the same place; the travel notes' tips wait for the card.

## Effects on the length of roads

No road may get shorter by more than 5 %. `skimmer` is worth 3.5 % at most, by night, over 500 m with a tank of 160, and 0.2 % by
day: `tests/test_knots.gd` flies every distance up to 4 km in a loop with the broom's own numbers, which is why the cord has to
dry. `long_night` and the night tea do nothing for the broom (`player.gd` `MANA_NIGHT`, `MANA_DAY`). `thin_ice` is slower
than the broom in every case.

## The charms

`charms.gd` hangs up to three small cords under the broom's tail, one mesh of the shapes in `cords.gd`; they swing with her
speed and turn, and are gone with the broom. The same shapes are drawn as lines on the page and on the HUD chip
(`Cords.path`), and hang in the cords beside the way (`Cords.into`).

## For other systems

    var K = G.sys("knots")
    K.on("heron")   K.has(id)   K.owned()   K.loops()   K.tied()   K.give(K.next())   await K.open()
    events: knots:got {id, tied} · knots:changed {} · knots:work {id}

What the systems it touches keep for it: `spells.free_gust`, `spells.lent`, `combat.veiled`, `broom.thrift`,
`floes.freeze(…, quiet)`, `craft.gd` asks `stitch()` before the thread takes aim.

State `state.knots {own, on, from}`, all optional. Test: `tests/test_knots.gd`.

Learned from: ship's knots and the wind knots sold to sailors on the Isle of Man and in Finland (three knots in a cord, a
breeze in the first), quipu, the *mizuhiki* cords of Japanese gifts.
