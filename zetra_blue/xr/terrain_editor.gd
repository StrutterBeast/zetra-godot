@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Terrain page (Zetra Green). Terrain3D (bundled in addons/terrain_3d, MIT, Tokisan Games) does the
## sculpting in Godot's 3D view; this page checks it, drops a Terrain3D node into your scene and jumps
## to the 3D view where its brush toolbar appears. VR lives on its own page: xr/openxr_editor.gd.

const Bridge := preload("res://addons/zetra_blue/xr/xr_bridge.gd")

var _status: RichTextLabel
var _msg: Label


func _get_id() -> String:
	return "terrain"


func _get_title() -> String:
	return "Terrain"


func _get_icon_name() -> String:
	return "Terrain3D"


func _register() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var h1 := Label.new()
	h1.text = "Terrain3D"
	h1.add_theme_font_size_override("font_size", 20)
	box.add_child(h1)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.text = "Terrain3D v1.0.2 ships with Zetra (addons/terrain_3d). Add the node to a 3D scene, then select it: the brush toolbar appears in the 3D view. After a first install, restart Godot once so the extension loads."
	box.add_child(info)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_btn("Enable Terrain3D", _on_enable))
	row.add_child(_btn("Add Terrain3D to scene", _on_add_terrain))
	row.add_child(_btn("Select Terrain3D", _on_select_terrain))
	row.add_child(_btn("Docs", func(): OS.shell_open(Bridge.URL_TERRAIN_DOCS)))

	box.add_child(HSeparator.new())
	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	_status.scroll_active = false
	box.add_child(_status)
	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_msg)


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _open(_extra = null) -> void:
	_refresh()


func _on_enable() -> void:
	if not Bridge.addon_folder_exists("terrain"):
		_say("addons/terrain_3d is missing. Copy it from the Zetra package into your project.")
		return
	if not EditorInterface.is_plugin_enabled("terrain_3d"):
		EditorInterface.set_plugin_enabled("terrain_3d", true)
	_say("Terrain3D enabled. If 'loaded' stays off below, restart Godot.")
	_refresh()


func _on_add_terrain() -> void:
	if not Bridge.terrain3d_ready():
		_say("Terrain3D is not loaded yet. Press Enable Terrain3D and restart Godot.")
		return
	if EditorInterface.get_edited_scene_root() == null:
		_say("Open or create a 3D scene first.")
		return
	var t: Node = Bridge.add_terrain3d()
	if t == null:
		_say("Could not add Terrain3D.")
		return
	_select(t)
	_say("Added Terrain3D. Terrain data will be saved under res://terrain_data.")


func _on_select_terrain() -> void:
	var t: Node = Bridge.find_terrain3d()
	if t == null:
		_say("No Terrain3D node in the open scene.")
		return
	_select(t)


func _select(n: Node) -> void:
	var sel: EditorSelection = EditorInterface.get_selection()
	sel.clear()
	sel.add_node(n)
	EditorInterface.set_main_screen_editor("3D")


func _say(t: String) -> void:
	if _msg != null:
		_msg.text = t


func _refresh() -> void:
	if _status == null:
		return
	var lines := PackedStringArray()
	lines.append("[b]Detected[/b]")
	var installed: bool = Bridge.addon_folder_exists("terrain")
	var ready: bool = Bridge.terrain3d_ready()
	if ready:
		lines.append("  [color=#43c463]Terrain3D: installed, loaded[/color]")
	elif installed:
		lines.append("  [color=#e8b64c]Terrain3D: installed, not loaded yet (enable it and restart Godot)[/color]")
	else:
		lines.append("  [color=#8c8c8c]Terrain3D: not installed[/color]")
	_status.text = "\n".join(lines)
