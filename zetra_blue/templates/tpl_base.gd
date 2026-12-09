@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Shared screen for the game templates (Zetra Green > Templates): MMO, RPG, Blockgame, 2D Pixel Art Game.
##
## A template is a small ready-to-run game. You pick a few options, press "Create template", and the
## game's scripts and scene are written into your project (default res://templates/<name>/). They are
## plain Godot files that need no addon, so you can edit, extend or ship them. "Play" runs the scene.
##
## Each template is a tiny script that extends this one and overrides _def():
##   id, title, icon, blurb, folder, root_type, options, files, project_settings, notes
## Game source lives in templates/files/<name>/*.tpl. {{KEY}} markers in them are replaced by your options.

const BASE := "res://addons/zetra_blue/templates/files/"
const Preview := preload("res://addons/zetra_blue/templates/tpl_preview.gd")

var _controls: Dictionary = {}   # option key -> Control
var _folder: LineEdit
var _overwrite: CheckBox
var _set_main: CheckBox
var _pixel_cb: CheckBox
var _status: Label


## Override in each template.
func _def() -> Dictionary:
	return {}


func _get_id() -> String:
	return String(_def().get("id", "template"))


func _get_title() -> String:
	return String(_def().get("title", "Template"))


func _get_icon_name() -> String:
	return String(_def().get("icon", "PackedScene"))


var _form_root: Control


func _register() -> void:
	_rebuild_form()


## Builds (or rebuilds, for the Template packs screen) the whole form from _def().
func _rebuild_form() -> void:
	if _form_root != null:
		_form_root.queue_free()
		_form_root = null
	_controls.clear()
	var d := _def()
	if d.is_empty():
		return
	var Look = load("res://addons/zetra_blue/studio/zb_look.gd")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_form_root = scroll
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 6)
	scroll.add_child(page)

	# Title bar, like ObCraft's docks
	var head_bar := PanelContainer.new()
	head_bar.add_theme_stylebox_override("panel", Look._box(Look.HEAD_BG, Look.EDGE, 1, 0, 10, 5))
	var head := Label.new()
	head.text = String(d.get("title", "Template"))
	head.add_theme_font_size_override("font_size", 15)
	head_bar.add_child(head)
	page.add_child(head_bar)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 6)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 6)
	columns.add_child(right)

	# Left: what it is + preview
	var about := VBoxContainer.new()
	about.add_theme_constant_override("separation", 8)
	var blurb := Label.new()
	blurb.text = String(d.get("blurb", ""))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.add_child(blurb)
	if String(d.get("preview", "")) != "":
		var pv := Preview.new()
		pv.kind = String(d["preview"])
		pv.custom_minimum_size = Vector2(0, 170)
		about.add_child(pv)
	left.add_child(Look.dock("Preview", about))

	var notes := String(d.get("notes", ""))
	if notes != "":
		var nl := Label.new()
		nl.text = notes
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.modulate = Color(1, 1, 1, 0.75)
		left.add_child(Look.dock("Notes", nl))

	# Right: settings
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(Look.dock("Settings", grid))

	for o in (d.get("options", []) as Array):
		var opt: Dictionary = o
		var key := String(opt["key"])
		var kind := String(opt.get("type", "string"))
		var tip := String(opt.get("tip", ""))
		var lab := Label.new()
		lab.text = String(opt.get("label", key))
		lab.tooltip_text = tip
		grid.add_child(lab)
		var ctl: Control
		match kind:
			"int", "float":
				var sp := SpinBox.new()
				sp.min_value = float(opt.get("min", 0))
				sp.max_value = float(opt.get("max", 100))
				sp.step = float(opt.get("step", 1 if kind == "int" else 0.1))
				sp.value = float(opt.get("default", 0))
				sp.custom_minimum_size = Vector2(140, 0)
				ctl = sp
			"bool":
				var cb := CheckBox.new()
				cb.button_pressed = bool(opt.get("default", false))
				ctl = cb
			_:
				var le := LineEdit.new()
				le.text = String(opt.get("default", ""))
				le.custom_minimum_size = Vector2(180, 0)
				le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ctl = le
		ctl.tooltip_text = tip
		grid.add_child(ctl)
		_controls[key] = ctl

	# Right: create + export
	var build := VBoxContainer.new()
	build.add_theme_constant_override("separation", 6)
	var frow := HBoxContainer.new()
	build.add_child(frow)
	var fl := Label.new()
	fl.text = "Create in folder"
	frow.add_child(fl)
	_folder = LineEdit.new()
	_folder.text = String(d.get("folder", "res://templates/template"))
	_folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frow.add_child(_folder)

	_overwrite = CheckBox.new()
	_overwrite.text = "Overwrite files that already exist"
	build.add_child(_overwrite)
	_set_main = CheckBox.new()
	_set_main.text = "Set the template scene as the project's main scene"
	build.add_child(_set_main)
	if not (d.get("project_settings", {}) as Dictionary).is_empty():
		_pixel_cb = CheckBox.new()
		_pixel_cb.text = String(d.get("project_settings_label", "Apply the recommended project settings"))
		_pixel_cb.button_pressed = true
		build.add_child(_pixel_cb)

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	build.add_child(row)
	row.add_child(_button("Create template", _on_create))
	row.add_child(_button("Play", _on_play))
	row.add_child(_button("Test (headless)", _on_test))
	row.add_child(_button("Show in FileSystem", _on_show))
	row.add_child(_button("Save as pack...", _on_save_pack))
	var xrow := HFlowContainer.new()
	xrow.add_theme_constant_override("h_separation", 6)
	build.add_child(xrow)
	var xl := Label.new()
	xl.text = "Export build:"
	xrow.add_child(xl)
	for t in EXPORTS:
		xrow.add_child(_button(String(t), _on_export.bind(String(t))))
	right.add_child(Look.dock("Create", build))

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)


