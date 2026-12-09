@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Template packs: shareable .zetratemplate files (a template's options + source in one JSON file).
## Make one with "Save as pack..." on any template. Add one here with Import. Packs live in
## res://templates/packs/. A pack is game code that runs in your project: only use packs you trust.

const PACK_DIR := "res://templates/packs"

var _pack: Dictionary = {}
var _pick: OptionButton
var _dialog: EditorFileDialog
var _paths: PackedStringArray = []
var _hint: Label


func _get_id() -> String:
	return "tpl_packs"


func _get_title() -> String:
	return "Template packs"


func _get_icon_name() -> String:
	return "Folder"


func _def() -> Dictionary:
	return _pack


func _register() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	var l := Label.new()
	l.text = "Pack"
	row.add_child(l)
	_pick = OptionButton.new()
	_pick.custom_minimum_size = Vector2(260, 0)
	_pick.item_selected.connect(_on_pick)
	row.add_child(_pick)
	row.add_child(_button("Import .zetratemplate...", func(): _dialog.popup_file_dialog()))
	row.add_child(_button("Reload list", _scan))
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.modulate = Color(1, 1, 1, 0.75)
	_hint.text = "Packs contain game scripts that run in your project. Only use packs from people you trust. Make your own with 'Save as pack...' on any template."
	add_child(_hint)
	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.filters = PackedStringArray(["*.zetratemplate ; Zetra template pack"])
	_dialog.file_selected.connect(_import)
	add_child(_dialog)
	_scan()


func _open(_extra = null) -> void:
	_scan()


func _scan() -> void:
	_paths.clear()
	_pick.clear()
	var dir := DirAccess.open(PACK_DIR)
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".zetratemplate"):
				_paths.append(PACK_DIR + "/" + f)
	_paths.sort()
	for p in _paths:
		_pick.add_item(p.get_file().get_basename())
	if _paths.is_empty():
		_pack = {}
		_rebuild_form()
		_hint.text = "No packs yet. Import a .zetratemplate file, or open a template and press 'Save as pack...'."
	else:
		_load(_paths[0])


func _on_pick(i: int) -> void:
	_load(_paths[i])


func _load(path: String) -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and String((parsed as Dictionary).get("format", "")) == "zetratemplate":
		_pack = parsed
	else:
		_pack = {}
		_hint.text = "%s is not a valid .zetratemplate file." % path
	_rebuild_form()


func _import(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PACK_DIR))
	var dst := PACK_DIR + "/" + path.get_file()
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary) or String((parsed as Dictionary).get("format", "")) != "zetratemplate":
		_hint.text = "That file is not a Zetra template pack."
		return
	_write(dst, text)
	EditorInterface.get_resource_filesystem().scan()
	_scan()
