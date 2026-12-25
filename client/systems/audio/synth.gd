extends RefCounted
## Procedural fallback sounds (port of the web src/audio/synth.js), rendered once into AudioStreamWAV (16-bit PCM).
## They cover names with no fitting file (snow / sand steps, the dialogue tick, beam hum, quake rumble, sparkle, chime)
## and stand in when a file is missing. Same formulas and the same seeded RNG (mulberry32) as the web edition.

const Accents := preload("res://systems/audio/accents.gd")
const StoneSong := preload("res://systems/audio/stone_song.gd")
const FrogSong := preload("res://systems/audio/frog_song.gd")
const JarSong := preload("res://systems/audio/jar_song.gd")
const SeaOrgan := preload("res://systems/audio/sea_organ.gd")

const KINDS: Array[String] = ["tick", "snow", "sand", "hum", "wind", "rumble", "sparkle", "chime", "thud",
	"focus_catch", "focus_release", "lesson_reply", "star_clasp",
	"wand_lift", "wand_snap", "wand_empty", "strike", "resonance", "ward_tick", "crystal_pair", "canopy", "glass_break", "slipstream", "martin", "lesson_clap", "bottle_tap", "sleet", "rose_chime",
	"stone_song_1", "stone_song_2", "stone_song_3", "stone_song_4", "logan_knock",
	"frog_low", "frog_mid", "frog_high", "frog_burp", "frog_choir",
	"jar_song_1", "jar_song_2", "jar_song_3", "jar_song_4",
	"sea_organ_1", "sea_organ_2", "sea_organ_3", "sea_organ_4", "sea_organ_5",
	"sea_organ_song_1", "sea_organ_song_2", "sea_organ_song_3", "sea_organ_song_4", "slab_ring", "bone_whistle",
	"kite_cry", "goose_low", "goose_high"]

