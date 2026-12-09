@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## FexCraft: build your own shader by stacking effects, then save it as a normal .gdshader.
##
## Layout idea borrowed from ArtCraft's scene editor: a left "Stack" outliner (one row per effect with
## eye + lock toggles), a live preview in the middle, an inspector on the right, an add (+) menu and a
## prompt-style quick-add bar on top. Build the look first; the shader code is generated from the stack.
##
## Every layer is a small module from fexcraft_modules.gd. Distort layers run first, then the picture is
## sampled, then Colour layers run top to bottom. The result is one `shader_type canvas_item` shader that
## works on Sprite2D / TextureRect / ShaderPolygon2D.
##
## One tool, one screen: the stack, the preview and the inspector on top, and a timeline underneath. Every
## inspector parameter has a keyframe button; scrub or play the timeline and export the frames as PNGs.
## (This used to be two tabs, Design and Animate. The old Animate tab was the first EffectCraft.)

const M := preload("res://addons/zetra_blue/fexcraft/fexcraft_modules.gd")
const DEFAULT_PATH := "res://fexcraft/untitled.fexcraft"
const MAX_FRAMES := 900
const POLY_DIR := "res://addons/zetra_blue/polygon_shaders/shaders/"
const EXT_HIDDEN: Array[String] = ["poly_min", "poly_size", "fex_time", "effect_time"]
const MAX_UNDO := 60

var _stack: Array = []            # layers, top first (see fexcraft_modules.gd)
var _selected := -1               # uid of the selected layer, -1 = none
var _next_uid := 1
var _title := "Untitled shader"
var _image_path := ""
var _path := DEFAULT_PATH
var _dialog_mode := ""

var _undo: Array[String] = []
var _redo: Array[String] = []
var _last_edit_key := ""
var _last_edit_msec := 0

var _texture: Texture2D
var _shader := Shader.new()
var _material := ShaderMaterial.new()

# Shader source: "" = the effect stack, otherwise a .gdshader file (a Polygon Shader or your own) whose
# float / int / bool / colour uniforms are shown in the inspector and can be keyframed (layer uid 0).
var _ext_path := ""
var _ext_params: Array = []        # [{name, type, min, max, step, ranged}]
var _ext_values: Dictionary = {}   # uniform name -> value
var _poly_files: Array[String] = []
var _source_option: OptionButton
var _ext_edit: LineEdit

# Animation. Keys are stored per parameter: "<layer uid>:<param>" -> [{t, v}] sorted by time.
var _keys: Dictionary = {}
var _time := 0.0
var _duration := 4.0
var _fps := 24.0
var _playing := false
var _exporting := false
var _param_setters: Dictionary = {}   # key -> Callable(value): shows a value in its inspector control
var _key_buttons: Dictionary = {}     # key -> Button
var _play_button: Button
var _time_slider: HSlider
var _time_label: Label
var _duration_spin: SpinBox
var _fps_spin: SpinBox

var _rows_box: VBoxContainer
var _inspector_box: VBoxContainer
var _preview: TextureRect
var _code_edit: CodeEdit
var _status: Label
var _title_edit: LineEdit
var _path_edit: LineEdit
var _image_edit: LineEdit
var _quick_edit: LineEdit
var _add_menu: MenuButton
var _undo_button: Button
var _redo_button: Button
var _compare_button: Button
var _file_dialog
var _add_ids: Array[String] = []   # popup item id -> module id


func _get_id() -> String:
	return "fexcraft"


func _get_title() -> String:
	return "FexCraft"


func _get_icon_name() -> String:
	return "VisualShader"


func _register() -> void:
	_build_ui()
	_load_texture()
	_preview.material = _material
	_material.shader = _shader
	_new_project(false)
	_refresh_all()


func _open(_extra = null) -> void:
	_refresh_all()


func _close() -> void:
	_stop_play()


# --- UI ----------------------------------------------------------------------------------------

