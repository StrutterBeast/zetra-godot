@tool
extends RefCounted
## Optional FBX support for Zetra Blue.
##
## When a NEW .fbx lands in the project, a popup asks:
##   [Convert to Godot format (.glb)]   writes <name>.glb next to the FBX (original is kept)
##   [Keep as-is (Blender / default)]   leaves the FBX alone; Godot's normal importer handles it
## "Remember my choice" stores the answer for the project. Reset it from Project > Tools.
## Uses Godot 4.7.2's built-in FBX importer (ufbx).

const CHOICES_DIR := "res://.zetra_blue"          # dot-folder: Godot does not scan it
const CHOICES_PATH := "res://.zetra_blue/fbx_choices.json"
const MENU_CONVERT := "Zetra Blue: Convert FBX to GLB..."
const MENU_RESET := "Zetra Blue: Reset FBX prompt"

var _p: EditorPlugin
var _dialog: ConfirmationDialog
var _label: Label
var _remember: CheckBox
var _file_dialog: EditorFileDialog
var _pending: PackedStringArray = PackedStringArray()
var _seen: Dictionary = {}
var _default := "ask"            # "ask" | "convert" | "keep"
var _snapshot_done := false


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	_load_choices()
	_build_ui()
	_p.add_tool_menu_item(MENU_CONVERT, _pick_file)
	_p.add_tool_menu_item(MENU_RESET, _reset_choice)
	EditorInterface.get_resource_filesystem().resources_reimported.connect(_on_reimported)
	if not _snapshot_done:
		_snapshot_when_ready()


func exit() -> void:
	_p.remove_tool_menu_item(MENU_CONVERT)
	_p.remove_tool_menu_item(MENU_RESET)
	var fs := EditorInterface.get_resource_filesystem()
	if fs.resources_reimported.is_connected(_on_reimported):
		fs.resources_reimported.disconnect(_on_reimported)
	for n in [_dialog, _file_dialog]:
		if is_instance_valid(n):
			n.queue_free()


# --- UI ---------------------------------------------------------------------

func _build_ui() -> void:
	_dialog = ConfirmationDialog.new()
	_dialog.title = "Zetra Blue: FBX file detected"
	_dialog.ok_button_text = "Convert to Godot format (.glb)"
	_dialog.cancel_button_text = "Keep as-is (Blender / default)"
	_dialog.confirmed.connect(_on_confirmed)
	_dialog.canceled.connect(_on_canceled)

	var box := VBoxContainer.new()
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(520, 0)
	box.add_child(_label)
	_remember = CheckBox.new()
	_remember.text = "Remember my choice for this project"
	box.add_child(_remember)
	_dialog.add_child(box)
	EditorInterface.get_base_control().add_child(_dialog)

	_file_dialog = EditorFileDialog.new()
	_file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.title = "Pick FBX file(s) to convert to GLB"
	_file_dialog.add_filter("*.fbx", "FBX models")
	_file_dialog.files_selected.connect(_convert_all)
	EditorInterface.get_base_control().add_child(_file_dialog)


func _show_dialog() -> void:
	var names: Array[String] = []
	for p in _pending:
		names.append(p.get_file())
	var shown := ", ".join(names.slice(0, 6))
	if names.size() > 6:
		shown += " and %d more" % (names.size() - 6)
	_label.text = "%d new FBX file(s) added: %s\n\nConvert to Godot's own format (.glb, saved next to the FBX; the FBX is kept), or leave it as-is and let Godot's default importer handle it?" % [names.size(), shown]
	_remember.button_pressed = false
	if not _dialog.visible:
		_dialog.popup_centered()


func _on_confirmed() -> void:
	if _remember.button_pressed:
		_default = "convert"
		_save_choices()
	var items := _pending.duplicate()
	_pending.clear()
	_convert_all(items)


func _on_canceled() -> void:
	if _remember.button_pressed:
		_default = "keep"
		_save_choices()
	_pending.clear()


func _msg(text: String) -> void:
	print("[Zetra Blue] ", text)
	var d := AcceptDialog.new()
	d.title = "Zetra Blue"
	d.dialog_text = text
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	EditorInterface.get_base_control().add_child(d)
	d.popup_centered(Vector2i(520, 240))


# --- Detecting new FBX files -------------------------------------------------

func _snapshot_when_ready() -> void:
	# First run in a project: mark existing FBX files as seen so only NEW ones prompt.
	var fs := EditorInterface.get_resource_filesystem()
	if fs.get_filesystem() == null or fs.is_scanning():
		await fs.filesystem_changed
	_walk(fs.get_filesystem())
	_snapshot_done = true
	_save_choices()


func _walk(dir: EditorFileSystemDirectory) -> void:
	if dir == null:
		return
	for i in dir.get_file_count():
		var path := dir.get_file_path(i)
		if path.get_extension().to_lower() == "fbx":
			_seen[path] = true
	for i in dir.get_subdir_count():
		_walk(dir.get_subdir(i))


func _on_reimported(resources: PackedStringArray) -> void:
	if not _snapshot_done:
		return
	var fresh := PackedStringArray()
	for r in resources:
		if r.get_extension().to_lower() != "fbx" or r.begins_with("res://addons/"):
			continue
		if _seen.has(r):
			continue
		_seen[r] = true
		fresh.append(r)
	if fresh.is_empty():
		return
	_save_choices()
	match _default:
		"convert":
			_convert_all(fresh)
		"keep":
			pass
		_:
			_pending.append_array(fresh)
			_show_dialog()


# --- Conversion --------------------------------------------------------------

## Converts an imported FBX into a .glb next to it. Returns an Error code.
static func convert_fbx(path: String) -> int:
	var out := path.get_basename() + ".glb"
	if FileAccess.file_exists(out):
		return ERR_ALREADY_EXISTS
	var scene := load(path) as PackedScene
	if scene == null:
		return ERR_FILE_CANT_OPEN
	var root := scene.instantiate()
	if root == null:
		return ERR_CANT_CREATE
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, out)
	root.free()
	return err


func _convert_all(paths: PackedStringArray) -> void:
	var done := 0
	var notes: Array[String] = []
	for path in paths:
		var err := convert_fbx(path)
		if err == OK:
			done += 1
		elif err == ERR_ALREADY_EXISTS:
			notes.append("%s: a .glb already exists, skipped" % path.get_file())
		else:
			notes.append("%s: failed (error %d)" % [path.get_file(), err])
	EditorInterface.get_resource_filesystem().scan()
	var text := "Converted %d of %d FBX file(s) to .glb (originals kept)." % [done, paths.size()]
	if not notes.is_empty():
		text += "\n\n- " + "\n- ".join(notes)
	_msg(text)


func _pick_file() -> void:
	_file_dialog.popup_centered_ratio(0.7)


func _reset_choice() -> void:
	_default = "ask"
	_save_choices()
	_msg("FBX prompt reset. Zetra Blue will ask again for new FBX files.")


# --- Stored choice -----------------------------------------------------------

func _load_choices() -> void:
	if not FileAccess.file_exists(CHOICES_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(CHOICES_PATH))
	if d is Dictionary:
		_default = str(d.get("default", "ask"))
		_snapshot_done = bool(d.get("snapshot", false))
		for p in d.get("seen", []):
			_seen[str(p)] = true


func _save_choices() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CHOICES_DIR))
	var f := FileAccess.open(CHOICES_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"default": _default,
			"snapshot": _snapshot_done,
			"seen": _seen.keys(),
		}, "\t"))
