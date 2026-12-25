extends RefCounted
## Five in a row on a board of N by N: the crab's game in the Ink Cove (systems/regions/places/ink_cove.gd). A board is a
## PackedByteArray, 0 empty, 1 and 2 the two sides.

const N := 9
const WAYS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
const WORTH := [0.0, 1.0, 9.0, 60.0, 420.0, 5000.0]            # what k of one side in a window of five are worth


static func fresh() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(N * N)
	return b


static func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < N and y < N


## The five that won, [] while nobody has.
static func won(b: PackedByteArray) -> PackedInt32Array:
	for y in N:
		for x in N:
			var who := b[y * N + x]
			if who == 0:
				continue
			for w: Vector2i in WAYS:
				if not inside(x + w.x * 4, y + w.y * 4):
					continue
				var five := PackedInt32Array()
				for q in 5:
					var i := (y + w.y * q) * N + x + w.x * q
					if b[i] != who:
						break
					five.append(i)
				if five.size() == 5:
					return five
	return PackedInt32Array()


static func full(b: PackedByteArray) -> bool:
	return b.find(0) < 0


## What a point is worth to a side: every window of five through it that the other side has not broken.
static func worth(b: PackedByteArray, i: int, who: int) -> float:
	var x := i % N
	var y := i / N
	var sum := 0.0
	for w: Vector2i in WAYS:
		var best := 0
		var open := 0
		for s in range(-4, 1):
			var a := Vector2i(x + w.x * s, y + w.y * s)
			if not inside(a.x, a.y) or not inside(a.x + w.x * 4, a.y + w.y * 4):
				continue
			var mine := 1
			for q in 5:
				var c := b[(a.y + w.y * q) * N + a.x + w.x * q]
				if c == who:
					mine += 1
				elif c != 0:
					mine = 0
					break
			if mine > 0:
				open += 1
				best = maxi(best, mine)
				sum += WORTH[mini(mine, 5)] * 0.18
		if open > 1:                                         # open at both ends: twice as hard to stop
			sum += WORTH[mini(best, 5)] * 0.55
	return sum


## Where a side plays: the best point, now and then the next best. care 0..1: how well it sees what the other is up to.
static func think(b: PackedByteArray, who: int, care: float, rng: RandomNumberGenerator) -> int:
	var other := 3 - who
	var best := -1
	var top := -1.0
	var c := (N - 1) * 0.5
	for i in b.size():
		if b[i] != 0:
			continue
		var mine := worth(b, i, who)
		var theirs := worth(b, i, other)
		if theirs < 1200.0 and rng.randf() > care:           # a five about to be made it never misses, a three it may
			theirs *= 0.25
		var v := mine * 1.12 + theirs * 0.92 + rng.randf() * 2.0 - 0.35 * (absf(i % N - c) + absf(i / N - c))
		if v > top:
			top = v
			best = i
	return best
