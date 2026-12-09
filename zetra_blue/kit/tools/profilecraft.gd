@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## ProfileCraft (Zetra Green > Ship): a one-click report of the heaviest files in your project.

const TEXTURE_EXT := ["png", "jpg", "jpeg", "webp", "svg", "exr", "hdr"]
const AUDIO_EXT := ["wav", "ogg", "mp3"]
const MODEL_EXT := ["glb", "gltf", "fbx", "obj", "blend"]

var _addons: CheckBox
var _report: TextEdit


func _get_id() -> String:
	return "profilecraft"


func _get_title() -> String:
	return "ProfileCraft"


func _get_icon_name() -> String:
	return "Performance"


func _register() -> void:
	var r1 := _hflow()
	_btn(r1, "Scan project", _scan)
	_btn(r1, "Save report (.md)", _save_report)
	_addons = CheckBox.new()
	_addons.text = "Include addons"
	r1.add_child(_addons)
	_report = TextEdit.new()
	_report.editable = false
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_report)
	_make_status()


func _walk(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or (dir == "res://" and d == "addons" and not _addons.button_pressed):
			continue
		_walk(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		var p := dir.path_join(f)
		var fa := FileAccess.open(p, FileAccess.READ)
		if fa != null:
			out.append([p, fa.get_length()])
			fa.close()


func _mb(bytes: int) -> String:
	return "%.2f MB" % (float(bytes) / 1048576.0)


func _png_size(path: String) -> Vector2i:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 24:
		return Vector2i.ZERO
	f.big_endian = true
	var magic := f.get_buffer(8)
	if magic.size() < 8 or magic[1] != 0x50 or magic[2] != 0x4E or magic[3] != 0x47:
		return Vector2i.ZERO
	f.seek(16)
	return Vector2i(f.get_32(), f.get_32())


func _scan() -> void:
	var files: Array = []
	_walk("res://", files)
	var totals := {"textures": 0, "audio": 0, "models": 0, "scenes": 0, "scripts": 0, "other": 0}
	var counts := {"textures": 0, "audio": 0, "models": 0, "scenes": 0, "scripts": 0, "other": 0}
	var total := 0
	var big_tex: Array = []
	var scripts: Array = []
	var scenes: Array = []
	for item in files:
		var p := String(item[0])
		var fsize := int(item[1])
		var ext := p.get_extension().to_lower()
		var cat := "other"
		if ext in TEXTURE_EXT:
			cat = "textures"
			if ext == "png":
				var d := _png_size(p)
				if d.x > 2048 or d.y > 2048:
					big_tex.append("%s  %dx%d" % [p, d.x, d.y])
		elif ext in AUDIO_EXT:
			cat = "audio"
		elif ext in MODEL_EXT:
			cat = "models"
		elif ext == "tscn" or ext == "scn":
			cat = "scenes"
			if ext == "tscn":
				scenes.append([p, FileAccess.get_file_as_string(p).count("[node ")])
		elif ext == "gd":
			cat = "scripts"
			scripts.append([p, FileAccess.get_file_as_string(p).count("\n") + 1])
		totals[cat] = int(totals[cat]) + fsize
		counts[cat] = int(counts[cat]) + 1
		total += fsize
	files.sort_custom(_by_size)
	scripts.sort_custom(_by_size)
	scenes.sort_custom(_by_size)
	var out := PackedStringArray()
	out.append("# ProfileCraft report")
	out.append("")
	out.append("%d files, %s%s" % [files.size(), _mb(total), "" if _addons.button_pressed else " (addons not included)"])
	out.append("")
	out.append("## By type")
	for k in totals:
		out.append("- %s: %d files, %s" % [k, counts[k], _mb(int(totals[k]))])
	out.append("")
	out.append("## Largest files")
	for i in mini(15, files.size()):
		out.append("- %s  %s" % [files[i][0], _mb(int(files[i][1]))])
	out.append("")
	out.append("## Textures larger than 2048 px (png)")
	if big_tex.is_empty():
		out.append("- none")
	for t in big_tex.slice(0, 15):
		out.append("- " + String(t))
	out.append("")
	out.append("## Longest scripts")
	for i in mini(10, scripts.size()):
		out.append("- %s  %d lines" % [scripts[i][0], scripts[i][1]])
	out.append("")
	out.append("## Scenes with the most nodes")
	for i in mini(10, scenes.size()):
		out.append("- %s  %d nodes" % [scenes[i][0], scenes[i][1]])
	_report.text = "\n".join(out)
	_say("Scanned %d files." % files.size())


func _by_size(a: Array, b: Array) -> bool:
	return int(a[1]) > int(b[1])


func _save_report() -> void:
	if _report.text == "":
		_say("Scan the project first.")
		return
	var f := FileAccess.open("res://profilecraft_report.md", FileAccess.WRITE)
	if f == null:
		_say("Could not write the report.")
		return
	f.store_string(_report.text)
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved res://profilecraft_report.md.")
