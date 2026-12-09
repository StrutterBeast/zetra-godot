@tool
extends VBoxContainer
## The timeline panel: layer rows on the left, bars and keyframes on the right, a ruler with the work area on top.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")
const Props := preload("res://addons/zetra_blue/effectcraft/ec_props.gd")

const LEFT_W := 560.0
const ROW_H := 26.0
const RULER_H := 46.0

var ed
var pps := 80.0
var view_start := 0.0
var modes_view := false
var search := ""
var sel_keys: Array = []        # [{k: key dict, p: property dict, t0: float}]

var _rows: VBoxContainer
var _scroll: ScrollContainer
var _ruler: Ruler
var _time_btn: Button
var _fps_label: Label
var _updaters: Array = []
var _cells: Array = []
var _zoom_slider: HSlider
var _mode_btn: Button
var _ms_label: Label
var _key_menu: PopupMenu
var _label_menu: PopupMenu
var _label_target := 0
var _rename: LineEdit = null


func setup(editor) -> void:
	ed = editor
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	add_child(_build_header())
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	add_child(head)
	var hl := ColHeader.new()
	hl.custom_minimum_size = Vector2(LEFT_W, RULER_H)
	hl.tl = self
	head.add_child(hl)
	_ruler = Ruler.new()
	_ruler.tl = self
	_ruler.custom_minimum_size = Vector2(100, RULER_H)
	_ruler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_ruler)
	var sb := Control.new()
	sb.custom_minimum_size.x = 10
	head.add_child(sb)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_drag_forwarding(Callable(), _can_drop_rows, _drop_rows)
	add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 0)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	add_child(_build_footer())
	_key_menu = PopupMenu.new()
	for it in [["Linear", "lin"], ["Hold", "hold"], ["Easy Ease", "ease"], ["Easy Ease In", "ein"], ["Easy Ease Out", "eout"]]:
		_key_menu.add_item(it[0])
		_key_menu.set_item_metadata(_key_menu.item_count - 1, it[1])
	_key_menu.add_separator()
	_key_menu.add_item("Delete Keyframes")
	_key_menu.id_pressed.connect(func(i: int) -> void:
		if i == _key_menu.item_count - 1:
			delete_selected_keys()
		else:
			set_key_interp(String(_key_menu.get_item_metadata(i))))
	add_child(_key_menu)
	_label_menu = PopupMenu.new()
	for i in Doc.LABELS.size():
		_label_menu.add_item(String(Doc.LABELS[i][0]), i)
	_label_menu.id_pressed.connect(func(i: int) -> void: ed.set_layer_label(_label_target, i))
	add_child(_label_menu)
	ed.time_changed.connect(_on_time)
	ed.selection_changed.connect(func() -> void: rebuild())
	ed.comp_changed.connect(func() -> void:
		sel_keys.clear()
		view_start = 0.0
		fit_view()
		rebuild())
	ed.doc_changed.connect(_on_doc)
	_update_time_label()


func _build_header() -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 4))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bg.add_child(h)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	h.add_child(tv)
	_time_btn = Button.new()
	_time_btn.flat = true
	_time_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_time_btn.add_theme_font_size_override("font_size", 24)
	_time_btn.add_theme_color_override("font_color", UI.ACCENT_TEXT)
	_time_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_time_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_time_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	_time_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	_time_btn.tooltip_text = "Current time. Click to type a time (0:00:03:00, 3:00 or a frame number)."
	_time_btn.pressed.connect(func() -> void: ed.ask_go_to_time())
	tv.add_child(_time_btn)
	_fps_label = Label.new()
	_fps_label.add_theme_color_override("font_color", UI.MUTED)
	_fps_label.add_theme_font_size_override("font_size", 11)
	tv.add_child(_fps_label)
	var se := LineEdit.new()
	se.placeholder_text = "Search layers"
	se.custom_minimum_size.x = 170
	se.clear_button_enabled = true
	se.text_changed.connect(func(t: String) -> void:
		search = t
		rebuild())
	h.add_child(se)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	return bg


