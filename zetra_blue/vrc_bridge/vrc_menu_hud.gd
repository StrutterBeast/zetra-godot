class_name VRCMenuHud
extends CanvasLayer
## A small in-game toggle menu (hats, outfits, expressions) driven by the manifest's
## "toggles" list. The backdrop is a ShaderPolygon2D from the Polygon Shaders plugin
## when it's installed, or a plain ColorRect when it isn't.

var _avatar: Node
var _key: Key = KEY_TAB
var _panel: Control


func setup(avatar: Node, toggles: Array, key: Key) -> void:
	_avatar = avatar
	_key = key
	layer = 50

	_panel = Control.new()
	_panel.position = Vector2(24, 24)
	_panel.visible = false
	add_child(_panel)

	var w := 280.0
	var h := 52.0 + 36.0 * toggles.size()
	var backdrop_script := VRCBridge.script_for("ShaderPolygon2D")
	if backdrop_script != null:
		var poly: Polygon2D = backdrop_script.new()
		poly.polygon = PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)])
		poly.set("preset", 2)  # ShaderPolygon2D.Preset.GRADIENT
		poly.set("shader_parameter/color_a", Color(0.16, 0.10, 0.28, 0.92))
		poly.set("shader_parameter/color_b", Color(0.05, 0.22, 0.36, 0.92))
		_panel.add_child(poly)
	else:
		var bg := ColorRect.new()
		bg.color = Color(0.1, 0.1, 0.15, 0.92)
		bg.size = Vector2(w, h)
		_panel.add_child(bg)

	var title := Label.new()
	title.text = "Avatar menu  (%s to close)" % OS.get_keycode_string(_key)
	title.position = Vector2(12, 8)
	_panel.add_child(title)

	var box := VBoxContainer.new()
	box.position = Vector2(12, 40)
	box.size = Vector2(w - 24.0, h - 48.0)
	_panel.add_child(box)

	for t in toggles:
		if not t is Dictionary:
			continue
		var toggle: Dictionary = t
		var cb := CheckButton.new()
		cb.text = String(toggle.get("name", "Toggle"))
		cb.button_pressed = _current_state(toggle)
		cb.toggled.connect(_apply.bind(toggle))
		box.add_child(cb)


func _target(toggle: Dictionary) -> Node:
	return _avatar.find_child(String(toggle.get("mesh", "")), true, false)


func _current_state(toggle: Dictionary) -> bool:
	var node := _target(toggle)
	if node == null:
		return false
	if String(toggle.get("type", "visibility")) == "blendshape":
		return float(node.get("blend_shapes/%s" % toggle.get("blendshape", ""))) > 0.5
	return bool(node.get("visible"))


func _apply(on: bool, toggle: Dictionary) -> void:
	var node := _target(toggle)
	if node == null:
		push_warning("[VRC Bridge] Toggle '%s': no node named '%s'." % [toggle.get("name", "?"), toggle.get("mesh", "")])
		return
	if String(toggle.get("type", "visibility")) == "blendshape":
		node.set("blend_shapes/%s" % toggle.get("blendshape", ""), 1.0 if on else 0.0)
	else:
		node.set("visible", on)


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == _key:
		_panel.visible = not _panel.visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _panel.visible else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