func _open(_extra = null) -> void:
	pass


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _say(msg: String) -> void:
	if _status != null:
		_status.text = msg


# --- reading the options ---------------------------------------------------------------------------

func _value(key: String):
	var c = _controls.get(key)
	if c is SpinBox:
		return (c as SpinBox).value
	if c is CheckBox:
		return (c as CheckBox).button_pressed
	if c is LineEdit:
		return (c as LineEdit).text
	return ""


## "{{KEY}}" in the template text -> the option value. Text options are made safe to sit inside a
## GDScript "..." string; numbers keep a decimal point when the option is a float.
func _fill(text: String) -> String:
	for o in (_def().get("options", []) as Array):
		var opt: Dictionary = o
		var key := String(opt["key"])
		var kind := String(opt.get("type", "string"))
		var v = _value(key)
		var s: String
		match kind:
			"int":
				s = str(int(v))
			"float":
				s = str(float(v))
				if not s.contains("."):
					s += ".0"
			"bool":
				s = "true" if bool(v) else "false"
			_:
				s = String(v).replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", " ")
		text = text.replace("{{" + key + "}}", s)
	return text


# --- create / play ---------------------------------------------------------------------------------

func _target_folder() -> String:
	var f := _folder.text.strip_edges()
	while f.ends_with("/") and f.length() > 6:
		f = f.trim_suffix("/")
	return f


