@tool
extends PanelContainer
## PhotoCraft timeline. A video-timeline panel under the canvas: one track per layer, with Position and
## Opacity rows you can animate (stopwatch = start animating, diamond = add/remove a keyframe at the
## playhead). Keyframes are stored on each layer as layer["tl"], and the animation previews on the canvas.
## It reads PhotoCraft's own layers, so it needs the editor passed to setup().

const Gif := preload("res://addons/zetra_blue/photocraft/photocraft_gif.gd")
const LEFT_W := 200.0
const RULER_H := 26.0
const ROW_H := 28.0
const KEY_HIT := 7.0
const FPS_CHOICES: Array[int] = [12, 24, 25, 30, 60]
const STEPS: Array[int] = [1, 2, 5, 10, 15, 30, 60, 120, 300, 600]

var ed                         # the PhotoCraft editor (untyped on purpose: its variables are read directly)
var fps := 30
var length := 150              # last frame; 150 at 30 fps is five seconds
var frame := 0
var loop := false
var playing := false
var ppf := 4.0                 # pixels per frame (the zoom slider)

var _acc := 0.0
var _scroll := 0
var _area: Control
var _time_label: Label
var _fps_label: Label
var _play_btn: Button
var _zoom_slider: HSlider
var _menu: PopupMenu
var _fps_menu: PopupMenu
var _dlg: ConfirmationDialog
var _sp_a: SpinBox
var _sp_b: SpinBox
var _sel := {}                 # {"layer": Dictionary, "prop": String, "f": int} for the selected keyframe, or {}
var _drag := ""                # "seek" or "key" while the mouse is down
var _edit := {}                # keyframe being edited in the dialog
var _rows: Array = []
var _busy := false
var _drag_layer: Dictionary = {}   # the layer whose bar is being trimmed or moved
var _grab := 0                     # frames between the pointer and the bar's start when a move began
var _grab_len := 0
var _handle: Control
var _exp_dlg: ConfirmationDialog
var _exp_format: OptionButton
var _exp_width: SpinBox
var _exp_transparent: CheckBox
var _exp_files: EditorFileDialog


func setup(editor) -> void:
	ed = editor
	custom_minimum_size.y = 230
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	# A thin grip along the top edge: drag it up or down to make the whole timeline taller or shorter.
	_handle = Control.new()
	_handle.custom_minimum_size.y = 8
	_handle.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	_handle.tooltip_text = "Drag to resize the timeline"
	_handle.draw.connect(func() -> void:
		var hw := _handle.size.x
		_handle.draw_line(Vector2(hw * 0.5 - 24.0, 4.0), Vector2(hw * 0.5 + 24.0, 4.0), Color(1, 1, 1, 0.35), 2.0))
	_handle.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			custom_minimum_size.y = clampf(custom_minimum_size.y - (event as InputEventMouseMotion).relative.y, 130.0, 900.0))
	box.add_child(_handle)

	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = "Timeline"
	head.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var menu_btn := MenuButton.new()
	menu_btn.text = "≡"
	menu_btn.flat = true
	menu_btn.tooltip_text = "Timeline options"
	head.add_child(menu_btn)
	_menu = menu_btn.get_popup()
	_menu.add_item("Set Timeline Length...", 1)
	_menu.add_check_item("Loop Playback", 2)
	_menu.add_separator()
	_menu.add_item("Trim Layer Start to Playhead", 4)
	_menu.add_item("Trim Layer End to Playhead", 5)
	_menu.add_item("Set Layer Start and End...", 6)
	_menu.add_item("Reset All Layer Lengths", 3)
	_menu.add_separator()
	_fps_menu = PopupMenu.new()
	_fps_menu.name = "fps"
	for f in FPS_CHOICES:
		_fps_menu.add_radio_check_item("%d fps" % f, f)
	_fps_menu.id_pressed.connect(_on_fps_picked)
	_menu.add_child(_fps_menu)
	_menu.add_submenu_item("Frame Rate", "fps")
	_menu.id_pressed.connect(_on_menu_id)
	_refresh_fps_menu()

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 2)
	box.add_child(bar)
	bar.add_child(_tbtn("|<", "Go to first frame", func() -> void: _set_frame(0)))
	bar.add_child(_tbtn("<", "Previous frame", func() -> void: _set_frame(frame - 1)))
	_play_btn = _tbtn("Play", "Play / pause", _toggle_play)
	bar.add_child(_play_btn)
	bar.add_child(_tbtn(">", "Next frame", func() -> void: _set_frame(frame + 1)))
	bar.add_child(_tbtn(">|", "Go to last frame", func() -> void: _set_frame(length)))
	_time_label = Label.new()
	_time_label.custom_minimum_size.x = 90
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.add_child(_time_label)
	_fps_label = Label.new()
	_fps_label.modulate = Color(1, 1, 1, 0.7)
	bar.add_child(_fps_label)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp2)
	var zl := Label.new()
	zl.text = "Zoom"
	zl.modulate = Color(1, 1, 1, 0.7)
	bar.add_child(zl)
	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = 1.0
	_zoom_slider.max_value = 16.0
	_zoom_slider.step = 0.5
	_zoom_slider.value = ppf
	_zoom_slider.custom_minimum_size.x = 140
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.value_changed.connect(func(v: float) -> void:
		ppf = v
		_area.queue_redraw())
	bar.add_child(_zoom_slider)
	bar.add_child(_tbtn("Export...", "Export the animation as a GIF or a PNG sequence", _open_export))

	_area = Control.new()
	_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_area.clip_contents = true
	_area.focus_mode = Control.FOCUS_CLICK
	_area.draw.connect(_draw_area)
	_area.gui_input.connect(_area_input)
	box.add_child(_area)

	_dlg = ConfirmationDialog.new()
	_dlg.title = "Keyframe value"
	var dh := HBoxContainer.new()
	_sp_a = SpinBox.new()
	_sp_b = SpinBox.new()
	for s in [_sp_a, _sp_b]:
		(s as SpinBox).min_value = -99999.0
		(s as SpinBox).max_value = 99999.0
		(s as SpinBox).step = 0.1
		(s as SpinBox).custom_minimum_size.x = 110
		dh.add_child(s)
	_dlg.add_child(dh)
	_dlg.confirmed.connect(_on_dialog_ok)
	add_child(_dlg)
	_build_export_dialog()
	set_process(false)
	_update_labels()


