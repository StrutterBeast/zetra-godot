@tool
extends RefCounted

var _p: EditorPlugin

const AvatarBuilder := preload("res://addons/zetra_blue/avatar_importer/avatar_builder.gd")
const MENU_ITEM := "Build Playable Avatar..."
const MODEL_FILTER := "*.fbx, *.glb, *.gltf, *.blend"

var _model_dialog: EditorFileDialog
var _anim_dialog: EditorFileDialog
var _pending_model := ""


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	_p.add_tool_menu_item(MENU_ITEM, _on_menu_pressed)

	_model_dialog = _make_dialog(EditorFileDialog.FILE_MODE_OPEN_FILE, "Pick the avatar model (FBX / GLB / GLTF / BLEND)")
	_model_dialog.file_selected.connect(_on_model_selected)

	_anim_dialog = _make_dialog(EditorFileDialog.FILE_MODE_OPEN_FILES, "Optional: pick extra animation files (Cancel to skip)")
	_anim_dialog.files_selected.connect(_on_anims_selected)
	_anim_dialog.canceled.connect(_on_anims_skipped)


func exit() -> void:
	_p.remove_tool_menu_item(MENU_ITEM)
	for dialog in [_model_dialog, _anim_dialog]:
		if is_instance_valid(dialog):
			dialog.queue_free()


func _make_dialog(mode: EditorFileDialog.FileMode, title: String) -> EditorFileDialog:
	var dialog := EditorFileDialog.new()
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	dialog.file_mode = mode
	dialog.title = title
	dialog.add_filter(MODEL_FILTER, "3D models")
	EditorInterface.get_base_control().add_child(dialog)
	return dialog


func _on_menu_pressed() -> void:
	_pending_model = ""
	_model_dialog.popup_centered_ratio(0.7)


func _on_model_selected(path: String) -> void:
	_pending_model = path
	# Ask for optional animation files next. Cancel skips straight to building.
	_anim_dialog.current_dir = path.get_base_dir()
	_anim_dialog.call_deferred("popup_centered_ratio", 0.7)


func _on_anims_selected(paths: PackedStringArray) -> void:
	_build(paths)


func _on_anims_skipped() -> void:
	if _pending_model != "":
		_build(PackedStringArray())


func _build(anim_paths: PackedStringArray) -> void:
	var model := _pending_model
	_pending_model = ""
	if model == "":
		return

	# Don't treat the model itself as an animation source.
	var cleaned := PackedStringArray()
	for p in anim_paths:
		if p != model:
			cleaned.append(p)

	var result: Dictionary = AvatarBuilder.build(model, cleaned)
	if result.get("ok", false):
		EditorInterface.get_resource_filesystem().scan()
		# Give the filesystem a moment to register the new files before opening.
		await _p.get_tree().create_timer(0.5).timeout
		EditorInterface.open_scene_from_path(result["avatar_path"])
	_show_message(String(result.get("message", "Done.")))


func _show_message(text: String) -> void:
	print("[Avatar Importer] ", text)
	var dialog := AcceptDialog.new()
	dialog.title = "Avatar Importer"
	dialog.dialog_text = text
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_centered(Vector2i(560, 240))
