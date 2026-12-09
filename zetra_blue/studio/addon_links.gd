@tool
extends RefCounted
## Zetra's links to other add-ons you may have in the same project. Nothing here is required: each
## link only acts when that add-on's folder exists, and it only fixes what is broken, so you never
## have to switch the add-on on or repair its icons by hand.
##   controller_icons  its scripts need the "ControllerIcons" autoload; if the add-on is copied in but
##                     not switched on, Godot prints "Identifier ControllerIcons not declared".
##                     Zetra switches it on, which registers the autoload.
##   at-icons          its .svg files must be imported before Godot can load them; if they were not,
##                     Godot prints "Failed loading resource ...svg". Zetra asks Godot to import them.
##   zetra autoloads   UICraft, DialogCraft and QuestCraft add autoloads that point into res://uicraft/,
##                     res://dialogcraft/ and res://questcraft/. If that folder is gone, Godot prints
##                     "Failed loading resource ... File not found" on every run. Zetra removes only
##                     those entries, and only when their file is missing.


static func connect_all() -> void:
	_controller_icons()
	_at_icons()
	_dangling_autoloads()


## Folders whose autoloads Zetra tools write. Entries pointing into them with a missing file are removed.
const GENERATED_DIRS := ["res://uicraft/", "res://dialogcraft/", "res://questcraft/"]


static func _dangling_autoloads() -> void:
	var removed := PackedStringArray()
	for prop in ProjectSettings.get_property_list():
		var key := String(prop["name"])
		if not key.begins_with("autoload/"):
			continue
		var path := String(ProjectSettings.get_setting(key, "")).trim_prefix("*")
		for dir in GENERATED_DIRS:
			if path.begins_with(dir) and not FileAccess.file_exists(path):
				removed.append(key.trim_prefix("autoload/"))
				ProjectSettings.set_setting(key, null)
	if removed.is_empty():
		return
	ProjectSettings.save()
	print("Zetra: removed autoload(s) whose file is missing: %s" % ", ".join(removed))


static func _controller_icons() -> void:
	if not FileAccess.file_exists("res://addons/controller_icons/plugin.cfg"):
		return
	if not FileAccess.file_exists("res://addons/controller_icons/ControllerIcons.gd"):
		return
	if not EditorInterface.is_plugin_enabled("controller_icons"):
		EditorInterface.set_plugin_enabled("controller_icons", true)


static func _svgs(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "svg":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			_svgs(dir.path_join(d), out)


static func _at_icons() -> void:
	var root := "res://addons/at-icons"
	if not DirAccess.dir_exists_absolute(root) or Engine.has_meta("zetra_at_icons_checked"):
		return
	Engine.set_meta("zetra_at_icons_checked", true)
	var all := PackedStringArray()
	_svgs(root, all)
	if all.is_empty():
		return
	# A quick check on a few files; only when one is not loadable do we ask Godot to import them.
	var broken := false
	for i in mini(3, all.size()):
		if not ResourceLoader.exists(all[i]) or not FileAccess.file_exists(all[i] + ".import"):
			broken = true
	if not broken:
		return
	var missing := PackedStringArray()
	for p in all:
		if not FileAccess.file_exists(p + ".import") or not ResourceLoader.exists(p):
			missing.append(p)
	if missing.is_empty():
		return
	var fs := EditorInterface.get_resource_filesystem()
	if fs == null:
		return
	if fs.is_scanning():
		await fs.filesystem_changed
	fs.reimport_files(missing)
	print("[Zetra Blue] Imported %d icon file(s) from addons/at-icons." % missing.size())