func _build_footer() -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 10, 3))
	var h := HBoxContainer.new()
	bg.add_child(h)
	_mode_btn = Button.new()
	_mode_btn.text = "Toggle Switches / Modes"
	_mode_btn.flat = true
	_mode_btn.tooltip_text = "Switch the layer columns between the switches and the blending mode"
	_mode_btn.pressed.connect(func() -> void:
		modes_view = not modes_view
		rebuild())
	h.add_child(_mode_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	_ms_label = Label.new()
	_ms_label.add_theme_color_override("font_color", UI.MUTED)
	h.add_child(_ms_label)
	var s1 := UI.IcoBtn.new("mount_s", "Zoom out", Vector2(22, 22))
	s1.pressed.connect(func() -> void: set_pps(pps / 1.4))
	h.add_child(s1)
	_zoom_slider = HSlider.new()
	_zoom_slider.custom_minimum_size.x = 120
	_zoom_slider.min_value = 0.0
	_zoom_slider.max_value = 1.0
	_zoom_slider.step = 0.001
	_zoom_slider.focus_mode = Control.FOCUS_NONE
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.value_changed.connect(func(v: float) -> void: set_pps(8.0 * pow(150.0, v), true))
	h.add_child(_zoom_slider)
	var s2 := UI.IcoBtn.new("mount_l", "Zoom in", Vector2(22, 22))
	s2.pressed.connect(func() -> void: set_pps(pps * 1.4))
	h.add_child(s2)
	return bg


func set_render_ms(ms: float) -> void:
	_ms_label.text = "Frame Render Time  %dms" % int(ms)


# --- view ----------------------------------------------------------------------------------------------------

func x_of(t: float) -> float:
	return (t - view_start) * pps


func t_of(x: float) -> float:
	return x / pps + view_start


func visible_span() -> float:
	return maxf(0.1, _ruler.size.x / pps)


func set_pps(p: float, from_slider: bool = false) -> void:
	var mid := view_start + visible_span() * 0.5
	pps = clampf(p, 8.0, 1200.0)
	view_start = maxf(0.0, mid - visible_span() * 0.5)
	if not from_slider:
		_zoom_slider.set_value_no_signal(log(pps / 8.0) / log(150.0))
	_clamp_view()
	redraw_all()


func fit_view() -> void:
	var c: Dictionary = ed.comp()
	if c.is_empty() or _ruler == null:
		return
	var w := maxf(200.0, _ruler.size.x - 20.0)
	pps = clampf(w / float(c["dur"]), 8.0, 1200.0)
	view_start = 0.0
	_zoom_slider.set_value_no_signal(log(pps / 8.0) / log(150.0))


func _clamp_view() -> void:
	var c: Dictionary = ed.comp()
	if c.is_empty():
		return
	view_start = clampf(view_start, 0.0, maxf(0.0, float(c["dur"]) - visible_span() * 0.25))


func redraw_all() -> void:
	_ruler.queue_redraw()
	for c in _cells:
		if is_instance_valid(c):
			(c as Control).queue_redraw()


func _on_time() -> void:
	_update_time_label()
	if ed.playing:
		var t: float = ed.time
		if t < view_start or t > view_start + visible_span():
			view_start = maxf(0.0, t - visible_span() * 0.1)
	for u in _updaters:
		(u as Callable).call()
	redraw_all()


func _on_doc(kind: String) -> void:
	if kind == "structure":
		rebuild()
	else:
		for u in _updaters:
			(u as Callable).call()
		redraw_all()


func _update_time_label() -> void:
	if _time_btn == null:
		return
	var f: float = ed.fps()
	_time_btn.text = Doc.timecode(ed.time, f)
	_fps_label.text = "%05d (%s fps)" % [Doc.frame_of(ed.time, f), ("%.2f" % f).trim_suffix("0").trim_suffix(".0") if f != roundf(f) else "%d" % int(f)]


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _ruler != null:
		_clamp_view()


# --- building rows ------------------------------------------------------------------------------------------------

func rebuild() -> void:
	if _rows == null:
		return
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_updaters.clear()
	_cells.clear()
	var comp: Dictionary = ed.comp()
	if comp.is_empty():
		return
	# keep only keyframe selections that still exist
	var layers: Array = comp["layers"]
	for i in layers.size():
		var l: Dictionary = layers[i]
		if search != "" and String(l["name"]).findn(search) < 0:
			continue
		_add_layer_row(i, l)
		if bool(l["expanded"]):
			_add_children(l)
	redraw_all()
	_update_time_label()
	for u in _updaters:
		(u as Callable).call()


func _row_style(selected: bool, alt: bool) -> StyleBoxFlat:
	var c := Color("#232323") if not alt else Color("#272727")
	if selected:
		c = Color("#2e3441")
	return UI._sb(c, Color(0, 0, 0, 0), 0, 0, 0, 0)


func _new_row(selected: bool, kind: String, lid: int, path: String = "") -> Dictionary:
	var row := Row.new()
	row.tl = self
	row.lid = lid
	row.add_theme_constant_override("separation", 0)
	_rows.add_child(row)
	var left := PanelContainer.new()
	left.custom_minimum_size = Vector2(LEFT_W, ROW_H)
	left.add_theme_stylebox_override("panel", _row_style(selected, row.get_index() % 2 == 1))
	left.clip_contents = true
	row.add_child(left)
	var cell := Cell.new()
	cell.tl = self
	cell.kind = kind
	cell.lid = lid
	cell.path = path
	cell.selected = selected
	cell.alt = row.get_index() % 2 == 1
	cell.custom_minimum_size = Vector2(100, ROW_H)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cell)
	var pad := Control.new()
	pad.custom_minimum_size.x = 10
	row.add_child(pad)
	_cells.append(cell)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	left.add_child(h)
	return {"row": row, "left": left, "h": h, "cell": cell}


