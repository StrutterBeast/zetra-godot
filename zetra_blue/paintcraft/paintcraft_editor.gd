@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## PaintCraft (Zetra Blue tab): paint PBR textures straight onto a 3D model. Original code.
##
## Optional drop-in, like the Blecraft tool: if this file exists, studio_main.gd adds the button.
## Idea only from the kind of tool ArmorPaint is (3D PBR texture painting); no ArmorPaint code or
## assets are used.
##
## Screen layout (Substance Painter style): menu row, tool options row (Size, Flow, Hardness, Spacing),
## tool column, 3D viewport + 2D texture viewport side by side (each with its own camera / channel
## drop-down), Layers on the right with Properties - Paint / Texture Set Settings / Export tabs, status bar.
## - Tools: Brush, Eraser, Fill, Picker; X-symmetry (3D view); brush size is in screen pixels. Paint in either view.
## - Paints base colour, roughness, metallic, height and emission at once (tick the channels).
## - Layers with opacity, visibility and blend modes; undo / redo.
## - Shapes: sphere, cube, cylinder, torus, capsule, plane; or import a model / use the selected node.
## - Export presets (Godot, generic, glTF ORM, Unity, Unreal) and a ready StandardMaterial3D .tres.
## - Save / open .paintcraft project files.
##
## Mouse in the 2D view: left = paint on the texture.
## Mouse in the 3D view: left = paint, right = orbit, middle = pan, wheel = zoom, Alt + left = orbit.
## Keys (3D view focused): B brush, E eraser, G fill, I picker, X symmetry, [ ] size, Ctrl+Z / Ctrl+Y.

const PCDoc := preload("res://addons/zetra_blue/paintcraft/pc_doc.gd")
const PCBrush := preload("res://addons/zetra_blue/paintcraft/pc_brush.gd")
const PCMesh := preload("res://addons/zetra_blue/paintcraft/pc_mesh.gd")
const PCExport := preload("res://addons/zetra_blue/paintcraft/pc_export.gd")

enum Tool { BRUSH, ERASER, FILL, PICKER }
const TOOL_NAMES: PackedStringArray = ["Brush", "Eraser", "Fill", "Picker"]
const TOOL_ICONS: PackedStringArray = ["Edit", "Eraser", "Bucket", "ColorPick"]
const RESOLUTIONS: Array = [512, 1024, 2048, 4096]
const VIEWS: PackedStringArray = ["Material", "Base color", "Roughness", "Metallic", "Height", "Normal", "Emission"]
const FILE_MAGIC := "PAINTCRAFT1"
const VERSION_TEXT := "PaintCraft 1.0"
const CAMERA_PRESETS: Array = [["Default camera", 0.6, 0.35], ["Front", 0.0, 0.0], ["Back", PI, 0.0], ["Left", -PI * 0.5, 0.0], ["Right", PI * 0.5, 0.0], ["Top", 0.0, 1.5]]

var _doc: Node
var _picker := PCMesh.new()
var _mesh_source: String = "builtin:Sphere"

# 3D view
var _view_root: Control
var _svc: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _mesh_inst: MeshInstance3D
var _overlay: Control
var _mat: StandardMaterial3D
var _unlit: StandardMaterial3D
var _yaw: float = 0.6
var _pitch: float = 0.35
var _dist: float = 2.5
var _target: Vector3 = Vector3.ZERO
var _orbiting: bool = false
var _panning: bool = false
var _mouse: Vector2 = Vector2.ZERO
var _mouse_in: bool = false

# painting state
var _tool: int = Tool.BRUSH
var _painting: bool = false
var _last: Dictionary = {}
var _sym: bool = false
var _sel: int = 0                       # selected layer index in _doc.layers
var _project_path: String = ""
var _busy: bool = false

# controls
var _tool_buttons: Array[Button] = []
var _sym_button: Button
var _radius: HSlider
var _opacity: HSlider
var _hardness: HSlider
var _spacing: HSlider
var _chan_check: Array[CheckBox] = []
var _col_base: ColorPickerButton
var _col_emit: ColorPickerButton
var _val_rough: HSlider
var _val_metal: HSlider
var _val_height: HSlider
var _layer_tree: Tree
var _layers_panel: Control
var _right_tabs: TabContainer
var _brush_preview: Control
var _mat_preview: Control
var _status_right: Label
var _cam_option: OptionButton
var _view2_option: OptionButton
var _uv_root: Control
var _uv_tex: TextureRect
var _uv_overlay: Control
var _uv_mouse: Vector2 = Vector2.ZERO
var _uv_mouse_in: bool = false
var _painting_2d: bool = false
var _val_labels: Dictionary = {}
var _layer_name: LineEdit
var _layer_visible: CheckBox
var _layer_opacity: HSlider
var _layer_blend: OptionButton
var _mesh_option: OptionButton
var _res_option: OptionButton
var _view_option: OptionButton
var _normal_strength: HSlider
var _export_folder: LineEdit
var _export_name: LineEdit
var _export_preset: OptionButton
var _status: Label
var _file_save: EditorFileDialog
var _file_open: EditorFileDialog
var _file_mesh: EditorFileDialog


func _get_id() -> String:
	return "paintcraft"


func _get_title() -> String:
	return "PaintCraft"


func _get_icon_name() -> String:
	return "CanvasItemMaterial"


# --- UI -----------------------------------------------------------------------------------------

func _register() -> void:
	_doc = PCDoc.new()
	add_child(_doc)  # its _ready builds the compositing viewports
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)

	# Screen plan (Substance Painter style): menu row, tool options row, then
	# tool column | 3D viewport | 2D (texture) viewport | Layers + properties | dock strip, and a status bar.
	_build_menu_bar()
	_build_options_bar()

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	body.add_child(_build_tool_column())

	var center := HSplitContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	_build_view()
	_view_root.custom_minimum_size = Vector2(300, 260)
	center.add_child(_pane(_build_header_3d(), _view_root))
	_build_uv_view()
	center.add_child(_pane(_build_header_2d(), _uv_root))

	body.add_child(_build_right_column())
	body.add_child(_build_dock_strip())

	var bar := HBoxContainer.new()
	add_child(bar)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(1, 1, 1, 0.7)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_status)
	_status_right = Label.new()
	_status_right.modulate = Color(1, 1, 1, 0.7)
	bar.add_child(_status_right)

	_build_dialogs()

	_doc.layers_changed.connect(_refresh_layers)
	_doc.textures_created.connect(_bind_textures)
	_doc.new_document(1024)
	_set_mesh(_mesh_source)
	_say("Left mouse paints, right mouse orbits, middle pans, wheel zooms. Click the 3D view first for the keyboard shortcuts.")