func _build_ui() -> void:
	add_theme_constant_override("separation", 4)
	set_process(false)

	# Row 1: add menu, quick add (the "prompt bar"), undo / redo, compare.
	var row1 := HBoxContainer.new()
	add_child(row1)
	_add_menu = MenuButton.new()
	_add_menu.text = "+ Add effect"
	_add_menu.tooltip_text = "Add an effect layer to the stack"
	_add_menu.flat = false
	var pop := _add_menu.get_popup()
	for cat in M.CATEGORIES:
		pop.add_separator(cat)
		for id in M.MODULES.keys():
			var m: Dictionary = M.MODULES[id]
			if m["category"] == cat:
				_add_ids.append(id)
				pop.add_item(m["title"], _add_ids.size() - 1)
				pop.set_item_tooltip(pop.get_item_index(_add_ids.size() - 1), m["hint"])
	pop.id_pressed.connect(func(i: int) -> void: _add_layer(_add_ids[i]))
	row1.add_child(_add_menu)
	row1.add_child(VSeparator.new())

	_quick_edit = LineEdit.new()
	_quick_edit.placeholder_text = "Quick add: describe the look, e.g. retro vhs glitch, anime outline, burn away..."
	_quick_edit.custom_minimum_size.x = 380
	_quick_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_edit.text_submitted.connect(_on_quick_add)
	row1.add_child(_quick_edit)
	row1.add_child(_btn("Add", func() -> void: _on_quick_add(_quick_edit.text), "Add the effects that match the words (no AI, just a keyword list)"))
	row1.add_child(VSeparator.new())
	_undo_button = _btn("Undo", _do_undo, "Ctrl+Z")
	row1.add_child(_undo_button)
	_redo_button = _btn("Redo", _do_redo, "Ctrl+Y")
	row1.add_child(_redo_button)
	_compare_button = Button.new()
	_compare_button.text = "Original"
	_compare_button.toggle_mode = true
	_compare_button.tooltip_text = "Hold on to see the picture without the shader"
	_compare_button.toggled.connect(func(on: bool) -> void: _preview.material = null if on else _material)
	row1.add_child(_compare_button)

	# Row 2: picture, project file, export.
	var row2 := HBoxContainer.new()
	add_child(row2)
	row2.add_child(_lbl("Name:"))
	_title_edit = LineEdit.new()
	_title_edit.custom_minimum_size.x = 150
	_title_edit.text_changed.connect(func(t: String) -> void:
		_title = t
		_update_code())
	row2.add_child(_title_edit)
	row2.add_child(VSeparator.new())
	row2.add_child(_lbl("Picture:"))
	_image_edit = LineEdit.new()
	_image_edit.placeholder_text = "res://picture.png (empty = test picture)"
	_image_edit.custom_minimum_size.x = 210
	_image_edit.text_submitted.connect(func(t: String) -> void:
		_image_path = t.strip_edges()
		_load_texture())
	row2.add_child(_image_edit)
	row2.add_child(_btn("Browse", _pick.bind("image"), "Choose a picture to preview the shader on"))
	row2.add_child(VSeparator.new())
	_path_edit = LineEdit.new()
	_path_edit.custom_minimum_size.x = 220
	_path_edit.text_changed.connect(func(t: String) -> void: _path = t)
	row2.add_child(_path_edit)
	row2.add_child(_btn("New", func() -> void: _new_project(true), "Start an empty stack"))
	row2.add_child(_btn("Open", _open_project, "Open the .fexcraft project in the box"))
	row2.add_child(_btn("Save", _save_project, "Save the stack as a .fexcraft project"))
	row2.add_child(VSeparator.new())
	row2.add_child(_btn("Export .gdshader", _export_shader, "Write the generated shader next to the project file. Use it on any CanvasItem material. Keyframes are not part of the .gdshader: export PNG frames for those."))

	# Row 2b: shader source (the effect stack, a Polygon Shader, or your own .gdshader).
	var row2b := HBoxContainer.new()
	add_child(row2b)
	row2b.add_child(_lbl("Shader source:"))
	_source_option = OptionButton.new()
	_source_option.add_item("Effect stack")
	_scan_poly_shaders()
	for f in _poly_files:
		_source_option.add_item(f.get_file().get_basename())
	_source_option.tooltip_text = "Animate the effect stack you build here, or one of the Polygon Shaders"
	_source_option.item_selected.connect(func(i: int) -> void:
		_set_external("" if i == 0 else _poly_files[i - 1]))
	row2b.add_child(_source_option)
	_ext_edit = LineEdit.new()
	_ext_edit.placeholder_text = "or your own res://...gdshader"
	_ext_edit.custom_minimum_size.x = 260
	_ext_edit.text_submitted.connect(func(t: String) -> void: _set_external(t.strip_edges()))
	row2b.add_child(_ext_edit)
	row2b.add_child(_btn("Browse", _pick.bind("shader"), "Choose a .gdshader (for example one made by the Unity shader converter)"))
	row2b.add_child(_btn("Use effect stack", func() -> void: _set_external(""), "Go back to the effects you stacked"))

	# Body: Stack | Preview | Inspector / Code
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 270
	split.add_child(left)
	left.add_child(_header("Stack"))
	var hint := _lbl("Top runs first. Distort effects bend the picture, then Colour effects change it.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 250
	left.add_child(hint)
	var lscroll := ScrollContainer.new()
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(lscroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 2)
	lscroll.add_child(_rows_box)

	var inner := HSplitContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(inner)

	var center := Control.new()
	center.custom_minimum_size = Vector2(320, 320)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.clip_contents = true
	inner.add_child(center)
	var checker := TextureRect.new()
	checker.texture = _make_checker()
	checker.stretch_mode = TextureRect.STRETCH_TILE
	checker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(checker)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(_preview)

	var tabs := TabContainer.new()
	tabs.custom_minimum_size.x = 400
	inner.add_child(tabs)
	var iscroll := ScrollContainer.new()
	iscroll.name = "Inspector"
	iscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(iscroll)
	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iscroll.add_child(_inspector_box)
	var code_box := VBoxContainer.new()
	code_box.name = "Code"
	tabs.add_child(code_box)
	_code_edit = CodeEdit.new()
	_code_edit.editable = false
	_code_edit.gutters_draw_line_numbers = true
	_code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_box.add_child(_code_edit)
	code_box.add_child(_btn("Copy code", func() -> void:
		DisplayServer.clipboard_set(_code_edit.text)
		_set_status("Shader code copied."), "Copy the generated shader to the clipboard"))

	# Timeline: play, scrub, length, frame rate, export.
	var row3 := HBoxContainer.new()
	add_child(row3)
	_play_button = _btn("Play", _toggle_play, "Play / pause the timeline")
	row3.add_child(_play_button)
	row3.add_child(_btn("⏮", func() -> void: _set_time(0.0), "Back to 0"))
	_time_slider = HSlider.new()
	_time_slider.min_value = 0.0
	_time_slider.max_value = _duration
	_time_slider.step = 0.01
	_time_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_slider.value_changed.connect(func(v: float) -> void: _set_time(v, false))
	row3.add_child(_time_slider)
	_time_label = Label.new()
	_time_label.custom_minimum_size.x = 170
	row3.add_child(_time_label)
	row3.add_child(_lbl("Length (s):"))
	_duration_spin = _spin(_duration, 0.5, 120.0, 0.5)
	_duration_spin.value_changed.connect(_on_duration)
	row3.add_child(_duration_spin)
	row3.add_child(_lbl("FPS:"))
	_fps_spin = _spin(_fps, 1.0, 60.0, 1.0)
	_fps_spin.value_changed.connect(func(v: float) -> void:
		_fps = v
		_update_time_label())
	row3.add_child(_fps_spin)
	row3.add_child(_btn("Export PNG frames", _pick.bind("export"), "Render every frame of the timeline to a folder as frame_0000.png ..."))
	_update_time_label()

	_status = Label.new()
	add_child(_status)

	_file_dialog = EditorFileDialog.new() if Engine.is_editor_hint() else FileDialog.new()
	_file_dialog.file_selected.connect(_on_file_picked)
	_file_dialog.dir_selected.connect(_on_dir_picked)
	add_child(_file_dialog)


func _btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func _lbl(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
	return l


func _spin(value: float, lo: float, hi: float, step: float) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = step
	sp.value = value
	return sp


func _header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	return l


func _icon(icon_name: String) -> Texture2D:
	var theme := EditorInterface.get_editor_theme()
	if theme != null and theme.has_icon(icon_name, "EditorIcons"):
		return theme.get_icon(icon_name, "EditorIcons")
	return null


## A button that shows an editor icon, or `fallback` text when the icon is missing.
func _icon_btn(icon_name: String, fallback: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.tooltip_text = tip
	var ic := _icon(icon_name)
	if ic != null:
		b.icon = ic
	else:
		b.text = fallback
	b.pressed.connect(cb)
	return b


func _set_status(text: String) -> void:
	_status.text = text


func _make_checker() -> Texture2D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var light := ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, Color(0.20, 0.21, 0.24) if light else Color(0.16, 0.17, 0.19))
	return ImageTexture.create_from_image(img)


# --- Stack rows --------------------------------------------------------------------------------

func _refresh_all() -> void:
	_rebuild_rows()
	_rebuild_inspector()
	_update_code()
	_update_undo_buttons()


func _rebuild_rows() -> void:
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	if _ext_path != "":
		var note := _lbl("Using the shader %s.\nThe effect stack is not used right now. Press Use effect stack to go back." % _ext_path.get_file())
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows_box.add_child(note)
		return
	if _stack.is_empty():
		var empty := _lbl("Nothing here yet.\nUse + Add effect or the quick add bar.")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows_box.add_child(empty)
		return
	for i in _stack.size():
		_rows_box.add_child(_make_row(i))


func _make_row(i: int) -> Control:
	var layer: Dictionary = _stack[i]
	var uid := int(layer["uid"])
	var locked := bool(layer["locked"])
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var selected := uid == _selected
	sb.bg_color = Color(0.22, 0.34, 0.55, 0.9) if selected else Color(0.17, 0.18, 0.21, 0.9)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	panel.add_child(h)

	var vis := bool(layer["visible"])
	h.add_child(_icon_btn("GuiVisibilityVisible" if vis else "GuiVisibilityHidden", "●" if vis else "○",
		"Show / hide this effect", func() -> void: _toggle_visible(uid)))
	h.add_child(_icon_btn("Lock" if locked else "Unlock", "L" if locked else "-",
		"Lock: stops edits, moves and delete", func() -> void: _toggle_lock(uid)))

	var m: Dictionary = M.MODULES[layer["module"]]
	var name_btn := Button.new()
	name_btn.flat = true
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_btn.text = "%s   [%s]" % [layer["name"], "Distort" if m["stage"] == M.STAGE_UV else "Colour"]
	name_btn.clip_text = true
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.tooltip_text = m["hint"]
	name_btn.modulate = Color(1, 1, 1, 1.0 if vis else 0.45)
	name_btn.pressed.connect(func() -> void: _select(uid))
	h.add_child(name_btn)

	var up := _icon_btn("MoveUp", "^", "Move up (runs earlier)", func() -> void: _move_layer(uid, -1))
	up.disabled = locked or i == 0
	h.add_child(up)
	var down := _icon_btn("MoveDown", "v", "Move down (runs later)", func() -> void: _move_layer(uid, 1))
	down.disabled = locked or i == _stack.size() - 1
	h.add_child(down)
	h.add_child(_icon_btn("Duplicate", "+", "Duplicate (Ctrl+D)", func() -> void: _duplicate_layer(uid)))
	var del := _icon_btn("Remove", "x", "Delete (Del)", func() -> void: _delete_layer(uid))
	del.disabled = locked
	h.add_child(del)
	return panel


# --- Inspector -----------------------------------------------------------------------------------

func _rebuild_inspector() -> void:
	_param_setters.clear()
	_key_buttons.clear()
	for c in _inspector_box.get_children():
		_inspector_box.remove_child(c)
		c.queue_free()
	if _ext_path != "":
		_build_ext_inspector()
		return
	var layer := _layer_by_uid(_selected)
	if layer.is_empty():
		var l := _lbl("Select an effect in the Stack to edit it.")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(l)
		return
	var uid := int(layer["uid"])
	var locked := bool(layer["locked"])
	var m: Dictionary = M.MODULES[layer["module"]]

	_inspector_box.add_child(_header(String(m["title"])))
	var hint := _lbl(String(m["hint"]))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 300
	_inspector_box.add_child(hint)
	if locked:
		_inspector_box.add_child(_lbl("Locked: unlock it in the Stack to edit."))

	var name_row := HBoxContainer.new()
	_inspector_box.add_child(name_row)
	name_row.add_child(_lbl("Label:"))
	var name_edit := LineEdit.new()
	name_edit.text = String(layer["name"])
	name_edit.editable = not locked
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_submitted.connect(func(t: String) -> void: _rename_layer(uid, t))
	name_edit.focus_exited.connect(func() -> void: _rename_layer(uid, name_edit.text))
	name_row.add_child(name_edit)
	_inspector_box.add_child(HSeparator.new())

	for p in m["params"]:
		_inspector_box.add_child(_make_param_row(layer, p, locked))

	var reset := _btn("Reset to defaults", func() -> void: _reset_layer(uid), "Put every value back to the effect's defaults")
	reset.disabled = locked
	_inspector_box.add_child(reset)


func _make_param_row(layer: Dictionary, p: Dictionary, locked: bool) -> Control:
	var uid := int(layer["uid"])
	var pname := String(p["name"])
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = String(p["label"])
	l.custom_minimum_size.x = 92
	l.clip_text = true
	row.add_child(l)
	var key := _key_id(uid, pname)
	if String(p["type"]) == "color":
		var cp := ColorPickerButton.new()
		cp.color = layer["values"].get(pname, p["default"])
		cp.edit_alpha = true
		cp.custom_minimum_size.x = 90
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp.disabled = locked
		cp.color_changed.connect(func(c: Color) -> void: _set_value(uid, pname, c))
		row.add_child(cp)
		_param_setters[key] = func(v) -> void:
			if v is Color:
				cp.color = v
		_add_key_buttons(row, uid, pname, locked)
		return row
	var slider := HSlider.new()
	slider.min_value = float(p["min"])
	slider.max_value = float(p["max"])
	slider.step = float(p["step"])
	slider.value = float(layer["values"].get(pname, p["default"]))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 80
	slider.editable = not locked
	row.add_child(slider)
	var spin := SpinBox.new()
	spin.min_value = float(p["min"])
	spin.max_value = float(p["max"])
	spin.step = float(p["step"])
	spin.value = slider.value
	spin.custom_minimum_size.x = 84
	spin.editable = not locked
	row.add_child(spin)
	slider.value_changed.connect(func(v: float) -> void:
		spin.set_value_no_signal(v)
		_set_value(uid, pname, v))
	spin.value_changed.connect(func(v: float) -> void:
		slider.set_value_no_signal(v)
		_set_value(uid, pname, v))
	_param_setters[key] = func(v) -> void:
		slider.set_value_no_signal(float(v))
		spin.set_value_no_signal(float(v))
	_add_key_buttons(row, uid, pname, locked)
	return row


## The keyframe diamond and the clear button at the end of a parameter row.
func _add_key_buttons(row: HBoxContainer, uid: int, pname: String, locked: bool) -> void:
	var kb := Button.new()
	kb.tooltip_text = "Add a keyframe at the current time. Click again on the same time to remove it."
	kb.disabled = locked
	kb.pressed.connect(_toggle_key.bind(uid, pname))
	row.add_child(kb)
	_key_buttons[_key_id(uid, pname)] = kb
	var clear := Button.new()
	clear.text = "✕"
	clear.tooltip_text = "Remove all keyframes of this parameter"
	clear.disabled = locked
	clear.pressed.connect(_clear_keys.bind(uid, pname))
	row.add_child(clear)
	_refresh_key_buttons()


# --- Editing the stack -----------------------------------------------------------------------------

func _layer_by_uid(uid: int) -> Dictionary:
	for layer in _stack:
		if int(layer["uid"]) == uid:
			return layer
	return {}


func _index_of(uid: int) -> int:
	for i in _stack.size():
		if int(_stack[i]["uid"]) == uid:
			return i
	return -1


## Call before changing the stack. Edits of the same value within a second are one undo step.
func _push_undo(edit_key: String = "") -> void:
	var now := Time.get_ticks_msec()
	if edit_key != "" and edit_key == _last_edit_key and now - _last_edit_msec < 1000:
		_last_edit_msec = now
		return
	_last_edit_key = edit_key
	_last_edit_msec = now
	_undo.append(_snapshot())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func _snapshot() -> String:
	return JSON.stringify({"stack": _encode_stack(_stack), "selected": _selected, "next_uid": _next_uid, "keys": _encode_keys()})


func _restore(text: String) -> void:
	var d = JSON.parse_string(text)
	if not (d is Dictionary):
		return
	_stack = _decode_stack(d.get("stack", []))
	_keys = _decode_keys(d.get("keys", {}))
	_selected = int(d.get("selected", -1))
	_next_uid = maxi(int(d.get("next_uid", 1)), _max_uid() + 1)
	if _index_of(_selected) < 0:
		_selected = -1


func _max_uid() -> int:
	var m := 0
	for layer in _stack:
		m = maxi(m, int(layer["uid"]))
	return m


func _do_undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_snapshot())
	_restore(_undo.pop_back())
	_last_edit_key = ""
	_structure_changed()


func _do_redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_snapshot())
	_restore(_redo.pop_back())
	_last_edit_key = ""
	_structure_changed()


