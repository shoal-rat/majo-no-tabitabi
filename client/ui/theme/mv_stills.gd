extends RefCounted
## The picture behind the title, the loading page and the gallery: captures of the game itself (tools/look/title.sh), one for
## each light of the day. The title shows the one of the hour at which her journey stands still; where none has begun, the
## valley at sunrise.

const DIR := "res://assets/title/"
const FIRST := "dawn"
## [until this hour, picture]
const DAY := [[4.8, "night"], [8.6, "dawn"], [16.6, "day"], [19.4, "dusk"], [24.0, "night"]]
const DRIFT := 0.028     # how much nearer the picture comes …
const DRIFT_S := 30.0    # … in this many seconds, and as slowly back


## The picture for a stored journey ({hour} of save_info(), systems/save/save.gd), or for none.
static func pick(info := {}) -> String:
	if not info.has("hour"):
		return FIRST
	var h := fposmod(float(info.hour), 24.0)
	for row in DAY:
		if h < row[0]:
			return row[1]
	return FIRST


static func texture(name := FIRST) -> Texture2D:
	var path := DIR + name + ".webp"
	return load(path) if ResourceLoader.exists(path) else null


## Its size on the screen after t seconds of drift.
static func drift(t: float) -> float:
	return 1.0 + DRIFT * (0.5 - 0.5 * cos(t * PI / DRIFT_S))
