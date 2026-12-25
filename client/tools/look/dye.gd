extends SceneTree
## Her travelling clothes' two cloth sheets in the colours of the game's own paintings (ui_outfit_elaina.webp): reads the sheets the
## model carries, keeps what is folds in them (the weave is smoothed away) and dyes every patch anew between a colour for its folds
## and one for its crests. Writes render/tex/traveller_silks.webp and render/tex/witch_hat.webp, which systems/look/look.gd puts in
## the place of the model's own (SHEETS).
##   tools/godot.sh --headless --path . -s res://tools/look/dye.gd

const MODEL := "res://assets/web/models/journey/elaina.glb"
const Hat := preload("res://actors/hat_fit.gd")
## sheet -> [material, file, how fine its folds are across and along (parts of a patch's pixels), [[x0, y0, x1, y1 (of the sheet,
## 0..1), colour in the folds, on the crests, how much of the weave stays], …]]
const SHEETS := {
	"silks": ["cloth_traveller_wool", "res://render/tex/traveller_silks.webp", Vector2(8, 60), [
		[0.0835, 0.0, 0.495, 0.4, "#402841", "#563d57", 0.06],               # the coat, its sleeves
		[0.495, 0.0, 0.7475, 0.332, "#402841", "#563d57", 0.06],
		[0.0835, 0.4, 0.495, 0.6825, "#452c44", "#684164", 0.08],            # the skirt's pleats
		[0.35, 0.6825, 0.495, 1.0, "#d3a3bd", "#f6d2d9", 0.08],              # linings, turned cuffs: a warm rose
		[0.495, 0.561, 1.0, 0.869, "#c790af", "#f5d0d8", 0.08],
		[0.495, 0.869, 1.0, 1.0, "#e2c4c4", "#fff0e6", 0.35],                # the ruffle
		[0.0, 0.0, 0.0835, 0.0625, "#402841", "#563d57", 0.0],               # the strip of plain swatches: coat, skirt, waistband, …
		[0.0, 0.0625, 0.0835, 0.125, "#452c44", "#684164", 0.0],
		[0.0, 0.125, 0.0835, 0.1875, "#3f2841", "#5a3d58", 0.0],
		[0.0, 0.1875, 0.0835, 0.25, "#cd9cb4", "#f5d0d8", 0.0],
		[0.0, 0.25, 0.0835, 0.3125, "#c9809f", "#eeb0c4", 0.0],
		[0.0, 0.3125, 0.0835, 0.375, "#74466c", "#a87498", 0.0],
		[0.0, 0.375, 0.0835, 0.4375, "#b89a8b", "#fbf4e6", 0.0],             # linen
	]],
	"hat": ["cloth_witch_hat", "res://render/tex/witch_hat.webp", Vector2(34, 12), [
		[0.0, 0.0, 1.0, 0.125, "#3b293e", "#594059", 0.06],                  # crown and the brim's upper side
		[0.0, 0.25, 1.0, 0.375, "#3f2e48", "#44334d", 0.06],
		[0.0, 0.375, 1.0, 0.5, "#eeb0c8", "#f4b9ce", 0.95],                  # the bands
		[0.0, 0.5, 1.0, 0.625, "#f4b6cc", "#f8c2d3", 0.40],
	]],
}


func _initialize() -> void:
	var root := (load(MODEL) as PackedScene).instantiate()
	for name: String in SHEETS:
		var row: Array = SHEETS[name]
		var img := _sheet(root, row[0])
		if img == null:
			push_error("no sheet on " + str(row[0]))
			continue
		img.convert(Image.FORMAT_RGB8)
		var w := img.get_width()
		var h := img.get_height()
		for p: Array in row[3]:
			var r := Rect2i(roundi(p[0] * w), roundi(p[1] * h), 0, 0)
			r.end = Vector2i(roundi(p[2] * w), roundi(p[3] * h))
			_dye(img, r, Color.html(p[4]), Color.html(p[5]), p[6], row[2])
		if name == "hat":
			_under(img, Color.html("#5c4053"), Color.html("#a87388"))
			_crown(img, Color.html("#332337"), Color.html("#5c435d"))
		img.save_webp(row[1], true, 0.94)
		print("[dye] %s %d x %d, %d KB" % [row[1], w, h, FileAccess.open(row[1], FileAccess.READ).get_length() / 1024])
	root.free()
	quit()