## Local feedback. Keep the onset audible underneath a positional spell
## even at the far end of its range. The audio worker renders each once.
const ACCENTS := {
	"focus_catch": {"vol": 0.246, "cd": 0.065, "bus": "ui"},
	"focus_release": {"vol": 0.19, "cd": 0.065, "bus": "ui"},
	"lesson_reply": {"vol": 0.267, "cd": 0.16, "bus": "ui"},
	"star_clasp": {"vol": 0.265, "cd": 0.4, "bus": "ui"},
	"rose_chime": {"vol": 0.55, "cd": 0.16, "range": 59.0},
	"sleet": {"vol": 0.33, "cd": 0.08, "range": 15.0},
	"bottle_tap": {"vol": 0.54, "cd": 0.045, "range": 18.0},
	"lesson_clap": {"vol": 0.49, "cd": 0.25, "range": 15.0},
	"martin": {"vol": 0.16, "cd": 0.24, "pitch": 0.039, "range": 19.0, "bus": "amb", "pri": 1},
	"canopy": {"vol": 0.36, "cd": 0.11, "pitch": 0.085, "range": 15.0, "bus": "amb", "pri": 1},
	"wand_lift": {"vol": 0.12, "cd": 0.12},
	"wand_snap": {"vol": 0.21, "cd": 0.06},
	"wand_empty": {"vol": 0.22, "cd": 0.19},
	"strike": {"vol": 0.31, "cd": 0.085},
	"resonance": {"vol": 0.42, "cd": 0.10},
	"ward_tick": {"vol": 0.22, "cd": 0.095},
	"crystal_pair": {"vol": 0.235, "cd": 0.14},
	"glass_break": {"vol": 0.385, "cd": 0.13},
	"slipstream": {"vol": 0.35, "cd": 0.14},
}
## Voices of places (systems/regions/places): they carry, last as long as they need to, and need no attack to cut through a fight.
const PLACES := {
	"stone_song_1": {"vol": 0.44, "cd": 2.0, "range": 95.0, "poly": 1},
	"stone_song_2": {"vol": 0.44, "cd": 2.0, "range": 95.0, "poly": 1},
	"stone_song_3": {"vol": 0.44, "cd": 2.0, "range": 95.0, "poly": 1},
	"stone_song_4": {"vol": 0.44, "cd": 2.0, "range": 95.0, "poly": 1},
	"logan_knock": {"vol": 0.62, "cd": 0.3, "range": 240.0, "poly": 3},
	"frog_low": {"vol": 0.55, "cd": 0.12, "range": 90.0, "poly": 4},
	"frog_mid": {"vol": 0.45, "cd": 0.12, "range": 90.0, "poly": 4},
	"frog_high": {"vol": 0.38, "cd": 0.12, "range": 90.0, "poly": 4},
	"frog_burp": {"vol": 0.50, "cd": 0.4, "range": 60.0, "poly": 2},
	"frog_choir": {"vol": 0.62, "cd": 4.0, "range": 150.0, "poly": 1},
	"jar_song_1": {"vol": 0.40, "cd": 1.0, "range": 26.0, "poly": 1},
	"jar_song_2": {"vol": 0.40, "cd": 1.0, "range": 26.0, "poly": 1},
	"jar_song_3": {"vol": 0.40, "cd": 1.0, "range": 26.0, "poly": 1},
	"jar_song_4": {"vol": 0.40, "cd": 1.0, "range": 26.0, "poly": 1},
	"sea_organ_1": {"vol": 0.60, "cd": 0.12, "range": 210.0, "poly": 3},
	"sea_organ_2": {"vol": 0.60, "cd": 0.12, "range": 210.0, "poly": 3},
	"sea_organ_3": {"vol": 0.60, "cd": 0.12, "range": 210.0, "poly": 3},
	"sea_organ_4": {"vol": 0.60, "cd": 0.12, "range": 210.0, "poly": 3},
	"sea_organ_5": {"vol": 0.60, "cd": 0.12, "range": 210.0, "poly": 3},
	"sea_organ_song_1": {"vol": 0.66, "cd": 2.0, "range": 420.0, "poly": 1},
	"sea_organ_song_2": {"vol": 0.66, "cd": 2.0, "range": 420.0, "poly": 1},
	"sea_organ_song_3": {"vol": 0.66, "cd": 2.0, "range": 420.0, "poly": 1},
	"sea_organ_song_4": {"vol": 0.66, "cd": 2.0, "range": 420.0, "poly": 1},
	"slab_ring": {"vol": 0.46, "cd": 0.03, "range": 70.0, "poly": 8},
	"bone_whistle": {"vol": 0.40, "cd": 1.0, "range": 160.0, "poly": 1},
	"kite_cry": {"vol": 0.34, "cd": 3.0, "range": 220.0, "poly": 1, "pitch": 0.05},
	"goose_low": {"vol": 0.42, "cd": 0.14, "range": 190.0, "poly": 3, "pitch": 0.05},
	"goose_high": {"vol": 0.36, "cd": 0.14, "range": 190.0, "poly": 3, "pitch": 0.05},
}
const TAU := PI * 2.0


## Render one kind at `sr` Hz. Unknown kinds fall back to "thud". Peak-normalised to 0.8 like the web.
static func render(kind: String, sr: int = 48000) -> AudioStreamWAV:
	var k := kind if KINDS.has(kind) else "thud"
	var rng := Mulberry32.new(k.length() * 7919 + 13)
	var chans: Array = _kind(k, sr, rng)
	var peak := 1e-6
	for ch: PackedFloat32Array in chans:
		for i in ch.size():
			peak = maxf(peak, absf(ch[i]))
	var g := 0.8 / peak
	var c0: PackedFloat32Array = chans[0]
	var c1: PackedFloat32Array = chans[1] if chans.size() > 1 else c0
	var n := c0.size()
	var nc := chans.size()
	var bytes := PackedByteArray()
	bytes.resize(n * nc * 2)
	for i in n:
		bytes.encode_s16(i * nc * 2, int(round(clampf(c0[i] * g, -1.0, 1.0) * 32767.0)))
		if nc == 2:
			bytes.encode_s16(i * 4 + 2, int(round(clampf(c1[i] * g, -1.0, 1.0) * 32767.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.stereo = nc == 2
	w.data = bytes
	if k == "hum" or k == "wind":   # the seamless loops
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


## A short canopy pass. The broad swish carries several irregular, much
## shorter high-frequency leaf tips. Mono by design: the 3D voice pans it.
static func _canopy(sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * 0.48))
	var air := 0.0
	var body := 0.0
	var brush := 0.0
	var click := 0.0
	var until := 0.0
	var a := 1.0 - exp(-TAU * 5400.0 / sr)
	var b := 1.0 - exp(-TAU * 620.0 / sr)
	for i in out.size():
		var t := float(i) / sr
		var n := 2.0 * rng.next() - 1.0
		air += a * (n - air)
		body += b * (air - body)
		if t > until:
			until = t + 0.007 + 0.035 * rng.next()
			click = 0.25 + 0.75 * rng.next()
		click *= 1.0 - 125.0 / sr
		brush += (click - brush) * (1650.0 / sr)
		var env := smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.15, 0.48, t))
		out[i] = env * (body * 0.95 + (air - body) * (0.25 + 1.45 * brush) + (n - air) * brush * 0.25)
	return out


