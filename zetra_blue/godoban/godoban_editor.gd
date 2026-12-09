@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Godoban task board as a Zetra tab (Zetra White). The board itself is the unchanged Godoban
## main-screen control (Jael Gonzalez, MIT, see godoban/LICENSE); this wrapper only hosts it.
## Boards are still stored in res://godoban_boards/.

const Screen := preload("res://addons/zetra_blue/godoban/godoban_main_screen.gd")

var _screen: Control


func _get_id() -> String:
	return "godoban"


func _get_title() -> String:
	return "Godoban"


func _get_icon_name() -> String:
	return "Groups"


func _register() -> void:
	_screen = Screen.new()
	_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_screen)


func _save_changes() -> void:
	if not is_instance_valid(_screen):
		return
	var store = _screen.get("store")
	if store != null and store.has_method("save_now"):
		store.save_now()


func _exit_tree() -> void:
	_save_changes()
