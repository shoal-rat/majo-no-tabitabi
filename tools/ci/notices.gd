extends SceneTree
## Write the engine's licence and third-party notices, as compiled into this Godot build, to a text file:
##   godot --headless --path . -s res://tools/ci/notices.gd -- --out=<file>
## (Engine.get_license_text / get_copyright_info / get_license_info: the same data as Godot's COPYRIGHT.txt.)


func _initialize() -> void:
	var out := "notices.txt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var v := Engine.get_version_info()
	var s := "Godot Engine %s (godotengine.org)\n\n" % v.string
	s += Engine.get_license_text().strip_edges() + "\n\n"
	s += "=".repeat(100) + "\nThird-party components\n" + "=".repeat(100) + "\n\n"
	for c in Engine.get_copyright_info():
		s += "Component: %s\n" % c.name
		for p in c.parts:
			if p.files.size() > 0:
				s += "  Files: %s\n" % ", ".join(p.files)
			for cr in p.copyright:
				s += "  Copyright: %s\n" % cr
			s += "  License: %s\n" % p.license
		s += "\n"
	s += "=".repeat(100) + "\nLicence texts\n" + "=".repeat(100) + "\n\n"
	var lic := Engine.get_license_info()
	var names := lic.keys()
	names.sort()
	for n in names:
		s += "License: %s\n\n%s\n\n%s\n\n" % [n, str(lic[n]).strip_edges(), "-".repeat(100)]
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		printerr("cannot write " + out)
		quit(1)
		return
	f.store_string(s)
	f.close()
	print("notices: %s (%d components, %d licence texts)" % [out, Engine.get_copyright_info().size(), names.size()])
	quit(0)