## The call of a bird of prey far up: a thin whistle that leaps to its note, trembles and slides away.
static func _kite_cry(sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * 1.15))
	var ph := 0.0
	for i in out.size():
		var t := float(i) / sr
		var f := lerpf(1750.0, 2540.0, smoothstep(0.0, 0.07, t)) - 900.0 * smoothstep(0.18, 1.1, t) + 70.0 * sin(TAU * 13.0 * t) * smoothstep(0.12, 0.3, t)
		ph += TAU * f / sr
		var env := smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.35, 0.98, t))
		var back: float = 0.16 * out[i - int(sr * 0.13)] if t > 0.13 else 0.0
		out[i] = (env * (sin(ph) + 0.16 * sin(2.0 * ph) + 0.10 * (rng.next() - 0.5)) + back) * (1.0 - smoothstep(1.06, 1.14, t))
	return out


## One honk of a flying goose: the voice breaks upwards in the middle, rich and nasal like a small horn. The open land gives
## a little of it back, dull and late.
static func _goose(sr: int, rng: Mulberry32, low: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * 0.58))
	var late := int(sr * 0.19)
	var dull := 0.0
	var ph := 0.0
	for i in out.size():
		var t := float(i) / sr
		var f := low * (0.92 + 0.42 * smoothstep(0.045, 0.085, t) - 0.30 * smoothstep(0.13, 0.28, t)) * (1.0 + 0.012 * sin(TAU * 31.0 * t))
		ph += TAU * f / sr
		var v := 0.0
		for h in range(1, 13):
			var at := f * h
			var nose := 0.25 + exp(-pow((at - 1050.0) / 420.0, 2.0)) * 1.0 + 0.55 * exp(-pow((at - 2350.0) / 600.0, 2.0))
			v += sin(ph * h + h * 0.7) * nose / pow(h, 0.72)
		var env := smoothstep(0.0, 0.016, t) * (1.0 - smoothstep(0.17, 0.29, t)) * (0.72 + 0.28 * smoothstep(0.05, 0.09, t))
		out[i] = env * (v + 0.35 * (rng.next() - 0.5))
		if i >= late:
			dull += (out[i - late] - dull) * 0.16 * 48000.0 / sr
			out[i] += 0.30 * dull * (1.0 - smoothstep(0.42, 0.56, t))
	return out