func _update_undo_buttons() -> void:
	_undo_button.disabled = _undo.is_empty()
	_redo_button.disabled = _redo.is_empty()


## The list changed shape (add, delete, move, visibility...): rebuild the shader and every panel.
func _structure_changed() -> void:
	_rebuild_shader()
	_refresh_all()


func _add_layer(module_id: String) -> void:
	if not M.MODULES.has(module_id):
		return
	if _ext_path != "":
		_set_status("An external shader is selected. Press Use effect stack to add effects.")
		return
	_push_undo()
	var layer := M.make_layer(module_id, _next_uid)
	_next_uid += 1
	var at := _index_of(_selected)
	if at >= 0:
		_stack.insert(at + 1, layer)
	else:
		_stack.append(layer)
	_selected = int(layer["uid"])
	_structure_changed()
	_set_status("Added %s." % layer["name"])


func _on_quick_add(text: String) -> void:
	if _ext_path != "":
		_set_status("An external shader is selected. Press Use effect stack to add effects.")
		return
	var ids := M.match_keywords(text)
	if ids.is_empty():
		_set_status("No effect matched \"%s\". Try words like wave, pixel, glitch, vhs, toon, outline, burn, vignette, tint. Or use + Add effect." % text.strip_edges())
		return
	_push_undo()
	var names := PackedStringArray()
	for id in ids:
		var layer := M.make_layer(id, _next_uid)
		_next_uid += 1
		_stack.append(layer)
		_selected = int(layer["uid"])
		names.append(String(layer["name"]))
	_quick_edit.text = ""
	_structure_changed()
	_set_status("Added: %s." % ", ".join(names))