func _add_layer_row(index: int, l: Dictionary) -> void:
	var lid := int(l["id"])
	var selected: bool = ed.sel.has(lid)
	var r := _new_row(selected, "layer", lid)
	var h: HBoxContainer = r["h"]
	var eye := UI.Tog.new("eye", "Show / hide this layer")
	eye.on = bool(l["visible"])
	eye.toggled.connect(func(on: bool) -> void: ed.set_layer_flag(lid, "visible", on))
	h.add_child(eye)
	var solo := UI.Tog.new("solo", "Solo: show only soloed layers")
	solo.on = bool(l["solo"])
	solo.show_off = true
	solo.toggled.connect(func(on: bool) -> void: ed.set_layer_flag(lid, "solo", on))
	h.add_child(solo)
	var lock := UI.Tog.new("lock", "Lock: stops edits in the viewer")
	lock.on = bool(l["locked"])
	lock.show_off = true
	lock.toggled.connect(func(on: bool) -> void: ed.set_layer_flag(lid, "locked", on))
	h.add_child(lock)
	var lab := LabelChip.new()
	lab.col = Doc.LABELS[int(l["label"])][1]
	lab.pressed.connect(func() -> void:
		_label_target = lid
		_label_menu.position = Vector2i(DisplayServer.mouse_get_position())
		_label_menu.popup())
	h.add_child(lab)
	var num := Label.new()
	num.text = str(index + 1)
	num.custom_minimum_size.x = 26
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.add_theme_color_override("font_color", UI.MUTED)
	h.add_child(num)
	var arrow := UI.IcoBtn.new("arrow_d" if bool(l["expanded"]) else "arrow_r", "Show / hide the properties of this layer", Vector2(20, 22))
	arrow.icon_color = UI.MUTED
	arrow.pad = 6.0
	arrow.pressed.connect(func() -> void: ed.toggle_expanded(lid))
	h.add_child(arrow)
	var ti := UI.IcoBtn.new(_type_icon(String(l["type"])), String(l["type"]).capitalize(), Vector2(22, 22))
	ti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ti.icon_color = UI.MUTED
	ti.pad = 4.0
	h.add_child(ti)
	var nm := Label.new()
	nm.text = String(l["name"])
	nm.clip_text = true
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.mouse_filter = Control.MOUSE_FILTER_STOP
	nm.add_theme_color_override("font_color", Color.WHITE if selected else UI.TEXT)
	nm.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := e as InputEventMouseButton
			if mb.double_click:
				_start_rename(lid, nm)
			elif mb.shift_pressed or mb.ctrl_pressed:
				ed.toggle_select(lid)
			else:
				ed.select_layers([lid]))
	h.add_child(nm)
	if modes_view:
		var bo := OptionButton.new()
		for n in Doc.BLEND_NAMES:
			bo.add_item(n)
		bo.select(maxi(0, Doc.BLEND_IDS.find(String(l["blend"]))))
		bo.custom_minimum_size.x = 92
		bo.focus_mode = Control.FOCUS_NONE
		bo.item_selected.connect(func(i: int) -> void: ed.set_layer_value(lid, "blend", Doc.BLEND_IDS[i]))
		h.add_child(bo)
	else:
		var fx := UI.Tog.new("fx", "Effects on / off for this layer", 24)
		fx.on = bool(l["fx"])
		fx.show_off = (l["effects"] as Array).size() > 0
		fx.toggled.connect(func(on: bool) -> void: ed.set_layer_value(lid, "fx", on))
		h.add_child(fx)
		var sp := Control.new()
		sp.custom_minimum_size.x = 68
		h.add_child(sp)
	var po := OptionButton.new()
	po.add_item("None")
	var comp: Dictionary = ed.comp()
	var ids: Array = [0]
	var layers: Array = comp["layers"]
	for i in layers.size():
		if int(layers[i]["id"]) == lid:
			continue
		po.add_item("%d. %s" % [i + 1, layers[i]["name"]])
		ids.append(int(layers[i]["id"]))
	po.select(maxi(0, ids.find(int(l["parent"]))))
	po.custom_minimum_size.x = 118
	po.focus_mode = Control.FOCUS_NONE
	po.item_selected.connect(func(i: int) -> void: ed.set_layer_parent(lid, int(ids[i])))
	h.add_child(po)
	h.add_child(Control.new())


func _type_icon(t: String) -> String:
	return {"solid": "solid", "text": "text", "shape": "star", "null": "null", "comp": "comp", "image": "image", "audio": "audio"}.get(t, "solid") as String


func _is_open(l: Dictionary, key: String) -> bool:
	return bool((l["open"] as Dictionary).get(key, true))


func _add_children(l: Dictionary) -> void:
	var lid := int(l["id"])
	var selected: bool = ed.sel.has(lid)
	if l.has("reveal") and not (l["reveal"] as Array).is_empty():
		for pth in l["reveal"]:
			if not Doc.resolve(l, String(pth)).is_empty():
				_add_prop_row(l, String(pth), 30.0)
		return
	var type := String(l["type"])
	var content: Array = ed.doc.content_props(l)
	if type == "text":
		_add_group(l, "g_content", "Text", 12.0)
		if _is_open(l, "g_content"):
			_add_info_row(l, "Source Text", String(l["text"]["text"]).replace("\n", " ").substr(0, 40), 30.0)
			_add_group(l, "g_anim", "Animators", 30.0, true)
			if _is_open(l, "g_anim"):
				for a in l.get("animators", []):
					_add_animator(l, a)
	elif not content.is_empty():
		_add_group(l, "g_content", {"solid": "Solid", "shape": "Contents", "audio": "Audio"}.get(type, "Contents") as String, 12.0)
		if _is_open(l, "g_content"):
			for pth in content:
				_add_prop_row(l, String(pth), 30.0)
	if type == "audio":
		_add_group(l, "g_audio", "Audio", 12.0)
		if _is_open(l, "g_audio"):
			_add_prop_row(l, "level", 30.0)
	if not (l["effects"] as Array).is_empty():
		_add_group(l, "g_effects", "Effects", 12.0)
		if _is_open(l, "g_effects"):
			for e in l["effects"]:
				_add_effect(l, e)
	_add_group(l, "g_transform", "Transform", 12.0)
	if _is_open(l, "g_transform"):
		for n in Doc.TRANSFORM:
			_add_prop_row(l, n, 30.0)


