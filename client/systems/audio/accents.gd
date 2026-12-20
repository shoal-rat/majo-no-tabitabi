extends RefCounted
## Local magic sounds. Bake once on the existing synthesis worker.
## A close transient stays centred for small speakers. Narrow early
## returns carry the higher modes, never the sub or the positional hit.
const LENGTH := {
	"focus_catch": 0.198, "focus_release": 0.161, "lesson_reply": 0.327, "star_clasp": 0.504,
	"wand_lift": 0.298, "wand_snap": 0.205, "wand_empty": 0.174,
	"strike": 0.219, "resonance": 0.325, "ward_tick": 0.263,
	"crystal_pair": 0.332, "glass_break": 0.329, "slipstream": 0.312
}


## Start time, fundamental, amplitude, decay per second and bend.
## Bend integrates a short fall in pitch. Long bell modes stay tuned.
static func _modes(voice: String) -> Array:
	match voice:
		"star_clasp":
			# Needle, catch, then three small glass pendants a little
			# apart. The glass holds the final G of the teacher's reply.
			return [[0, 382, 0.47, 98, 1.8], [0.001, 1572, 0.26, 107, -0.58],
				[0.035, 292, 0.50, 42, 0.95], [0.035, 885, 0.19, 62, 0.5],
				[0.048, 784.0, 0.42, 10.1, 0], [0.049, 2143, 0.19, 23, 0],
				[0.077, 1174.66, 0.23, 14.0, 0], [0.109, 1568.0, 0.18, 12.2, 0]]
		# The two focus gestures close upwards and release downwards.
		"focus_catch":
			return [[0, 184, 0.50, 60, 2.7], [0.002, 494, 0.42, 48, -0.5],
				[0.004, 1517, 0.12, 72, -0.9], [0.022, 329.63, 0.55, 24, 0.28],
				[0.024, 659.25, 0.37, 27, 0], [0.025, 1982, 0.13, 30, 0.06]]
		"focus_release":
			return [[0, 328, 0.56, 49, 0.82], [0.002, 663, 0.20, 52, 1.15],
				[0.034, 245.9, 0.55, 40, 0.36], [0.035, 485, 0.27, 41, 0.4]]
		"lesson_reply":
			return [[0, 493.88, 0.55, 23, 0], [0.002, 1473, 0.14, 33, 0],
				[0.047, 659.25, 0.51, 19, 0], [0.047, 1323, 0.16, 23, 0],
				[0.121, 783.99, 0.47, 15, 0], [0.123, 2360, 0.11, 25, 0],
				[0.124, 392, 0.31, 16, 0]]
		"wand_snap":
			return [[0, 192, 0.55, 53, 5.2], [0.002, 773, 0.21, 86, 1.8],
				[0.009, 880, 0.212, 24, 0], [0.014, 1767, 0.145, 26, 0],
				[0.035, 2630, 0.051, 45, 0], [0.027, 410, 0.175, 47, 1.3]]
		"wand_lift":
			return [[0.008, 660, 0.33, 10, -5.0], [0.036, 988, 0.248, 10, -4.4],
				[0.073, 1320, 0.178, 10, -1.7], [0.119, 1760, 0.153, 18, -1.3],
				[0.148, 2646, 0.126, 19, 0]]
		"wand_empty":
			return [[0, 261, 0.64, 66, 0.85], [0, 625, 0.4, 105, 0],
				[0.044, 198, 0.41, 54, 2.1], [0.047, 496, 0.22, 71, 0.25]]
		"strike":
			return [[0, 129, 0.87, 30, 8.7], [0.003, 232, 0.41, 39, 5.1],
				[0.005, 98, 0.43, 26, 1.9], [0.009, 501, 0.21, 70, 0],
				[0.024, 352, 0.12, 35, 2.1], [0.039, 1130, 0.072, 55, 1.7]]
		"resonance":
			return [[0, 98, 0.65, 38, 13.0], [0.004, 165, 0.55, 23, 6.7],
				[0.012, 64, 0.97, 14, 3.2], [0.013, 126, 0.48, 17, 1.55],
				[0.019, 307, 0.27, 35, 4.0], [0.024, 421, 0.18, 19, 0.8],
				[0.057, 93, 0.33, 24, 3.2], [0.086, 238, 0.123, 32, 0]]
		"ward_tick":
			return [[0, 274, 0.69, 41, 2.7], [0.001, 416, 0.48, 32, 0],
				[0.003, 818, 0.41, 18, -0.5], [0.003, 1223, 0.26, 17, 0.3],
				[0.005, 2255, 0.16, 20, 0], [0.017, 2297, 0.086, 24, 0],
				[0.008, 3651, 0.104, 49, 0], [0.034, 565, 0.10, 22, 0]]
		"crystal_pair":
			return [[0, 329.63, 0.39, 20, 0.81], [0, 659.25, 0.59, 15, 0],
				[0.001, 1988, 0.26, 18, 0], [0.003, 2673, 0.14, 28, 0],
				[0.032, 988, 0.40, 13, 0], [0.034, 998, 0.21, 20, 0],
				[0.082, 1318, 0.14, 19, 0], [0.083, 2660, 0.115, 23, 0]]
		"glass_break":
			return [[0, 312, 0.78, 40, 2.7], [0.003, 645, 0.35, 29, 1.2],
				[0.006, 1143, 0.52, 23, 0], [0.012, 1811, 0.48, 23, 0],
				[0.033, 2218, 0.29, 39, 0], [0.055, 3189, 0.184, 37, 0],
				[0.060, 866, 0.37, 17, 0], [0.098, 1361, 0.34, 20, 0],
				[0.102, 3530, 0.124, 31, 0], [0.148, 2130, 0.12, 28, 0]]
		"slipstream":
			return [[0.001, 186, 0.41, 32, 2.8], [0.022, 338, 0.23, 27, -2.6],
				[0.093, 1318, 0.18, 15, 0], [0.109, 1760, 0.143, 17, 0]]
	return []