func _select(uid: int) -> void:
	_selected = uid
	_rebuild_rows()
	_rebuild_inspector()


func _toggle_visible(uid: int) -> void:
	var layer := _layer_by_uid(uid)
	if layer.is_empty():
		return
	_push_undo()
	layer["visible"] = not bool(layer["visible"])
	_structure_changed()


func _toggle_lock(uid: int) -> void:
	var layer := _layer_by_uid(uid)
	if layer.is_empty():
		return
	_push_undo()
	layer["locked"] = not bool(layer["locked"])
	_structure_changed()


func _move_layer(uid: int, delta: int) -> void:
	if _ext_path != "":
		return
	var i := _index_of(uid)
	var j := i + delta
	if i < 0 or j < 0 or j >= _stack.size() or bool(_stack[i]["locked"]):
		return
	_push_undo()
	var layer: Dictionary = _stack[i]
	_stack.remove_at(i)
	_stack.insert(j, layer)
	_structure_changed()


func _duplicate_layer(uid: int) -> void:
	if _ext_path != "":
		return
	var i := _index_of(uid)
	if i < 0:
		return
	_push_undo()
	var copy: Dictionary = _decode_stack(_encode_stack([_stack[i]]))[0]
	copy["uid"] = _next_uid
	_next_uid += 1
	copy["name"] = String(copy["name"]) + " copy"
	copy["locked"] = false
	_stack.insert(i + 1, copy)
	_copy_keys(uid, int(copy["uid"]))
	_selected = int(copy["uid"])
	_structure_changed()


