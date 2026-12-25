extends RefCounted
## What the wind sings through the four holed stones (systems/regions/places/hum_stone.gd): each has one line of a tune.
## Blown like an ocarina: the pitch slides from note to note, breath goes along with it, the slab gives back a short
## echo. Rendered at half the rate and filled in, on the synthesis worker (synth.gd).

const ROOT := 293.66                            # Hz
const BEAT := 0.62                              # s
const TAIL := 1.1                               # s after the last note
# [semitones above the root, beats]
const LINES := [
	[[4, 1.0], [7, 0.5], [9, 1.5], [7, 0.5], [4, 0.5], [2, 2.0]],
	[[2, 1.0], [4, 0.5], [7, 1.5], [4, 0.5], [2, 0.5], [-3, 2.0]],
	[[9, 1.0], [12, 0.5], [14, 1.5], [12, 0.5], [9, 0.5], [7, 2.0]],
	[[4, 1.0], [7, 0.5], [4, 1.0], [2, 0.5], [-3, 0.5], [0, 2.5]],
]


## When each note of a line begins (s), and after the last one when it is over.
static func starts(line: int) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for n: Array in LINES[line]:
		out.append(out[out.size() - 1] + float(n[1]) * BEAT)
	return out


static func seconds(line: int) -> float:
	var s := starts(line)
	return s[s.size() - 1]


static func render(line: int, sr: int) -> Array:
	var half := sr / 2
	var dt := 1.0 / half
	var at := starts(line)
	var notes: Array = LINES[line]
	var over := at[at.size() - 1]
	var n := int((over + TAIL) * half)
	var tone := PackedFloat32Array()
	tone.resize(n)
	var hz := PackedFloat32Array()
	for q: Array in notes:
		hz.append(ROOT * pow(2.0, float(q[0]) / 12.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + line
	var j := 0
	var f := hz[0] * 0.94
	var phase := 0.0
	var amp := 0.0
	var air := 0.0
	var band := 0.0
	var low := 0.0
	for i in n:
		var t := i * dt
		while j + 1 < notes.size() and t >= at[j + 1]:
			j += 1
		var into := t - at[j]
		var left := at[j + 1] - t
		f += (hz[j] - f) * 24.0 * dt                          # the slide
		var want := 0.0
		if t < over:
			want = 0.62 + 0.38 * minf(1.0, into * 3.2)        # it swells into a note and thins before the next
			if left < 0.11 and j + 1 < notes.size():
				want *= 0.55
		amp += (want - amp) * (13.0 if want > amp else 5.5) * dt
		var shake := 1.0 + 0.0055 * sin(TAU * 5.1 * t) * minf(1.0, into * 1.4)
		phase = fposmod(phase + TAU * f * shake * dt, TAU * 2.0)
		var white := rng.randf() * 2.0 - 1.0
		low += 0.045 * (white - low)                          # the wind outside
		var g := TAU * f * dt                                 # and the breath, close about the note
		air += g * band
		band += g * (white - air) - band * 0.10
		var s := sin(phase) + 0.17 * sin(phase * 2.0) + 0.075 * sin(phase * 3.0) + 0.15 * sin(phase * 0.5)
		tone[i] = amp * (0.62 * s + 0.055 * band) + (0.10 + 0.25 * amp) * low * 0.6 * minf(1.0, t * 3.0) * minf(1.0, (n - i) * dt * 1.6)
	var one := int(0.127 * half)                              # what the slab gives back
	var two := int(0.291 * half)
	for i in n:
		tone[i] += (0.24 * tone[i - one] if i >= one else 0.0) + (0.13 * tone[i - two] if i >= two else 0.0)
	var out := PackedFloat32Array()
	out.resize(n * 2)
	for i in n:
		tone[i] *= minf(1.0, (n - 1 - i) * dt * 20.0)         # it ends in silence
	for i in n:
		out[i * 2] = tone[i]
		out[i * 2 + 1] = 0.5 * (tone[i] + (tone[i + 1] if i + 1 < n else 0.0))
	return [out]