func _tbtn(text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


# --- keyframe data ----------------------------------------------------------------------------

func _tl(layer: Dictionary, make: bool = false) -> Dictionary:
	if not layer.has("tl"):
		if not make:
			return {}
		layer["tl"] = {}
	return layer["tl"]


func _keys(layer: Dictionary, prop: String) -> Array:
	return _tl(layer).get(prop, [])


func _default_value(layer: Dictionary, prop: String) -> Variant:
	if prop == "opacity":
		return float(layer.get("opacity", 1.0))
	return layer.get("tl_pos", Vector2.ZERO)


func value_at(layer: Dictionary, prop: String, f: int) -> Variant:
	var arr: Array = _keys(layer, prop)
	if arr.is_empty():
		return _default_value(layer, prop)
	if f <= int(arr[0]["f"]):
		return arr[0]["v"]
	if f >= int(arr[arr.size() - 1]["f"]):
		return arr[arr.size() - 1]["v"]
	for i in range(arr.size() - 1):
		var a: Dictionary = arr[i]
		var b: Dictionary = arr[i + 1]
		if f >= int(a["f"]) and f <= int(b["f"]):
			var t := float(f - int(a["f"])) / float(maxi(1, int(b["f"]) - int(a["f"])))
			if prop == "opacity":
				return lerpf(float(a["v"]), float(b["v"]), t)
			return (a["v"] as Vector2).lerp(b["v"] as Vector2, t)
	return arr[arr.size() - 1]["v"]


func _key_index(layer: Dictionary, prop: String, f: int) -> int:
	var arr: Array = _keys(layer, prop)
	for i in range(arr.size()):
		if int(arr[i]["f"]) == f:
			return i
	return -1


func _set_key(layer: Dictionary, prop: String, f: int, v: Variant) -> void:
	var t := _tl(layer, true)
	if not t.has(prop):
		t[prop] = []
	var arr: Array = t[prop]
	var i := _key_index(layer, prop, f)
	if i >= 0:
		arr[i]["v"] = v
	else:
		arr.append({"f": f, "v": v})
		arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["f"]) < int(b["f"]))


func _remove_key(layer: Dictionary, prop: String, f: int) -> void:
	var i := _key_index(layer, prop, f)
	if i < 0:
		return
	var t := _tl(layer)
	(t[prop] as Array).remove_at(i)
	if (t[prop] as Array).is_empty():
		t.erase(prop)
		if prop == "position":
			layer["tl_pos"] = Vector2.ZERO
	if t.is_empty():
		layer.erase("tl")
	if not _sel.is_empty() and is_same(_sel["layer"], layer) and _sel["prop"] == prop and int(_sel["f"]) == f:
		_sel = {}