func _delete_layer(uid: int) -> void:
	if _ext_path != "":
		return
	var i := _index_of(uid)
	if i < 0 or bool(_stack[i]["locked"]):
		return
	_push_undo()
	_stack.remove_at(i)
	_erase_keys_of(uid)
	if _selected == uid:
		_selected = int(_stack[mini(i, _stack.size() - 1)]["uid"]) if not _stack.is_empty() else -1
	_structure_changed()


func _rename_layer(uid: int, text: String) -> void:
	var layer := _layer_by_uid(uid)
	var t := text.strip_edges()
	if layer.is_empty() or t == "" or t == String(layer["name"]) or bool(layer["locked"]):
		return
	_push_undo()
	layer["name"] = t
	_rebuild_rows()
	_update_code()


func _reset_layer(uid: int) -> void:
	var layer := _layer_by_uid(uid)
	if layer.is_empty() or bool(layer["locked"]):
		return
	_push_undo()
	var fresh := M.make_layer(String(layer["module"]), uid)
	layer["values"] = fresh["values"]
	_structure_changed()


## A slider / colour moved. Only the uniform is updated, the shader is not recompiled.
func _set_value(uid: int, pname: String, value) -> void:
	var layer := _layer_by_uid(uid)
	if layer.is_empty() or bool(layer["locked"]):
		return
	_push_undo("%d:%s" % [uid, pname])
	layer["values"][pname] = value
	if _keys.has(_key_id(uid, pname)):
		_write_key(_key_id(uid, pname), value)  # editing an animated value changes the key at this time
		_refresh_key_buttons()
	if bool(layer["visible"]):
		_material.set_shader_parameter(M.uniform_prefix(layer) + pname, value)
	_update_code()
	_update_undo_buttons()


func _rebuild_shader() -> void:
	_evaluate_keys()
	if _ext_path != "":
		var src: Shader = null
		if ResourceLoader.exists(_ext_path):
			src = load(_ext_path) as Shader
		if src != null:
			_shader = Shader.new()
			_shader.code = _preview_code(src.code)
			_material.shader = _shader
			_build_ext_params()
			_apply_all(_material)
			return
		_set_status("Could not load the shader %s, back to the effect stack." % _ext_path)
		_ext_path = ""
		_sync_source_ui()
	_shader = Shader.new()
	_shader.code = _preview_code(M.generate(_stack, _title))
	_material.shader = _shader
	_apply_all(_material)


## The preview and the PNG export read time from a parameter (fex_time) instead of TIME, so scrubbing
## and exporting give the same frames every time. The exported .gdshader keeps the real TIME.
func _preview_code(code: String) -> String:
	if code.find("TIME") < 0:
		return code
	code = RegEx.create_from_string("\\bTIME\\b").sub(code, "fex_time", true)
	if code.find("uniform float fex_time") >= 0:
		return code
	var at := code.find(";", maxi(code.find("shader_type"), 0)) + 1
	return code.insert(at, "\nuniform float fex_time = 0.0;")