func _icon(icon_name: String) -> Texture2D:
	# Our own drawn icon first (the same style as PhotoCraft's), so a missing Godot icon never turns into a letter.
	var drawn := preload("res://addons/zetra_blue/studio/zb_icons.gd").make(icon_name)
	if drawn != null:
		return drawn
	var et := EditorInterface.get_editor_theme()
	if et != null and et.has_icon(icon_name, "EditorIcons"):
		return et.get_icon(icon_name, "EditorIcons")
	return null


func _menu(title: String, items: Array, handler: Callable) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = title
	mb.flat = true
	var pm := mb.get_popup()
	for i in items.size():
		if String(items[i]) == "-":
			pm.add_separator()
		else:
			pm.add_item(String(items[i]), i)
	pm.id_pressed.connect(func(id: int) -> void: handler.call(String(items[id])))
	return mb


func _icon_btn(icon_name: String, fallback: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = _icon(icon_name)
	if b.icon == null:
		b.text = fallback
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


## A viewport with a small header row above it (the camera / channel drop-downs).
func _pane(header: Control, content: Control) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.add_child(header)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(content)
	return v


func _build_menu_bar() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_menu("File", ["New", "Open...", "Save", "Save as...", "-", "Export textures", "Export Godot material (.tres)"], _on_menu_file))
	bar.add_child(_menu("Edit", ["Undo", "Redo", "-", "Clear ticked channels"], _on_menu_edit))
	bar.add_child(_menu("Viewport", Array(VIEWS), _on_menu_viewport))
	bar.add_child(_menu("Help", ["Controls"], _on_menu_help))


func _on_menu_file(item: String) -> void:
	match item:
		"New": _on_new()
		"Open...": _file_open.popup_centered_ratio(0.6)
		"Save": _on_save()
		"Save as...": _file_save.popup_centered_ratio(0.6)
		"Export textures": _export(false)
		"Export Godot material (.tres)": _export(true)


func _on_menu_edit(item: String) -> void:
	match item:
		"Undo": _on_undo()
		"Redo": _on_redo()
		"Clear ticked channels": _on_clear_layer()


func _on_menu_viewport(item: String) -> void:
	var i := VIEWS.find(item)
	if i >= 0:
		_view_option.select(i)
		_view2_option.select(i)
		_apply_view()


func _on_menu_help(_item: String) -> void:
	var d := AcceptDialog.new()
	d.title = "PaintCraft controls"
	d.dialog_text = "3D view: left mouse paints, right mouse (or Alt + left) orbits, middle mouse pans, wheel zooms.\n2D view: left mouse paints straight onto the texture.\nKeys (view focused): B brush, E eraser, G fill, I picker, X symmetry (3D), [ ] size, Ctrl+Z / Ctrl+Y."
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	EditorInterface.get_base_control().add_child(d)
	d.popup_centered()


# Tool options row: Size, Flow, Hardness, Spacing, symmetry, undo / redo.
func _build_options_bar() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	_radius = _slider(2, 200, 1, 40, _on_brush_changed)
	_opacity = _slider(0.02, 1.0, 0.01, 1.0, _on_brush_changed)
	_hardness = _slider(0.0, 1.0, 0.01, 0.6, _on_brush_changed)
	_spacing = _slider(0.05, 1.0, 0.01, 0.2, _on_brush_changed)
	_opt_slider(bar, "Size", _radius)
	_opt_slider(bar, "Flow", _opacity)
	_opt_slider(bar, "Hardness", _hardness)
	_opt_slider(bar, "Spacing", _spacing)
	_sym_button = Button.new()
	_sym_button.text = "Symmetry X"
	_sym_button.toggle_mode = true
	_sym_button.toggled.connect(func(on: bool): _sym = on)
	bar.add_child(_sym_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_icon_btn("UndoRedo", "Undo", "Undo (Ctrl+Z)", _on_undo))
	bar.add_child(_icon_btn("Redo", "Redo", "Redo (Ctrl+Y)", _on_redo))
	_on_brush_changed(0.0)