func _toggle_animate(layer: Dictionary, prop: String) -> void:
	var t := _tl(layer)
	if t.has(prop):
		t.erase(prop)
		if prop == "position":
			layer["tl_pos"] = Vector2.ZERO
		if t.is_empty():
			layer.erase("tl")
		_sel = {}
	else:
		_set_key(layer, prop, frame, _default_value(layer, prop))
	_apply_layer(layer)
	_changed()


func _toggle_key(layer: Dictionary, prop: String) -> void:
	if not _tl(layer).has(prop):
		return
	if _key_index(layer, prop, frame) >= 0:
		_remove_key(layer, prop, frame)
	else:
		_set_key(layer, prop, frame, value_at(layer, prop, frame))
		_sel = {"layer": layer, "prop": prop, "f": frame}
	_changed()


## The editor calls this when the layer's opacity is changed by hand: with the opacity stopwatch on,
## that edit becomes a keyframe at the playhead.
func value_edited(layer: Dictionary) -> void:
	if _tl(layer).has("opacity"):
		_set_key(layer, "opacity", frame, float(layer["opacity"]))
		_area.queue_redraw()


# --- layer start and end (the bar's length) ---------------------------------------------------

## First and last frame the layer is shown. A layer with no trim runs the whole timeline.
func span(layer: Dictionary) -> Vector2i:
	var a := clampi(int(layer.get("tl_in", 0)), 0, length)
	var b := int(layer.get("tl_out", -1))
	if b < 0 or b > length:
		b = length
	return Vector2i(a, maxi(a, b))


func in_range(layer: Dictionary) -> bool:
	var sp := span(layer)
	return frame >= sp.x and frame <= sp.y


func _store_span(layer: Dictionary, a: int, b: int) -> void:
	a = clampi(a, 0, length)
	b = clampi(b, a, length)
	if a == 0:
		layer.erase("tl_in")
	else:
		layer["tl_in"] = a
	if b == length:
		layer.erase("tl_out")   # follows the timeline if its length changes later
	else:
		layer["tl_out"] = b


func _spans_changed() -> void:
	reapply()
	_changed()


func _open_span_dialog(layer: Dictionary) -> void:
	var sp := span(layer)
	_edit = {"kind": "span", "layer": layer}
	_dlg.title = "Layer start and end (frames)"
	_sp_a.min_value = 0.0
	_sp_a.max_value = float(length)
	_sp_a.step = 1.0
	_sp_a.value = float(sp.x)
	_sp_b.min_value = 0.0
	_sp_b.max_value = float(length)
	_sp_b.step = 1.0
	_sp_b.value = float(sp.y)
	_sp_b.visible = true
	_dlg.popup_centered()


# --- applying the animation to the canvas -----------------------------------------------------

func _apply_layer(layer: Dictionary) -> void:
	var t := _tl(layer)
	if t.has("opacity"):
		layer["opacity"] = clampf(float(value_at(layer, "opacity", frame)), 0.0, 1.0)
		ed._tl_apply(layer)
	if t.has("position"):
		layer["tl_pos"] = value_at(layer, "position", frame)
	var node := layer.get("node") as TextureRect
	if node != null:
		node.visible = bool(layer["visible"]) and in_range(layer)
	_place(layer)


func _place(layer: Dictionary) -> void:
	var node := layer.get("node") as TextureRect
	if node == null:
		return
	var p: Vector2 = layer.get("tl_pos", Vector2.ZERO) * float(ed._zoom)
	node.offset_left = p.x
	node.offset_right = p.x
	node.offset_top = p.y
	node.offset_bottom = p.y


## Re-applies the current frame to every layer. The editor calls it after it rebuilds the canvas or zooms.
func reapply() -> void:
	if ed == null:
		return
	for layer in ed._layers:
		_apply_layer(layer)
	if _area != null:
		_area.queue_redraw()


## Only re-places layers that have a position animation (cheap; the editor calls it on every zoom or pan).
func reapply_positions() -> void:
	if ed == null:
		return
	for layer in ed._layers:
		_place(layer)


func _changed() -> void:
	ed._mark_dirty()
	_area.queue_redraw()


# --- time -------------------------------------------------------------------------------------

func _set_frame(f: int) -> void:
	frame = clampi(f, 0, length)
	reapply()
	_update_labels()


