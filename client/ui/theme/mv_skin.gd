extends RefCounted
## Named sheets of the sketchbook (docs/systems/ui.md "Sketchbook"): parameters of the box shader
## (ui/theme/mv_box.gdshader). Lengths in design units. Two families: PAPER, written on in sepia ink, and WASH, indigo
## watercolour with pale lines and letters. Add a skin here rather than setting shader parameters by hand in a screen.

const T = preload("res://ui/theme/mv_tok.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")


static func c(r: int, g: int, b: int, a: float = 1.0) -> Color:
	return Color(r / 255.0, g / 255.0, b / 255.0, a)


static var _skins: Dictionary = {}


static func get_skin(name: String) -> Dictionary:
	if _skins.is_empty():
		_build()
	return _skins.get(name, {})


static func names() -> Array:
	if _skins.is_empty():
		_build()
	return _skins.keys()


static func _build() -> void:
	var S := _skins
	var pale := c(250, 236, 204, 0.5)           # a pale line on a wash
	# ---- a page (.mv-paper > .bg): cut by hand, stained at the rim, a frame ruled with the pen ----
	S["paper"] = {
		"radius": Vector4(5, 7, 4, 6), "fill_kind": 1, "fill0": Color("#fcf5e6"), "fill1": Color("#f3e6cb"), "fill_angle": 170.0,
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 1.0,
		"inner": 46.0, "inner_c": c(176, 122, 62, 0.20), "ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.42),
		"rule": Vector4(9.0, 1.05, 7.0, 3.6), "rule_c": c(110, 72, 44, 0.60),
		"sh_off": Vector2(0, 10), "sh_blur": 30.0, "sh_c": c(28, 16, 22, 0.38), "sh2_off": Vector2(1, 2), "sh2_blur": 4.0, "sh2_c": c(28, 16, 22, 0.28),
	}
	S["paper_flat"] = S["paper"].duplicate()
	S["paper_flat"].erase("rule")
	# a torn-off strip: both short ends ragged
	S["strip"] = {
		"radius": Vector4(2, 2, 2, 2), "fill_kind": 1, "fill0": c(252, 245, 230, 0.97), "fill1": c(243, 231, 205, 0.96),
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.8, "torn": Vector4(4.5, 0, 4.5, 0),
		"inner": 10.0, "inner_c": c(176, 122, 62, 0.16), "ring_a": Vector2(0, 0.8), "ring_a_c": c(120, 82, 48, 0.34),
		"sh_off": Vector2(0.5, 2.5), "sh_blur": 7.0, "sh_c": c(28, 16, 22, 0.36),
	}
	# a scrap: every side torn
	S["scrap"] = S["strip"].duplicate()
	S["scrap"].merge({"torn": Vector4(3.0, 3.0, 3.0, 3.4), "inner": 16.0, "sh_off": Vector2(0.5, 4), "sh_blur": 11.0}, true)
	# ---- the cover (.mv-night > .bg): an indigo wash with gouache stars and a pale ruled frame ----
	S["night"] = {
		"radius": Vector4(7, 7, 7, 7), "fill_kind": 1, "fill0": Color("#465b8a"), "fill1": Color("#33446f"), "fill2": Color("#28355a"),
		"fill_mid": 0.55, "fill_angle": 170.0, "grain": "stars", "grain_mode": 2, "grain_px": 256.0, "edge": 1.1, "wash": 0.85, "wash_rim": 16.0,
		"rule": Vector4(7.0, 1.0, 6.0, 3.4), "rule_c": pale,
		"sh_off": Vector2(0, 14), "sh_blur": 38.0, "sh_c": c(18, 12, 26, 0.5), "sh2_off": Vector2(0, 2), "sh2_blur": 7.0, "sh2_c": c(18, 12, 26, 0.34),
	}
	S["night_flat"] = S["night"].duplicate()
	S["night_flat"].erase("rule")
	# the cover of the sketchbook: a painted night sky
	S["cover"] = S["night_flat"].duplicate()
	S["cover"].merge({"pic": MvArt.painting("cover"), "fill0": Color("#3a4d86"), "fill1": Color("#33477f"), "fill2": Color("#2f4176"), "wash": 0.35, "edge": 1.4}, true)
	# an index tab stuck to the page
	S["tab"] = {
		"radius": Vector4(9, 10, 3, 3), "fill_kind": 1, "fill0": Color("#fdf6e6"), "fill1": Color("#f3e5c8"),
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(0, 0, 0, 2.2), "hand": 0.6,
		"ring_a": Vector2(0, 1.0), "ring_a_c": c(120, 82, 48, 0.5), "sh_off": Vector2(0.5, 3), "sh_blur": 9.0, "sh_c": c(18, 12, 26, 0.42),
	}
	# ---- small chips over the picture (.hud-count, .hud-dango): a scrap of paper ----
	S["glass_chip"] = {
		"radius": Vector4(4, 5, 4, 6), "fill_kind": 1, "fill0": c(252, 245, 230, 0.95), "fill1": c(243, 231, 205, 0.93),
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(0, 0, 3.2, 0),
		"ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.4), "sh_off": Vector2(0.5, 2), "sh_blur": 6.0, "sh_c": c(28, 16, 22, 0.34),
	}
	S["glass_chip2"] = S["glass_chip"].duplicate()
	S["glass_chip2"]["ring_a_c"] = c(120, 82, 48, 0.6)
	# ---- the prompt (.hud-prompt): a strip of paper with a pen line round it ----
	S["parch_pill"] = {
		"radius": Vector4(7, 9, 7, 8), "fill_kind": 1, "fill0": c(253, 247, 234, 0.98), "fill1": c(244, 232, 207, 0.97),
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(0, 0, 4.0, 0), "hand": 0.8,
		"ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.4), "ring_b": Vector2(3.2, 1.0), "ring_b_c": c(110, 72, 44, 0.42),
		"sh_off": Vector2(0.5, 4), "sh_blur": 12.0, "sh_c": c(28, 16, 22, 0.38),
	}
	# ---- objective card (.hud-tracker): a page torn from the notebook ----
	S["tracker"] = {
		"radius": Vector4(3, 5, 4, 5), "fill_kind": 1, "fill0": c(252, 245, 230, 0.96), "fill1": c(243, 231, 205, 0.94),
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(4.0, 0, 0, 0),
		"inner": 16.0, "inner_c": c(176, 122, 62, 0.14), "ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.38),
		"sh_off": Vector2(1, 4), "sh_blur": 12.0, "sh_c": c(28, 16, 22, 0.38),
	}
	# ---- toast slip (.mv-toast) and the coach card (.mv-coach .card) ----
	S["slip"] = {
		"radius": Vector4(3, 5, 6, 4), "fill_kind": 1, "fill0": c(252, 245, 230, 0.97), "fill1": c(243, 231, 205, 0.95), "fill_angle": 100.0,
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(0, 0, 5.0, 0),
		"ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.36), "bar_left": 3.0, "bar_left_c": T.WINE,
		"sh_off": Vector2(0.5, 3), "sh_blur": 10.0, "sh_c": c(28, 16, 22, 0.36),
	}
	# ---- key caps (.keycap): a small wash; on paper a box drawn with the pen ----
	S["keycap"] = {
		"radius": Vector4(5, 5, 5, 5), "fill_kind": 1, "fill0": c(78, 100, 150, 0.96), "fill1": c(48, 63, 104, 0.96), "wash": 0.7, "wash_rim": 4.0, "edge": 0.5,
		"hand": 0.4, "ring_a": Vector2(0, 1), "ring_a_c": T.HAIR2, "sh_off": Vector2(0, 1.5), "sh_blur": 3.0, "sh_c": c(18, 12, 26, 0.34),
	}
	S["keycap_paper"] = {
		"radius": Vector4(5, 4, 5, 4), "fill_kind": 1, "fill0": Color("#fffbf1"), "fill1": Color("#f6ead1"), "edge": 0.5, "hand": 0.5,
		"ring_a": Vector2(0, 1.1), "ring_a_c": c(96, 62, 40, 0.72), "sh_off": Vector2(0.6, 1.4), "sh_blur": 0.8, "sh_c": c(96, 62, 40, 0.34),
	}
	# ---- the round key of a prompt (.hud-prompt .keycap, .hud-struggle .keycap): a dab of indigo ----
	S["medal_key"] = {
		"radius": Vector4(16, 16, 16, 16), "fill_kind": 2, "fill0": Color("#5c74ab"), "fill1": Color("#3a4c7c"), "fill_mid": 0.7, "fill2": Color("#33426d"),
		"rad_center": Vector2(0.42, 0.36), "rad_size": Vector2(0.84, 0.84), "wash": 0.9, "wash_rim": 5.0, "edge": 0.9,
		"sh_off": Vector2(0, 1), "sh_blur": 3.0, "sh_c": c(18, 12, 26, 0.22),
	}
	# ---- round marks (.hud-pin .disc, .hud-compass .mk): paper cut round, the rim colour set per marker (out_a_c) ----
	S["coin"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#fdf7e9"), "fill1": Color("#f1e3c6"), "fill_mid": 0.8, "fill2": Color("#ead9b8"),
		"rad_center": Vector2(0.45, 0.4), "rad_size": Vector2(0.84, 0.84), "edge": 0.6, "hand": 0.5,
		"ring_a": Vector2(2.0, 0.9), "ring_a_c": c(96, 62, 40, 0.45),
		"out_a": Vector2(0, 1.6), "out_a_c": Color("#64493a"), "sh_off": Vector2(0, 1.5), "sh_blur": 5.0, "sh_c": c(28, 16, 22, 0.42),
	}
	# ---- name plate (.dlg-name): a brush of indigo with the name in it ----
	S["plate"] = {
		"radius": Vector4(5, 9, 4, 10), "fill_kind": 1, "fill0": Color("#50679b"), "fill1": Color("#33446f"), "fill_angle": 120.0,
		"wash": 1.0, "wash_rim": 8.0, "edge": 1.6, "sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": c(18, 12, 26, 0.26),
	}
	# ---- portrait (.dlg-port): a small painting pasted in, a white rim of paper round it ----
	S["cameo"] = {
		"radius": Vector4(9, 7, 8, 7), "fill_kind": 2, "fill0": Color("#8fa6cc"), "fill1": Color("#5670a4"), "fill2": Color("#3f5385"),
		"fill_mid": 0.66, "rad_center": Vector2(0.5, 0.38), "rad_size": Vector2(0.86, 0.8), "wash": 0.9, "wash_rim": 14.0, "edge": 0.8,
		"out_a": Vector2(0, 5.0), "out_a_c": Color("#fdf7ea"), "out_b": Vector2(5.0, 0.9), "out_b_c": c(120, 82, 48, 0.42),
		"sh_off": Vector2(1, 5), "sh_blur": 12.0, "sh_c": c(28, 16, 22, 0.42),
	}
	# ---- an answer in a talk (.dlg-ch) and the one the pen points at ----
	S["choice"] = {
		"radius": Vector4(4, 6, 5, 4), "fill_kind": 1, "fill0": c(252, 245, 230, 0.95), "fill1": c(243, 231, 205, 0.93), "fill_angle": 100.0,
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(4.0, 0, 0, 0),
		"ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.36), "sh_off": Vector2(0.5, 3), "sh_blur": 10.0, "sh_c": c(28, 16, 22, 0.34),
	}
	S["choice_sel"] = S["choice"].duplicate()
	S["choice_sel"].merge({"fill0": Color("#fbe3a8"), "fill1": Color("#efc67c"), "wash": 0.55, "wash_rim": 9.0, "hand": 0.7,
		"ring_a": Vector2(0, 1.2), "ring_a_c": c(140, 60, 40, 0.62), "sh_blur": 14.0, "sh_c": c(28, 16, 22, 0.42)}, true)
	# ---- spell medallion (.hud-sp.main) and the vitals orb (.hud-orb): a round of paper with a pen ring ----
	S["medallion"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#fdf7e9"), "fill1": Color("#f4e7cb"), "fill2": Color("#e7d4b0"),
		"fill_mid": 0.7, "rad_center": Vector2(0.46, 0.4), "rad_size": Vector2(0.8, 0.8), "edge": 0.8, "hand": 0.9,
		"ring_a": Vector2(2.5, 1.3), "ring_a_c": c(80, 50, 34, 0.75), "ring_b": Vector2(5.6, 0.7), "ring_b_c": c(80, 50, 34, 0.42),
		"sh_off": Vector2(0.5, 3), "sh_blur": 11.0, "sh_c": c(28, 16, 22, 0.44),
	}
	S["orb"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#5b73a8"), "fill1": Color("#3a4b7b"), "fill2": Color("#2c3a62"),
		"fill_mid": 0.6, "rad_center": Vector2(0.5, 0.34), "rad_size": Vector2(0.86, 0.86), "wash": 0.9, "wash_rim": 7.0, "edge": 0.5,
	}
	# ---- wax seal (.seal) ----
	S["seal"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#cf5a5c"), "fill1": T.WINE, "fill2": Color("#6a1a24"),
		"fill_mid": 0.5, "rad_center": Vector2(0.36, 0.3), "rad_size": Vector2(0.95, 0.95), "edge": 1.3, "wash": 0.35, "wash_rim": 4.0,
		"inner": 3.0, "inner_c": c(50, 6, 14, 0.42), "sh_off": Vector2(0, 1.5), "sh_blur": 3.5, "sh_c": c(50, 10, 18, 0.36),
	}
	# ---- bars: a trough drawn with the pen (.hud-boss .hud-bar) ----
	S["rod"] = {
		"radius": Vector4(3, 3, 3, 3), "fill_kind": 1, "fill0": c(247, 236, 212, 0.9), "fill1": c(232, 215, 182, 0.9), "edge": 0.5, "hand": 0.5,
		"out_a": Vector2(0, 1.2), "out_a_c": c(72, 44, 30, 0.85), "sh_off": Vector2(0, 1.5), "sh_blur": 5.0, "sh_c": c(28, 16, 22, 0.42),
	}
	# ---- a soft backing (title wash pieces, banners) ----
	S["wash"] = {"radius": Vector4.ZERO, "fill_kind": 1, "fill0": c(34, 46, 82, 0.72), "fill1": c(44, 58, 98, 0.0), "fill_angle": 90.0, "wash": 0.8, "wash_rim": 2.0}
	# ---- settings slider: a pen line, the part to the left of the bead gone over with ochre ----
	S["track"] = {
		"radius": Vector4(2, 2, 2, 2), "fill_kind": 1, "fill0": c(51, 35, 27, 0.10), "fill1": c(51, 35, 27, 0.10), "hand": 0.4,
		"ring_a": Vector2(0, 0.9), "ring_a_c": c(96, 62, 40, 0.46),
	}
	S["track_fill"] = {"radius": Vector4(2, 2, 2, 2), "fill_kind": 1, "fill0": Color("#b5772c"), "fill1": Color("#d29a45"), "fill_angle": 90.0, "wash": 0.8, "wash_rim": 2.0}
	S["knob"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#d8615c"), "fill1": T.WINE, "fill2": Color("#7d1c28"), "fill_mid": 0.6,
		"rad_center": Vector2(0.4, 0.34), "rad_size": Vector2(0.8, 0.8), "wash": 0.5, "wash_rim": 3.0, "edge": 0.4,
		"out_a": Vector2(0, 1.4), "out_a_c": Color("#fdf7ea"), "sh_off": Vector2(0, 1.5), "sh_blur": 3.5, "sh_c": c(28, 16, 22, 0.36),
	}
	# ---- option chip (.mv-set .opt.on) ----
	S["opt_on"] = {
		"radius": Vector4(9, 11, 8, 12), "fill_kind": 1, "fill0": c(226, 172, 84, 0.42), "fill1": c(208, 146, 62, 0.40), "wash": 1.0, "wash_rim": 5.0, "edge": 1.0,
	}
	# ---- row highlight (.mv-set .row.sel, .btn.sel on paper / on a wash) ----
	S["row_sel"] = {"radius": Vector4(5, 7, 6, 5), "fill_kind": 1, "fill0": c(226, 172, 84, 0.34), "fill1": c(226, 172, 84, 0.20), "fill_angle": 90.0, "wash": 1.0, "wash_rim": 6.0, "edge": 1.2}
	S["row_sel_night"] = {"radius": Vector4(5, 7, 6, 5), "fill_kind": 1, "fill0": c(246, 230, 194, 0.17), "fill1": c(246, 230, 194, 0.10), "fill_angle": 90.0, "wash": 0.8, "edge": 1.2}
	# ---- status chip (.hud-vit .st): paper with a rim in the element colour (ring_a_c per use) ----
	S["status"] = {"radius": Vector4(6, 8, 6, 8), "fill_kind": 1, "fill0": c(252, 245, 230, 0.95), "fill1": c(243, 231, 205, 0.93), "edge": 0.8, "hand": 0.4,
		"ring_a": Vector2(0, 1.2), "ring_a_c": T.INK2, "sh_off": Vector2(0.5, 1.5), "sh_blur": 4.0, "sh_c": c(28, 16, 22, 0.32)}
	# ---- an entry of the title: a strip cut at the left, torn off at the right ----
	S["entry"] = {
		"radius": Vector4(2, 3, 3, 2), "fill_kind": 1, "fill0": Color("#fdf6e6"), "fill1": Color("#f4e6ca"), "fill_angle": 100.0,
		"grain": "parch", "grain_mode": 1, "grain_px": 340.0, "edge": 0.9, "torn": Vector4(0, 0, 8.0, 0), "wash_rim": 9.0,
		"inner": 12.0, "inner_c": c(176, 122, 62, 0.14), "ring_a": Vector2(0, 0.9), "ring_a_c": c(120, 82, 48, 0.4),
		"sh_off": Vector2(1, 4), "sh_blur": 11.0, "sh_c": c(18, 12, 26, 0.42),
	}
	# ---- the page that fills the window while the game loads: its cut edge lies outside ----
	S["leaf"] = {
		"fill_kind": 2, "fill0": Color("#fdf7e9"), "fill1": Color("#f8edd6"), "fill2": Color("#ecdab6"), "fill_mid": 0.6,
		"rad_center": Vector2(0.5, 0.46), "rad_size": Vector2(0.78, 0.86), "grain": "parch", "grain_mode": 1, "grain_px": 340.0,
		"inner": 90.0, "inner_c": c(176, 122, 62, 0.26), "rule": Vector4(40.0, 1.3, 9.0, 4.4), "rule_c": c(110, 72, 44, 0.6),
	}
