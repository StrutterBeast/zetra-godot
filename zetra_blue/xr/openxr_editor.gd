@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## OpenXR page (Zetra Green). Turns Godot's built-in OpenXR on or off, adds an XR rig, and detects the
## optional Godot XR Tools and OpenXR Vendors add-ons. Middle-click this tab's button to toggle VR.

const Bridge := preload("res://addons/zetra_blue/xr/xr_bridge.gd")

var _status: RichTextLabel
var _vr_button: Button
var _msg: Label


func _get_id() -> String:
	return "openxr"


func _get_title() -> String:
	return "OpenXR"


func _get_icon_name() -> String:
	return "XROrigin3D"


func _register() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var h := Label.new()
	h.text = "VR (OpenXR)"
	h.add_theme_font_size_override("font_size", 20)
	box.add_child(h)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.text = "OpenXR is built into Godot 4. The button switches XR > OpenXR and XR > Shaders in the project settings (restart Godot afterwards). Godot XR Tools and Godot OpenXR Vendors are optional extras; if installed they are switched on too."
	box.add_child(info)
	var row := HBoxContainer.new()
	box.add_child(row)
	_vr_button = _btn("", _toggle_vr)
	row.add_child(_vr_button)
	row.add_child(_btn("Add XR rig to scene", _on_add_rig))
	row.add_child(_btn("Get XR Tools", func(): OS.shell_open(Bridge.URL_XR_TOOLS)))
	row.add_child(_btn("Get OpenXR Vendors", func(): OS.shell_open(Bridge.URL_VENDORS)))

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


## Called by studio_main when this editor's button in the top bar is middle-clicked.
func _on_tab_middle_click() -> void:
	_toggle_vr()


func _toggle_vr() -> void:
	var want: bool = not Bridge.openxr_enabled()
	var err: Error = Bridge.set_openxr(want)
	if err == OK:
		_say("VR (OpenXR) is now %s in the project settings. Restart Godot for it to take effect." % ("ON" if want else "OFF"))
	else:
		_say("Could not save project settings (error %d)." % err)
	_refresh()


func _on_add_rig() -> void:
	if Bridge.add_xr_rig() == null:
		_say("Open or create a 3D scene first.")
	else:
		_say("Added XROrigin3D with camera and two controllers.")


func _say(t: String) -> void:
	if _msg != null:
		_msg.text = t


func _refresh() -> void:
	if _vr_button != null:
		_vr_button.text = "VR: ON (click to turn off)" if Bridge.openxr_enabled() else "VR: OFF (click to turn on)"
	if _status == null:
		return
	var lines := PackedStringArray()
	lines.append("[b]Detected[/b]")
	lines.append(_line("Godot XR Tools", Bridge.addon_folder_exists("xr_tools"), Bridge.addon_enabled("xr_tools"), "enabled"))
	lines.append(_line("Godot OpenXR Vendors", Bridge.addon_folder_exists("vendors"), Bridge.addon_enabled("vendors"), "enabled"))
	_status.text = "\n".join(lines)


func _line(label: String, installed: bool, active: bool, active_word: String) -> String:
	if active:
		return "  [color=#43c463]%s: installed, %s[/color]" % [label, active_word]
	if installed:
		return "  [color=#e8b64c]%s: installed, not %s yet (enable it and restart Godot)[/color]" % [label, active_word]
	return "  [color=#8c8c8c]%s: not installed[/color]" % label