static func render(voice: String, sr: int, random) -> Array:
	var n := roundi(float(LENGTH[voice]) * sr)
	var dry := PackedFloat32Array()
	var dust := PackedFloat32Array()
	dry.resize(n)
	dust.resize(n)
	var lift := voice == "wand_lift"
	var crack := voice == "glass_break"
	var reply := voice == "lesson_reply"
	var clasp := voice.begins_with("focus_") or voice == "star_clasp"
	var dash := voice == "slipstream"
	var snap := voice == "wand_snap"
	var heavy := voice == "resonance"
	var hit := voice == "strike" or heavy
	var inv := 1.0 / float(sr)
	for component in _modes(voice):
		var first := roundi(float(component[0]) * sr)
		var omega := TAU * float(component[1])
		var amplitude := float(component[2])
		var decay := float(component[3])
		var bend := float(component[4])
		var attack := 69.0 if lift else (135.0 if first > sr * 0.01 else 1500.0)
		var last := mini(n, first + int(sr * 5.5 / decay))
		for i in range(first, last):
			var t := (i - first) * inv
			var phase := omega * t + bend * (1.0 - exp(-t * 111.0))
			dry[i] += sin(phase) * amplitude * minf(1.0, t * attack) * exp(-t * decay)
	# Broadband fracture, mid-band cloth and the low breath use the same
	# excitation. Irregular secondaries keep this from sounding like a click.
	var air := 0.0
	var wood := 0.0
	var rumble := 0.0
	var hiss := 0.0
	var next := 0.0
	var a := 1.0 - exp(-TAU * 5800.0 * inv)
	var b := 1.0 - exp(-TAU * 1200.0 * inv)
	var c := 1.0 - exp(-TAU * 220.0 * inv)
	for i in n:
		var t := float(i) * inv
		var noise := float(random.next()) * 2.0 - 1.0
		air += (noise - air) * a
		wood += (air - wood) * b
		rumble += (wood - rumble) * c
		if t >= next:
			next = t + 0.004 + float(random.next()) * 0.021
			hiss += 0.24 + 0.69 * float(random.next())
		hiss *= 1.0 - inv * 228.0
		var steel := air - wood
		var grain := wood - rumble
		var edge := (0.36 * (noise - air) + steel) * exp(-t * 212.0)
		if reply:
			dust[i] = (grain + 0.32 * steel) * exp(-t * 74.0) * 0.225
		elif clasp:
			var close := exp(-absf(t - (0.022 if voice == "focus_catch" else 0.034)) * 320.0)
			dust[i] = edge * 0.22 + (grain * 1.08 + steel * 0.33) * (exp(-t * 100.0) + close * 0.48)
		elif dash or lift:
			var sweep := smoothstep(0.0, 0.056 if dash else 0.14, t) * (1.0 - smoothstep(0.09 if dash else 0.16, 0.29, t))
			dust[i] = (2.6 * rumble + 1.36 * grain + steel * (0.15 + hiss * 0.19)) * sweep * (0.66 if dash else 0.35)
		elif snap:
			dust[i] = (edge * 0.57 + (grain * 1.42 + steel * 0.39) * exp(-t * 44.0)
				+ (rumble * 2.28 + steel * hiss * 0.31) * exp(-t * 20.0))
		elif hit:
			var age := exp(-t * (13.5 if heavy else 23.0))
			dust[i] = 0.86 * edge + (rumble * 2.86 + grain * (1.14 + hiss * 0.73)) * age + steel * (hiss * 1.14 + 0.27) * age * age
		else:
			dust[i] = edge * 0.58 + (0.91 * grain + steel * (0.31 + hiss * 0.92)) * exp(-t * (11.0 if crack else 42.0))
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(n)
	right.resize(n)
	var l := int(sr * 0.0131)
	var r := int(sr * 0.0197)
	var far := int(sr * 0.0413)
	for i in n:
		var t := i * inv
		var ramp := minf(1.0, t * 2800.0) * minf(1.0, float(n - 1 - i) / (0.018 * sr))
		var ll := (dust[i-l] * 0.36 + dry[i-l] * 0.12) if i >= l else 0.0
		var rr := (dust[i-r] * 0.36 + dry[i-r] * 0.12) if i >= r else 0.0
		var tail := (dust[i-far] + dry[i-far]) * 0.134 if i >= far else 0.0
		var pan := 0.43 * (smoothstep(0.009, 0.159, t) * 2.0 - 1.0) if dash else 0.0
		left[i] = (dry[i] + dust[i] * (1.0 - pan) + ll + tail) * ramp
		right[i] = (dry[i] + dust[i] * (1.0 + pan) + rr + tail * 0.48) * ramp
	return [left, right]