func _opt_slider(parent: Control, text: String, s: HSlider) -> void:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.7)
	parent.add_child(l)
	s.custom_minimum_size = Vector2(90, 0)
	s.size_flags_horizontal = Control.SIZE_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(34, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(v)
	_val_labels[s] = v


func _on_brush_changed(_v: float) -> void:
	for s in _val_labels:
		var sl := s as HSlider
		var shown: float = sl.value if sl == _radius else sl.value * 100.0
		(_val_labels[s] as Label).text = "%d" % int(round(shown))
	if _overlay != null:
		_overlay.queue_redraw()
	if _uv_overlay != null:
		_uv_overlay.queue_redraw()
	_refresh_previews()


func _build_tool_column() -> Control:
	var col := VBoxContainer.new()
	var group := ButtonGroup.new()
	var keys: PackedStringArray = ["B", "E", "G", "I"]
	for i in TOOL_NAMES.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.tooltip_text = "%s (%s)" % [TOOL_NAMES[i], keys[i]]
		b.icon = _icon(TOOL_ICONS[i])
		if b.icon == null:
			b.text = TOOL_NAMES[i].left(1)
		b.button_pressed = i == Tool.BRUSH
		b.pressed.connect(_set_tool.bind(i))
		col.add_child(b)
		_tool_buttons.append(b)
	return col


func _build_header_3d() -> Control:
	var h := HBoxContainer.new()
	_cam_option = OptionButton.new()
	for p in CAMERA_PRESETS:
		_cam_option.add_item(String(p[0]))
	_cam_option.item_selected.connect(_set_camera_preset)
	h.add_child(_cam_option)
	_view_option = OptionButton.new()
	for v in VIEWS:
		_view_option.add_item(v)
	_view_option.item_selected.connect(func(_i: int): _apply_view())
	h.add_child(_view_option)
	return h


func _build_header_2d() -> Control:
	var h := HBoxContainer.new()
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	_view2_option = OptionButton.new()
	for v in VIEWS:
		_view2_option.add_item(v)
	_view2_option.item_selected.connect(func(_i: int): _apply_view())
	h.add_child(_view2_option)
	return h


func _set_camera_preset(i: int) -> void:
	var p: Array = CAMERA_PRESETS[clampi(i, 0, CAMERA_PRESETS.size() - 1)]
	_yaw = float(p[1])
	_pitch = float(p[2])
	_target = Vector3.ZERO
	_update_cam()


# 2D view: the texture itself, flat. Painting here writes straight into the layer.
func _build_uv_view() -> void:
	_uv_root = Control.new()
	_uv_root.custom_minimum_size = Vector2(240, 260)
	_uv_root.clip_contents = true
	var bg := ColorRect.new()
	bg.color = Color(0.17, 0.17, 0.17)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_uv_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_uv_tex = TextureRect.new()
	_uv_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_uv_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_uv_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_uv_root.add_child(_uv_tex)
	_uv_overlay = Control.new()
	_uv_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_uv_overlay.focus_mode = Control.FOCUS_ALL
	_uv_overlay.mouse_default_cursor_shape = Control.CURSOR_CROSS
	_uv_overlay.gui_input.connect(_on_uv_input)
	_uv_overlay.draw.connect(_draw_uv_cursor)
	_uv_overlay.mouse_entered.connect(func():
		_uv_mouse_in = true
		_uv_overlay.queue_redraw())
	_uv_overlay.mouse_exited.connect(func():
		_uv_mouse_in = false
		_uv_overlay.queue_redraw())
	_uv_root.add_child(_uv_overlay)
	_uv_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_uv_root.resized.connect(_layout_uv)


func _uv_rect() -> Rect2:
	var s := _uv_root.size
	var side := maxf(minf(s.x, s.y) - 24.0, 16.0)
	return Rect2((s - Vector2(side, side)) * 0.5, Vector2(side, side))


func _layout_uv() -> void:
	var r := _uv_rect()
	_uv_tex.position = r.position
	_uv_tex.size = r.size
	_uv_overlay.queue_redraw()


func _draw_uv_cursor() -> void:
	var r := _uv_rect()
	_uv_overlay.draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
	if not _uv_mouse_in or _tool == Tool.FILL or not r.has_point(_uv_mouse):
		return
	var rad: float = _radius.value if _tool != Tool.PICKER else 6.0
	_uv_overlay.draw_arc(_uv_mouse, rad, 0.0, TAU, 48, Color(0, 0, 0, 0.7), 3.0)
	_uv_overlay.draw_arc(_uv_mouse, rad, 0.0, TAU, 48, Color(1, 1, 1, 0.95), 1.5)


func _on_uv_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_uv_overlay.grab_focus()
				_begin_paint_2d(mb.position)
			else:
				_end_paint_2d()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		_uv_mouse = mm.position
		_uv_overlay.queue_redraw()
		if _painting_2d:
			_paint_move_2d(mm.position)
	elif ev is InputEventKey:
		var k := ev as InputEventKey
		if k.pressed and not k.echo:
			_on_key(k)


func _begin_paint_2d(pos: Vector2) -> void:
	var r := _uv_rect()
	if _doc.layers.is_empty() or not r.has_point(pos):
		return
	if _tool == Tool.PICKER:
		_pick_at_uv((pos - r.position) / r.size)
		return
	var chans: Array = _active_channels()
	if chans.is_empty():
		_say("Tick at least one channel (Base color, Roughness...) to paint.")
		return
	if _tool == Tool.FILL:
		_do_fill(chans)
		return
	_doc.begin_stroke(_cur_layer(), chans)
	_painting_2d = true
	_last = {}
	_paint_move_2d(pos)


func _end_paint_2d() -> void:
	if _painting_2d:
		_painting_2d = false
		_doc.end_stroke()
		_refresh_layers()


func _paint_move_2d(pos: Vector2) -> void:
	var r := _uv_rect()
	if not r.grow(2.0).has_point(pos):
		_last.erase(0)
		return
	var layer: PCDoc.Layer = _cur_layer()
	var chans: Array = _active_channels()
	var tex: Vector2 = ((pos - r.position) / r.size).clamp(Vector2.ZERO, Vector2.ONE) * float(_doc.res)
	var radius: float = clampf(_radius.value * float(_doc.res) / r.size.x, 0.75, float(_doc.res) * 0.5)
	var spacing: float = maxf(1.0, radius * _spacing.value)
	var points: Array = [tex]
	if _last.has(0):
		var a: Vector2 = _last[0]
		var dist: float = a.distance_to(tex)
		if dist <= spacing:
			return
		points = []
		var n: int = int(dist / spacing)
		for k in range(1, n + 1):
			points.append(a.lerp(tex, float(k) / float(n)))
	for p in points:
		var pt: Vector2 = p
		for ch in chans:
			PCBrush.stamp(layer.images[ch], pt.x, pt.y, radius, _hardness.value, _opacity.value,
				_channel_color(int(ch)), _tool == Tool.ERASER)
	_last[0] = tex
	for ch in chans:
		_doc.touch(layer, int(ch))


# Right column: Layers on top, then the Properties / Texture Set Settings / Export tabs.
func _build_right_column() -> Control:
	var right := VSplitContainer.new()
	right.custom_minimum_size = Vector2(320, 0)
	_layers_panel = _build_layers_panel()
	right.add_child(_layers_panel)
	_right_tabs = TabContainer.new()
	_right_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_tabs.custom_minimum_size = Vector2(0, 240)
	right.add_child(_right_tabs)
	_right_tabs.add_child(_build_paint_tab())
	_right_tabs.add_child(_build_texset_tab())
	_right_tabs.add_child(_build_export_tab())
	return right


func _build_layers_panel() -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pc.custom_minimum_size = Vector2(0, 200)
	var v := VBoxContainer.new()
	pc.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Label.new()
	t.text = "LAYERS"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(_icon_btn("Add", "+", "Add layer", _layer_add))
	head.add_child(_icon_btn("Duplicate", "Dup", "Duplicate layer", _layer_dup))
	head.add_child(_icon_btn("MoveUp", "Up", "Move layer up", _layer_move.bind(1)))
	head.add_child(_icon_btn("MoveDown", "Dn", "Move layer down", _layer_move.bind(-1)))
	head.add_child(_icon_btn("Clear", "Clr", "Clear the ticked channels of this layer", _on_clear_layer))
	head.add_child(_icon_btn("Remove", "Del", "Delete layer", _layer_del))

	_layer_tree = Tree.new()
	_layer_tree.columns = 3
	_layer_tree.hide_root = true
	_layer_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layer_tree.set_column_expand(0, false)
	_layer_tree.set_column_custom_minimum_width(0, 28)
	_layer_tree.set_column_expand(2, false)
	_layer_tree.set_column_custom_minimum_width(2, 84)
	_layer_tree.item_selected.connect(_on_layer_tree_selected)
	_layer_tree.item_edited.connect(_on_layer_tree_edited)
	v.add_child(_layer_tree)

	_layer_name = LineEdit.new()
	_layer_name.text_submitted.connect(_on_layer_props)
	_layer_name.focus_exited.connect(func(): _on_layer_props(""))
	_row(v, "Name", _layer_name)
	_layer_visible = CheckBox.new()
	_layer_visible.text = "Visible"
	_layer_visible.button_pressed = true
	_layer_visible.toggled.connect(func(_on: bool): _on_layer_props(""))
	v.add_child(_layer_visible)
	_layer_opacity = _slider(0, 1, 0.01, 1.0, func(_v: float): _on_layer_props(""))
	_row(v, "Opacity", _layer_opacity)
	_layer_blend = OptionButton.new()
	for b in PCDoc.BLEND_NAMES:
		_layer_blend.add_item(b)
	_layer_blend.item_selected.connect(func(_i: int): _on_layer_props(""))
	_row(v, "Blend", _layer_blend)
	return pc


func _layer_add() -> void:
	var l: PCDoc.Layer = _doc.add_layer("", _sel + 1)
	_sel = _doc.layers.find(l)
	_refresh_layers()


func _layer_dup() -> void:
	var l: PCDoc.Layer = _doc.duplicate_layer(_cur_layer())
	_sel = _doc.layers.find(l)
	_refresh_layers()


func _layer_del() -> void:
	_doc.remove_layer(_cur_layer())
	_sel = clampi(_sel, 0, _doc.layers.size() - 1)
	_refresh_layers()


func _layer_move(dir: int) -> void:
	_doc.move_layer(_cur_layer(), dir)
	_sel = clampi(_sel + dir, 0, _doc.layers.size() - 1)
	_refresh_layers()


# Properties - Paint: brush and material previews, then one block per channel the brush paints.
func _build_paint_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Properties - Paint"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(side)

	var prev := HBoxContainer.new()
	side.add_child(prev)
	_brush_preview = Control.new()
	_brush_preview.custom_minimum_size = Vector2(150, 90)
	_brush_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brush_preview.draw.connect(_draw_brush_preview)
	prev.add_child(_brush_preview)
	_mat_preview = Control.new()
	_mat_preview.custom_minimum_size = Vector2(90, 90)
	_mat_preview.draw.connect(_draw_mat_preview)
	prev.add_child(_mat_preview)

	var names: PackedStringArray = PCDoc.CH_NAMES
	for ch in PCDoc.CHANNELS:
		var c := CheckBox.new()
		c.text = names[ch]
		c.button_pressed = ch <= 1
		_chan_check.append(c)
	_col_base = ColorPickerButton.new()
	_col_base.color = Color(0.85, 0.35, 0.25)
	_col_base.custom_minimum_size = Vector2(0, 24)
	_col_base.color_changed.connect(func(_c: Color): _refresh_previews())
	_col_emit = ColorPickerButton.new()
	_col_emit.color = Color(1.0, 0.8, 0.3)
	_col_emit.custom_minimum_size = Vector2(0, 24)
	_val_rough = _slider(0, 1, 0.01, 0.5, func(_v: float): _refresh_previews())
	_val_metal = _slider(0, 1, 0.01, 0.0, func(_v: float): _refresh_previews())
	_val_height = _slider(0, 1, 0.01, 0.8)
	var pairs: Array = [[0, _col_base], [1, _val_rough], [2, _val_metal], [3, _val_height], [4, _col_emit]]
	for pr in pairs:
		side.add_child(HSeparator.new())
		side.add_child(_chan_check[int(pr[0])])
		var ctl := pr[1] as Control
		ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_child(ctl)
	return scroll


func _refresh_previews() -> void:
	if _brush_preview != null:
		_brush_preview.queue_redraw()
	if _mat_preview != null:
		_mat_preview.queue_redraw()


func _draw_brush_preview() -> void:
	var c := _brush_preview
	var sz := c.size
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.12, 0.12, 0.13))
	var hard: float = _hardness.value
	var flow: float = _opacity.value
	var r: float = clampf(_radius.value / 200.0, 0.08, 1.0) * sz.y * 0.4
	var n := 36
	for i in n + 1:
		var t := float(i) / float(n)
		var p := Vector2(lerpf(r + 4.0, sz.x - r - 4.0, t), sz.y * 0.5 + sin(t * TAU) * sz.y * 0.2)
		for k in 4:
			var f := float(k) / 3.0
			c.draw_circle(p, r * (1.0 - f * (1.0 - hard) * 0.85), Color(0.78, 0.78, 0.8, flow * 0.12))


