extends RefCounted
## The numbers of the ten knots and their clocks. Nothing here knows the world, so the tests can run a day in a loop.

const GUST_KEEP := 8.0         # s the free gust waits for her (return_wind)
const ICE_MANA := 4.0          # mana a second while she walks on water (thin_ice) …
const ICE_FLOOR := 3.0         # … and what must be left for the next floe
const ICE_R := 2.05            # m, a floe of the path; it stands ICE_LIFE seconds
const ICE_LIFE := 7.0
const ICE_AHEAD := 1.45        # m before her feet the ice must already be there
const STILL := 1.5             # s of standing still before nobody sees her (heron) …
const AFTER := 1.4             # … and how long that lasts when she walks on
const CHARMS := 3              # charms that carry a reflected bolt's element (borrowed_flame)
const LOW := 3.0               # s of low flight that pay (skimmer) …
const CHEAP := 3.0             # … for so many seconds of boost …
const CHEAP_K := 0.6           # … at this share of the mana …
const DRY := 20.0              # … and then the cord has to dry: no road gets shorter by more than 3.5 % (test_knots.gd)
const DROP_SPEED := 12.0       # m/s she must have had when she lets go of the broom (goose)
const DROP_H := Vector2(1.6, 15.0)         # m over the ground, at least and at most
const DROP_MANA := 10.0
const DROP_FALL := 17.0        # m/s she comes down with
const DROP_R := 4.0
const DROP_DMG := 26.0
const TIE_REACH := 20.0        # m the thread flies (stitch) …
const TIE_SPAN := 9.0          # … and to the second foe from the first
const TIE_SEC := 5.0
const TIE_SHARE := 0.4
const TIE_ROPE := 3.4          # m they get apart before it pulls
const TIE_MANA := 12.0
const TIE_REST := 7.0
const ECHO_WITHIN := 4.0       # s between two different mixtures (echo) …
const ECHO_AFTER := 0.55       # … and until the second one sounds again
const ECHO_K := 0.5
const ECHO_REST := 1.5
const PURSE := Vector2(20.0, 26.0)         # mana: under x the charms fly twice as fast, over y no longer (empty_purse)


## Low flight that pays for a boost: how much of the boost's mana is due now.
class Skim:
	extends RefCounted
	var low := 0.0
	var left := 0.0
	var dry := 0.0

	func step(dt: float, skimming: bool, boosting: bool) -> float:
		dry = maxf(0.0, dry - dt)
		if left > 0.0:
			if not boosting:
				return CHEAP_K
			left -= dt
			if left <= 0.0:
				dry = DRY
			return CHEAP_K
		low = minf(LOW, low + dt) if skimming and not boosting and dry <= 0.0 else 0.0
		if low >= LOW:
			low = 0.0
			left = CHEAP
			return CHEAP_K
		return 1.0


## Standing still: whether she is seen.
class Still:
	extends RefCounted
	var t := 0.0
	var walk := 0.0
	var hidden := false

	func step(dt: float, still: bool, free: bool) -> bool:
		if not free:
			t = 0.0
			hidden = false
			return false
		if still:
			t += dt
			walk = 0.0
			hidden = hidden or t >= STILL
		else:
			t = 0.0
			walk += dt
			if walk > AFTER:
				hidden = false
		return hidden


## Which mixture comes back: the second of two different ones, not the same place over and over.
class Echo:
	extends RefCounted
	var last := ""
	var at := -99.0
	var rest := -99.0

	func heard(id: String, now: float) -> bool:
		var back := id != last and last != "" and now - at <= ECHO_WITHIN and now >= rest
		last = id
		at = now
		if back:
			rest = now + ECHO_REST
		return back


static func loops(slots: Array, flags: Dictionary, pages: int) -> int:
	var n := 0
	for s: Dictionary in slots:
		if s.has("flag") and flags.get(s.flag, false) or s.has("pages") and pages >= int(s.pages):
			n += 1
	return n


## The knot a source gives to somebody who has `own`: its own one, else the next in the book, "" when she has all.
static func gift(knots: Dictionary, own: Dictionary, source: String) -> String:
	var next := ""
	for id: String in knots:
		if own.has(id):
			continue
		if source in knots[id].get("from", []):
			return id
		if next == "":
			next = id
	return next


static func is_source(knots: Dictionary, source: String) -> bool:
	for id: String in knots:
		if source in knots[id].get("from", []):
			return true
	return false
