extends RefCounted
## The stone pipes of the Organ Shore (systems/regions/places/organ_shore.gd): five rows, one note each, and the four lines
## of the holed stones' tune played by the swell. Water pushes the air up the pipe: the note fills slowly, wavers with the
## water under it, and goes out with a sigh. Two pipes of a row are never quite alike, so each note beats a little.

const StoneSong := preload("res://systems/audio/stone_song.gd")
const ROOT := StoneSong.ROOT / 2.0                # an octave under the stones, its own octave under that along with it
const NOTES := [-3, 2, 4, 7, 9]                   # semitones over the root, row by row
const LEAD := 0.25                                # s before the first note
const BEAT := 0.86                                # s
const HOLD := 2.1                                 # s a single note is blown
const TAIL := 1.9                                 # s it takes to go out


## The row that plays a note of the tune: its own, or the same an octave away, or the nearest.
static func row_of(semis: int) -> int:
	var best := 0
	var least := 99
	for i in NOTES.size():
		for o in [0, 12, -12]:
			var d := absi(int(NOTES[i]) + int(o) - semis) * 4 + (1 if o != 0 else 0)
			if d < least:
				least = d
				best = i
	return best


static func seconds(line: int) -> float:
	var beats := 0.0
	for n: Array in StoneSong.LINES[line]:
		beats += float(n[1])
	return LEAD + beats * BEAT + TAIL


static func note(r: int, sr: int) -> Array:
	var half := sr / 2
	var out := PackedFloat32Array()
	out.resize(int((LEAD + HOLD + TAIL) * half))
	_blow(out, half, 0.02, int(NOTES[r]), HOLD, 1.0, 300 + r)
	return [_whole(out, half)]


static func render(line: int, sr: int) -> Array:
	var half := sr / 2
	var out := PackedFloat32Array()
	out.resize(int(seconds(line) * half))
	var at := LEAD
	var j := 0
	for n: Array in StoneSong.LINES[line]:
		_blow(out, half, at, int(n[0]), float(n[1]) * BEAT, 0.8, 320 + line * 16 + j)
		at += float(n[1]) * BEAT
		j += 1
	return [_whole(out, half)]


## One note: the pipe's tone with its odd overtones, a second pipe a hair off, an octave below, the breath in it.
static func _blow(out: PackedFloat32Array, sr: int, at: float, semis: int, hold: float, loud: float, seed: int) -> void:
	var f := ROOT * pow(2.0, semis / 12.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var from := int(at * sr)
	var n := mini(int((hold + TAIL * 0.92) * sr), out.size() - from)
	var dt := 1.0 / sr
	var a := 0.0
	var b := rng.randf() * TAU
	var c := 0.0
	var amp := 0.0
	var air := 0.0
	var band := 0.0
	var low := 0.0
	var water := rng.randf() * TAU
	var wa := TAU * f * dt
	var wb := TAU * f * 1.0042 * dt
	var wc := TAU * f * 0.5 * dt
	var g := TAU * f * 2.0 * dt
	for i in n:
		var t := i * dt
		var want := 0.0
		if t < hold:
			want = 0.70 + 0.30 * sin(TAU * 0.62 * t + water)          # the water under it goes up and down
		amp += (want - amp) * (6.5 if want > amp else 2.6) * dt
		var bend := 1.0 - 0.018 * exp(-t * 9.0)                      # it comes up to its note from below
		a = fposmod(a + wa * bend, TAU)
		b = fposmod(b + wb * bend, TAU)
		c = fposmod(c + wc * bend, TAU)
		var white := rng.randf() * 2.0 - 1.0
		low += 0.05 * (white - low)
		air += g * band
		band += g * (white - air) - band * 0.16
		var s := sin(a) + 0.62 * sin(b) + 0.20 * amp * sin(a * 3.0) + 0.07 * amp * sin(a * 5.0) + 0.34 * sin(c)
		out[from + i] += loud * (amp * 0.36 * s + (0.05 + 0.10 * amp) * amp * band * 0.35 + 0.20 * amp * low) * minf(1.0, (n - i) * dt * 6.0)


## The hall gives it back from its walls; then it is filled in to the full rate.
static func _whole(tone: PackedFloat32Array, sr: int) -> PackedFloat32Array:
	var n := tone.size()
	for d: Array in [[0.083, 0.30], [0.171, 0.22], [0.307, 0.15]]:
		var l := int(float(d[0]) * sr)
		var soft := 0.0
		for i in range(l, n):
			soft += 0.40 * (tone[i - l] - soft)
			tone[i] += soft * float(d[1])
	var out := PackedFloat32Array()
	out.resize(n * 2)
	for i in n:
		tone[i] *= minf(1.0, float(n - 1 - i) / (0.35 * sr)) * minf(1.0, i / (0.01 * sr))
	for i in n:
		out[i * 2] = tone[i]
		out[i * 2 + 1] = 0.5 * (tone[i] + (tone[i + 1] if i + 1 < n else 0.0))
	return out
