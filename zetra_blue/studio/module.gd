@tool
extends RefCounted
## Zetra Blue Studio: the "Zetra Blue" tab at the top of the editor (next to 2D / 3D / Script).
## Holds PhotoCraft, VectorCraft, EffectCraft and Zia. The other workspaces (Red, Green, White,
## Gray, Black) are their own addons, see studio/workspaces.gd.
##
## A main-screen tab is not something a module can add on its own: Godot asks the EditorPlugin
## itself (_has_main_screen, _make_visible, _get_plugin_name, _get_plugin_icon). plugin.gd answers
## those and forwards them to this module, which owns the tab's content.
##
## Also adds Project > Tools > Zetra: Visual Novel Builder, a shortcut that switches to the Zetra Green tab.

const BASE := "res://addons/zetra_blue/"
const MENU_VN := "Zetra: Visual Novel Builder"
const StudioMain := preload("res://addons/zetra_blue/studio/studio_main.gd")
const Workspaces := preload("res://addons/zetra_blue/studio/workspaces.gd")

var _p: EditorPlugin
var _main: Control


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	_main = StudioMain.new()
	_main.setup(Workspaces.get_config("blue"))
	_main.name = "ZetraBlueStudio"
	EditorInterface.get_editor_main_screen().add_child(_main)
	_main.hide()  # the editor shows it through _make_visible when the tab is clicked
	_p.add_tool_menu_item(MENU_VN, _open_vn_builder)


func exit() -> void:
	_p.remove_tool_menu_item(MENU_VN)
	if is_instance_valid(_main):
		_main.save_all()
		_main.get_parent().remove_child(_main)
		_main.queue_free()
	_main = null


func get_tab_icon() -> Texture2D:
	var path := BASE + "studio/icon.svg"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return EditorInterface.get_editor_theme().get_icon("Script", "EditorIcons")


## Forwarded from EditorPlugin._make_visible.
func set_main_screen_visible(is_visible: bool) -> void:
	if not is_instance_valid(_main):
		return
	_main.visible = is_visible
	if is_visible:
		_main.on_shown()
	else:
		_main.on_hidden()


## Forwarded from EditorPlugin._save_external_data (runs on Scene > Save All and on project save).
func save_external_data() -> void:
	if is_instance_valid(_main):
		_main.save_all()


func _open_vn_builder() -> void:
	# The Visual Novel Builder lives in Zetra Green; open_editor switches to that tab.
	if is_instance_valid(_main):
		_main.open_editor("vn_builder")