func _draw_mat_preview() -> void:
	var c := _mat_preview
	var centre := c.size * 0.5
	var r := minf(c.size.x, c.size.y) * 0.45
	var base: Color = _col_base.color if _col_base != null else Color(0.8, 0.8, 0.8)
	var rough: float = _val_rough.value if _val_rough != null else 0.5
	var metal: float = _val_metal.value if _val_metal != null else 0.0
	base = base.darkened(metal * 0.5)
	for k in 24:
		var f := float(k) / 23.0
		var col := base.darkened(0.55 * (1.0 - f))
		c.draw_circle(centre + Vector2(-r, -r) * 0.25 * f, r * (1.0 - f * 0.8), col)
	c.draw_circle(centre + Vector2(-r, -r) * 0.4, r * lerpf(0.12, 0.35, rough), Color(1, 1, 1, lerpf(0.55, 0.12, rough)))


func _build_texset_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Texture Set Settings"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(side)
	_mesh_option = OptionButton.new()
	for s in PCMesh.BUILTIN:
		_mesh_option.add_item(s)
	_mesh_option.item_selected.connect(func(i: int): _set_mesh("builtin:" + PCMesh.BUILTIN[i]))
	_row(side, "Mesh", _mesh_option)
	side.add_child(_btn("Import model...", func(): _file_mesh.popup_centered_ratio(0.7)))
	side.add_child(_btn("Use selected node", _on_use_selected))
	_res_option = OptionButton.new()
	for r in RESOLUTIONS:
		_res_option.add_item("%d x %d" % [r, r])
	_res_option.select(1)
	_res_option.item_selected.connect(_on_resolution)
	_row(side, "Size", _res_option)
	_normal_strength = _slider(0.5, 40.0, 0.5, 8.0, func(v: float): _doc.normal_strength = v)
	_row(side, "Bump", _normal_strength)
	return scroll


