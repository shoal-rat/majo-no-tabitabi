extends RefCounted
## Figures drawn in one stroke (systems/regions/places/glass_flats.gd): stars, and lines between them. She stands on a star
## and walks to the next one along a line; a line can be walked only once. A figure can be finished from the stars at which
## an odd number of lines meet, and ends at the other of them.

## stars in metres, x to the right, y away from the reader; lines as pairs of stars
const FIGURES := [
	{"id": "broom", "stars": [[0.0, -21.0], [0.0, 3.0], [-9.5, 19.0], [9.5, 19.0]],
		"lines": [[0, 1], [1, 2], [2, 3], [3, 1]]},
	{"id": "hat", "stars": [[-27.0, -12.0], [-11.0, -9.0], [11.0, -9.0], [27.0, -12.0], [0.0, -21.0], [-7.5, 2.0], [7.5, 2.0], [4.0, 27.0]],
		"lines": [[0, 1], [1, 5], [5, 7], [7, 6], [6, 2], [2, 3], [3, 4], [4, 0], [5, 6]]},
	{"id": "goose", "stars": [[37.0, 8.0], [24.0, 2.0], [14.0, 15.0], [-8.0, 33.0], [14.0, -12.0], [-12.0, -32.0], [2.0, 0.0], [-20.0, -2.0], [-35.0, 6.0], [-34.0, -11.0]],
		"lines": [[0, 1], [1, 2], [2, 3], [3, 6], [1, 4], [4, 5], [5, 6], [1, 6], [6, 7], [7, 8], [8, 9], [9, 7]]},
]

var stars: Array = []
var lines: Array = []
var at := -1                       # the star she stood on last, -1: none yet
var walked := 0                    # the lines behind her, a bit each
var path := PackedInt32Array()     # the stars in the order she came by


func begin(figure: int) -> void:
	stars = FIGURES[figure].stars
	lines = FIGURES[figure].lines
	again()


func again() -> void:
	at = -1
	walked = 0
	path.clear()


## The line between two stars, or -1.
func between(a: int, b: int) -> int:
	for i in lines.size():
		if (lines[i][0] == a and lines[i][1] == b) or (lines[i][0] == b and lines[i][1] == a):
			return i
	return -1


func has(line: int) -> bool:
	return (walked >> line) & 1 == 1


## She steps on a star. "start" a first one · "line" a line is drawn · "twice" that line has been walked · "none" no line
## leads there · "same" she has not left it.
func step(star: int) -> String:
	if star == at:
		return "same"
	if at < 0 or walked == 0 and between(at, star) < 0:
		at = star
		path = PackedInt32Array([star])
		return "start"
	var line := between(at, star)
	if line < 0:
		return "none"
	if has(line):
		return "twice"
	walked |= 1 << line
	at = star
	path.append(star)
	return "line"


func whole() -> bool:
	return walked == (1 << lines.size()) - 1


## No way on from here, and the figure not finished.
func stuck() -> bool:
	if at < 0 or whole():
		return false
	for i in lines.size():
		if not has(i) and (lines[i][0] == at or lines[i][1] == at):
			return false
	return true


## How many lines meet at a star.
func meet(star: int) -> int:
	var n := 0
	for q: Array in lines:
		if q[0] == star or q[1] == star:
			n += 1
	return n


## The stars one can begin at, a bit each.
func heads() -> int:
	var bits := 0
	for i in stars.size():
		if meet(i) % 2 == 1:
			bits |= 1 << i
	return bits if bits != 0 else (1 << stars.size()) - 1


## A way that finishes the figure from a star (for the tests, and for whoever wants to be shown): the stars in order.
static func solve(figure: int, from: int) -> PackedInt32Array:
	var left: Array = (FIGURES[figure].lines as Array).duplicate()
	var way: Array[int] = [from]
	var out := PackedInt32Array()
	while not way.is_empty():
		var here: int = way[-1]
		var next := -1
		for i in left.size():
			if left[i][0] == here or left[i][1] == here:
				next = left[i][1] if left[i][0] == here else left[i][0]
				left.remove_at(i)
				break
		if next >= 0:
			way.append(next)
		else:
			out.append(way.pop_back())
	out.reverse()
	return out
