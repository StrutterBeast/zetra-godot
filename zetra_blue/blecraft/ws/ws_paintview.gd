extends VBoxContainer
## Image editor of the Texture Paint tab: shows the picture of the selected object. Drag on it to paint too.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")

var host
var _view: TextureRect
var _title: Label


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_title = UI.lbl(self, "Image Editor")
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.custom_minimum_size = Vector2(300, 300)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_input)
	add_child(_view)


func enter() -> void:
	refresh()


func on_select() -> void:
	refresh()


func refresh() -> void:
	var i: int = host.ws_selected()
	_view.texture = null
	_title.text = "Image Editor (select a mesh and start painting)"
	if i >= 0 and i < host.ws_count():
		var o: Dictionary = host.ws_obj(i)
		if o.has("paint"):
			_view.texture = (o["paint"] as Dictionary)["tex"]
			_title.text = "Image Editor: %s" % String(o["name"])


func _on_input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	var down := false
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		down = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		pos = (event as InputEventMouseMotion).position
		down = true
	if not down or _view.texture == null:
		return
	var tex_size := _view.texture.get_size()
	var box := _view.size
	var s := minf(box.x / tex_size.x, box.y / tex_size.y)
	var shown := tex_size * s
	var origin := (box - shown) * 0.5
	var uv := (pos - origin) / shown
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		return
	var tool_node: Control = host.ws_panel("mode_paint")
	tool_node.call("paint_uv", uv)
