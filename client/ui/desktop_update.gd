extends RefCounted
## Only the packaged launcher sets this folder. The browser and editor have no update channel.
## Keep this small handoff independent of the save schema and of the game installation.

static func home() -> String:
	if OS.has_feature("web"):
		return ""
	var dir := OS.get_environment("MAJO_UPDATE_HOME").replace("\\", "/")
	return dir if dir.is_absolute_path() and dir.ends_with("/MajoJourney/desktop-v1") else ""


static func enabled() -> bool:
	return home() != "" and not FileAccess.file_exists(home().path_join("disabled"))


static func set_enabled(on: bool) -> void:
	if home() == "" or enabled() == on:
		return
	var path := home().path_join("disabled")
	if on:
		DirAccess.remove_absolute(path)
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.close()


static func ready() -> void:
	if home() == "":
		return
	var file := FileAccess.open(home().path_join("started"), FileAccess.WRITE)
	if file:
		file.store_string("ready")
		file.close()


static func status() -> String:
	if home() == "":
		return ""
	if not enabled():
		return G.t("client.update.disabled")
	var file := FileAccess.open(home().path_join("status"), FileAccess.READ)
	if not file:
		return ""
	var fields := file.get_line().split(" ", false, 1)
	if fields.is_empty():
		return ""
	if fields[0] == "downloading" and fields.size() == 2:
		return G.t("client.update.downloading", {"pct": clampi(fields[1].to_int(), 0, 100)})
	if fields[0] in ["checking", "current", "ready", "offline", "rejected", "retry", "fallback"]:
		return G.t("client.update." + fields[0])
	return ""