func _toggle_play() -> void:
	playing = not playing
	_acc = 0.0
	if playing and frame >= length:
		frame = 0
	_play_btn.text = "Pause" if playing else "Play"
	set_process(playing)


func _process(delta: float) -> void:
	_acc += delta
	var step := 1.0 / float(fps)
	var moved := false
	while _acc >= step:
		_acc -= step
		frame += 1
		moved = true
		if frame > length:
			if loop:
				frame = 0
			else:
				frame = length
				_toggle_play()
				break
	if moved:
		reapply()
		_update_labels()


func _timecode(f: int) -> String:
	var secs := f / fps
	return "%d:%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60, f % fps]


func _update_labels() -> void:
	_time_label.text = _timecode(frame)
	_fps_label.text = "(%.2f fps)" % float(fps)
	if _area != null:
		_area.queue_redraw()


func _on_menu_id(id: int) -> void:
	match id:
		1:
			_edit = {"kind": "length"}
			_dlg.title = "Timeline length (seconds)"
			_sp_a.min_value = 1.0
			_sp_a.step = 0.5
			_sp_a.value = float(length) / float(fps)
			_sp_b.visible = false
			_dlg.popup_centered()
		2:
			loop = not loop
			_menu.set_item_checked(_menu.get_item_index(2), loop)
		3:
			for layer in ed._layers:
				layer.erase("tl_in")
				layer.erase("tl_out")
			_spans_changed()
		4, 5, 6:
			if ed._active < 0 or ed._active >= ed._layers.size():
				return
			var layer: Dictionary = ed._layers[ed._active]
			var sp := span(layer)
			if id == 4:
				_store_span(layer, mini(frame, sp.y), sp.y)
				_spans_changed()
			elif id == 5:
				_store_span(layer, sp.x, maxi(frame, sp.x))
				_spans_changed()
			else:
				_open_span_dialog(layer)


func _on_fps_picked(id: int) -> void:
	var secs := float(length) / float(fps)
	var t := float(frame) / float(fps)
	fps = id
	length = maxi(1, int(round(secs * float(fps))))
	frame = clampi(int(round(t * float(fps))), 0, length)
	_refresh_fps_menu()
	reapply()
	_update_labels()


func _refresh_fps_menu() -> void:
	for i in range(_fps_menu.item_count):
		_fps_menu.set_item_checked(i, _fps_menu.get_item_id(i) == fps)


# --- rows -------------------------------------------------------------------------------------

func _build_rows() -> void:
	_rows.clear()
	if ed == null:
		return
	var layers: Array = ed._layers
	for i in range(layers.size() - 1, -1, -1):
		var layer: Dictionary = layers[i]
		_rows.append({"kind": "layer", "layer": layer, "idx": i})
		if bool(layer.get("tl_open", false)):
			_rows.append({"kind": "prop", "layer": layer, "prop": "position", "idx": i})
			_rows.append({"kind": "prop", "layer": layer, "prop": "opacity", "idx": i})
	_rows.append({"kind": "audio"})


func _row_at(y: float) -> int:
	var r := int((y - RULER_H) / ROW_H) + _scroll
	if y < RULER_H or r < 0 or r >= _rows.size():
		return -1
	return r


func _row_y(r: int) -> float:
	return RULER_H + float(r - _scroll) * ROW_H


func _frame_x(f: int) -> float:
	return LEFT_W + 8.0 + float(f) * ppf


func _x_frame(x: float) -> int:
	return clampi(int(round((x - LEFT_W - 8.0) / ppf)), 0, length)


# --- drawing ----------------------------------------------------------------------------------