func _build_export_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Export"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(side)
	_export_name = LineEdit.new()
	_export_name.text = "paint"
	_row(side, "Name", _export_name)
	_export_folder = LineEdit.new()
	_export_folder.text = "res://paintcraft_out"
	_row(side, "Folder", _export_folder)
	_export_preset = OptionButton.new()
	for p in PCExport.PRESETS:
		_export_preset.add_item(String(p["label"]))
	_export_preset.select(0)
	side.add_child(_export_preset)
	side.add_child(_btn("Export textures", func(): _export(false)))
	side.add_child(_btn("Godot material (.tres) + textures", func(): _export(true)))
	return scroll


# The thin strip of dock buttons on the far right: show or hide the Layers and Properties docks.
func _build_dock_strip() -> Control:
	var col := VBoxContainer.new()
	for spec in [["Layers", "L", "Show / hide the Layers panel"], ["Properties", "P", "Show / hide the Properties panel"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = true
		b.text = String(spec[1])
		b.tooltip_text = String(spec[2])
		var which: String = String(spec[0])
		b.toggled.connect(func(on: bool) -> void:
			if which == "Layers":
				_layers_panel.visible = on
			else:
				_right_tabs.visible = on)
		col.add_child(b)
	return col


func _blend_short(b: int) -> String:
	return ["Norm", "Add", "Sub", "Mult"][clampi(b, 0, 3)]


func _layer_thumb(l: PCDoc.Layer) -> Texture2D:
	var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	im.fill(Color(0.25, 0.25, 0.25))
	var src: Image = l.images[0]
	if src != null:
		var w := src.get_width()
		var h := src.get_height()
		for y in 32:
			for x in 32:
				var c := src.get_pixel(int((float(x) + 0.5) / 32.0 * float(w)), int((float(y) + 0.5) / 32.0 * float(h)))
				var bg := im.get_pixel(x, y)
				im.set_pixel(x, y, bg.lerp(Color(c.r, c.g, c.b, 1.0), c.a))
	return ImageTexture.create_from_image(im)


func _update_status_right() -> void:
	if _status_right != null and _doc != null:
		_status_right.text = "Texture %d x %d     Layers %d     %s" % [_doc.res, _doc.res, _doc.layers.size(), VERSION_TEXT]


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _slider(lo: float, hi: float, step: float, value: float, cb: Callable = Callable()) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(140, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if cb.is_valid():
		s.value_changed.connect(cb)
	return s


func _row(parent: Control, text: String, control: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(80, 0)
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	parent.add_child(h)


func _title(parent: Control, text: String) -> void:
	parent.add_child(HSeparator.new())
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	parent.add_child(l)


func _build_view() -> void:
	_view_root = Control.new()
	_view_root.custom_minimum_size = Vector2(480, 360)
	_view_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view_root.clip_contents = true

	_svc = SubViewportContainer.new()
	_svc.stretch = true
	_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view_root.add_child(_svc)

	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.handle_input_locally = false
	_svc.add_child(_vp)

	_cam = Camera3D.new()
	_cam.fov = 40.0
	_vp.add_child(_cam)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, -35.0, 0.0)
	sun.light_energy = 1.2
	_vp.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.5, 0.75)
	sky_mat.sky_horizon_color = Color(0.75, 0.8, 0.85)
	sky_mat.ground_horizon_color = Color(0.45, 0.45, 0.45)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.22)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.17, 0.19)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	_mat = StandardMaterial3D.new()
	_mat.roughness = 1.0
	_mat.metallic = 1.0
	_mat.metallic_specular = 0.5
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_unlit = StandardMaterial3D.new()
	_unlit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_unlit.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.material_override = _mat
	_vp.add_child(_mesh_inst)

	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.focus_mode = Control.FOCUS_ALL
	_overlay.mouse_default_cursor_shape = Control.CURSOR_CROSS
	_overlay.gui_input.connect(_on_view_input)
	_overlay.draw.connect(_draw_cursor)
	_overlay.mouse_entered.connect(func():
		_mouse_in = true
		_overlay.queue_redraw())
	_overlay.mouse_exited.connect(func():
		_mouse_in = false
		_overlay.queue_redraw())
	_view_root.add_child(_overlay)


func _build_dialogs() -> void:
	_file_save = EditorFileDialog.new()
	_file_save.access = EditorFileDialog.ACCESS_RESOURCES
	_file_save.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_file_save.add_filter("*.paintcraft", "PaintCraft project")
	_file_save.file_selected.connect(func(p: String):
		_project_path = p if p.ends_with(".paintcraft") else p + ".paintcraft"
		_save_project())
	_file_open = EditorFileDialog.new()
	_file_open.access = EditorFileDialog.ACCESS_RESOURCES
	_file_open.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_open.add_filter("*.paintcraft", "PaintCraft project")
	_file_open.file_selected.connect(_open_project)
	_file_mesh = EditorFileDialog.new()
	_file_mesh.access = EditorFileDialog.ACCESS_RESOURCES
	_file_mesh.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_mesh.add_filter("*.glb, *.gltf, *.fbx, *.obj, *.tres, *.res", "Models")
	_file_mesh.file_selected.connect(func(p: String): _set_mesh(p))
	for d in [_file_save, _file_open, _file_mesh]:
		EditorInterface.get_base_control().add_child(d)


