extends Control
## Eight accents on a fine ruled line. The outside pair converges on
## the centre as a downbeat approaches. A filled pip means a tap.
const T := preload("res://ui/theme/mv_tok.gd")
const HK := preload("res://ui/screens/hud/hk.gd")
const INK := T.INK2
const PALE := T.INK3
const JADE := Color("2f7d63")
const WINE := T.WINE2

var phrase


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if phrase == null:
		return
	var centre := size * 0.5
	var gap := minf(18.5, (size.x - 39.0) / 8.0)
	var pulse: float = phrase.pulse()
	var diff := absf(phrase.phase() - 0.5) * 2.0
	var accent := JADE if diff > 0.56 else INK
	var axis := Vector2.RIGHT * (gap * 4.0 + 8.0)
	HK.flick(self, centre - axis, centre + axis, 1.7, PALE)
	for i in 8:
		var sign_x := -1 if i < 4 else 1
		var x := (i - 3.5) * gap + sign_x * 8.0
		var slot := centre + Vector2(x, 0)
		var lit: bool = i < phrase.n
		var c := JADE if phrase.mask & (1 << i) else WINE
		var beat := 1.0 - smoothstep(0.07, 0.34, phrase.hit_time) if i == phrase.n - 1 else 0.0
		draw_circle(slot, 3.4 + beat * 1.4, c if lit else Color("fffbf1"), true, -1, true)
		if not lit:
			draw_circle(slot, 3.27, PALE, false, 1.0, true)
		elif beat > 0.01:
			draw_circle(slot, 6.4 - beat, Color(c, beat), false, 0.9, true)
	var r := 4.6 + pulse * 1.9
	draw_circle(centre, 10.0 - diff * 3, Color(accent, 0.5 + 0.4 * pulse), false, 1.2, true)
	var diamond := PackedVector2Array([centre - Vector2(0, r), centre + Vector2(r * 0.73, 0),
		centre + Vector2(0, r), centre - Vector2(r * 0.73, 0)])
	draw_colored_polygon(diamond, accent)