## Sixty tons of granite set down on granite: a short hard tock, the block's own low note, grit that is crushed, and the
## hills giving it back twice.
static func _logan(sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var dry := PackedFloat32Array()
	dry.resize(int(sr * 0.75))
	var low := 0.0
	var grit := 0.0
	for i in dry.size():
		var t := float(i) / sr
		var n := 2.0 * rng.next() - 1.0
		low += (n - low) * 0.11
		grit = grit * 0.55 + n * 0.45 if rng.next() > 0.965 - 0.05 * exp(-t * 9.0) else grit * 0.80
		var tock := (0.62 * sin(TAU * 236.0 * t) * exp(-t * 34.0) + 0.40 * sin(TAU * 391.0 * t + 0.6) * exp(-t * 47.0)
				+ 0.22 * sin(TAU * 742.0 * t + 1.9) * exp(-t * 78.0) + 0.75 * low * exp(-t * 95.0))
		var body := 0.95 * sin(TAU * (58.0 * t - 1.1 * (1.0 - exp(-t * 14.0)))) * exp(-t * 7.5)
		dry[i] = (tock + body + 0.10 * grit * exp(-t * 8.0)) * smoothstep(0.0, 0.0012, t)
	var out := PackedFloat32Array()
	out.resize(int(sr * 1.9))
	var veil := 0.0
	for i in out.size():
		var v := dry[i] if i < dry.size() else 0.0
		for e: Vector2 in [Vector2(0.43, 0.20), Vector2(0.97, 0.085)]:
			var j := i - int(e.x * sr)
			if j >= 0 and j < dry.size():
				v += dry[j] * e.y * 1.4
		if i > int(0.40 * sr):                               # what comes back from the hills is dull
			veil += (v - veil) * 0.065
			v = lerpf(v, veil * 1.6, clampf((float(i) / sr - 0.40) * 30.0, 0.0, 1.0))
		out[i] = v * minf(1.0, (out.size() - 1 - i) / (0.08 * sr))
	return out


## A splinter of basalt that hangs free, struck with a pebble: the tones of a loose bar, the higher the shorter, and the
## click of the stroke. At pitch 1 it gives the root of the holed stones' tune (stone_song.gd).
static func _slab(sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * 2.3))
	for p: Array in [[1.0, 0.62, 2.1], [1.004, 0.24, 1.7], [2.756, 0.26, 5.5], [5.404, 0.10, 13.0], [8.93, 0.04, 26.0], [0.5, 0.10, 7.0]]:
		var w := TAU * StoneSong.ROOT * float(p[0]) / sr
		var fade := exp(-float(p[2]) / sr)
		var a := float(p[1])
		for i in out.size():
			out[i] += a * sin(w * i)
			a *= fade
	var click := 0.0
	for i in int(0.03 * sr):
		click += 0.35 * (rng.next() * 2.0 - 1.0 - click)
		out[i] += 0.5 * click * exp(-float(i) / sr * 190.0)
	for i in out.size():
		out[i] *= minf(1.0, i / (0.0009 * sr)) * minf(1.0, float(out.size() - 1 - i) / (0.25 * sr))
	return out


## Two notes on a hollow bone, the second higher and held; a cliff gives them back, duller.
static func _whistle(sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * 2.1))
	var phase := 0.0
	var amp := 0.0
	var air := 0.0
	for i in int(1.0 * sr):
		var t := float(i) / sr
		var want := 1.0 if t < 0.24 or (t > 0.33 and t < 0.86) else 0.0
		amp += (want - amp) * (70.0 if want > amp else 34.0) / sr
		var f := lerpf(1480.0, 1690.0, smoothstep(0.0, 0.22, t)) if t < 0.30 else 2090.0 + 130.0 * smoothstep(0.30, 0.42, t) + 26.0 * sin(TAU * 6.2 * t) * smoothstep(0.45, 0.7, t)
		phase += TAU * f / sr
		air += 0.5 * (rng.next() * 2.0 - 1.0 - air)
		out[i] = amp * (0.72 * sin(phase) + 0.13 * sin(phase * 2.0) + 0.05 * sin(phase * 3.0) + 0.16 * air)
	for e: Array in [[0.43, 0.26, 0.16], [0.79, 0.13, 0.08]]:
		var l := int(float(e[0]) * sr)
		var dull := 0.0
		for i in range(l, out.size()):
			dull += float(e[2]) * ((out[i - l] if i - l < int(1.0 * sr) else 0.0) - dull)
			out[i] += dull * float(e[1]) * 2.6
	for i in out.size():
		out[i] *= minf(1.0, float(out.size() - 1 - i) / (0.2 * sr))
	return out


## A pair of dry contact calls. Stagger the three strokes and shake
## the pitch inside each one. A single 3D source carries the whole phrase.
static func _martin(sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * 0.348))
	for note: Vector4 in [Vector4(0.0, 0.063, 2940.0, 0.67), Vector4(0.061, 0.096, 2580.0, 1.0),
			Vector4(0.221, 0.114, 2310.0, 0.812)]:
		var phase := 0.0
		var rasp := 0.0
		var start := int(note.x * sr)
		for j in int(note.y * sr):
			var t := float(j) / sr
			var u := t / note.y
			var env := smoothstep(0.0, 0.121, u) * pow(1.0 - u, 1.17)
			var flutter := sin(TAU * (t * 58.0 - 7.4 * t * t))
			rasp = 0.83 * rasp + (rng.next() - 0.5) * 0.17
			var hz := note.z * (0.87 + 0.26 * sin(u * 3.67) + 0.051 * flutter + rasp * 0.148)
			phase += TAU * hz / sr
			var call := sin(phase) + 0.193 * sin(phase * 2.012) + 0.11 * sin(phase * 0.546 + 1.7 * flutter)
			out[start + j] += note.w * env * (call * (0.86 + 0.17 * flutter) + 0.271 * rasp)
	return out