func _draw_area() -> void:
	_build_rows()
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var w := _area.size.x
	var h := _area.size.y
	var bg := Color(0.2, 0.2, 0.21)
	var line := Color(1, 1, 1, 0.12)
	_area.draw_rect(Rect2(0, 0, w, h), Color(0.16, 0.16, 0.17))

	var rows_visible := int(ceil((h - RULER_H) / ROW_H)) + 1
	for r in range(_scroll, mini(_rows.size(), _scroll + rows_visible)):
		var row: Dictionary = _rows[r]
		var y := _row_y(r)
		var is_active: bool = row["kind"] == "layer" and int(row["idx"]) == int(ed._active)
		_area.draw_rect(Rect2(0, y, LEFT_W, ROW_H), Color(0.26, 0.27, 0.3) if is_active else bg)
		_area.draw_rect(Rect2(LEFT_W, y, w - LEFT_W, ROW_H), Color(0.22, 0.22, 0.23))
		_area.draw_line(Vector2(0, y + ROW_H), Vector2(w, y + ROW_H), line)
		var ty := y + ROW_H * 0.5 + float(fs) * 0.35
		match String(row["kind"]):
			"layer":
				var layer: Dictionary = row["layer"]
				var open := bool(layer.get("tl_open", false))
				_draw_chevron(Vector2(12, y + ROW_H * 0.5), open)
				_area.draw_string(font, Vector2(26, ty), String(layer["name"]), HORIZONTAL_ALIGNMENT_LEFT, LEFT_W - 34.0, fs)
				var sp := span(layer)
				var x0 := _frame_x(sp.x)
				var x1 := _frame_x(sp.y)
				var bar_col := Color(0.46, 0.33, 0.72) if bool(layer["visible"]) else Color(0.3, 0.3, 0.34)
				_area.draw_rect(Rect2(x0, y + 3, x1 - x0, ROW_H - 6), bar_col)
				_area.draw_rect(Rect2(x0, y + 3, 4, ROW_H - 6), bar_col.lightened(0.35))
				_area.draw_rect(Rect2(x1 - 4, y + 3, 4, ROW_H - 6), bar_col.lightened(0.35))
				_area.draw_string(font, Vector2(x0 + 8, ty), String(layer["name"]), HORIZONTAL_ALIGNMENT_LEFT, maxf(0.0, x1 - x0 - 12.0), fs, Color(1, 1, 1, 0.9))
			"prop":
				var layer: Dictionary = row["layer"]
				var prop := String(row["prop"])
				var on := _tl(layer).has(prop)
				var cy := y + ROW_H * 0.5
				if on:
					_draw_diamond(Vector2(60, cy), 5.0, _key_index(layer, prop, frame) >= 0, false)
				_draw_stopwatch(Vector2(84, cy), on)
				_area.draw_string(font, Vector2(100, ty), prop.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, LEFT_W - 104.0, fs, Color(1, 1, 1, 1.0 if on else 0.75))
				_area.draw_rect(Rect2(_frame_x(0), y + 3, _frame_x(length) - _frame_x(0), ROW_H - 6), Color(0.3, 0.24, 0.45, 0.55))
				for k in _keys(layer, prop):
					var selected: bool = not _sel.is_empty() and is_same(_sel["layer"], layer) and _sel["prop"] == prop and int(_sel["f"]) == int(k["f"])
					_draw_diamond(Vector2(_frame_x(int(k["f"])), cy), 5.0, selected, true)
			"audio":
				_area.draw_string(font, Vector2(12, ty), "Audio Track", HORIZONTAL_ALIGNMENT_LEFT, LEFT_W - 16.0, fs, Color(1, 1, 1, 0.75))

	# ruler
	_area.draw_rect(Rect2(0, 0, w, RULER_H), Color(0.12, 0.12, 0.13))
	_area.draw_line(Vector2(0, RULER_H), Vector2(w, RULER_H), Color(1, 1, 1, 0.25))
	var step := STEPS[STEPS.size() - 1]
	for s in STEPS:
		if float(s) * ppf >= 70.0:
			step = s
			break
	var f := 0
	while f <= length:
		var x := _frame_x(f)
		if x > w:
			break
		_area.draw_line(Vector2(x, RULER_H - 8), Vector2(x, RULER_H), Color(1, 1, 1, 0.5))
		_area.draw_string(font, Vector2(x + 3, RULER_H - 10), "%02d:%02d" % [f / fps, f % fps], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color(1, 1, 1, 0.7))
		f += step
	_area.draw_rect(Rect2(0, 0, LEFT_W, RULER_H), Color(0.12, 0.12, 0.13))

	# end-of-timeline marker and playhead
	var xe := _frame_x(length)
	_area.draw_line(Vector2(xe, RULER_H), Vector2(xe, h), Color(1, 1, 1, 0.25))
	var px := _frame_x(frame)
	if px >= LEFT_W:
		_area.draw_line(Vector2(px, RULER_H), Vector2(px, h), Color(0.9, 0.2, 0.2))
		_area.draw_colored_polygon(PackedVector2Array([Vector2(px - 6, RULER_H - 12), Vector2(px + 6, RULER_H - 12), Vector2(px + 6, RULER_H - 4), Vector2(px, RULER_H + 1), Vector2(px - 6, RULER_H - 4)]), Color(0.3, 0.55, 0.95))
	_area.draw_line(Vector2(LEFT_W, 0), Vector2(LEFT_W, h), Color(0, 0, 0, 0.5))


