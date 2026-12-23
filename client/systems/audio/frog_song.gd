extends RefCounted
## The frogs of the Lampwick Fen (systems/regions/places/lampwick_fen.gd). A frog's call is a run of short pulses from
## the throat, sounded by the sac: the rate of the pulses gives the rasp, the sac's own note the pitch. Three sizes sing
## here, and all together they know the whole tune of which each holed stone has one line (stone_song.gd).
##   frog_low, frog_mid, frog_high: one call each · frog_choir: the tune · frog_burp: what one gets by day

const ROOT := 146.83                            # Hz, an octave under the stones
const BEAT := 0.36                              # s
# the choir: [who (0 low, 1 mid, 2 high), semitones above the root, start (beats), beats]
const TUNE := [
	[2, 16, 0.0, 1.0], [2, 19, 1.0, 0.5], [2, 21, 1.5, 1.5], [1, 7, 0.0, 1.0], [0, 0, 0.0, 1.0], [0, 0, 2.0, 0.5],
	[2, 19, 3.0, 0.5], [2, 16, 3.5, 0.5], [2, 14, 4.0, 2.0], [1, 9, 3.0, 1.0], [1, 7, 4.0, 1.5], [0, -3, 3.0, 1.0], [0, -5, 4.0, 1.0],
	[1, 14, 6.0, 1.0], [1, 16, 7.0, 0.5], [2, 19, 7.5, 1.5], [0, 2, 6.0, 1.0], [0, 0, 7.5, 1.0],
	[2, 16, 9.0, 0.5], [1, 14, 9.5, 0.5], [1, 9, 10.0, 2.0], [0, -3, 9.0, 1.0], [0, -5, 10.0, 1.5],
	[2, 21, 12.0, 1.0], [2, 24, 13.0, 0.5], [2, 26, 13.5, 1.5], [1, 12, 12.0, 1.0], [1, 14, 13.5, 1.0], [0, 5, 12.0, 1.0], [0, 7, 13.5, 1.0],
	[2, 24, 15.0, 0.5], [2, 21, 15.5, 0.5], [2, 19, 16.0, 2.0], [1, 12, 15.0, 1.0], [1, 7, 16.0, 1.5], [0, 0, 15.0, 1.0], [0, -5, 16.0, 1.0],
	[2, 16, 18.0, 1.0], [2, 19, 19.0, 0.5], [2, 16, 19.5, 1.0], [2, 14, 20.5, 0.5], [1, 9, 21.0, 0.5], [2, 12, 21.5, 2.6],
	[1, 7, 18.0, 1.0], [1, 4, 19.5, 1.0], [1, 4, 21.5, 2.4], [0, 0, 18.0, 1.0], [0, -5, 19.5, 1.0], [0, -12, 21.5, 2.4],
]


## Seconds the choir sings.
static func seconds() -> float:
	return 24.2 * BEAT


static func render(kind: String, sr: int) -> Array:
	var half := sr / 2
	var out := PackedFloat32Array()
	match kind:
		"frog_choir":
			out.resize(int((seconds() + 0.4) * half))
			for q: Array in TUNE:
				call_(out, half, float(q[2]) * BEAT + 0.02 * (int(q[1]) % 3), float(q[3]) * BEAT * 0.92, int(q[0]), int(q[1]), [0.95, 0.60, 0.52][int(q[0])])
				if int(q[0]) == 2:                   # a second high one, a little behind and flat
					call_(out, half, float(q[2]) * BEAT + 0.055, float(q[3]) * BEAT * 0.80, 2, int(q[1]), 0.24, 0.988)
		"frog_burp":
			out.resize(int(0.75 * half))
			call_(out, half, 0.02, 0.42, 0, -9, 1.0, 0.9)
		_:
			var who: int = {"frog_low": 0, "frog_mid": 1, "frog_high": 2}[kind]
			out.resize(int(0.95 * half))
			call_(out, half, 0.02, [0.62, 0.46, 0.34][who], who, [0, 7, 16][who], 1.0)
	var pond := int(0.083 * half)                             # the far bank
	for i in range(pond, out.size()):
		out[i] += 0.17 * out[i - pond]
	var full := PackedFloat32Array()
	full.resize(out.size() * 2)
	var n := out.size()
	for i in n:
		out[i] *= minf(1.0, float(n - 1 - i) / (0.05 * half))
	for i in n:
		full[i * 2] = out[i]
		full[i * 2 + 1] = 0.5 * (out[i] + (out[i + 1] if i + 1 < n else 0.0))
	return [full]


## One call added to `out` at `at` seconds.
static func call_(out: PackedFloat32Array, sr: int, at: float, long: float, who: int, semis: int, loud: float, tune := 1.0) -> void:
	var f := ROOT * pow(2.0, semis / 12.0) * tune
	var rate: float = [31.0, 44.0, 62.0][who]                 # pulses a second
	var ring: float = [0.030, 0.021, 0.014][who]              # s a pulse rings on
	var n := int(long * sr)
	var first := int(at * sr)
	var phase := 0.0
	var pulse := 0.0
	var env := 0.0
	var dt := 1.0 / sr
	for i in n:
		if first + i >= out.size():
			return
		var t := i * dt
		var u := t / long
		pulse += rate * (1.0 + 0.16 * sin(PI * u)) * dt
		if pulse >= 1.0:
			pulse -= 1.0
			env = 1.0
		env *= exp(-dt / ring)
		phase = fposmod(phase + TAU * f * (1.0 + 0.035 * sin(PI * minf(1.0, u * 1.6)) - 0.02) * dt, TAU * 4.0)
		var sac := sin(phase) + 0.42 * sin(phase * 2.0 + 0.4) + 0.23 * sin(phase * 3.0) + 0.10 * sin(phase * 5.0)
		var shape := smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.72, 1.0, u))
		out[first + i] += loud * shape * sac * (0.30 + 0.70 * env)
