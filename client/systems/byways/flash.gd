extends RefCounted
## flash — the few words two lamps across a valley know, in long and short lights. A list of words becomes a time line:
## span(words) s long, at(words, t) → {lit, word (index, -1 between two), n (marks of it begun)}. "" is a silence.

const WORDS := {"night": "-..", "here": ".", "fog": "--", "oil": ".-.", "cold": "...", "tomorrow": "--.", "gone": "---", "thanks": "-."}
const ORDER := ["night", "here", "fog", "oil", "cold", "tomorrow", "gone", "thanks"]
const DOT := 0.30
const DASH := 0.95
const GAP := 0.36
const PAUSE := 1.5
const SILENCE := 3.2


static func _long(w: String) -> float:
	if w == "":
		return SILENCE
	var s := PAUSE
	for c in WORDS[w]:
		s += (DASH if c == "-" else DOT) + GAP
	return s


static func span(words: Array) -> float:
	var s := 0.0
	for w in words:
		s += _long(str(w))
	return s


static func at(words: Array, t: float, out: Dictionary) -> Dictionary:
	out["lit"] = false
	out["word"] = -1
	out["n"] = 0
	if t < 0.0:
		return out
	for i in words.size():
		var w := str(words[i])
		var all := _long(w)
		if t >= all:
			t -= all
			continue
		if w == "":
			return out
		out["word"] = i
		var sign: String = WORDS[w]
		for c in sign.length():
			var on := DASH if sign[c] == "-" else DOT
			if t < 0.0:
				break
			out["n"] = c + 1
			if t < on:
				out["lit"] = true
				break
			t -= on + GAP
		return out
	return out