func _exit_tree() -> void:
	for d in [_file_save, _file_open, _file_mesh]:
		if is_instance_valid(d):
			d.queue_free()


func _open(_extra = null) -> void:
	_refresh_layers()


func _say(text: String) -> void:
	if _status != null:
		_status.text = text


# --- mesh and material --------------------------------------------------------------------------

func _set_mesh(source: String) -> void:
	var m: Mesh = null
	if source.begins_with("builtin:"):
		m = PCMesh.builtin(source.trim_prefix("builtin:"))
	else:
		var res: Resource = load(source)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			m = PCMesh.find_mesh(inst)
			inst.free()
		elif res is Mesh:
			m = res as Mesh
	if m == null:
		_say("Could not get a mesh from %s." % source)
		return
	if not _picker.setup(m):
		_say("That mesh has no UV coordinates (or no triangles), so it cannot be painted. Unwrap it in Blender first.")
		return
	_mesh_source = source
	_mesh_inst.mesh = m
	var box: AABB = m.get_aabb()
	_target = box.get_center()
	_dist = maxf(box.size.length() * 1.3, 0.5)
	_update_cam()
	_apply_view()
	_say("Painting on %s." % source.trim_prefix("builtin:"))


func _on_use_selected() -> void:
	for n in EditorInterface.get_selection().get_selected_nodes():
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null:
			var path: String = mi.mesh.resource_path
			if path != "" and not path.contains("::"):
				_set_mesh(path)
			else:
				# A mesh built into a scene (no file of its own): use the object directly.
				if _picker.setup(mi.mesh):
					_mesh_source = "selection"
					_mesh_inst.mesh = mi.mesh
					var box: AABB = mi.mesh.get_aabb()
					_target = box.get_center()
					_dist = maxf(box.size.length() * 1.3, 0.5)
					_update_cam()
					_apply_view()
					_say("Painting on the mesh of %s (it is not saved in the project file)." % mi.name)
				else:
					_say("The selected mesh has no UVs.")
			return
	_say("Select a MeshInstance3D in the scene tree first.")


func _bind_textures() -> void:
	var d: Array = _doc.display
	_mat.albedo_texture = d[0]
	_mat.roughness_texture = d[1]
	_mat.metallic_texture = d[2]
	_mat.normal_enabled = d[5] != null
	_mat.normal_texture = d[5]
	_mat.emission_enabled = d[4] != null
	_mat.emission_texture = d[4]
	_mat.emission_energy_multiplier = 1.0
	_apply_view()


func _apply_view() -> void:
	if _uv_tex != null and _doc != null and _view2_option != null:
		var slot2: Array = [0, 0, 1, 2, 3, 5, 4]   # view index -> _doc.display slot
		_uv_tex.texture = _doc.display[int(slot2[_view2_option.selected])]
	if _mesh_inst == null:
		return
	var v: int = _view_option.selected if _view_option != null else 0
	if v == 0:
		_mesh_inst.material_override = _mat
		return
	# Single-channel views: Base, Roughness, Metallic, Height, Normal, Emission.
	var slot: Array = [0, 1, 2, 3, 5, 4]
	_unlit.albedo_texture = _doc.display[int(slot[v - 1])]
	_mesh_inst.material_override = _unlit


func _on_resolution(i: int) -> void:
	_doc.set_resolution(int(RESOLUTIONS[i]))
	_say("Texture size %d x %d (existing paint was resampled; undo history cleared)." % [RESOLUTIONS[i], RESOLUTIONS[i]])


# --- camera -------------------------------------------------------------------------------------

func _update_cam() -> void:
	_pitch = clampf(_pitch, -1.5, 1.5)
	_dist = clampf(_dist, 0.1, 200.0)
	var off := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw)) * _dist
	_cam.look_at_from_position(_target + off, _target, Vector3.UP)


# --- input --------------------------------------------------------------------------------------

func _on_view_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_overlay.grab_focus()
				if mb.alt_pressed:
					_orbiting = mb.pressed
				elif mb.pressed:
					_begin_paint(mb.position)
				else:
					_end_paint()
			MOUSE_BUTTON_RIGHT:
				_orbiting = mb.pressed
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_dist *= 0.9
					_update_cam()
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_dist /= 0.9
					_update_cam()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		_mouse = mm.position
		_overlay.queue_redraw()
		if _orbiting:
			_yaw -= mm.relative.x * 0.01
			_pitch += mm.relative.y * 0.01
			_update_cam()
		elif _panning:
			var k: float = _dist * 0.0015
			var b: Basis = _cam.global_transform.basis
			_target += (-b.x * mm.relative.x + b.y * mm.relative.y) * k
			_update_cam()
		elif _painting:
			_paint_move(mm.position)
	elif ev is InputEventKey:
		var k := ev as InputEventKey
		if k.pressed and not k.echo:
			_on_key(k)


func _on_key(k: InputEventKey) -> void:
	if k.ctrl_pressed or k.meta_pressed:
		if k.keycode == KEY_Z and not k.shift_pressed:
			_on_undo()
			_overlay.accept_event()
		elif k.keycode == KEY_Y or (k.keycode == KEY_Z and k.shift_pressed):
			_on_redo()
			_overlay.accept_event()
		return
	match k.keycode:
		KEY_B:
			_set_tool(Tool.BRUSH)
		KEY_E:
			_set_tool(Tool.ERASER)
		KEY_G:
			_set_tool(Tool.FILL)
		KEY_I:
			_set_tool(Tool.PICKER)
		KEY_X:
			_sym_button.button_pressed = not _sym_button.button_pressed
		KEY_BRACKETLEFT:
			_radius.value = maxf(_radius.min_value, _radius.value - 4.0)
		KEY_BRACKETRIGHT:
			_radius.value += 4.0
		_:
			return
	_overlay.accept_event()


func _set_tool(t: int) -> void:
	_tool = t
	for i in _tool_buttons.size():
		_tool_buttons[i].set_pressed_no_signal(i == t)


