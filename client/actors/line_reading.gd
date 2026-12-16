extends RefCounted
## Silent dialogue. A little coarticulation on the rig's own A/I/U/E/O
## shapes, independent of both typewriter speed and story timing.
const MOUTHS := ["a", "i", "u", "e", "o"]
const AMP := [0.54, 0.41, 0.38, 0.46, 0.49]
const REST := -1
const CLOSED := 8
static var _phones := {}

var weights := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _keys := PackedInt32Array()
var _length := PackedFloat32Array()
var _gain := PackedFloat32Array()
var _time := 0.0
var _index := 0
var _blink_at := -1
var breath := false


static func _load_phones() -> void:
	var table = JSON.parse_string(FileAccess.get_file_as_string("res://data/reading_zh.json"))
	if not table is Dictionary:
		_phones[""] = REST
		return
	for k in table:
		var id := MOUTHS.find(k.to_lower())
		if id < 0:
			continue
		var letters: String = table[k]
		for i in letters.length():
			_phones[letters[i]] = id + (CLOSED if k == k.to_upper() else 0)


func _init(line: String) -> void:
	if _phones.is_empty():
		_load_phones()
	# Hold for the cut. Ignore paired quotes and stage typography. Collapse
	# neighbouring punctuation so a written ellipsis is just one breath.
	var syllable := 0
	var pause := 0.065
	for j in line.length():
		var c := line[j]
		if "—…！？。!?.".contains(c):
			pause = maxf(pause, 0.285)
			continue
		if "，、：；,;:".contains(c):
			pause = maxf(pause, 0.163)
			continue
		if "「」『』《》“”‘’（）()【】〈〉\"'".contains(c):
			continue
		var code := c.unicode_at(0)
		var han := code >= 0x4e00 and code <= 0x9fff
		if not han and not (code >= 48 and code <= 57 or code >= 65 and code <= 90 or code >= 97 and code <= 122):
			pause = maxf(pause, 0.066)
			continue
		if pause > 0.0:
			if _blink_at < 0 and pause >= 0.16 and syllable >= 5:
				_blink_at = _keys.size()
			_add(REST, pause, 0.0)
			syllable = 0
			pause = 0.0
		var key: int = _phones.get(c, (code % 3) + 1)
		var first := syllable == 0
		var last := j == line.length() - 1 or "、，；：！。？…!,.?;:".contains(line[j + 1])
		var duration := (0.134 + float(code % 5) * 0.008) if han else 0.076
		var stress := 1.0 if first else 0.9 if last else 0.75 + 0.044 * float(syllable % 4)
		_add(key, duration + (0.037 if last else 0.0), stress)
		syllable += 1


func _add(key: int, duration: float, gain: float) -> void:
	_keys.append(key)
	_length.append(duration)
	_gain.append(gain)


## Return false to retire this track as soon as the last syllable closes.
## Compute from elapsed time so a 20 fps web frame and a 60 fps native
## frame agree at the same instant, even across a long hitch.
func advance(dt: float) -> bool:
	breath = false
	_time += maxf(0.0, dt)
	while _index < _keys.size() and _time >= _length[_index]:
		_time -= _length[_index]
		_index += 1
		breath = _index == _blink_at
	weights.fill(0.0)
	if _index >= _keys.size():
		return false
	var key := _keys[_index]
	if key == REST:
		return true
	var t := _time / _length[_index]
	var prev := _keys[_index - 1] if _index > 0 else REST
	var next := _keys[_index + 1] if _index + 1 < _keys.size() else REST
	var opening := 0.24 if key >= CLOSED else 0.0
	var start := 0.31 if prev >= 0 and key < CLOSED else 0.0
	var end := 0.31 if next >= 0 and next < CLOSED else 0.0
	var peak := opening + 0.37
	var gain := lerpf(start, _gain[_index], smoothstep(opening, peak, t))
	gain = lerpf(gain, end, smoothstep(maxf(0.56, peak), 1.0, t))
	var share := 0.5 * (1.0 - smoothstep(0.0, 0.31, t)) if start > 0.0 else 0.0
	if share > 0.0:
		weights[prev % CLOSED] = share * gain * AMP[prev % CLOSED]
	elif end > 0.0:
		share = 0.5 * smoothstep(0.69, 1.0, t)
		weights[next] = share * gain * AMP[next]
	weights[key % CLOSED] += (1.0 - share) * gain * AMP[key % CLOSED]
	return true