func _add_group(l: Dictionary, key: String, title: String, indent: float, sub: bool = false) -> void:
	var lid := int(l["id"])
	var r := _new_row(ed.sel.has(lid), "group", lid)
	var h: HBoxContainer = r["h"]
	var sp := Control.new()
	sp.custom_minimum_size.x = indent + 4
	h.add_child(sp)
	var open := _is_open(l, key)
	var b := UI.IcoBtn.new("arrow_d" if open else "arrow_r", "", Vector2(20, 22))
	b.icon_color = UI.MUTED
	b.pad = 6.0
	b.pressed.connect(func() -> void: ed.toggle_open(lid, key))
	h.add_child(b)
	var t := Label.new()
	t.text = title
	t.add_theme_color_override("font_color", UI.TEXT)
	h.add_child(t)


func _add_info_row(l: Dictionary, title: String, value: String, indent: float) -> void:
	var r := _new_row(ed.sel.has(int(l["id"])), "group", int(l["id"]))
	var h: HBoxContainer = r["h"]
	var sp := Control.new()
	sp.custom_minimum_size.x = indent + 26
	h.add_child(sp)
	var t := Label.new()
	t.text = title
	t.custom_minimum_size.x = 110
	h.add_child(t)
	var v := Label.new()
	v.text = value
	v.add_theme_color_override("font_color", UI.MUTED)
	v.clip_text = true
	v.custom_minimum_size.x = 200
	h.add_child(v)


func _add_animator(l: Dictionary, a: Dictionary) -> void:
	var lid := int(l["id"])
	var key := "an%d" % int(a["id"])
	var r := _new_row(ed.sel.has(lid), "group", lid)
	var h: HBoxContainer = r["h"]
	var sp := Control.new()
	sp.custom_minimum_size.x = 46
	h.add_child(sp)
	var open := _is_open(l, key)
	var b := UI.IcoBtn.new("arrow_d" if open else "arrow_r", "", Vector2(20, 22))
	b.icon_color = UI.MUTED
	b.pad = 6.0
	b.pressed.connect(func() -> void: ed.toggle_open(lid, key))
	h.add_child(b)
	var t := Label.new()
	t.text = String(a["name"])
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var rm := UI.IcoBtn.new("x", "Remove this animator", Vector2(22, 22))
	rm.icon_color = UI.MUTED
	var aid := int(a["id"])
	rm.pressed.connect(func() -> void: ed.remove_animator(lid, aid))
	h.add_child(rm)
	if open:
		var names: Array = ["start", "end", "offset"]
		for n in (a["props"] as Dictionary).keys():
			if not names.has(n):
				names.append(n)
		for n in names:
			_add_prop_row(l, "%s.%s" % [key, n], 60.0)


func _add_effect(l: Dictionary, e: Dictionary) -> void:
	var lid := int(l["id"])
	var key := "fx%d" % int(e["id"])
	var r := _new_row(ed.sel.has(lid), "group", lid)
	var h: HBoxContainer = r["h"]
	var sp := Control.new()
	sp.custom_minimum_size.x = 30
	h.add_child(sp)
	var open := _is_open(l, key)
	var b := UI.IcoBtn.new("arrow_d" if open else "arrow_r", "", Vector2(20, 22))
	b.icon_color = UI.MUTED
	b.pad = 6.0
	b.pressed.connect(func() -> void: ed.toggle_open(lid, key))
	h.add_child(b)
	var en := UI.Tog.new("fx", "Effect on / off", 24)
	en.on = bool(e["enabled"])
	en.show_off = true
	var eid := int(e["id"])
	en.toggled.connect(func(on: bool) -> void: ed.set_effect_enabled(lid, eid, on))
	h.add_child(en)
	var t := Label.new()
	t.text = String((Fx.REG[String(e["type"])] as Dictionary)["title"])
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var rm := UI.IcoBtn.new("x", "Remove this effect", Vector2(22, 22))
	rm.icon_color = UI.MUTED
	rm.pressed.connect(func() -> void: ed.remove_effect(lid, eid))
	h.add_child(rm)
	if open:
		for p in (Fx.REG[String(e["type"])] as Dictionary)["params"]:
			_add_prop_row(l, "%s.%s" % [key, p["name"]], 60.0)


func _add_prop_row(l: Dictionary, path: String, indent: float) -> void:
	var lid := int(l["id"])
	var r := _new_row(ed.sel.has(lid), "prop", lid, path)
	var h: HBoxContainer = r["h"]
	var sp := Control.new()
	sp.custom_minimum_size.x = indent
	h.add_child(sp)
	var built := Props.make(ed, lid, path, true, 120.0)
	var lab: Label = built["label"]
	if lab != null:
		lab.mouse_filter = Control.MOUSE_FILTER_STOP
		lab.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				select_all_keys(lid, path))
	h.add_child(built["box"])
	_updaters.append(built["update"])


