extends RefCounted
## One key, two arts. The summon key throws the star thread on a tap and calls the paper birds when it is held; the
## ultimate key lights the past on a tap and raises the pillar of light on a hold. Only a real key or pad button is
## split: a touch button (or a test) names the art it means and acts at once.
##
## `arts` (systems/spells) says each tick what the key could mean right now: TAP | HOLD waits for the finger to decide,
## a single one acts on the press as ever and keeps the other silent, 0 lets both through (each says why it cannot).

const TAP := 1
const HOLD := 2
const TIME := 0.35                                              # s: held this long it is the second art
const PAIRS := {"thread": "summon", "rewind": "ultimate"}      # tap: hold

var arts: Callable                                             # (tap action) -> TAP | HOLD
var _mask := {"thread": 0, "rewind": 0}
var _wait := {}                                                # tap action: s since the press


## Once a physics tick, before anyone reads a press. Decisions go to `out`, the tick's virtual presses.
func tick(dt: float, play: bool, locked: Dictionary, out: Dictionary) -> void:
	for tap: String in PAIRS:
		var hold: String = PAIRS[tap]
		var m := int(arts.call(tap)) if play and arts.is_valid() else 0
		_mask[tap] = m
		if m != TAP | HOLD:
			_wait.erase(tap)      # she mounted, fell, or a page opened: the press meant nothing after all
			continue
		if _wait.has(tap):
			if not (Input.is_action_pressed(tap) or Input.is_action_pressed(hold)):
				_wait.erase(tap)
				out[tap] = true
			else:
				_wait[tap] += dt
				if _wait[tap] >= TIME:
					_wait.erase(tap)
					out[hold] = true
		elif (Input.is_action_just_pressed(tap) and not locked.has(tap)) or (Input.is_action_just_pressed(hold) and not locked.has(hold)):
			_wait[tap] = 0.0


## May a real press of `action` act by itself this tick?
func passes(action: String) -> bool:
	if PAIRS.has(action):
		return _mask[action] == 0 or _mask[action] == TAP
	for tap: String in PAIRS:
		if PAIRS[tap] == action:
			return _mask[tap] == 0 or _mask[tap] == HOLD
	return true


## She knows at least one art of this pair.
func known(tap: String) -> bool:
	return _mask[tap] != 0


## Both arts wait on this key now, so the second one is written "hold Z".
func shared(action: String) -> bool:
	for tap: String in PAIRS:
		if tap == action or PAIRS[tap] == action:
			return _mask[tap] == TAP | HOLD
	return false


## 0–1 while the finger is deciding (the ring at the wheel), 0 otherwise.
func progress(hold: String) -> float:
	for tap: String in PAIRS:
		if PAIRS[tap] == hold and _wait.has(tap):
			return clampf(_wait[tap] / TIME, 0.0, 1.0)
	return 0.0
