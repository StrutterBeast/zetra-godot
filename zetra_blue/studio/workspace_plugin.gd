@tool
extends EditorPlugin
## Base for the extra Zetra workspace addons (red, green, white, gray, black).
## Each addon's plugin.gd only says which workspace it is:
##     extends "res://addons/zetra_blue/studio/workspace_plugin.gd"
##     func _workspace_id() -> String: return "red"
## The tab content, the "Coming soon" page and the editors all come from zetra_blue/studio/.

const StudioMain := preload("res://addons/zetra_blue/studio/studio_main.gd")
const Workspaces := preload("res://addons/zetra_blue/studio/workspaces.gd")

var _main: Control
var _cfg: Dictionary = {}


func _workspace_id() -> String:
	return ""


func _enter_tree() -> void:
	_cfg = Workspaces.get_config(_workspace_id())
	_main = StudioMain.new()
	_main.setup(_cfg)
	_main.name = "Zetra%sStudio" % String(_cfg.get("title", "Workspace")).replace(" ", "")
	EditorInterface.get_editor_main_screen().add_child(_main)
	_main.hide()


func _exit_tree() -> void:
	if is_instance_valid(_main):
		_main.save_all()
		_main.get_parent().remove_child(_main)
		_main.queue_free()
	_main = null


func _has_main_screen() -> bool:
	return true


func _get_plugin_name() -> String:
	# Compact top-bar label: "Zetra" plus one letter, so all the tabs fit.
	var letters := {"army": "A", "black": "K", "gray": "Y", "green": "G", "purple": "P", "red": "R", "white": "W"}
	var id := _workspace_id()
	if letters.has(id):
		return "Zetra " + String(letters[id])
	return String(Workspaces.get_config(id).get("title", "Zetra"))


func _get_plugin_icon() -> Texture2D:
	var path := String(Workspaces.get_config(_workspace_id()).get("icon", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return EditorInterface.get_editor_theme().get_icon("Script", "EditorIcons")


func _make_visible(visible: bool) -> void:
	if not is_instance_valid(_main):
		return
	_main.visible = visible
	if visible:
		_main.on_shown()
	else:
		_main.on_hidden()


func _save_external_data() -> void:
	if is_instance_valid(_main):
		_main.save_all()