func _on_create() -> void:
	var d := _def()
	var folder := _target_folder()
	if not folder.begins_with("res://") or folder.contains(".."):
		_say("The folder must start with res:// (inside your project) and must not contain '..'.")
		return
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	if err != OK:
		_say("Could not create %s (error %d)." % [folder, err])
		return

	var written: PackedStringArray = []
	var skipped: PackedStringArray = []
	for pair in (d.get("files", []) as Array):
		var src := BASE + String(pair[0])
		if String(pair[1]).contains("..") or String(pair[1]).begins_with("/") or String(pair[1]).contains(":"):
			_say("Refusing to write '%s': file names must stay inside the folder." % String(pair[1]))
			return
		var dst := folder + "/" + String(pair[1])
		if FileAccess.file_exists(dst) and not _overwrite.button_pressed:
			skipped.append(String(pair[1]))
			continue
		var text := _source(String(pair[0]))
		if text == "":
			_say("Missing template file %s. Reinstall the addon." % src)
			return
		if not _write(dst, _fill(text)):
			return
		written.append(String(pair[1]))

	# The scene is a one-node scene that loads main.gd, which builds the rest in code.
	var scene_path := folder + "/main.tscn"
	if not FileAccess.file_exists(scene_path) or _overwrite.button_pressed:
		var tscn := "[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"Script\" path=\"%s/main.gd\" id=\"1\"]\n\n[node name=\"Main\" type=\"%s\"]\nscript = ExtResource(\"1\")\n" % [folder, String(d.get("root_type", "Node2D"))]
		if not _write(scene_path, tscn):
			return
		written.append("main.tscn")
	else:
		skipped.append("main.tscn")

	var extra := ""
	if _pixel_cb != null and _pixel_cb.button_pressed:
		for k in (d["project_settings"] as Dictionary):
			if not (String(k).begins_with("display/") or String(k).begins_with("rendering/")):
				continue                 # a pack may only touch screen and rendering settings
			var val = (d["project_settings"] as Dictionary)[k]
			if val is float and val == floorf(val):
				val = int(val)           # packs come from JSON, where every number is a float
			ProjectSettings.set_setting(String(k), val)
		if _controls.has("VIEW_W") and _controls.has("VIEW_H"):   # follow the screen size you chose
			ProjectSettings.set_setting("display/window/size/viewport_width", int(_value("VIEW_W")))
			ProjectSettings.set_setting("display/window/size/viewport_height", int(_value("VIEW_H")))
		ProjectSettings.save()
		extra += " Project settings applied."
	if _set_main.button_pressed:
		ProjectSettings.set_setting("application/run/main_scene", scene_path)
		ProjectSettings.save()
		extra += " Main scene set."

	EditorInterface.get_resource_filesystem().scan()
	var msg := "Created %d file(s) in %s." % [written.size(), folder]
	if not skipped.is_empty():
		msg += " Kept existing: %s (tick Overwrite to replace)." % ", ".join(skipped)
	_say(msg + extra + " Press Play to try it.")


func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s (error %d)." % [path, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.close()
	return true


func _on_play() -> void:
	var scene_path := _target_folder() + "/main.tscn"
	if not FileAccess.file_exists(scene_path):
		_say("Nothing to play yet. Press Create template first.")
		return
	EditorInterface.play_custom_scene(scene_path)


func _on_show() -> void:
	var folder := _target_folder()
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(folder)):
		EditorInterface.get_file_system_dock().navigate_to_path(folder)
	else:
		_say("The folder does not exist yet. Press Create template first.")


## The source text of one template file: inline (a template pack) or a .tpl file in the addon.
func _source(file_name: String) -> String:
	var inline: Dictionary = _def().get("inline", {})
	if inline.has(file_name):
		return String(inline[file_name])
	var f := FileAccess.open(BASE + file_name, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	return text


# --- headless test ---------------------------------------------------------------------------------

## Runs the created game in a second Godot (no window) for a few seconds and lists script errors.
## The editor waits while it runs (a few seconds).
func _on_test() -> void:
	var scene_path := _target_folder() + "/main.tscn"
	if not FileAccess.file_exists(scene_path):
		_say("Nothing to test yet. Press Create template first.")
		return
	_say("Testing %s for a few seconds (the editor waits)..." % scene_path)
	await get_tree().process_frame
	var out: Array = []
	var args := ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "240", scene_path]
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var bad: PackedStringArray = []
	for chunk in out:
		for line in String(chunk).split("\n"):
			var l := line.strip_edges()
			if l.contains("SCRIPT ERROR") or l.contains("Parse Error") or l.begins_with("ERROR") or l.contains("Failed to load"):
				bad.append(l)
	if code != 0 and bad.is_empty():
		bad.append("Godot exited with code %d." % code)
	if bad.is_empty():
		_say("Test passed: the game started and ran for 240 frames with no script errors.")
	else:
		_say("Test found %d problem(s):\n%s" % [bad.size(), "\n".join(bad.slice(0, 8))])