## Sets every uniform of the stack (and the time) on a material.
func _apply_all(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("fex_time", _time)
	if _ext_path != "":
		mat.set_shader_parameter("poly_min", Vector2.ZERO)
		if _texture != null:
			mat.set_shader_parameter("poly_size", _texture.get_size())
		for pname in _ext_values.keys():
			if _ext_values[pname] != null:
				mat.set_shader_parameter(String(pname), _ext_values[pname])
		return
	for layer in _stack:
		if not bool(layer["visible"]):
			continue
		var prefix := M.uniform_prefix(layer)
		for pname in layer["values"].keys():
			mat.set_shader_parameter(prefix + String(pname), layer["values"][pname])


func _update_code() -> void:
	if _code_edit == null:
		return
	if _ext_path != "" and ResourceLoader.exists(_ext_path):
		_code_edit.text = (load(_ext_path) as Shader).code
	else:
		_code_edit.text = M.generate(_stack, _title)


# --- Picture ------------------------------------------------------------------------------------------

func _load_texture() -> void:
	_texture = null
	if _image_path != "":
		var img := Image.load_from_file(_image_path)
		if img != null and not img.is_empty():
			_texture = ImageTexture.create_from_image(img)
		else:
			_set_status("Could not read %s, using the test picture." % _image_path)
	if _texture == null:
		_texture = _make_test_picture()
	_preview.texture = _texture
	if _material != null:
		_apply_all(_material)


## A round "badge" with a colour gradient, stripes and a transparent background, so every effect
## (colour, distortion and alpha ones) shows something.
func _make_test_picture() -> Texture2D:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(c)
			if d > 100.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var t := float(x + y) / float(size * 2)
			var col := Color(0.95, 0.35, 0.25).lerp(Color(0.25, 0.55, 0.95), t)
			if d < 40.0:
				col = Color(0.97, 0.93, 0.8)
			elif (int(d) / 10) % 2 == 0:
				col = col.lightened(0.18)
			if absf(float(y) - c.y) < 3.0 and d > 40.0:
				col = Color(0.1, 0.1, 0.14)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


# --- Files ---------------------------------------------------------------------------------------------

func _pick(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.clear_filters()
	if mode == "export":
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	elif mode == "shader":
		_file_dialog.access = FileDialog.ACCESS_RESOURCES
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.add_filter("*.gdshader", "Godot shaders")
	else:
		_file_dialog.access = FileDialog.ACCESS_RESOURCES
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Images")
	_file_dialog.popup_centered_ratio(0.6)


func _on_dir_picked(dir: String) -> void:
	if _dialog_mode == "export":
		_export_frames(dir)


func _on_file_picked(path: String) -> void:
	if _dialog_mode == "image":
		_image_path = path
		_image_edit.text = path
		_load_texture()
	elif _dialog_mode == "shader":
		_set_external(path)


func _shader_path() -> String:
	return _path.get_basename() + ".gdshader"


func _new_project(record: bool) -> void:
	if record:
		_push_undo()
	_stack = []
	_keys = {}
	_ext_path = ""
	_ext_values = {}
	_sync_source_ui()
	_time = 0.0
	_time_slider.set_value_no_signal(0.0)
	_update_time_label()
	_selected = -1
	_next_uid = 1
	_title = "Untitled shader"
	_title_edit.text = _title
	_path = DEFAULT_PATH
	_path_edit.text = _path
	_rebuild_shader()
	if record:
		_refresh_all()
		_set_status("New empty stack.")


func _encode_value(v):
	if v is Color:
		return {"color": "#" + (v as Color).to_html(true)}
	return v


func _decode_value(v):
	if v is Dictionary and v.has("color"):
		return Color(String(v["color"]))
	return v


func _encode_stack(stack: Array) -> Array:
	var out := []
	for layer in stack:
		var values := {}
		for k in layer["values"].keys():
			values[k] = _encode_value(layer["values"][k])
		out.append({"uid": layer["uid"], "module": layer["module"], "visible": layer["visible"],
			"locked": layer["locked"], "name": layer["name"], "values": values})
	return out


## Rebuilds layers from saved data. Unknown effects are skipped; missing or out of range values get defaults.
func _decode_stack(data) -> Array:
	var out := []
	if not (data is Array):
		return out
	for item in data:
		if not (item is Dictionary) or not M.MODULES.has(String(item.get("module", ""))):
			continue
		var layer := M.make_layer(String(item["module"]), int(item.get("uid", 0)))
		layer["visible"] = bool(item.get("visible", true))
		layer["locked"] = bool(item.get("locked", false))
		layer["name"] = String(item.get("name", layer["name"]))
		var saved: Dictionary = item.get("values", {}) if item.get("values", {}) is Dictionary else {}
		for p in M.MODULES[layer["module"]]["params"]:
			var pname := String(p["name"])
			if not saved.has(pname):
				continue
			var v = _decode_value(saved[pname])
			if String(p["type"]) == "color":
				if v is Color:
					layer["values"][pname] = v
			elif v is float or v is int:
				layer["values"][pname] = clampf(float(v), float(p["min"]), float(p["max"]))
		out.append(layer)
	return out


func _save_project() -> void:
	var data := {"format": 1, "name": _title, "image": _image_path, "next_uid": _next_uid,
		"selected": _selected, "stack": _encode_stack(_stack),
		"duration": _duration, "fps": _fps, "keys": _encode_keys(),
		"source": _ext_path, "ext_values": _encode_ext_values()}
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not save %s (error %d)" % [_path, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	_set_status("Saved %s" % _path)
	_scan(_path)


func _open_project() -> void:
	if not FileAccess.file_exists(_path):
		_set_status("File not found: %s" % _path)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not (data is Dictionary) or not data.has("stack"):
		_set_status("%s is not a FexCraft project." % _path)
		return
	_push_undo()
	_stack = _decode_stack(data["stack"])
	_keys = _decode_keys(data.get("keys", {}))
	_ext_path = String(data.get("source", ""))
	_ext_values = {}
	var saved_ext = data.get("ext_values", {})
	if saved_ext is Dictionary:
		for pname in saved_ext.keys():
			_ext_values[String(pname)] = _decode_value(saved_ext[pname])
	_sync_source_ui()
	_duration = clampf(float(data.get("duration", 4.0)), 0.5, 120.0)
	_fps = clampf(float(data.get("fps", 24.0)), 1.0, 60.0)
	_duration_spin.set_value_no_signal(_duration)
	_fps_spin.set_value_no_signal(_fps)
	_time_slider.max_value = _duration
	_time = 0.0
	_time_slider.set_value_no_signal(0.0)
	_update_time_label()
	# Layers need unique ids; repair anything odd in a hand-edited file.
	var seen := {}
	var top := _max_uid()
	for layer in _stack:
		var u := int(layer["uid"])
		if u <= 0 or seen.has(u):
			top += 1
			layer["uid"] = top
		seen[int(layer["uid"])] = true
	_next_uid = maxi(int(data.get("next_uid", 1)), _max_uid() + 1)
	_drop_orphan_keys()
	_selected = int(data.get("selected", -1))
	if _index_of(_selected) < 0:
		_selected = int(_stack[0]["uid"]) if not _stack.is_empty() else -1
	_title = String(data.get("name", "Untitled shader"))
	_title_edit.text = _title
	_image_path = String(data.get("image", ""))
	_image_edit.text = _image_path
	_load_texture()
	_structure_changed()
	_set_status("Opened %s (%d effects, %d animated values)." % [_path, _stack.size(), _keys.size()])


## Writes the generated shader. Returns its path, or "" on failure.
func _export_shader() -> String:
	if _ext_path != "":
		_set_status("%s is already a shader file. Nothing to export." % _ext_path)
		return ""
	var path := _shader_path()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not write %s (error %d)" % [path, FileAccess.get_open_error()])
		return ""
	f.store_string(M.generate(_stack, _title))
	f.close()
	_scan(path)
	_set_status("Exported %s. Assign it as a ShaderMaterial's shader on any 2D node." % path)
	return path


func _scan(path: String) -> void:
	if path.begins_with("res://") and Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()


# --- External shader source ----------------------------------------------------------------------------

func _scan_poly_shaders() -> void:
	_poly_files.clear()
	var dir := DirAccess.open(POLY_DIR)
	if dir == null:
		return
	var names: Array[String] = []
	for f in dir.get_files():
		if f.ends_with(".gdshader"):
			names.append(f)
	names.sort()
	for f in names:
		_poly_files.append(POLY_DIR + f)


## Switches between the effect stack ("") and a .gdshader file.
func _set_external(path: String) -> void:
	if path != "" and (not ResourceLoader.exists(path) or not (load(path) is Shader)):
		_set_status("Could not load the shader %s" % path)
		_sync_source_ui()
		return
	if path != _ext_path:
		_ext_values = {}
		for id in _keys.keys():
			if int(_split_key(String(id))[0]) == 0:
				_keys.erase(id)  # keys belong to the old shader's parameters
	_ext_path = path
	_sync_source_ui()
	_structure_changed()
	_set_status("Using the effect stack." if path == "" else "Using the shader %s." % path.get_file())


func _sync_source_ui() -> void:
	if _source_option == null:
		return
	var idx := _poly_files.find(_ext_path)
	_source_option.select(0 if _ext_path == "" else (idx + 1 if idx >= 0 else -1))
	_ext_edit.text = "" if (_ext_path == "" or idx >= 0) else _ext_path


## Lists the animatable uniforms of the external shader (float, int, bool, colour).
func _build_ext_params() -> void:
	_ext_params.clear()
	for u in _shader.get_shader_uniform_list():
		var pname := String(u["name"])
		if EXT_HIDDEN.has(pname):
			continue
		var type := int(u["type"])
		if type != TYPE_FLOAT and type != TYPE_INT and type != TYPE_BOOL and type != TYPE_COLOR:
			continue
		var entry := {"name": pname, "type": type, "min": -1000.0, "max": 1000.0, "step": 0.01 if type == TYPE_FLOAT else 1.0, "ranged": false}
		if int(u.get("hint", 0)) == PROPERTY_HINT_RANGE:
			var parts := String(u.get("hint_string", "")).split(",")
			if parts.size() >= 2:
				entry["min"] = parts[0].to_float()
				entry["max"] = parts[1].to_float()
				entry["ranged"] = true
			if parts.size() >= 3 and parts[2].to_float() > 0.0:
				entry["step"] = parts[2].to_float()
		_ext_params.append(entry)
		if not _ext_values.has(pname) or _ext_values[pname] == null:
			_ext_values[pname] = RenderingServer.shader_get_parameter_default(_shader.get_rid(), pname)


func _build_ext_inspector() -> void:
	_inspector_box.add_child(_header(_ext_path.get_file()))
	var hint := _lbl("External shader. Float, int, bool and colour parameters are shown; press the diamond to keyframe one.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 300
	_inspector_box.add_child(hint)
	_inspector_box.add_child(HSeparator.new())
	if _ext_params.is_empty():
		_inspector_box.add_child(_lbl("This shader has no animatable parameters."))
		return
	for entry in _ext_params:
		_inspector_box.add_child(_make_ext_row(entry))


func _make_ext_row(entry: Dictionary) -> Control:
	var pname := String(entry["name"])
	var key := _key_id(0, pname)
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = pname
	l.custom_minimum_size.x = 92
	l.clip_text = true
	row.add_child(l)
	var type := int(entry["type"])
	var v = _ext_values.get(pname)
	if type == TYPE_BOOL:
		var cb := CheckBox.new()
		cb.button_pressed = bool(v)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.toggled.connect(func(on: bool) -> void: _set_ext_value(pname, on))
		row.add_child(cb)
		_param_setters[key] = func(x) -> void: cb.set_pressed_no_signal(bool(x))
	elif type == TYPE_COLOR:
		var cp := ColorPickerButton.new()
		cp.color = v if v is Color else Color.WHITE
		cp.edit_alpha = true
		cp.custom_minimum_size.x = 90
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp.color_changed.connect(func(c: Color) -> void: _set_ext_value(pname, c))
		row.add_child(cp)
		_param_setters[key] = func(x) -> void:
			if x is Color:
				cp.color = x
	else:
		var spin := SpinBox.new()
		spin.min_value = float(entry["min"])
		spin.max_value = float(entry["max"])
		spin.step = float(entry["step"])
		spin.allow_greater = not bool(entry["ranged"])
		spin.allow_lesser = not bool(entry["ranged"])
		spin.value = float(v) if v != null else 0.0
		spin.custom_minimum_size.x = 84
		var slider: HSlider = null
		if bool(entry["ranged"]):
			slider = HSlider.new()
			slider.min_value = spin.min_value
			slider.max_value = spin.max_value
			slider.step = spin.step
			slider.value = spin.value
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.custom_minimum_size.x = 80
			slider.value_changed.connect(func(x: float) -> void:
				spin.set_value_no_signal(x)
				_set_ext_value(pname, x if type == TYPE_FLOAT else int(x)))
			row.add_child(slider)
		else:
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.value_changed.connect(func(x: float) -> void:
			if slider != null:
				slider.set_value_no_signal(x)
			_set_ext_value(pname, x if type == TYPE_FLOAT else int(x)))
		row.add_child(spin)
		_param_setters[key] = func(x) -> void:
			spin.set_value_no_signal(float(x))
			if slider != null:
				slider.set_value_no_signal(float(x))
	_add_key_buttons(row, 0, pname, false)
	return row


## A control of the external shader moved.
func _set_ext_value(pname: String, value) -> void:
	_ext_values[pname] = value
	if _keys.has(_key_id(0, pname)):
		_write_key(_key_id(0, pname), value)
		_refresh_key_buttons()
	if _material != null:
		_material.set_shader_parameter(pname, value)


func _encode_ext_values() -> Dictionary:
	var out := {}
	for pname in _ext_values.keys():
		var v = _ext_values[pname]
		if v == null or v is Object:
			continue
		out[pname] = _encode_value(v)
	return out


# --- Animation: keyframes, timeline, export ---------------------------------------------------------

func _key_id(uid: int, pname: String) -> String:
	return "%d:%s" % [uid, pname]


func _split_key(id: String) -> Array:
	var at := id.find(":")
	return [int(id.substr(0, at)), id.substr(at + 1)]


func _toggle_key(uid: int, pname: String) -> void:
	var layer := _layer_by_uid(uid)
	if uid != 0 and (layer.is_empty() or bool(layer["locked"])):
		return
	var current = _ext_values.get(pname) if uid == 0 else layer["values"].get(pname)
	_push_undo()
	var id := _key_id(uid, pname)
	var list: Array = _keys.get(id, [])
	for i in list.size():
		if absf(float(list[i]["t"]) - _time) < 0.5 / _fps:
			list.remove_at(i)
			if list.is_empty():
				_keys.erase(id)
			else:
				_keys[id] = list
			_refresh_key_buttons()
			return
	list.append({"t": _time, "v": current})
	list.sort_custom(func(a, b) -> bool: return float(a["t"]) < float(b["t"]))
	_keys[id] = list
	_refresh_key_buttons()


func _clear_keys(uid: int, pname: String) -> void:
	var id := _key_id(uid, pname)
	if not _keys.has(id):
		return
	_push_undo()
	_keys.erase(id)
	_refresh_key_buttons()


## Sets the key at the current time (or adds one) for a parameter that already has keys.
func _write_key(id: String, value) -> void:
	var list: Array = _keys.get(id, [])
	for k in list:
		if absf(float(k["t"]) - _time) < 0.5 / _fps:
			k["v"] = value
			return
	list.append({"t": _time, "v": value})
	list.sort_custom(func(a, b) -> bool: return float(a["t"]) < float(b["t"]))
	_keys[id] = list


func _erase_keys_of(uid: int) -> void:
	for id in _keys.keys():
		if int(_split_key(String(id))[0]) == uid:
			_keys.erase(id)


func _copy_keys(from_uid: int, to_uid: int) -> void:
	for id in _keys.keys():
		var parts := _split_key(String(id))
		if int(parts[0]) == from_uid:
			var list := []
			for k in _keys[id]:
				list.append({"t": k["t"], "v": k["v"]})
			_keys[_key_id(to_uid, String(parts[1]))] = list


func _drop_orphan_keys() -> void:
	for id in _keys.keys():
		var uid := int(_split_key(String(id))[0])
		if uid != 0 and _index_of(uid) < 0:
			_keys.erase(id)


func _refresh_key_buttons() -> void:
	for id in _key_buttons.keys():
		var b: Button = _key_buttons[id]
		if not is_instance_valid(b):
			continue
		var list: Array = _keys.get(id, [])
		var on_key := false
		for k in list:
			if absf(float(k["t"]) - _time) < 0.5 / _fps:
				on_key = true
		b.text = "◆" if on_key else ("◈" if not list.is_empty() else "◇")


func _encode_keys() -> Dictionary:
	var out := {}
	for id in _keys.keys():
		var list := []
		for k in _keys[id]:
			list.append({"t": k["t"], "v": _encode_value(k["v"])})
		out[id] = list
	return out


func _decode_keys(data) -> Dictionary:
	var out := {}
	if not (data is Dictionary):
		return out
	for id in data.keys():
		if not (data[id] is Array) or String(id).find(":") < 0:
			continue
		var list := []
		for k in data[id]:
			if k is Dictionary and k.has("t") and k.has("v"):
				list.append({"t": float(k["t"]), "v": _decode_value(k["v"])})
		list.sort_custom(func(a, b) -> bool: return float(a["t"]) < float(b["t"]))
		if not list.is_empty():
			out[String(id)] = list
	return out


## Puts every animated parameter at the current time: layer value, shader uniform and inspector control.
func _evaluate_keys() -> void:
	for id in _keys.keys():
		var list: Array = _keys[id]
		if list.is_empty():
			continue
		var parts := _split_key(String(id))
		var pname := String(parts[1])
		var v = _sample(list)
		if int(parts[0]) == 0:
			if _ext_path == "":
				continue
			_ext_values[pname] = v
			if _material != null:
				_material.set_shader_parameter(pname, v)
		else:
			var layer := _layer_by_uid(int(parts[0]))
			if layer.is_empty():
				continue
			layer["values"][pname] = v
			if bool(layer["visible"]) and _material != null:
				_material.set_shader_parameter(M.uniform_prefix(layer) + pname, v)
		var setter = _param_setters.get(id)
		if setter != null:
			(setter as Callable).call(v)


func _sample(list: Array):
	if _time <= float(list[0]["t"]):
		return list[0]["v"]
	if _time >= float(list[list.size() - 1]["t"]):
		return list[list.size() - 1]["v"]
	for i in range(list.size() - 1):
		var a: Dictionary = list[i]
		var b: Dictionary = list[i + 1]
		if _time >= float(a["t"]) and _time <= float(b["t"]):
			var span := float(b["t"]) - float(a["t"])
			var f := 0.0 if span <= 0.0 else (_time - float(a["t"])) / span
			if a["v"] is float and b["v"] is float:
				return lerpf(a["v"], b["v"], f)
			if a["v"] is Color and b["v"] is Color:
				return (a["v"] as Color).lerp(b["v"], f)
			return a["v"]
	return list[0]["v"]


func _on_duration(v: float) -> void:
	_duration = v
	_time_slider.max_value = v
	_set_time(minf(_time, v))


func _set_time(t: float, move_slider: bool = true) -> void:
	_time = t
	if move_slider:
		_time_slider.set_value_no_signal(t)
	_evaluate_keys()
	if _material != null:
		_material.set_shader_parameter("fex_time", _time)
	_refresh_key_buttons()
	_update_time_label()


func _update_time_label() -> void:
	if _time_label != null:
		_time_label.text = "%.2f / %.1f s  (frame %d)" % [_time, _duration, int(round(_time * _fps))]


func _toggle_play() -> void:
	if _playing:
		_stop_play()
	else:
		_playing = true
		_play_button.text = "Pause"
		set_process(true)


func _stop_play() -> void:
	_playing = false
	if _play_button != null:
		_play_button.text = "Play"
	set_process(false)


func _process(delta: float) -> void:
	if not _playing or _exporting:
		return
	if not is_visible_in_tree():
		_stop_play()
		return
	var t := _time + delta
	if t > _duration:
		t = 0.0
	_set_time(t)


func _export_frames(dir: String) -> void:
	if _exporting:
		return
	_stop_play()
	_exporting = true
	var frames := mini(MAX_FRAMES, int(ceil(_duration * _fps)))
	var vp := SubViewport.new()
	vp.size = Vector2i(_texture.get_size())
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var rect := TextureRect.new()
	rect.texture = _texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.size = _texture.get_size()
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	rect.material = mat
	vp.add_child(rect)
	var saved := _time
	var failed := 0
	for f in frames:
		_time = float(f) / _fps
		_evaluate_keys()
		_apply_all(mat)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if img == null or img.save_png("%s/frame_%04d.png" % [dir, f]) != OK:
			failed += 1
		_set_status("Exporting frame %d / %d ..." % [f + 1, frames])
	vp.queue_free()
	_exporting = false
	_set_time(saved)
	_set_status("Exported %d frames to %s%s" % [frames - failed, dir, "" if failed == 0 else " (%d failed)" % failed])
	_scan(dir)


# --- Keyboard ----------------------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := event as InputEventKey
	var ctrl := k.ctrl_pressed or k.meta_pressed
	if ctrl and k.keycode == KEY_Z:
		if k.shift_pressed:
			_do_redo()
		else:
			_do_undo()
	elif ctrl and k.keycode == KEY_Y:
		_do_redo()
	elif ctrl and k.keycode == KEY_D:
		_duplicate_layer(_selected)
	elif k.keycode == KEY_DELETE:
		_delete_layer(_selected)
	elif k.alt_pressed and k.keycode == KEY_UP:
		_move_layer(_selected, -1)
	elif k.alt_pressed and k.keycode == KEY_DOWN:
		_move_layer(_selected, 1)
	else:
		return
	get_viewport().set_input_as_handled()
