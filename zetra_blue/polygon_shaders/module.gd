@tool
extends RefCounted

var _p: EditorPlugin
## Adds Project > Tools > "Convert Unity/VRChat Shader..." which converts a
## Unity .shader file inside res:// into a .gdshader next to it.

const MENU_NAME := "Convert Unity/VRChat Shader..."

var _dialog: EditorFileDialog
var _info: AcceptDialog


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	var base := EditorInterface.get_base_control()
	_dialog = EditorFileDialog.new()
	_dialog.title = "Pick a Unity .shader file (inside res://)"
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.add_filter("*.shader", "Unity ShaderLab")
	_dialog.file_selected.connect(_on_file_selected)
	base.add_child(_dialog)
	_info = AcceptDialog.new()
	_info.title = "Polygon Shaders"
	base.add_child(_info)
	_p.add_tool_menu_item(MENU_NAME, _dialog.popup_file_dialog)


func exit() -> void:
	_p.remove_tool_menu_item(MENU_NAME)
	if _dialog: _dialog.queue_free()
	if _info: _info.queue_free()


func _on_file_selected(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var result := UnityShaderConverter.convert_shader(text)
	var out_path := path.get_basename() + ".gdshader"
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		_info.dialog_text = "Could not write %s" % out_path
		_info.popup_centered()
		return
	f.store_string(result.code)
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	var msg := "Saved %s\n" % out_path
	if result.warnings.is_empty():
		msg += "\nNo warnings."
	else:
		msg += "\nNeeds manual review:\n- " + "\n- ".join(result.warnings)
	if result.get("poiyomi", false):
		if result.get("edition", "") == "Pro":
			msg += "\n\nAssign it to a ShaderPolygon2D: Preset = Poiyomi Pro, then set 'Poiyomi Pro Shader' to the new file."
		else:
			msg += "\n\nThe bundled Preset = Poiyomi Toon already uses this port. To keep the defaults from your file, set Preset = Custom and assign the new file."
	else:
		msg += "\n\nAssign it to a ShaderPolygon2D with Preset = Custom."
	_info.dialog_text = msg
	_info.popup_centered(Vector2i(560, 320))