func _start_rename(lid: int, label: Label) -> void:
	if _rename != null:
		return
	_rename = LineEdit.new()
	_rename.text = label.text
	_rename.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_child(_rename)
	_rename.grab_focus()
	_rename.select_all()
	var done := func(commit: bool) -> void:
		if _rename == null:
			return
		var txt := _rename.text.strip_edges()
		var re := _rename
		_rename = null
		re.queue_free()
		if commit and txt != "":
			ed.rename_layer(lid, txt)
	_rename.text_submitted.connect(func(_t: String) -> void: done.call(true))
	_rename.focus_exited.connect(func() -> void: done.call(true))


func start_rename_selected() -> void:
	if ed.sel.size() != 1:
		return
	var l: Dictionary = ed.doc.find_layer(ed.comp(), int(ed.sel[0]))
	ed.ask_text("Rename Layer", String(l["name"]), func(t: String) -> void: ed.rename_layer(int(l["id"]), t))


# --- keyframes -------------------------------------------------------------------------------------------------------

func select_all_keys(lid: int, path: String) -> void:
	sel_keys.clear()
	var l: Dictionary = ed.doc.find_layer(ed.comp(), lid)
	var p := Doc.resolve(l, path)
	for k in p.get("k", []):
		sel_keys.append({"k": k, "p": p, "t0": float(k["t"])})
	redraw_all()


func delete_selected_keys() -> bool:
	if sel_keys.is_empty():
		return false
	ed.push_undo("")
	for e in sel_keys:
		var arr: Array = (e["p"] as Dictionary)["k"]
		arr.erase(e["k"])
		if arr.is_empty():
			(e["p"] as Dictionary)["v"] = e["k"]["v"]
	sel_keys.clear()
	ed.layer_changed("structure")
	return true


func set_key_interp(kind: String) -> void:
	if sel_keys.is_empty():
		return
	ed.push_undo("")
	for e in sel_keys:
		(e["k"] as Dictionary)["e"] = kind
	ed.layer_changed("values")


func set_sel_keys_interp(kind: String) -> void:
	set_key_interp(kind)


func key_selected(k: Dictionary) -> bool:
	for e in sel_keys:
		if e["k"] == k:
			return true
	return false


## All times (seconds) that dragging should snap to.
func snap_times(skip_layer: int = 0) -> Array:
	var out: Array = [ed.time]
	var c: Dictionary = ed.comp()
	out.append(float(c["work_in"]))
	out.append(float(c["work_out"]))
	for l in c["layers"]:
		if int(l["id"]) == skip_layer:
			continue
		out.append(float(l["in"]))
		out.append(float(l["out"]))
	return out


func snap(t: float, skip_layer: int = 0) -> float:
	var f: float = ed.fps()
	var q := Doc.snap_time(t, f)
	if ed.snap_on:
		for c in snap_times(skip_layer):
			if absf(x_of(float(c)) - x_of(t)) < 8.0:
				return float(c)
	return q


# --- dropping project items on the rows ---------------------------------------------------------------------------------

func _can_drop_rows(_pos: Vector2, data) -> bool:
	return data is Dictionary and (data.has("ec_item") or data.has("ec_layer"))


func _drop_rows(pos: Vector2, data) -> void:
	var idx := _index_at(pos)
	if data.has("ec_item"):
		ed.add_item_layer(int(data["ec_item"]), Vector2(-1, -1), idx)
	elif data.has("ec_layer"):
		ed.move_layer_to(int(data["ec_layer"]), idx)


func _index_at(pos: Vector2) -> int:
	var y := pos.y + _scroll.scroll_vertical
	var best := (ed.comp()["layers"] as Array).size()
	var count := 0
	for r in _rows.get_children():
		var row := r as Row
		if row == null:
			continue
		if row.lid != 0 and row.get_child_count() > 0 and row.kind_is_layer():
			var ry := row.position.y
			if y < ry + ROW_H * 0.5:
				return count
			count += 1
	return best


# --- inner classes -------------------------------------------------------------------------------------------------------------

class LabelChip extends Control:
	signal pressed
	var col := Color.RED

	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "Label colour"

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			pressed.emit()
			accept_event()

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(2)
		draw_style_box(sb, Rect2(Vector2(5, 5), Vector2(12, 12)))


class Row extends HBoxContainer:
	var tl
	var lid := 0

	func kind_is_layer() -> bool:
		return get_child_count() > 1 and (get_child(1) as Cell).kind == "layer"

	func _get_drag_data(_pos: Vector2):
		if not kind_is_layer():
			return null
		var pv := Label.new()
		pv.text = "  layer"
		set_drag_preview(pv)
		return {"ec_layer": lid}

	func _can_drop_data(_pos: Vector2, data) -> bool:
		return data is Dictionary and (data.has("ec_item") or data.has("ec_layer"))

	func _drop_data(pos: Vector2, data) -> void:
		tl._drop_rows(position + pos, data)