## Palm slap, two smaller staggered finger contacts and the short
## cupped-air resonance of the hands. Short early reflections off the
## clearing stones flank a dry, centred onset. Keep the low body mono.
static func _clap(sr: int, rng: Mulberry32) -> Array:
	var out := PackedFloat32Array()
	out.resize(roundi(0.214 * sr))
	var slap := PackedFloat32Array()
	slap.resize(out.size())
	var right := PackedFloat32Array()
	right.resize(out.size())
	var left_t := roundi(sr * 0.0113)
	var right_t := roundi(sr * 0.0167)
	var lp := 0.0
	var hp := 0.0
	var a := 1.0-exp(-TAU*6200.0/sr)
	var b := 1.0-exp(-TAU*650.0/sr)
	for i in out.size():
		var t := float(i)/sr
		var noise := rng.next()*2.0-1.0
		lp += a*(noise-lp)
		hp += b*(lp-hp)
		var env := exp(-117.0*t)
		if t > 0.005:
			env += 0.60*exp(-154.0*(t-0.005))
		if t > 0.013:
			env += 0.49*exp(-92.0*(t-0.013))
		var body := (sin(TAU*t*927.0) + 0.43*sin(TAU*t*2014.0))*exp(-169.0*t)
		slap[i] = (lp-hp)*(env+0.17*exp(-28.0*t))
		var centre := slap[i]+0.22*body+0.49*hp*exp(-87.0*t)
		var gain := minf(1.0,t*4600.0) * (1.0-smoothstep(0.19,0.213,t))
		out[i] = gain * (centre + (slap[i-left_t]*0.242 if i >= left_t else 0.0))
		right[i] = gain * (centre + (slap[i-right_t]*0.202 if i >= right_t else 0.0))
	return [out,right]


## The first contact is mono for localisation. A pair of quiet, damped
## returns carry the room or the stone underfoot without moving the hit.
static func _returns(tap: PackedFloat32Array, sr: int, delay: float, gain: float) -> Array:
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(tap.size())
	right.resize(tap.size())
	var l := maxi(1, roundi(sr * delay))
	var r := maxi(1, roundi(sr * delay * 1.59))
	var wall := 0.0
	for i in tap.size():
		var exit := smoothstep(0.0, sr * 0.022, tap.size() - 1 - i)
		wall += 0.61 * (tap[i] - wall)
		var dry := tap[i]
		tap[i] = wall
		left[i] = (dry + (tap[i-l] * gain if i >= l else 0.0)) * exit
		right[i] = (dry + (tap[i-r] * gain * 0.83 if i >= r else 0.0)) * exit
	return [left, right]


