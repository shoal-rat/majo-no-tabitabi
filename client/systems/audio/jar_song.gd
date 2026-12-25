extends RefCounted
## The buried jar at the moss spring (systems/regions/places/moss_spring.gd). Water poured on the pebbles over it drips
## into the dark, and every drop rings: a short bell with a small upward slide, held by the clay for a while. Each ladle
## gives one line of the tune the holed stones know (stone_song.gd), with stray drops between its notes.

const StoneSong := preload("res://systems/audio/stone_song.gd")
const ROOT := StoneSong.ROOT * 4.0                # two octaves over the stones
const BEAT := 0.66                                # s
const TAIL := 2.7                                 # s after the last note
const STRAY := [0, 2, 4, 7, 9, 12, 14, 16]


static func seconds(line: int) -> float:
	var beats := 0.0
	for n: Array in StoneSong.LINES[line]:
		beats += float(n[1])
	return 0.35 + beats * BEAT + TAIL


static func render(line: int, sr: int) -> Array:
	var half := sr / 2
	var n := int(seconds(line) * half)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + line
	var at := 0.35
	for q: Array in StoneSong.LINES[line]:
		_drop(out, half, at + rng.randf_range(-0.03, 0.03), int(q[0]), 1.0)
		if float(q[1]) >= 1.0:                       # a small one falls after the long notes
			_drop(out, half, at + float(q[1]) * BEAT * rng.randf_range(0.45, 0.7), STRAY[rng.randi() % STRAY.size()], rng.randf_range(0.16, 0.34))
		at += float(q[1]) * BEAT
	_drop(out, half, at + 0.35, STRAY[rng.randi() % 4], 0.22)
	for d: Array in [[0.0311, 0.36], [0.0473, 0.30], [0.0617, 0.26]]:      # the clay gives it back
		var l := int(float(d[0]) * half)
		var soft := 0.0
		for i in range(l, n):
			soft += 0.55 * (out[i - l] - soft)
			out[i] += soft * float(d[1])
	var full := PackedFloat32Array()
	full.resize(n * 2)
	for i in n:
		out[i] *= minf(1.0, float(n - 1 - i) / (0.4 * half)) * minf(1.0, i / (0.01 * half))
	for i in n:
		full[i * 2] = out[i]
		full[i * 2 + 1] = 0.5 * (out[i] + (out[i + 1] if i + 1 < n else 0.0))
	return [full]


## One drop: its own note, two partials of the bell, the round body of the bubble.
static func _drop(out: PackedFloat32Array, sr: int, at: float, semis: int, loud: float) -> void:
	var f := ROOT * pow(2.0, semis / 12.0)
	var from := int(at * sr)
	for p: Array in [[1.0, 0.62, 2.6], [2.71, 0.20, 5.2], [5.18, 0.07, 10.0], [0.5, 0.13, 8.0]]:
		var w := TAU * f * float(p[0]) / sr
		if w > 2.8:
			continue
		var x := 0.0
		var y := float(p[1]) * loud
		var fade := exp(-float(p[2]) / sr)
		var slide := 0.075                              # it starts a little low
		var ease := exp(-95.0 / sr)
		var last := mini(int(2.4 * sr), out.size() - from)
		for i in mini(1200, last):
			var c := cos(w * (1.0 - slide))
			var s := sin(w * (1.0 - slide))
			slide *= ease
			var nx := (x * c + y * s) * fade
			y = (y * c - x * s) * fade
			x = nx
			out[from + i] += x * minf(1.0, i / (0.0016 * sr))
		var c2 := cos(w)
		var s2 := sin(w)
		for i in range(1200, last):
			var nx := (x * c2 + y * s2) * fade
			y = (y * c2 - x * s2) * fade
			x = nx
			out[from + i] += x