func _draw_cursor() -> void:
	if not _mouse_in or _tool == Tool.FILL:
		return
	var r: float = _radius.value if _tool != Tool.PICKER else 6.0
	_overlay.draw_arc(_mouse, r, 0.0, TAU, 48, Color(0, 0, 0, 0.7), 3.0)
	_overlay.draw_arc(_mouse, r, 0.0, TAU, 48, Color(1, 1, 1, 0.95), 1.5)
	if _sym:
		var mirror: Vector2 = _screen_mirror(_mouse)
		_overlay.draw_arc(mirror, r, 0.0, TAU, 48, Color(1, 0.85, 0.3, 0.6), 1.5)


## Where the mirrored brush lands on screen (only for the cursor ring; painting mirrors the ray).
func _screen_mirror(pos: Vector2) -> Vector2:
	var hit: Dictionary = _pick(pos, false)
	if hit.is_empty():
		return pos
	var p: Vector3 = hit["position"]
	p.x = -p.x
	return _cam.unproject_position(_mesh_inst.global_transform * p)


# --- painting -----------------------------------------------------------------------------------

func _cur_layer() -> PCDoc.Layer:
	_sel = clampi(_sel, 0, _doc.layers.size() - 1)
	return _doc.layers[_sel]


func _active_channels() -> Array:
	var out: Array = []
	for ch in PCDoc.CHANNELS:
		if _chan_check[ch].button_pressed:
			out.append(ch)
	return out


func _channel_color(ch: int) -> Color:
	match ch:
		0:
			return Color(_col_base.color, 1.0)
		1:
			return Color(_val_rough.value, _val_rough.value, _val_rough.value, 1.0)
		2:
			return Color(_val_metal.value, _val_metal.value, _val_metal.value, 1.0)
		3:
			return Color(_val_height.value, _val_height.value, _val_height.value, 1.0)
	return Color(_col_emit.color, 1.0)


## Ray under the mouse -> hit on the mesh (see PCMesh.pick), optionally mirrored across x = 0.
func _pick(pos: Vector2, mirror: bool) -> Dictionary:
	var o: Vector3 = _cam.project_ray_origin(pos)
	var d: Vector3 = _cam.project_ray_normal(pos)
	var inv: Transform3D = _mesh_inst.global_transform.affine_inverse()
	var lo: Vector3 = inv * o
	var ld: Vector3 = (inv.basis * d).normalized()
	if mirror:
		lo.x = -lo.x
		ld.x = -ld.x
	var hit: Dictionary = _picker.pick(lo, ld)
	if not hit.is_empty():
		hit["world"] = _mesh_inst.global_transform * (hit["position"] as Vector3)
	return hit


## Brush radius in screen pixels -> radius in texels at this spot of the model.
func _texel_radius(hit: Dictionary) -> float:
	var world: Vector3 = hit["world"]
	var dist: float = maxf(_cam.global_position.distance_to(world), 0.001)
	var px_per_unit: float = float(_vp.size.y) / (2.0 * dist * tan(deg_to_rad(_cam.fov) * 0.5))
	var mesh_area: float = maxf(float(hit["mesh_area"]), 1e-12)
	var texels_per_unit: float = sqrt(float(hit["uv_area"]) * float(_doc.res) * float(_doc.res) / mesh_area)
	return clampf(_radius.value / px_per_unit * texels_per_unit, 0.75, float(_doc.res) * 0.5)


func _begin_paint(pos: Vector2) -> void:
	if _doc.layers.is_empty():
		return
	if _tool == Tool.PICKER:
		_pick_color(pos)
		return
	var chans: Array = _active_channels()
	if chans.is_empty():
		_say("Tick at least one channel (Base color, Roughness...) to paint.")
		return
	if _tool == Tool.FILL:
		_do_fill(chans)
		return
	_doc.begin_stroke(_cur_layer(), chans)
	_painting = true
	_last = {}
	_paint_move(pos)


func _end_paint() -> void:
	if _painting:
		_painting = false
		_doc.end_stroke()
		_refresh_layers()


func _paint_move(pos: Vector2) -> void:
	var layer: PCDoc.Layer = _cur_layer()
	var chans: Array = _active_channels()
	var sides: int = 2 if _sym else 1
	for i in sides:
		var hit: Dictionary = _pick(pos, i == 1)
		if hit.is_empty():
			_last.erase(i)
			continue
		var tex: Vector2 = (hit["uv"] as Vector2) * float(_doc.res)
		var radius: float = _texel_radius(hit)
		var spacing: float = maxf(1.0, radius * _spacing.value)
		var points: Array = [tex]
		if _last.has(i):
			var a: Vector2 = _last[i]
			var dist: float = a.distance_to(tex)
			if dist <= spacing:
				continue  # not moved far enough for another dab
			if dist < float(_doc.res) * 0.15:  # a jump across a UV seam is not connected
				points = []
				var n: int = int(dist / spacing)
				for k in range(1, n + 1):
					points.append(a.lerp(tex, float(k) / float(n)))
		for p in points:
			for ch in chans:
				PCBrush.stamp(layer.images[ch], (p as Vector2).x, (p as Vector2).y, radius,
					_hardness.value, _opacity.value, _channel_color(int(ch)), _tool == Tool.ERASER)
		_last[i] = tex
	for ch in chans:
		_doc.touch(layer, int(ch))


func _do_fill(chans: Array) -> void:
	var layer: PCDoc.Layer = _cur_layer()
	_doc.begin_stroke(layer, chans)
	for ch in chans:
		var img: Image = layer.images[ch]
		img.fill(Color(0, 0, 0, 0) if _tool == Tool.ERASER else _channel_color(int(ch)))
		_doc.touch(layer, int(ch))
	_doc.end_stroke()
	_say("Filled the layer.")


func _pick_color(pos: Vector2) -> void:
	var hit: Dictionary = _pick(pos, false)
	if hit.is_empty():
		return
	_pick_at_uv(hit["uv"])