class ColHeader extends Control:
	var tl

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.BG1)
		var f := get_theme_default_font()
		var y := size.y - 8
		var x := 6.0
		UI.draw_icon(self, "eye", Rect2(Vector2(x, y - 16), Vector2(16, 16)), UI.MUTED)
		UI.draw_icon(self, "solo", Rect2(Vector2(x + 20, y - 16), Vector2(16, 16)), UI.MUTED)
		UI.draw_icon(self, "lock", Rect2(Vector2(x + 40, y - 16), Vector2(16, 16)), UI.MUTED)
		draw_string(f, Vector2(x + 106, y - 3), "#", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.MUTED)
		draw_string(f, Vector2(x + 150, y - 3), "Layer Name", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.MUTED)
		draw_string(f, Vector2(size.x - 152, y - 3), "Modes" if tl.modes_view else "fx", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.MUTED)
		draw_string(f, Vector2(size.x - 124, y - 3), "Parent & Link", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.MUTED)
		draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), UI.LINE)


class Ruler extends Control:
	var tl
	var _drag := ""
	var _nav_off := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func _total() -> float:
		return float(tl.ed.comp().get("dur", 10.0))

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.BG1)
		var ed = tl.ed
		var comp: Dictionary = ed.comp()
		if comp.is_empty():
			return
		var total := _total()
		var fps: float = ed.fps()
		# navigator strip
		var nav := Rect2(4, 3, size.x - 8, 7)
		draw_rect(nav, Color("#171717"))
		var a: float = nav.position.x + nav.size.x * tl.view_start / total
		var b := nav.position.x + nav.size.x * minf(1.0, (tl.view_start + tl.visible_span()) / total)
		draw_rect(Rect2(a, nav.position.y, maxf(8.0, b - a), nav.size.y), Color("#555555"))
		# work area
		var wx0: float = tl.x_of(float(comp["work_in"]))
		var wx1: float = tl.x_of(float(comp["work_out"]))
		draw_rect(Rect2(wx0, 14, wx1 - wx0, 6), Color("#4a4a4a"))
		draw_rect(Rect2(wx0 - 2, 12, 4, 10), Color("#9a9a9a"))
		draw_rect(Rect2(wx1 - 2, 12, 4, 10), Color("#9a9a9a"))
		# cached frames
		var cache: Dictionary = ed.cache
		if not cache.is_empty():
			var f0 := int(maxf(0.0, tl.view_start * fps))
			var f1 := int((tl.view_start + tl.visible_span()) * fps) + 1
			var run := -1
			for f in range(f0, f1 + 2):
				var has := cache.has(f)
				if has and run < 0:
					run = f
				elif not has and run >= 0:
					draw_rect(Rect2(tl.x_of(float(run) / fps), 21, tl.x_of(float(f) / fps) - tl.x_of(float(run) / fps), 2), UI.GREEN)
					run = -1
		# ticks
		var px_per_frame: float = tl.pps / fps
		var step_frames := 1
		for cand in [1, 2, 5, 10, int(roundf(fps)) / 2, int(roundf(fps)), int(roundf(fps)) * 2, int(roundf(fps)) * 5, int(roundf(fps)) * 10, int(roundf(fps)) * 30, int(roundf(fps)) * 60]:
			if cand >= 1 and float(cand) * px_per_frame >= 78.0:
				step_frames = cand
				break
			step_frames = maxi(1, cand)
		var f_first := int(floor(tl.view_start * fps / float(step_frames))) * step_frames
		var f_last := int((tl.view_start + tl.visible_span()) * fps) + step_frames
		var base := maxi(1, int(roundf(fps)))
		var f := f_first
		var font := get_theme_default_font()
		while f <= f_last:
			var x: float = tl.x_of(float(f) / fps)
			draw_line(Vector2(x, 30), Vector2(x, size.y), Color("#7a7a7a"))
			var secs := f / base
			var ff := f % base
			var txt := "%02d:%02df" % [secs, ff] if secs < 60 else "%d:%02d:%02df" % [secs / 60, secs % 60, ff]
			draw_string(font, Vector2(x + 3, 41), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.MUTED)
			f += step_frames
		if px_per_frame >= 5.0:
			var fa := int(maxf(0.0, floor(tl.view_start * fps)))
			var fb := int((tl.view_start + tl.visible_span()) * fps) + 1
			for fr in range(fa, fb):
				var xx: float = tl.x_of(float(fr) / fps)
				draw_line(Vector2(xx, 38), Vector2(xx, size.y), Color("#4a4a4a"))
		draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), UI.LINE)
		# playhead
		var px: float = tl.x_of(ed.time)
		draw_line(Vector2(px, 26), Vector2(px, size.y), UI.PLAYHEAD, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px - 6, 26), Vector2(px + 6, 26), Vector2(px + 6, 34), Vector2(px, 41), Vector2(px - 6, 34)]), UI.PLAYHEAD)

	func _gui_input(event: InputEvent) -> void:
		var ed = tl.ed
		var comp: Dictionary = ed.comp()
		if comp.is_empty():
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					tl.set_pps(tl.pps * (1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2))
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					var y := mb.position.y
					var wx0: float = tl.x_of(float(comp["work_in"]))
					var wx1: float = tl.x_of(float(comp["work_out"]))
					if y < 12:
						_drag = "nav"
						_nav_off = 0.0
						_nav_to(mb.position.x)
					elif y < 24 and absf(mb.position.x - wx0) < 6:
						_drag = "wi"
						ed.push_undo("work")
					elif y < 24 and absf(mb.position.x - wx1) < 6:
						_drag = "wo"
						ed.push_undo("work")
					else:
						_drag = "time"
						_scrub(mb.position.x)
				else:
					_drag = ""
		elif event is InputEventMouseMotion and _drag != "":
			var x := (event as InputEventMouseMotion).position.x
			match _drag:
				"time":
					_scrub(x)
				"nav":
					_nav_to(x)
				"wi":
					comp["work_in"] = clampf(tl.snap(tl.t_of(x)), 0.0, float(comp["work_out"]) - 1.0 / ed.fps())
					ed.layer_changed("time")
				"wo":
					comp["work_out"] = clampf(tl.snap(tl.t_of(x)), float(comp["work_in"]) + 1.0 / ed.fps(), float(comp["dur"]))
					ed.layer_changed("time")

	func _scrub(x: float) -> void:
		var comp: Dictionary = tl.ed.comp()
		var t: float = clampf(Doc.snap_time(tl.t_of(x), tl.ed.fps()), 0.0, float(comp["dur"]) - 1.0 / tl.ed.fps())
		tl.ed.set_time(t)

	func _nav_to(x: float) -> void:
		var total := _total()
		tl.view_start = clampf((x - 4.0) / maxf(1.0, size.x - 8.0) * total - tl.visible_span() * 0.5, 0.0, total)
		tl.redraw_all()