func _draw_chevron(c: Vector2, open: bool) -> void:
	var col := Color(1, 1, 1, 0.8)
	if open:
		_area.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -2), c + Vector2(4, -2), c + Vector2(0, 3)]), col)
	else:
		_area.draw_colored_polygon(PackedVector2Array([c + Vector2(-2, -4), c + Vector2(3, 0), c + Vector2(-2, 4)]), col)


func _draw_diamond(c: Vector2, r: float, filled: bool, in_track: bool) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	var col := Color(1.0, 0.85, 0.25) if filled and in_track else Color.WHITE
	if filled:
		_area.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_area.draw_polyline(pts, Color(0.05, 0.05, 0.05) if filled else Color(1, 1, 1, 0.85), 1.0)


func _draw_stopwatch(c: Vector2, on: bool) -> void:
	var col := Color(0.35, 0.65, 1.0) if on else Color(1, 1, 1, 0.65)
	_area.draw_arc(c + Vector2(0, 1), 5.0, 0.0, TAU, 20, col, 1.5)
	_area.draw_line(c + Vector2(0, 1), c + Vector2(0, -2), col, 1.5)
	_area.draw_line(c + Vector2(-2, -6), c + Vector2(2, -6), col, 1.5)


# --- mouse and keys ---------------------------------------------------------------------------

func _area_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_scroll = maxi(0, _scroll - 1)
			_area.queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_scroll = clampi(_scroll + 1, 0, maxi(0, _rows.size() - 1))
			_area.queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_area.grab_focus()
				_press(mb)
			else:
				if _drag == "trim_in" or _drag == "trim_out" or _drag == "move":
					_changed()
				_drag = ""
				_drag_layer = {}
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag == "seek":
			_set_frame(_x_frame(mm.position.x))
		elif (_drag == "trim_in" or _drag == "trim_out" or _drag == "move") and not _drag_layer.is_empty():
			var f := _x_frame(mm.position.x)
			var sp3 := span(_drag_layer)
			if _drag == "trim_in":
				_store_span(_drag_layer, mini(f, sp3.y), sp3.y)
			elif _drag == "trim_out":
				_store_span(_drag_layer, sp3.x, maxi(f, sp3.x))
			else:
				var na := clampi(f - _grab, 0, length - _grab_len)
				_store_span(_drag_layer, na, na + _grab_len)
			reapply()
		elif _drag == "key" and not _sel.is_empty():
			var layer: Dictionary = _sel["layer"]
			var prop := String(_sel["prop"])
			var nf := _x_frame(mm.position.x)
			var cur := int(_sel["f"])
			if nf != cur and _key_index(layer, prop, nf) < 0:
				var i := _key_index(layer, prop, cur)
				var arr: Array = _keys(layer, prop)
				arr[i]["f"] = nf
				arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["f"]) < int(b["f"]))
				_sel["f"] = nf
				reapply()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and (k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE) and not _sel.is_empty():
			_remove_key(_sel["layer"], String(_sel["prop"]), int(_sel["f"]))
			reapply()
			_changed()
			_area.accept_event()


func _press(mb: InputEventMouseButton) -> void:
	var p := mb.position
	if p.y < RULER_H:
		if p.x >= LEFT_W:
			_drag = "seek"
			_set_frame(_x_frame(p.x))
		return
	var r := _row_at(p.y)
	if r < 0:
		return
	var row: Dictionary = _rows[r]
	if String(row["kind"]) == "layer":
		var layer: Dictionary = row["layer"]
		if p.x < LEFT_W:
			if p.x < 24:
				layer["tl_open"] = not bool(layer.get("tl_open", false))
			ed._tl_select(int(row["idx"]))
			_area.queue_redraw()
		else:
			var sp2 := span(layer)
			var xa := _frame_x(sp2.x)
			var xb := _frame_x(sp2.y)
			if p.x >= xa - 5.0 and p.x <= xb + 5.0:
				ed._tl_select(int(row["idx"]))
				_drag_layer = layer
				if mb.double_click:
					_open_span_dialog(layer)
				elif absf(p.x - xa) <= 6.0:
					_drag = "trim_in"
				elif absf(p.x - xb) <= 6.0:
					_drag = "trim_out"
				else:
					_drag = "move"
					_grab = _x_frame(p.x) - sp2.x
					_grab_len = sp2.y - sp2.x
			else:
				_drag = "seek"
				_set_frame(_x_frame(p.x))
		return
	if String(row["kind"]) != "prop":
		if p.x >= LEFT_W:
			_drag = "seek"
			_set_frame(_x_frame(p.x))
		return
	var lyr: Dictionary = row["layer"]
	var prop := String(row["prop"])
	if p.x < LEFT_W:
		if absf(p.x - 84.0) < 9.0:
			_toggle_animate(lyr, prop)
		elif absf(p.x - 60.0) < 9.0:
			_toggle_key(lyr, prop)
		else:
			ed._tl_select(int(row["idx"]))
		return
	for k in _keys(lyr, prop):
		if absf(_frame_x(int(k["f"])) - p.x) <= KEY_HIT:
			_sel = {"layer": lyr, "prop": prop, "f": int(k["f"])}
			if mb.double_click:
				_open_value_dialog()
			else:
				_drag = "key"
				_set_frame(int(k["f"]))
			_area.queue_redraw()
			return
	_sel = {}
	_drag = "seek"
	_set_frame(_x_frame(p.x))


