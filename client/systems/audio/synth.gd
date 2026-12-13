extends RefCounted
## Procedural fallback sounds (port of the web src/audio/synth.js), rendered once into AudioStreamWAV (16-bit PCM).
## They cover names with no fitting file (snow / sand steps, the dialogue tick, beam hum, quake rumble, sparkle, chime)
## and stand in when a file is missing. Same formulas and the same seeded RNG (mulberry32) as the web edition.

const KINDS: Array[String] = ["tick", "snow", "sand", "hum", "wind", "rumble", "sparkle", "chime", "thud",
	"wand_lift", "wand_snap", "wand_empty", "strike", "resonance", "ward_tick", "crystal_pair", "canopy"]

## Local feedback. Keep the onset audible underneath a positional spell
## even at the far end of its range. The audio worker renders each once.
const ACCENTS := {
	"canopy": {"vol": 0.36, "cd": 0.11, "pitch": 0.085, "range": 15.0, "bus": "amb", "pri": 1},
	"wand_lift": {"vol": 0.12, "cd": 0.12},
	"wand_snap": {"vol": 0.21, "cd": 0.06},
	"wand_empty": {"vol": 0.22, "cd": 0.19},
	"strike": {"vol": 0.31, "cd": 0.085},
	"resonance": {"vol": 0.42, "cd": 0.10},
	"ward_tick": {"vol": 0.22, "cd": 0.095},
	"crystal_pair": {"vol": 0.235, "cd": 0.14},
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


## A swept, damped body under a sharp contact, with inharmonic partials
## on the shield. Envelope time is independent of the game's hit stop.
static func _accent(k: String, sr: int, rng: Mulberry32) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sr * (0.32 if k in ["crystal_pair", "resonance"] else 0.19)))
	var air := 0.0
	var ring := 0.0
	for i in out.size():
		var t := float(i) / sr
		var w := TAU * t
		var noise := 2.0 * rng.next() - 1.0
		air += (noise - air) * 0.19
		var edge := (noise - air) * exp(-260.0 * t)
		var sample := 0.0
		match k:
			"wand_lift":
				var phase := w * (505.0 + t * 1810.0)
				sample = (sin(phase) + 0.37 * sin(2.01 * phase) + 0.25 * air) * exp(-20.0 * t) * minf(t * 90.0, 1.0)
			"wand_snap":
				var phase := w * 224.0 + 12.0 * (1.0 - exp(-125.0 * t))
				sample = (sin(phase) + 1.12 * air) * exp(-47.0 * t) + 0.33 * sin(w * 1320.0) * exp(-32.0 * t) + 0.36 * edge
			"wand_empty":
				var echo := maxf(0.0, t - 0.052)
				sample = (sin(w * 326.0) + 0.5 * air) * exp(-78.0 * t) + 0.67 * sin(TAU * echo * 220.0) * exp(-69.0 * echo)
			"strike", "resonance":
				var heavy := k == "resonance"
				var phase := w * (74.0 if heavy else 156.0) + 11.0 * (1.0 - exp(-106.0 * t))
				var body := sin(phase) + 0.35 * sin(2.03 * phase)
				sample = body * exp((-15.0 if heavy else -39.0) * t) + (air * 1.25 + sin(w * 965.0) * 0.33) * exp(-81.0 * t) + edge * 0.7
			"ward_tick":
				sample = (sin(w * 462.0) + 0.53 * sin(w * 1293.0)) * exp(-51.0 * t) + 0.4 * edge
			"crystal_pair":
				var echo := maxf(0.0, t - 0.036)
				ring = (sin(w * 880.0) + 0.38 * sin(w * 2223.0)) * exp(-19.0 * t)
				sample = ring + 0.7 * sin(TAU * echo * 1320.0) * exp(-14.0 * echo) + edge * 0.3
		out[i] = sample * minf(1.0, t * 2400.0) * minf(1.0, (out.size() - 1 - i) / (0.012 * sr))
	return out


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


static func _kind(k: String, sr: int, rng: Mulberry32) -> Array:
	if k == "canopy":
		return [_canopy(sr, rng)]
	if ACCENTS.has(k):
		return [_accent(k, sr, rng)]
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