class Cell extends Control:
	var tl
	var kind := "layer"
	var lid := 0
	var path := ""
	var selected := false
	var alt := false
	var _drag := ""
	var _x0 := 0.0
	var _items: Array = []
	var _t0 := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func _layer() -> Dictionary:
		return tl.ed.doc.find_layer(tl.ed.comp(), lid)

	func _draw() -> void:
		var ed = tl.ed
		var bg := Color("#232323") if not alt else Color("#272727")
		if selected:
			bg = Color("#2e3441")
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		var l := _layer()
		if l.is_empty():
			return
		var h := size.y
		if kind == "layer":
			var x0: float = tl.x_of(float(l["in"]))
			var x1: float = tl.x_of(float(l["out"]))
			var col: Color = Doc.LABELS[int(l["label"])][1]
			var fill := col if selected else col.darkened(0.42)
			if not bool(l["visible"]):
				fill = fill.darkened(0.4)
			var sb := StyleBoxFlat.new()
			sb.bg_color = fill
			sb.set_corner_radius_all(2)
			sb.border_color = col.lightened(0.25) if selected else col.darkened(0.2)
			sb.set_border_width_all(1)
			draw_style_box(sb, Rect2(x0, 3, maxf(2.0, x1 - x0), h - 6))
		elif kind == "prop":
			var p := Doc.resolve(l, path)
			if not p.is_empty():
				var mid := h * 0.5
				for k in p["k"]:
					var x: float = tl.x_of(float(k["t"]))
					if x < -8 or x > size.x + 8:
						continue
					var on: bool = tl.key_selected(k)
					var c := UI.ACCENT_TEXT if on else Color("#d6d6d6")
					var e := String(k.get("e", "lin"))
					var pts: PackedVector2Array
					if e == "hold":
						pts = PackedVector2Array([Vector2(x - 5, mid - 5), Vector2(x + 5, mid - 5), Vector2(x + 5, mid + 5), Vector2(x - 5, mid + 5)])
					elif e in ["ease", "ein", "eout"]:
						pts = PackedVector2Array()
						for i in 12:
							var a := TAU * float(i) / 12.0
							pts.append(Vector2(x + cos(a) * 5.0, mid + sin(a) * 5.0))
					else:
						pts = PackedVector2Array([Vector2(x, mid - 6), Vector2(x + 6, mid), Vector2(x, mid + 6), Vector2(x - 6, mid)])
					draw_colored_polygon(pts, c)
		var px: float = tl.x_of(ed.time)
		draw_line(Vector2(px, 0), Vector2(px, h), UI.PLAYHEAD, 1.0)

	func _hit_key(x: float) -> Dictionary:
		var p := Doc.resolve(_layer(), path)
		if p.is_empty():
			return {}
		for k in p["k"]:
			if absf(tl.x_of(float(k["t"])) - x) < 7.0:
				return k
		return {}

	func _gui_input(event: InputEvent) -> void:
		var ed = tl.ed
		var l := _layer()
		if l.is_empty():
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if mb.ctrl_pressed:
					if mb.pressed:
						tl.set_pps(tl.pps * (1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2))
					accept_event()
				elif mb.shift_pressed:
					if mb.pressed:
						tl.view_start = maxf(0.0, tl.view_start + (-1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0) * tl.visible_span() * 0.1)
						tl.redraw_all()
					accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and kind == "prop":
				var k := _hit_key(mb.position.x)
				if not k.is_empty():
					if not tl.key_selected(k):
						tl.sel_keys = [{"k": k, "p": Doc.resolve(l, path), "t0": float(k["t"])}]
						tl.redraw_all()
					tl._key_menu.position = Vector2i(DisplayServer.mouse_get_position())
					tl._key_menu.popup()
				accept_event()
				return
			if mb.button_index != MOUSE_BUTTON_LEFT:
				return
			if mb.pressed:
				_press(mb, l)
			else:
				_release()
			accept_event()
		elif event is InputEventMouseMotion and _drag != "":
			_motion(event as InputEventMouseMotion, l)

	func _press(mb: InputEventMouseButton, l: Dictionary) -> void:
		var ed = tl.ed
		if kind == "layer":
			var x0: float = tl.x_of(float(l["in"]))
			var x1: float = tl.x_of(float(l["out"]))
			var x := mb.position.x
			if x < x0 - 6 or x > x1 + 6:
				if not mb.shift_pressed:
					ed.select_layers([])
				return
			if mb.shift_pressed or mb.ctrl_pressed:
				ed.toggle_select(lid)
			elif not ed.sel.has(lid):
				ed.select_layers([lid])
			_drag = "move"
			if absf(x - x0) < 6.0:
				_drag = "trim_in"
			elif absf(x - x1) < 6.0:
				_drag = "trim_out"
			if bool(l["locked"]):
				_drag = ""
				return
			_x0 = x
			ed.push_undo("ltime")
			_items = []
			for sid in ed.sel:
				var sl: Dictionary = ed.doc.find_layer(ed.comp(), int(sid))
				if sl.is_empty() or bool(sl["locked"]):
					continue
				_items.append({"l": sl, "start": float(sl["start"]), "in": float(sl["in"]), "out": float(sl["out"])})
		elif kind == "prop":
			var k := _hit_key(mb.position.x)
			var p := Doc.resolve(l, path)
			if k.is_empty():
				if mb.double_click and not p.is_empty() and Doc.is_animated(p):
					ed.push_undo("")
					Doc.add_key(p, Doc.snap_time(tl.t_of(mb.position.x), ed.fps()), Doc.value_at(p, tl.t_of(mb.position.x)), ed.fps())
					ed.layer_changed("structure")
				elif not mb.shift_pressed:
					tl.sel_keys.clear()
					tl.redraw_all()
				return
			if mb.shift_pressed:
				if tl.key_selected(k):
					for e in tl.sel_keys:
						if e["k"] == k:
							tl.sel_keys.erase(e)
							break
				else:
					tl.sel_keys.append({"k": k, "p": p, "t0": float(k["t"])})
			elif not tl.key_selected(k):
				tl.sel_keys = [{"k": k, "p": p, "t0": float(k["t"])}]
			_drag = "key"
			_x0 = mb.position.x
			for e in tl.sel_keys:
				e["t0"] = float(e["k"]["t"])
			ed.push_undo("keymove")
			tl.redraw_all()

	func _motion(mm: InputEventMouseMotion, l: Dictionary) -> void:
		var ed = tl.ed
		var dt: float = (mm.position.x - _x0) / tl.pps
		var fps: float = ed.fps()
		var comp: Dictionary = ed.comp()
		match _drag:
			"move":
				var main: Dictionary = {}
				for it in _items:
					if it["l"] == l:
						main = it
				if main.is_empty() and not _items.is_empty():
					main = _items[0]
				if main.is_empty():
					return
				var target: float = tl.snap(float(main["in"]) + dt, lid)
				var d := target - float(main["in"])
				for it in _items:
					var sl: Dictionary = it["l"]
					sl["start"] = float(it["start"]) + d
					sl["in"] = float(it["in"]) + d
					sl["out"] = float(it["out"]) + d
				ed.layer_changed("time")
			"trim_in":
				for it in _items:
					var sl: Dictionary = it["l"]
					var nv: float = tl.snap(float(it["in"]) + dt, lid)
					var lo := 0.0
					if String(sl["type"]) in ["comp", "image", "audio"] and String(sl["type"]) == "comp":
						lo = float(sl["start"])
					sl["in"] = clampf(nv, lo, float(sl["out"]) - 1.0 / fps)
				ed.layer_changed("time")
			"trim_out":
				for it in _items:
					var sl: Dictionary = it["l"]
					var nv: float = tl.snap(float(it["out"]) + dt, lid)
					var hi := float(comp["dur"])
					if String(sl["type"]) == "comp":
						var src: Dictionary = ed.doc.item(int(sl["source"]))
						if not src.is_empty():
							hi = minf(hi, float(sl["start"]) + float(src["dur"]))
					sl["out"] = clampf(nv, float(sl["in"]) + 1.0 / fps, hi)
				ed.layer_changed("time")
			"key":
				var d2 := Doc.snap_time(dt, fps)
				for e in tl.sel_keys:
					(e["k"] as Dictionary)["t"] = maxf(0.0, float(e["t0"]) + d2)
				ed.layer_changed("values")

	func _release() -> void:
		if _drag == "key":
			var seen: Array = []
			for e in tl.sel_keys:
				var p: Dictionary = e["p"]
				if not seen.has(p):
					seen.append(p)
					(p["k"] as Array).sort_custom(func(a, b) -> bool: return float(a["t"]) < float(b["t"]))
			tl.ed.layer_changed("values")
		_drag = ""
		_items = []