# --- keyframe value dialog --------------------------------------------------------------------

func _open_value_dialog() -> void:
	var layer: Dictionary = _sel["layer"]
	var prop := String(_sel["prop"])
	var i := _key_index(layer, prop, int(_sel["f"]))
	if i < 0:
		return
	var v: Variant = (_keys(layer, prop) as Array)[i]["v"]
	_edit = {"kind": "key", "layer": layer, "prop": prop, "f": int(_sel["f"])}
	if prop == "opacity":
		_dlg.title = "Opacity (%)"
		_sp_a.min_value = 0.0
		_sp_a.max_value = 100.0
		_sp_a.step = 1.0
		_sp_a.value = float(v) * 100.0
		_sp_b.visible = false
	else:
		_dlg.title = "Position (x, y in pixels)"
		_sp_a.min_value = -99999.0
		_sp_a.max_value = 99999.0
		_sp_a.step = 1.0
		_sp_b.min_value = -99999.0
		_sp_b.max_value = 99999.0
		_sp_b.step = 1.0
		_sp_a.value = (v as Vector2).x
		_sp_b.value = (v as Vector2).y
		_sp_b.visible = true
	_dlg.popup_centered()


func _on_dialog_ok() -> void:
	if _edit.is_empty():
		return
	if String(_edit["kind"]) == "length":
		length = maxi(1, int(round(_sp_a.value * float(fps))))
		frame = mini(frame, length)
		_set_frame(frame)
		return
	var layer: Dictionary = _edit["layer"]
	if String(_edit["kind"]) == "span":
		_store_span(layer, int(_sp_a.value), int(_sp_b.value))
		_spans_changed()
		return
	var prop := String(_edit["prop"])
	if prop == "opacity":
		_set_key(layer, prop, int(_edit["f"]), clampf(_sp_a.value / 100.0, 0.0, 1.0))
	else:
		_set_key(layer, prop, int(_edit["f"]), Vector2(_sp_a.value, _sp_b.value))
	reapply()
	_changed()


# --- saving -----------------------------------------------------------------------------------

## Keyframes of one layer as plain JSON data (empty when the layer has none).
func layer_to_json(layer: Dictionary) -> Dictionary:
	var out := {}
	if layer.has("tl_in"):
		out["in"] = int(layer["tl_in"])
	if layer.has("tl_out"):
		out["out"] = int(layer["tl_out"])
	var t := _tl(layer)
	if t.has("opacity"):
		out["opacity"] = (t["opacity"] as Array).map(func(k: Dictionary) -> Array: return [int(k["f"]), float(k["v"])])
	if t.has("position"):
		out["position"] = (t["position"] as Array).map(func(k: Dictionary) -> Array: return [int(k["f"]), float((k["v"] as Vector2).x), float((k["v"] as Vector2).y)])
	return out


func layer_from_json(layer: Dictionary, data: Dictionary) -> void:
	layer.erase("tl")
	layer.erase("tl_in")
	layer.erase("tl_out")
	if data.has("in"):
		layer["tl_in"] = int(data["in"])
	if data.has("out"):
		layer["tl_out"] = int(data["out"])
	for k in data.get("opacity", []):
		_set_key(layer, "opacity", int(k[0]), float(k[1]))
	for k in data.get("position", []):
		_set_key(layer, "position", int(k[0]), Vector2(float(k[1]), float(k[2])))


func doc_to_json() -> Dictionary:
	return {"fps": fps, "length": length}