## The brim's underside, from the hair out to the rim: a dull old rose, darker and greyer towards the head, where the crown shades it.
func _under(img: Image, shade: Color, light: Color) -> void:
	var w := img.get_width()
	var top := img.get_height() / 8
	var a := shade.srgb_to_linear()
	var b := light.srgb_to_linear()
	for y in range(top, 2 * top):
		var t := (y - top + 0.5) / top
		for x in w:
			var turn := TAU * (x + 0.5) / w
			var line := 0.75 + 0.03 * sin(turn - 0.35) + 0.03 * sin(2.0 * turn + 1.1)      # (hair and crown cover what lies under 0.5)
			img.set_pixel(x, y, a.lerp(b, smoothstep(line - 0.14, line + 0.10, t)).linear_to_srgb())


## The crown of her hat gets a patch of its own in the sheet's lowest quarter (hat_fit.gd CROWN_V): felt with a few large values,
## dark in the creases it is folded along, light on the rolls beside them and dim above the bands.
func _crown(img: Image, fold: Color, crest: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var a := fold.srgb_to_linear()
	var b := crest.srgb_to_linear()
	for y in range(h * 3 / 4, h):
		var row := inverse_lerp(Hat.CROWN_V.x, Hat.CROWN_V.y, (y + 0.5) / h) * (Hat.ROWS - 1)
		for x in w:
			var deg := (x + 0.5) / w * 360.0
			var v := 0.60 + 0.10 * sin(deg_to_rad(2.0 * deg + 14.0 * row) + 0.7) + 0.06 * sin(deg_to_rad(5.0 * deg - 9.0 * row))
			v += Hat.crease(deg, row) * 95.0
			v -= 0.30 * smoothstep(11.0, 7.5, row)
			img.set_pixel(x, y, a.lerp(b, clampf(v, 0.0, 1.0)).linear_to_srgb())


func _sheet(root: Node, material: String) -> Image:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m and m.resource_name == material and m.albedo_texture:
				var img := m.albedo_texture.get_image()
				if img.is_compressed():
					img.decompress()
				return img
	return null


func _dye(img: Image, r: Rect2i, fold: Color, crest: Color, weave: float, fine: Vector2) -> void:
	# the folds alone: this patch without its weave (its neighbours are other cloths, so it is cut out first)
	var soft := img.get_region(r)
	soft.convert(Image.FORMAT_RGBF)
	soft.resize(maxi(2, int(r.size.x / fine.x)), maxi(2, int(r.size.y / fine.y)), Image.INTERPOLATE_LANCZOS)
	soft.resize(r.size.x, r.size.y, Image.INTERPOLATE_CUBIC)
	# how dark and how light the patch's folds are (5th and 95th of a hundred samples)
	var l := PackedFloat32Array()
	for i in 400:
		l.append(soft.get_pixel((i * 7919) % r.size.x, (i * 104729) % r.size.y).get_luminance())
	l.sort()
	var lo := l[20]
	var hi := maxf(l[379], lo + 0.03)            # (a patch without folds stays even)
	var a := fold.srgb_to_linear()
	var b := crest.srgb_to_linear()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var s := soft.get_pixel(x - r.position.x, y - r.position.y).get_luminance()
			var c := a.lerp(b, pow(clampf((s - lo) / (hi - lo), 0.0, 1.0), 0.7))   # broad lit crests, narrow folds
			c *= 1.0 + weave * clampf(img.get_pixel(x, y).get_luminance() / maxf(s, 0.02) - 1.0, -0.5, 0.5)
			img.set_pixel(x, y, c.linear_to_srgb())