static func _kind(k: String, sr: int, rng: Mulberry32) -> Array:
	if k.begins_with("stone_song_"):
		return StoneSong.render(int(k.trim_prefix("stone_song_")) - 1, sr)
	if k.begins_with("jar_song_"):
		return JarSong.render(int(k.trim_prefix("jar_song_")) - 1, sr)
	if k.begins_with("sea_organ_song_"):
		return SeaOrgan.render(int(k.trim_prefix("sea_organ_song_")) - 1, sr)
	if k.begins_with("sea_organ_"):
		return SeaOrgan.note(int(k.trim_prefix("sea_organ_")) - 1, sr)
	if k.begins_with("frog_"):
		return FrogSong.render(k, sr)
	if k == "logan_knock":
		return [_logan(sr, rng)]
	if k == "slab_ring":
		return [_slab(sr, rng)]
	if k == "bone_whistle":
		return [_whistle(sr, rng)]
	if k == "kite_cry":
		return [_kite_cry(sr, rng)]
	if k.begins_with("goose_"):
		return [_goose(sr, rng, 318.0 if k == "goose_low" else 408.0)]
	if k == "sleet":
		var tap := PackedFloat32Array()
		tap.resize(int(0.092 * sr))
		for i in tap.size():
			var t := float(i) / sr
			var ice := (0.34*sin(TAU*2675.0*t)+0.26*sin(TAU*3280.0*t))*exp(-119.0*t)
			var ground := (rng.next()-0.5+0.37*sin(TAU*(495.0-3440.0*t)*t))*exp(-87.0*t)
			tap[i] = (ice + ground)*smoothstep(0.0, 0.00072, t)
		return _returns(tap, sr, 0.0037, 0.15)
	if k == "rose_chime":
		# A stroke of brass and two close reeds. Transpose the whole
		# sound by five then eight semitones for the porch figure.
		var bell := PackedFloat32Array()
		bell.resize(int(sr*0.825))
		for i in bell.size():
			var t := float(i)/sr
			var x := TAU*493.8833*t
			var reed := sin(x)*0.43 + sin(1.005*x)*0.32 + sin(0.5*x)*0.073
			var brass := 0.41*sin(x*2.013) + 0.22*sin(x*3.93) + 0.17*sin(x*5.42)
			var tap := (rng.next()-0.5)*exp(-125*t)
			var env := smoothstep(0.0,0.002,t)*smoothstep(0.0,0.11,0.819-t)
			bell[i] = env*(0.39*tap + reed*exp(-4.2*t) + brass*exp(-14.6*t))
		return _returns(bell,sr,0.011,0.29)
	if k == "bottle_tap":
		# The birch attack dies immediately. Two slightly split
		# resonances ring longer than the inharmonic glass partials.
		var tap := PackedFloat32Array()
		tap.resize(int(0.326 * sr))
		for i in tap.size():
			var t := float(i) / sr
			var x := TAU*t
			var wood := (0.32*sin(x*296.0) + 0.14*(rng.next()*2.0-1.0))*exp(-145.0*t)
			var ring := (0.51*sin(x*1046.5)+0.29*sin(x*1052.4))*exp(-13.0*t)
			var chink := 0.31*sin(x*2835.4)*exp(-25.0*t) + 0.09*sin(x*4960.2)*exp(-48.0*t)
			tap[i] = (wood + ring + chink)*smoothstep(0.0, 0.0012, t)*smoothstep(0.0, 0.063, 0.318-t)
		return _returns(tap, sr, 0.0058, 0.11)
	if k == "lesson_clap":
		return _clap(sr,rng)
	if k == "martin":
		return [_martin(sr, rng)]
	if k == "canopy":
		return [_canopy(sr, rng)]
	if ACCENTS.has(k):
		return Accents.render(k, sr, rng)
	match k:
		"tick":   # tiny wooden tick for the dialogue typewriter
			var n := int(sr * 0.045)
			var L := PackedFloat32Array(); L.resize(n)
			for i in n:
				var t := float(i) / sr
				L[i] = (sin(t * TAU * 2100.0) * 0.6 + sin(t * TAU * 3400.0) * 0.25 + (rng.next() * 2.0 - 1.0) * 0.15) * exp(-t * 140.0)
			return [L]
		"snow":   # crunchy snow step: dense grains over a low-passed noise body
			var n := int(sr * 0.26)
			var L := PackedFloat32Array(); L.resize(n)
			var lp := 0.0
			var lp2 := 0.0
			for i in n:
				var t := float(i) / sr
				var env := minf(1.0, t / 0.012) * exp(-t * 15.0)
				var grain := (rng.next() * 2.0 - 1.0) * 2.2 if rng.next() < 0.06 else 0.0
				lp += (rng.next() * 2.0 - 1.0 - lp) * 0.35
				lp2 += (lp - lp2) * 0.25
				L[i] = (lp2 * 1.4 + grain * 0.5) * env
			return [L]
		"sand":   # soft sand / earth shuffle
			var n := int(sr * 0.2)
			var L := PackedFloat32Array(); L.resize(n)
			var lp := 0.0
			var hp := 0.0
			var prev := 0.0
			for i in n:
				var t := float(i) / sr
				var env := minf(1.0, t / 0.02) * exp(-t * 18.0)
				lp += (rng.next() * 2.0 - 1.0 - lp) * 0.5
				hp = 0.9 * (hp + lp - prev)
				prev = lp
				L[i] = hp * env * 1.3
			return [L]
		"hum":    # seamless 2 s magic hum (beam / charge loops): detuned partials, whole-cycle tremolo
			var n := sr * 2
			var L := PackedFloat32Array(); L.resize(n)
			var R := PackedFloat32Array(); R.resize(n)
			var parts := [[110.0, 0.35], [165.0, 0.22], [220.0, 0.2], [330.0, 0.1], [440.0, 0.06]]
			for i in n:
				var t := float(i) / sr
				var trem := 0.8 + 0.2 * sin(t * TAU * 3.0)
				var l := 0.0
				var r := 0.0
				for p in parts:
					l += sin(t * TAU * p[0]) * p[1]
					r += sin(t * TAU * (p[0] + 0.5)) * p[1]
				var sh := (rng.next() * 2.0 - 1.0) * 0.03
				L[i] = (l * trem + sh) * 0.8
				R[i] = (r * trem + sh) * 0.8
			return [L, R]
		"wind":   # seamless 4 s wind: band-limited noise with slow swells, the end crossfaded into the start
			var n := sr * 4
			var L := PackedFloat32Array(); L.resize(n)
			var R := PackedFloat32Array(); R.resize(n)
			var a := 0.0
			var b := 0.0
			var c := 0.0
			var d := 0.0
			for i in n:
				var t := float(i) / sr
				var sw := 0.6 + 0.4 * sin(t * TAU * 0.5) * sin(t * TAU * 0.25 + 1.0)
				a += (rng.next() * 2.0 - 1.0 - a) * 0.06
				b += (a - b) * 0.2
				c += (rng.next() * 2.0 - 1.0 - c) * 0.05
				d += (c - d) * 0.2
				L[i] = b * 3.2 * sw
				R[i] = d * 3.2 * sw
			var xf := int(sr * 0.25)
			for i in xf:
				var k2 := float(i) / xf
				L[i] = L[i] * k2 + L[n - xf + i] * (1.0 - k2)
				R[i] = R[i] * k2 + R[n - xf + i] * (1.0 - k2)
			return [L.slice(0, n - xf), R.slice(0, n - xf)]
		"rumble": # low rumble for quakes / rising pillars
			var n := int(sr * 1.2)
			var L := PackedFloat32Array(); L.resize(n)
			var lp := 0.0
			var lp2 := 0.0
			for i in n:
				var t := float(i) / sr
				var env := minf(1.0, t / 0.04) * exp(-t * 3.2)
				lp += (rng.next() * 2.0 - 1.0 - lp) * 0.02
				lp2 += (lp - lp2) * 0.05
				L[i] = (lp2 * 9.0 + sin(t * TAU * (48.0 - t * 14.0)) * 0.35) * env
			return [L]
		"sparkle": # rising glitter of small bell pings
			var n := int(sr * 0.7)
			var L := PackedFloat32Array(); L.resize(n)
			var R := PackedFloat32Array(); R.resize(n)
			for k3 in 7:
				var t0 := k3 * 0.055 + rng.next() * 0.02
				var f := 2200.0 + k3 * 260.0 + rng.next() * 200.0
				var pan := rng.next()
				var s0 := int(floor(t0 * sr))
				for i in range(s0, n):
					var t := float(i - s0) / sr
					var v := sin(t * TAU * f) * exp(-t * 16.0) * 0.22
					L[i] += v * (1.0 - pan)
					R[i] += v * pan
			return [L, R]
		"chime":  # small temple-bell chime (inharmonic partials)
			var n := int(sr * 1.4)
			var L := PackedFloat32Array(); L.resize(n)
			var parts := [[880.0, 0.5, 4.0], [880.0 * 2.76, 0.25, 6.0], [880.0 * 5.4, 0.12, 9.0], [880.0 * 0.5, 0.15, 3.0]]
			for i in n:
				var t := float(i) / sr
				var v := 0.0
				for p in parts:
					v += sin(t * TAU * p[0]) * p[1] * exp(-t * p[2])
				L[i] = v * minf(1.0, t / 0.003)
			return [L]
	# thud: generic soft thump (last-resort stand-in)
	var n := int(sr * 0.3)
	var L := PackedFloat32Array(); L.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / sr
		ph += TAU * (130.0 - 260.0 * t) / sr
		L[i] = sin(ph) * exp(-t * 14.0) * 0.8
	return [L]


## The web's mulberry32 (core/util.js), on unsigned 32-bit values held in 64-bit ints.
class Mulberry32:
	var a: int

	func _init(seed: int) -> void:
		a = seed & 0xFFFFFFFF

	static func imul(x: int, y: int) -> int:
		x &= 0xFFFFFFFF
		y &= 0xFFFFFFFF
		return ((x & 0xFFFF) * y + ((((x >> 16) * y) & 0xFFFF) << 16)) & 0xFFFFFFFF

	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := a
		t = imul(t ^ (t >> 15), t | 1)
		t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0