func doc_from_json(data: Dictionary) -> void:
	fps = int(data.get("fps", 30))
	length = maxi(1, int(data.get("length", 150)))
	frame = 0
	_sel = {}
	_refresh_fps_menu()
	_update_labels()


# --- export: GIF and PNG sequence -------------------------------------------------------------

func _build_export_dialog() -> void:
	_exp_dlg = ConfirmationDialog.new()
	_exp_dlg.title = "Export animation"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_exp_dlg.add_child(v)
	_exp_format = OptionButton.new()
	_exp_format.add_item("GIF (one animated file)")
	_exp_format.add_item("PNG sequence (a folder of images)")
	v.add_child(_exp_format)
	var row := HBoxContainer.new()
	v.add_child(row)
	var l := Label.new()
	l.text = "GIF max width (pixels)"
	row.add_child(l)
	_exp_width = SpinBox.new()
	_exp_width.min_value = 32.0
	_exp_width.max_value = 8192.0
	_exp_width.step = 1.0
	_exp_width.value = 480.0
	row.add_child(_exp_width)
	_exp_transparent = CheckBox.new()
	_exp_transparent.text = "GIF: transparent background"
	_exp_transparent.button_pressed = true
	v.add_child(_exp_transparent)
	var note := Label.new()
	note.text = "Renders every frame from the first to the last, with animated Position and Opacity.\nGIF uses 256 colours and 1-bit transparency. PNG keeps full quality at full size."
	note.modulate = Color(1, 1, 1, 0.7)
	v.add_child(note)
	_exp_dlg.confirmed.connect(_pick_export_target)
	add_child(_exp_dlg)

	_exp_files = EditorFileDialog.new()
	_exp_files.access = EditorFileDialog.ACCESS_FILESYSTEM
	_exp_files.file_selected.connect(_on_export_file)
	_exp_files.dir_selected.connect(_on_export_dir)
	add_child(_exp_files)


func _open_export() -> void:
	if _busy or ed == null or not ed._has_doc:
		return
	_exp_dlg.popup_centered()


func _pick_export_target() -> void:
	_exp_files.clear_filters()
	if _exp_format.selected == 0:
		_exp_files.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		_exp_files.add_filter("*.gif", "GIF image")
		_exp_files.current_dir = "res://"
		_exp_files.current_file = String(ed._doc_name) + ".gif"
	else:
		_exp_files.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	_exp_files.popup_centered_ratio(0.6)


func _on_export_file(path: String) -> void:
	var out := path if path.get_extension() != "" else path + ".gif"
	_run_export(out, true)


func _on_export_dir(path: String) -> void:
	_run_export(path, false)


## Steps through every frame, flattens the layers (with animated Position and Opacity) and writes the result.
func _run_export(path: String, as_gif: bool) -> void:
	if _busy:
		return
	_busy = true
	if playing:
		_toggle_play()
	var start := frame
	var total := length + 1
	var frames: Array = []
	var failed := 0
	var gw := int(_exp_width.value)
	for f in range(total):
		_set_frame(f)
		var img: Image = ed._flatten(true)
		if as_gif:
			if not _exp_transparent.button_pressed:
				var white := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
				white.fill(Color.WHITE)
				white.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
				img = white
			if img.get_width() > gw:
				var nh := maxi(1, int(round(float(img.get_height()) * float(gw) / float(img.get_width()))))
				img.resize(gw, nh, Image.INTERPOLATE_BILINEAR)
			img.convert(Image.FORMAT_RGBA8)
			frames.append(img)
		else:
			if img.save_png("%s/%s_%04d.png" % [path, String(ed._doc_name), f + 1]) != OK:
				failed += 1
		ed._set_status("Rendering frame %d of %d" % [f + 1, total])
		if f % 2 == 1:
			await get_tree().process_frame
	_set_frame(start)
	if as_gif:
		ed._set_status("Encoding GIF...")
		await get_tree().process_frame
		var bytes: PackedByteArray = Gif.encode(frames, fps, loop)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null or bytes.is_empty():
			ed._set_status("Could not write %s (error %d)" % [path, FileAccess.get_open_error()])
		else:
			file.store_buffer(bytes)
			file.close()
			ed._set_status("Exported %s  (%d frames, %.1f MB)" % [path, total, float(bytes.size()) / 1048576.0])
	elif failed > 0:
		ed._set_status("Exported %d frames to %s (%d could not be written)" % [total - failed, path, failed])
	else:
		ed._set_status("Exported %d frames to %s" % [total, path])
	ed._scan_if_project(path)
	_busy = false
