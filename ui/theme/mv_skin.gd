extends RefCounted
## Named surfaces of the grimoire look: each is the web CSS of that surface (`src/ui/*.js`) translated to the box
## shader's parameters (ui/theme/mv_box.gdshader). Lengths in design units. `frame` adds the filigree border.
## Add a skin here rather than setting shader parameters by hand in a screen.

const T = preload("res://ui/theme/mv_tok.gd")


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
	# ---- parchment page (.mv-paper > .bg) ----
	S["paper"] = {
		"radius": Vector4(6, 6, 6, 6), "fill_kind": 1, "fill0": Color("#f8f2e4"), "fill1": Color("#ecdfc5"), "fill_angle": 180.0,
		"grain": "parch", "grain_mode": 1, "grain_px": 256.0,
		"glow_c": c(255, 253, 246, 0.75), "glow_center": Vector2(0.5, 0.42), "glow_size": Vector2(0.85, 0.75), "glow_end": 0.7,
		"ring_a": Vector2(0, 1), "ring_a_c": c(122, 92, 46, 0.4), "inner": 34.0, "inner_c": c(160, 118, 62, 0.2),
		"sh_off": Vector2(0, 14), "sh_blur": 34.0, "sh_c": c(4, 6, 16, 0.42), "sh2_off": Vector2(0, 2), "sh2_blur": 6.0, "sh2_c": c(4, 6, 16, 0.25),
		"frame": "paper",
	}
	S["paper_flat"] = S["paper"].duplicate()
	S["paper_flat"]["frame"] = ""
	# ---- night cover (.mv-night > .bg): leather and glass, a few stars, light brass frame ----
	S["night"] = {
		"radius": Vector4(6, 6, 6, 6), "fill_kind": 1, "fill0": Color("#1a243f"), "fill1": Color("#10172b"), "fill2": Color("#0c1222"),
		"fill_mid": 0.62, "fill_angle": 180.0, "grain": "stars", "grain_mode": 2, "grain_px": 256.0,
		"glow_c": c(92, 116, 190, 0.3), "glow_center": Vector2(0.5, -0.1), "glow_size": Vector2(0.8, 0.6), "glow_end": 0.7,
		"ring_a": Vector2(0, 1), "ring_a_c": c(236, 217, 164, 0.3), "top_hi": 1.0, "top_hi_c": c(255, 255, 255, 0.08),
		"sh_off": Vector2(0, 18), "sh_blur": 44.0, "sh_c": c(2, 4, 12, 0.55), "sh2_off": Vector2(0, 2), "sh2_blur": 8.0, "sh2_c": c(2, 4, 12, 0.35),
		"frame": "night",
	}
	S["night_flat"] = S["night"].duplicate()
	S["night_flat"]["frame"] = ""
	# ---- glass chips (.hud-count, .hud-dango, .hud-hints .ride): a pill of night glass with a brass hairline ----
	S["glass_chip"] = {
		"radius": Vector4(14, 14, 14, 14), "fill_kind": 1, "fill0": c(28, 38, 68, 0.84), "fill1": c(12, 18, 36, 0.78),
		"ring_a": Vector2(0, 1), "ring_a_c": T.HAIR, "sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": c(0, 0, 0, 0.3),
	}
	S["glass_chip2"] = S["glass_chip"].duplicate()
	S["glass_chip2"]["ring_a_c"] = T.HAIR2
	# ---- parchment pill (.hud-prompt) ----
	S["parch_pill"] = {
		"radius": Vector4(22, 22, 22, 22), "fill_kind": 1, "fill0": c(250, 245, 233, 0.96), "fill1": c(236, 224, 198, 0.94),
		"ring_a": Vector2(0, 1), "ring_a_c": c(122, 92, 46, 0.5), "ring_b": Vector2(1, 3), "ring_b_c": c(250, 245, 233, 0.6),
		"ring_c": Vector2(4, 1), "ring_c_c": c(148, 113, 47, 0.22), "sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": c(4, 6, 16, 0.35),
	}
	# ---- objective card (.hud-tracker): inked parchment, wine edge ----
	S["tracker"] = {
		"radius": Vector4(4, 10, 10, 4), "fill_kind": 1, "fill0": c(250, 245, 233, 0.94), "fill1": c(236, 224, 198, 0.92),
		"ring_a": Vector2(0, 1), "ring_a_c": c(122, 92, 46, 0.45), "ring_b": Vector2(4, 1), "ring_b_c": c(148, 113, 47, 0.28),
		"bar_left": 3.0, "bar_left_c": T.WINE, "sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": c(4, 6, 16, 0.35),
	}
	# ---- toast slip (.mv-toast) and the coach card (.mv-coach .card) ----
	S["slip"] = {
		"radius": Vector4(4, 18, 18, 4), "fill_kind": 1, "fill0": c(250, 245, 233, 0.97), "fill1": c(238, 227, 203, 0.93), "fill_angle": 90.0,
		"ring_a": Vector2(0, 1), "ring_a_c": c(122, 92, 46, 0.45), "bar_left": 3.0, "bar_left_c": T.WINE,
		"sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": c(4, 6, 16, 0.32),
	}
	# ---- key caps (.keycap): night glass; on parchment ivory with an ink rim ----
	S["keycap"] = {
		"radius": Vector4(5, 5, 5, 5), "fill_kind": 1, "fill0": c(44, 58, 96, 0.94), "fill1": c(16, 22, 42, 0.94),
		"ring_a": Vector2(0, 1), "ring_a_c": T.HAIR2, "top_hi": 1.0, "top_hi_c": c(255, 255, 255, 0.14),
		"sh_off": Vector2(0, 2), "sh_blur": 4.0, "sh_c": c(0, 0, 0, 0.35),
	}
	S["keycap_paper"] = {
		"radius": Vector4(5, 5, 5, 5), "fill_kind": 1, "fill0": Color("#fffaf0"), "fill1": Color("#efe3c9"),
		"ring_a": Vector2(0, 1), "ring_a_c": c(110, 84, 44, 0.42), "sh_off": Vector2(0, 1.5), "sh_blur": 0.6, "sh_c": c(110, 84, 44, 0.3),
	}
	# ---- night medallion key (.hud-prompt .keycap, .hud-struggle .keycap) ----
	S["medal_key"] = {
		"radius": Vector4(16, 16, 16, 16), "fill_kind": 2, "fill0": Color("#34477c"), "fill1": Color("#121a33"), "fill_mid": 0.75, "fill2": Color("#121a33"),
		"rad_center": Vector2(0.5, 0.34), "rad_size": Vector2(0.84, 0.84),
		"out_a": Vector2(0, 1.2), "out_a_c": T.BRASS, "sh_off": Vector2(0, 2), "sh_blur": 4.0, "sh_c": c(0, 0, 0, 0.3),
	}
	# ---- glass coin (.hud-pin .disc, .hud-compass .mk): the rim colour is set per marker (out_a_c) ----
	S["coin"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#2a3a64"), "fill1": Color("#0d1328"), "fill_mid": 0.75, "fill2": Color("#0d1328"),
		"rad_center": Vector2(0.5, 0.34), "rad_size": Vector2(0.84, 0.84),
		"out_a": Vector2(0, 1.5), "out_a_c": Color("#f3e9d4"), "sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": c(0, 0, 0, 0.5),
	}
	# ---- name plate (.dlg-name) ----
	S["plate"] = {
		"radius": Vector4(3, 3, 3, 3), "fill_kind": 1, "fill0": Color("#26355e"), "fill1": Color("#121a31"),
		"ring_a": Vector2(0, 1), "ring_a_c": T.HAIR2, "top_hi": 1.0, "top_hi_c": c(255, 255, 255, 0.1),
		"sh_off": Vector2(0, 4), "sh_blur": 10.0, "sh_c": c(0, 0, 0, 0.3),
	}
	# ---- portrait cameo (.dlg-port): an arch of night sky in a brass, cream and ink rim ----
	S["cameo"] = {
		"radius": Vector4(61, 61, 6, 6), "fill_kind": 2, "fill0": Color("#3a4f88"), "fill1": Color("#141c37"), "fill2": Color("#0c1224"),
		"fill_mid": 0.72, "rad_center": Vector2(0.5, 0.34), "rad_size": Vector2(0.8, 0.7),
		"grain": "stars", "grain_mode": 2, "grain_px": 256.0, "grain_alpha": 0.9,
		"out_a": Vector2(0, 1.5), "out_a_c": T.BRASS, "out_b": Vector2(1.5, 3.5), "out_b_c": Color("#f7f0e2"),
		"out_c": Vector2(5, 1), "out_c_c": c(122, 92, 46, 0.45), "sh_off": Vector2(0, 6), "sh_blur": 14.0, "sh_c": c(0, 0, 0, 0.35),
	}
	# ---- dialogue choice pill (.dlg-ch) and its selected state ----
	S["choice"] = {
		"radius": Vector4(22, 6, 6, 22), "fill_kind": 1, "fill0": c(30, 40, 74, 0.95), "fill1": c(14, 20, 38, 0.9), "fill_angle": 90.0,
		"ring_a": Vector2(0, 1), "ring_a_c": T.HAIR, "sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": c(0, 0, 0, 0.35),
	}
	S["choice_sel"] = {
		"radius": Vector4(22, 6, 6, 22), "fill_kind": 1, "fill0": c(52, 68, 114, 0.97), "fill1": c(22, 30, 56, 0.92), "fill_angle": 90.0,
		"ring_a": Vector2(0, 1.2), "ring_a_c": T.BRASS2, "sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": c(0, 0, 0, 0.35),
		"sh2_off": Vector2.ZERO, "sh2_blur": 18.0, "sh2_c": c(236, 217, 164, 0.4),
	}
	# ---- spell medallion (.hud-sp.main) and the vitals orb (.hud-orb) ----
	S["medallion"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#33477a"), "fill1": Color("#151d38"), "fill2": Color("#0a0f20"),
		"fill_mid": 0.58, "rad_center": Vector2(0.5, 0.3), "rad_size": Vector2(0.86, 0.86),
		"ring_a": Vector2(0, 1.5), "ring_a_c": c(236, 217, 164, 0.6), "ring_b": Vector2(1.5, 4.5), "ring_b_c": c(10, 15, 32, 0.55),
		"ring_c": Vector2(6, 1), "ring_c_c": c(236, 217, 164, 0.25), "sh_off": Vector2(0, 4), "sh_blur": 14.0, "sh_c": c(0, 0, 0, 0.45),
	}
	S["orb"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#304472"), "fill1": Color("#151d38"), "fill2": Color("#0a0f20"),
		"fill_mid": 0.6, "rad_center": Vector2(0.5, 0.32), "rad_size": Vector2(0.86, 0.86),
		"ring_a": Vector2(0, 1), "ring_a_c": c(236, 217, 164, 0.55), "inner": 10.0, "inner_c": c(0, 0, 0, 0.5),
	}
	# ---- wax seal (.seal) ----
	S["seal"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#c86373"), "fill1": T.WINE, "fill2": Color("#5a1d29"),
		"fill_mid": 0.5, "rad_center": Vector2(0.36, 0.3), "rad_size": Vector2(0.95, 0.95),
		"inner": 4.0, "inner_c": c(40, 6, 14, 0.4), "sh_off": Vector2(0, 2), "sh_blur": 4.0, "sh_c": c(50, 10, 18, 0.35),
	}
	# ---- bars: a dark rod with a brass hairline (.hud-boss .hud-bar) ----
	S["rod"] = {
		"radius": Vector4(0, 0, 0, 0), "fill_kind": 1, "fill0": c(6, 10, 24, 0.8), "fill1": c(6, 10, 24, 0.8),
		"out_a": Vector2(0, 1), "out_a_c": c(236, 217, 164, 0.72), "sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": c(0, 0, 0, 0.45),
	}
	# ---- a soft dark backing (title wash pieces, banners) ----
	S["wash"] = {"radius": Vector4.ZERO, "fill_kind": 1, "fill0": c(10, 16, 32, 0.72), "fill1": c(14, 22, 40, 0.0), "fill_angle": 90.0}
	# ---- settings slider track and knob ----
	S["track"] = {
		"radius": Vector4(2, 2, 2, 2), "fill_kind": 1, "fill0": c(42, 36, 30, 0.12), "fill1": c(42, 36, 30, 0.12),
		"ring_a": Vector2(0, 1), "ring_a_c": c(148, 113, 47, 0.25),
	}
	S["track_fill"] = {"radius": Vector4(2, 2, 2, 2), "fill_kind": 1, "fill0": T.BRASS3, "fill1": T.BRASS, "fill_angle": 90.0}
	S["knob"] = {
		"radius": Vector4(99, 99, 99, 99), "fill_kind": 2, "fill0": Color("#fff6d8"), "fill1": T.BRASS, "fill2": T.BRASS3, "fill_mid": 0.62,
		"rad_center": Vector2(0.4, 0.34), "rad_size": Vector2(0.8, 0.8),
		"out_a": Vector2(0, 1), "out_a_c": c(94, 72, 40, 0.5), "sh_off": Vector2(0, 2), "sh_blur": 4.0, "sh_c": c(0, 0, 0, 0.25),
	}
	# ---- option chip (.mv-set .opt.on) ----
	S["opt_on"] = {
		"radius": Vector4(12, 12, 12, 12), "fill_kind": 1, "fill0": c(148, 113, 47, 0.16), "fill1": c(148, 113, 47, 0.16),
		"ring_a": Vector2(0, 1), "ring_a_c": c(148, 113, 47, 0.55),
	}
	# ---- row highlight (.mv-set .row.sel, .btn.sel on parchment / night) ----
	S["row_sel"] = {"radius": Vector4(4, 4, 4, 4), "fill_kind": 1, "fill0": c(148, 113, 47, 0.12), "fill1": c(148, 113, 47, 0.12)}
	S["row_sel_night"] = {"radius": Vector4(4, 4, 4, 4), "fill_kind": 1, "fill0": c(236, 217, 164, 0.1), "fill1": c(236, 217, 164, 0.1)}
	# ---- status chip (.hud-vit .st): glass with a rim in the element colour (ring_a_c per use) ----
	S["status"] = {"radius": Vector4(11, 11, 11, 11), "fill_kind": 1, "fill0": T.GLASS2, "fill1": T.GLASS2, "ring_a": Vector2(0, 1), "ring_a_c": T.STAR}
