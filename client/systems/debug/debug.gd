extends Node
## Debug / harness system: headless test hooks and the off-screen capture (`-- --offscreen --shot=name --shot-frames=N`).
## Always last in systems.json once real systems exist.
##
## Off-screen runs park a 1x1 window off the screen (core/game.gd _go_offscreen). macOS then marks it occluded and
## Godot stops drawing after a few frames while process frames go on. So in off-screen mode this system forces a draw on
## every process frame the window cannot draw itself; animation, particles and captures then advance as in a real run.

var _frames := 0
var _offscreen := false
var drawn := 0          # frames drawn (normal + forced), for tests


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # draws and captures the pages of a paused game too
	_offscreen = G.params.has("offscreen")
	RenderingServer.frame_post_draw.connect(func(): drawn += 1)
	print("[debug] client %s, quality %s, systems ready%s" % [G.version, G.quality.get("name", "?"), " (off-screen)" if _offscreen else ""])


func _process(dt: float) -> void:
	if _offscreen and not DisplayServer.window_can_draw() and not G.params.has("take"):   # a take's rig draws itself
		RenderingServer.force_draw(false, dt)
	if not G.params.has("shot"):
		return
	_frames += 1
	if _frames == int(G.params.get("shot-frames", "30")):
		set_process(false)
		capture(G.params["shot"])
		get_tree().quit()


## Save the current frame (the root viewport, at the off-screen render size) to .tmp/shots/<name>.png. A draw is forced
## first, so the image is never stale, also when the parked window is occluded.
func capture(name: String) -> String:
	RenderingServer.force_draw(false, 0.0)
	var img := get_viewport().get_texture().get_image()
	if get_viewport().use_hdr_2d:
		img = _srgb8(img)   # an HDR 2D buffer holds linear colour; the screen blit converts, a read-back doesn't
	var dir := ProjectSettings.globalize_path("res://.tmp/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.png" % [dir, name]
	img.save_png(path)
	print("[debug] shot saved: %s (%dx%d, %d frames drawn)" % [path, img.get_width(), img.get_height(), drawn])
	return path


## Linear float image -> sRGB RGBA8 (Image.linear_to_srgb only takes 8-bit images). Capture-only, ~2 s at 1080p.
static func _srgb8(img: Image) -> Image:
	img.convert(Image.FORMAT_RGBAF)
	var f := img.get_data().to_float32_array()
	var lut := PackedByteArray()
	lut.resize(4097)
	for i in 4097:
		var l := i / 4096.0
		lut[i] = roundi(255.0 * (l * 12.92 if l <= 0.0031308 else 1.055 * pow(l, 1.0 / 2.4) - 0.055))
	var out := PackedByteArray()
	out.resize(f.size())
	for i in f.size():
		out[i] = roundi(clampf(f[i], 0.0, 1.0) * 255.0) if i % 4 == 3 else lut[int(clampf(f[i], 0.0, 1.0) * 4096.0)]
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, out)