# --- export ----------------------------------------------------------------------------------------

const EXPORTS := {
	"Windows": ["Zetra Windows", "Windows Desktop", "build/windows/game.exe"],
	"Linux": ["Zetra Linux", "Linux", "build/linux/game.x86_64"],
	"Web": ["Zetra Web", "Web", "build/web/index.html"],
}


## Adds the export preset if missing, makes this template the main scene, and runs Godot's exporter.
## Needs the matching export templates installed (Editor > Manage Export Templates).
func _on_export(target: String) -> void:
	var scene_path := _target_folder() + "/main.tscn"
	if not FileAccess.file_exists(scene_path):
		_say("Nothing to export yet. Press Create template first.")
		return
	var info: Array = EXPORTS[target]
	var preset_name := "%s %s" % [String(info[0]), String(_def().get("id", "game"))]
	var exclude := String(_def().get("export_exclude", "addons/zetra_*/*,addons/terrain_3d/*"))
	var cfg_path := "res://export_presets.cfg"
	var text := ""
	if FileAccess.file_exists(cfg_path):
		text = FileAccess.get_file_as_string(cfg_path)
	if not text.contains("name=\"%s\"" % preset_name):
		var index := 0
		while text.contains("[preset.%d]" % index):
			index += 1
		text += "\n[preset.%d]\n\nname=\"%s\"\nplatform=\"%s\"\nrunnable=false\nadvanced_options=false\ndedicated_server=false\ncustom_features=\"\"\nexport_filter=\"all_resources\"\ninclude_filter=\"\"\nexclude_filter=\"%s\"\nexport_path=\"%s\"\nencryption_include_filters=\"\"\nencryption_exclude_filters=\"\"\nseed=0\nencrypt_pck=false\nencrypt_directory=false\n\n[preset.%d.options]\n\n" % [index, preset_name, String(info[1]), exclude, String(info[2]), index]
		if not _write(cfg_path, text):
			return
	ProjectSettings.set_setting("application/run/main_scene", scene_path)
	ProjectSettings.save()
	var out_path := ProjectSettings.globalize_path("res://" + String(info[2]))
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	_say("Exporting %s build (the editor waits)..." % target)
	await get_tree().process_frame
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--export-release", preset_name, out_path], out, true)
	var problems: PackedStringArray = []
	for chunk in out:
		for line in String(chunk).split("\n"):
			if line.contains("ERROR") or line.contains("No export template"):
				problems.append(line.strip_edges())
	if code == 0 and problems.is_empty():
		_say("Exported to %s" % out_path)
	else:
		_say("Export did not finish. %s\nInstall export templates (Editor > Manage Export Templates) and try again." % "\n".join(problems.slice(0, 5)))


# --- template packs ---------------------------------------------------------------------------------

## Saves this template (its options and its source files) as one shareable .zetratemplate file.
func _on_save_pack() -> void:
	var d := _def()
	var files: Array = []
	var inline := {}
	for pair in (d.get("files", []) as Array):
		var dst := String(pair[1])
		inline[dst] = _source(String(pair[0]))
		files.append([dst, dst])
	var pack := {
		"format": "zetratemplate", "version": 1,
		"id": String(d.get("id", "pack")).replace("tpl_", "pack_"), "title": String(d.get("title", "Pack")),
		"icon": String(d.get("icon", "PackedScene")), "folder": String(d.get("folder", "res://templates/pack")),
		"root_type": String(d.get("root_type", "Node2D")), "blurb": String(d.get("blurb", "")),
		"options": d.get("options", []), "files": files, "inline": inline,
		"notes": String(d.get("notes", "")), "preview": String(d.get("preview", "")),
		"project_settings": d.get("project_settings", {}), "project_settings_label": String(d.get("project_settings_label", "")),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://templates/packs"))
	var path := "res://templates/packs/%s.zetratemplate" % String(d.get("title", "pack")).to_lower().replace(" ", "_")
	if _write(path, JSON.stringify(pack, "\t")):
		EditorInterface.get_resource_filesystem().scan()
		_say("Saved %s. Share that file; anyone can add it in Templates > Template packs." % path)