func _pick_at_uv(uv: Vector2) -> void:
	var px := Vector2i(clampi(int(uv.x * _doc.res), 0, _doc.res - 1), clampi(int(uv.y * _doc.res), 0, _doc.res - 1))
	var finals: Array = _doc.final_images
	if finals[0] == null:
		_say("Nothing to pick yet: paint something first.")
		return
	_col_base.color = (finals[0] as Image).get_pixelv(px)
	if finals[1] != null:
		_val_rough.value = (finals[1] as Image).get_pixelv(px).r
	if finals[2] != null:
		_val_metal.value = (finals[2] as Image).get_pixelv(px).r
	if finals[3] != null:
		_val_height.value = (finals[3] as Image).get_pixelv(px).r
	if finals[4] != null:
		_col_emit.color = (finals[4] as Image).get_pixelv(px)
	_say("Picked base color, roughness, metallic, height and emission at the cursor.")


func _on_undo() -> void:
	_end_paint()
	if not _doc.undo():
		_say("Nothing to undo.")


func _on_redo() -> void:
	if not _doc.redo():
		_say("Nothing to redo.")


# --- layers -------------------------------------------------------------------------------------

func _refresh_layers() -> void:
	if _layer_tree == null:
		return
	_sel = clampi(_sel, 0, maxi(_doc.layers.size() - 1, 0))
	_layer_tree.clear()
	var root := _layer_tree.create_item()
	for i in range(_doc.layers.size() - 1, -1, -1):
		var l: PCDoc.Layer = _doc.layers[i]
		var it := _layer_tree.create_item(root)
		it.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		it.set_checked(0, l.visible)
		it.set_editable(0, true)
		it.set_icon(1, _layer_thumb(l))
		it.set_icon_max_width(1, 32)
		it.set_text(1, l.name)
		it.set_text(2, "%s  %d" % [_blend_short(l.blend), int(round(l.opacity * 100.0))])
		it.set_text_alignment(2, HORIZONTAL_ALIGNMENT_RIGHT)
		it.set_metadata(0, i)
		if i == _sel:
			it.select(1)
	_load_layer_props()
	_update_status_right()


func _on_layer_tree_selected() -> void:
	var it := _layer_tree.get_selected()
	if it == null or it.get_metadata(0) == null:
		return
	_sel = int(it.get_metadata(0))
	_load_layer_props()


func _on_layer_tree_edited() -> void:
	var it := _layer_tree.get_edited()
	if it == null or it.get_metadata(0) == null:
		return
	var idx := int(it.get_metadata(0))
	if idx >= 0 and idx < _doc.layers.size():
		var l: PCDoc.Layer = _doc.layers[idx]
		l.visible = it.is_checked(0)
		_doc.apply_layer(l)
		if idx == _sel:
			_layer_visible.set_pressed_no_signal(l.visible)


func _load_layer_props() -> void:
	if _doc.layers.is_empty():
		return
	var l: PCDoc.Layer = _cur_layer()
	_layer_name.text = l.name
	_layer_visible.set_pressed_no_signal(l.visible)
	_layer_opacity.set_value_no_signal(l.opacity)
	_layer_blend.select(l.blend)


func _on_layer_props(_t: String) -> void:
	if _doc.layers.is_empty():
		return
	var l: PCDoc.Layer = _cur_layer()
	var renamed: bool = l.name != _layer_name.text and _layer_name.text != ""
	var vis_changed: bool = l.visible != _layer_visible.button_pressed
	l.name = _layer_name.text if _layer_name.text != "" else l.name
	l.visible = _layer_visible.button_pressed
	l.opacity = _layer_opacity.value
	l.blend = _layer_blend.selected
	_doc.apply_layer(l)
	if renamed or vis_changed:
		_refresh_layers()


func _on_clear_layer() -> void:
	var l: PCDoc.Layer = _cur_layer()
	for ch in _active_channels():
		_doc.clear_channel(l, int(ch))
	_say("Cleared the ticked channels of this layer (undo works).")


# --- project files ------------------------------------------------------------------------------

func _on_new() -> void:
	_doc.new_document(int(RESOLUTIONS[_res_option.selected]))
	_sel = 0
	_project_path = ""
	_refresh_layers()
	_say("New empty document.")


func _on_save() -> void:
	if _project_path == "":
		_file_save.popup_centered_ratio(0.6)
	else:
		_save_project()


func _save_project() -> void:
	var data: Dictionary = _doc.to_dict()
	data["magic"] = FILE_MAGIC
	data["mesh"] = _mesh_source
	var f := FileAccess.open(_project_path, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s." % _project_path)
		return
	f.store_var(data)
	f.close()
	_say("Saved %s." % _project_path)


func _open_project(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_say("Could not open %s." % path)
		return
	var data: Variant = f.get_var()
	f.close()
	if not (data is Dictionary) or String((data as Dictionary).get("magic", "")) != FILE_MAGIC:
		_say("%s is not a PaintCraft project." % path)
		return
	var d: Dictionary = data
	_doc.from_dict(d)
	_normal_strength.set_value_no_signal(_doc.normal_strength)
	var idx: int = RESOLUTIONS.find(_doc.res)
	if idx >= 0:
		_res_option.select(idx)
	var src: String = String(d.get("mesh", "builtin:Sphere"))
	if src != "selection":
		_set_mesh(src)
	_sel = 0
	_project_path = path
	_export_name.text = path.get_file().get_basename()
	_refresh_layers()
	_say("Opened %s." % path)


# --- export -------------------------------------------------------------------------------------

func _export(make_material: bool) -> void:
	if _busy:
		return
	_busy = true
	_say("Rendering the layers and packing textures...")
	await _doc.refresh_all()
	var preset_id: String = "godot" if make_material else String(PCExport.PRESETS[_export_preset.selected]["id"])
	var folder: String = _export_folder.text.strip_edges()
	var base: String = _export_name.text.strip_edges()
	if base == "":
		base = "paint"
	var written: Array = PCExport.export_preset(_doc.final_images, preset_id, folder, base)
	if written.is_empty():
		_say("Nothing was written. The 3D view has to be visible once so the layers can render, then try again.")
		_busy = false
		return
	var note: String = ""
	if make_material:
		var tres: String = "%s/%s.tres" % [folder.trim_suffix("/"), base]
		var f := FileAccess.open(tres, FileAccess.WRITE)
		if f != null:
			f.store_string(PCExport.godot_material_text(written))
			f.close()
			note = " and %s" % tres
	EditorInterface.get_resource_filesystem().scan()
	_say("Exported %d texture(s)%s to %s." % [written.size(), note, folder])
	_busy = false
