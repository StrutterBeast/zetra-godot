@tool
extends RefCounted
## The Type tool's Format and Styles popups.
##
## Format: Line space and Letter space sliders, an Align row (left, centre, right, justify) and a Style row
## (case, italic, bold, underline). Every button is a toggle: click it on, click it again to turn it off.
## Styles: Curve, Warp, Background, Outline and Shadow. Each has a switch; turning it on opens that
## effect's own sliders right underneath, inside the same popup (turning it off folds them away again).
##
## The settings live in `fx` (see photocraft_textfx.gd); the editor reads them when it places text.

const TextFx := preload("res://addons/zetra_blue/photocraft/photocraft_textfx.gd")
const Effects := preload("res://addons/zetra_blue/photocraft/photocraft_texteffects.gd")
const Asl := preload("res://addons/zetra_blue/photocraft/photocraft_asl.gd")
const CUSTOM_PATH := "user://zetra_photocraft_text_effects.json"
const POP_W := 300

## key, title, colour key ("" for none), sliders [label, min, max, step, key, suffix]
const SECTIONS: Array = [
	["curve", "Curve", "", [["Amount", -100, 100, 1, "curve", ""]]],
	["warp", "Warp", "", [["Bend", -100, 100, 1, "warp_bend", ""], ["Horizontal distortion", -100, 100, 1, "warp_h", ""], ["Vertical distortion", -100, 100, 1, "warp_v", ""]]],
	["bg", "Background", "bg_col", [["Opacity", 0, 100, 1, "bg_opacity", "%"], ["Roundness", 0, 100, 1, "bg_round", ""], ["Spread", 0, 100, 1, "bg_spread", " px"]]],
	["out", "Outline", "out_col", [["Thickness", 1, 50, 1, "out_thick", " px"], ["Opacity", 0, 100, 1, "out_opacity", "%"]]],
	["sh", "Shadow", "sh_col", [["Offset", 0, 100, 1, "sh_off", " px"], ["Direction", 0, 360, 1, "sh_dir", "°"], ["Blur", 0, 100, 1, "sh_blur", ""], ["Opacity", 0, 100, 1, "sh_opacity", "%"]]],
]

var ed                                   # the PhotoCraft editor
var fx: Dictionary = TextFx.defaults()

var _fmt: PopupPanel
var _sty: PopupPanel
var _sty_scroll: ScrollContainer
var _sty_box: VBoxContainer
var _sliders := {}                       # fx key -> [HSlider, value Label, suffix]
var _align_btns: Array[Button] = []
var _just_btn: Button
var _case_btn: Button
var _it_btn: Button
var _bold_btn: Button
var _ul_btn: Button
var _sections := {}                      # section key -> {"switch", "arrow", "body"}
var _colors := {}                        # fx key -> ColorPickerButton
var _custom: Array = []                  # custom effects: {"name", "parts", "on", "panel", "body", "arrow", "name_l"}
var _custom_box: VBoxContainer
var _name_dlg: ConfirmationDialog
var _name_edit: LineEdit
var _type_pick: OptionButton
var _type_row: HBoxContainer
var _dlg_target: Dictionary = {}         # the effect being renamed ({} while adding a new one)
var _asl_files: EditorFileDialog


func setup(editor) -> void:
	ed = editor
	_build_format()
	_build_styles()


# --- shared pieces ----------------------------------------------------------------------------

func _popup(title: String) -> Array:
	var p := PopupPanel.new()
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	p.add_child(margin)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = POP_W - 20
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := Button.new()
	close.text = "x"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(p.hide)
	head.add_child(close)
	ed.add_child(p)
	return [p, box]


func _slider(parent: Control, label: String, lo: float, hi: float, step: float, key: String, suffix: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var v := Label.new()
	row.add_child(v)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(fx[key])
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(val: float) -> void:
		fx[key] = val
		v.text = "%d%s" % [int(round(val)), suffix])
	parent.add_child(s)
	v.text = "%d%s" % [int(round(float(fx[key]))), suffix]
	_sliders[key] = [s, v, suffix]


func _toggle_btn(parent: Control, text: String, tip: String, icon: Texture2D = null) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.text = text
	b.icon = icon
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 30
	parent.add_child(b)
	return b


# --- Format -----------------------------------------------------------------------------------

func _build_format() -> void:
	var made := _popup("Format")
	_fmt = made[0]
	var box: VBoxContainer = made[1]
	_slider(box, "Line space", -100, 100, 1, "line", "")
	_slider(box, "Letter space", -100, 100, 1, "letter", "")

	box.add_child(_head("Align"))
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 4)
	box.add_child(arow)
	var names := ["Align Left", "Align Center", "Align Right"]
	for i in range(3):
		var b := _toggle_btn(arow, "", names[i] + " (click again to turn it off)", ed._proc_icon("al%d" % i))
		b.pressed.connect(func() -> void:
			ed._text_align = -1 if int(ed._text_align) == i else i
			sync())
		_align_btns.append(b)
	_just_btn = _toggle_btn(arow, "", "Justify: spreads every line but the last across the widest line", ed._proc_icon("al3"))
	_just_btn.pressed.connect(func() -> void:
		fx["justify"] = _just_btn.button_pressed)

	box.add_child(_head("Style"))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 4)
	box.add_child(srow)
	_case_btn = _toggle_btn(srow, "Tt", "All capitals")
	_case_btn.pressed.connect(func() -> void:
		fx["upper"] = _case_btn.button_pressed)
	_it_btn = _toggle_btn(srow, "I", "Italic")
	_it_btn.pressed.connect(func() -> void:
		ed._text_set_italic(_it_btn.button_pressed)
		sync())
	_bold_btn = _toggle_btn(srow, "B", "Bold")
	_bold_btn.pressed.connect(func() -> void:
		ed._text_set_bold(_bold_btn.button_pressed)
		sync())
	_ul_btn = _toggle_btn(srow, "U", "Underline")
	_ul_btn.pressed.connect(func() -> void:
		fx["underline"] = _ul_btn.button_pressed)


func _head(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


# --- Styles (accordion) -----------------------------------------------------------------------

func _build_styles() -> void:
	var made := _popup("Styles")
	_sty = made[0]
	var outer: VBoxContainer = made[1]
	_sty_scroll = ScrollContainer.new()
	_sty_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sty_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(_sty_scroll)
	_sty_box = VBoxContainer.new()
	_sty_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sty_box.add_theme_constant_override("separation", 6)
	_sty_scroll.add_child(_sty_box)
	for sec in SECTIONS:
		_build_section(sec as Array)

	# Custom effects: made with + Add effect, or brought in from a Photoshop .asl styles file.
	_custom_box = VBoxContainer.new()
	_custom_box.add_theme_constant_override("separation", 6)
	_custom_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sty_box.add_child(_custom_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_sty_box.add_child(row)
	var add := Button.new()
	add.text = "+ Add effect"
	add.tooltip_text = "Make your own effect: Drop Shadow, Inner Shadow, Outer Glow, Inner Glow, Bevel and Emboss, Satin, Color Overlay, Gradient Overlay or Stroke"
	add.focus_mode = Control.FOCUS_NONE
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.pressed.connect(_open_add)
	row.add_child(add)
	var imp := Button.new()
	imp.text = "Import .asl..."
	imp.tooltip_text = "Bring in a Photoshop styles file (.asl). Each style becomes a custom effect."
	imp.focus_mode = Control.FOCUS_NONE
	imp.pressed.connect(_open_import)
	row.add_child(imp)
	_build_name_dialog()
	_load_custom()
	_sty.popup_hide.connect(_save_custom)
	_fit()


func _build_section(sec: Array) -> void:
	var key: String = sec[0]
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sty_box.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var arrow := Button.new()
	arrow.flat = true
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.custom_minimum_size.x = 24
	head.add_child(arrow)
	var name_l := Label.new()
	name_l.text = String(sec[1])
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_l)
	var sw := CheckButton.new()
	sw.focus_mode = Control.FOCUS_NONE
	sw.tooltip_text = "Turn %s on or off" % String(sec[1])
	head.add_child(sw)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.visible = false
	v.add_child(body)
	var ckey: String = sec[2]
	if ckey != "":
		var crow := HBoxContainer.new()
		body.add_child(crow)
		var cl := Label.new()
		cl.text = "Colour"
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		crow.add_child(cl)
		var cp := ColorPickerButton.new()
		cp.edit_alpha = false
		cp.custom_minimum_size = Vector2(70, 24)
		cp.color = fx[ckey] as Color
		cp.color_changed.connect(func(c: Color) -> void:
			fx[ckey] = Color(c.r, c.g, c.b, 1.0))
		crow.add_child(cp)
		_colors[ckey] = cp
	for sl in (sec[3] as Array):
		_slider(body, String(sl[0]), float(sl[1]), float(sl[2]), float(sl[3]), String(sl[4]), String(sl[5]))

	_sections[key] = {"switch": sw, "arrow": arrow, "body": body}
	_set_open(key, false)
	sw.toggled.connect(func(on: bool) -> void:
		fx[key + "_on"] = on
		_set_open(key, on))          # turning an effect on opens its sliders; off folds them away
	arrow.pressed.connect(func() -> void:
		_set_open(key, not (body as Control).visible))


func _set_open(key: String, open: bool) -> void:
	var s: Dictionary = _sections[key]
	(s["body"] as Control).visible = open
	var arrow := s["arrow"] as Button
	var icon := EditorInterface.get_editor_theme().get_icon("GuiTreeArrowDown" if open else "GuiTreeArrowRight", "EditorIcons")
	if icon != null:
		arrow.icon = icon
		arrow.text = ""
	else:
		arrow.text = "v" if open else ">"
	_fit()


## Keeps the Styles popup as tall as its content (up to a limit, then it scrolls).
func _fit() -> void:
	if _sty_scroll == null:
		return
	_fit_apply.call_deferred()


func _fit_apply() -> void:
	var h := minf(_sty_box.get_combined_minimum_size().y + 4.0, 540.0)
	_sty_scroll.custom_minimum_size.y = h
	if _sty != null and _sty.visible:
		_sty.reset_size()


# --- opening and syncing ----------------------------------------------------------------------

func open_format(anchor: Control) -> void:
	sync()
	_fmt.popup_on_parent(Rect2i(Vector2i(anchor.get_global_position()) + Vector2i(0, int(anchor.size.y)), Vector2i(POP_W, 10)))


func open_styles(anchor: Control) -> void:
	sync()
	_fit_apply()
	_sty.popup_on_parent(Rect2i(Vector2i(anchor.get_global_position()) + Vector2i(0, int(anchor.size.y)), Vector2i(POP_W, 10)))


## Refreshes every control from the current settings (and from the editor's align and style choices).
func sync() -> void:
	if _fmt == null:
		return
	for key in _sliders:
		var e: Array = _sliders[key]
		(e[0] as HSlider).set_value_no_signal(float(fx[key]))
		(e[1] as Label).text = "%d%s" % [int(round(float(fx[key]))), String(e[2])]
	for i in range(_align_btns.size()):
		_align_btns[i].set_pressed_no_signal(int(ed._text_align) == i)
	_just_btn.set_pressed_no_signal(bool(fx["justify"]))
	_case_btn.set_pressed_no_signal(bool(fx["upper"]))
	_ul_btn.set_pressed_no_signal(bool(fx["underline"]))
	var style_i := int(ed._text_style_i)
	_it_btn.set_pressed_no_signal(style_i % 2 == 1)
	_bold_btn.set_pressed_no_signal(style_i / 2 >= 5)
	for key in _colors:
		(_colors[key] as ColorPickerButton).color = fx[key] as Color
	for sec in SECTIONS:
		var k: String = (sec as Array)[0]
		var on := bool(fx[k + "_on"])
		((_sections[k] as Dictionary)["switch"] as CheckButton).set_pressed_no_signal(on)


# --- custom effects ---------------------------------------------------------------------------

func _build_name_dialog() -> void:
	_name_dlg = ConfirmationDialog.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_name_dlg.add_child(v)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name"
	_name_edit.custom_minimum_size.x = 260
	v.add_child(_name_edit)
	_type_row = HBoxContainer.new()
	v.add_child(_type_row)
	var l := Label.new()
	l.text = "Type"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_row.add_child(l)
	_type_pick = OptionButton.new()
	for t in Effects.TYPES:
		_type_pick.add_item(String(Effects.TYPE_NAMES[t]))
	_type_row.add_child(_type_pick)
	_name_dlg.confirmed.connect(_on_name_ok)
	ed.add_child(_name_dlg)


func _open_add() -> void:
	_dlg_target = {}
	_name_dlg.title = "Add effect"
	_name_edit.text = ""
	_type_row.visible = true
	_name_dlg.popup_centered()
	_name_edit.grab_focus()


func _open_rename(effect: Dictionary) -> void:
	_dlg_target = effect
	_name_dlg.title = "Rename effect"
	_name_edit.text = String(effect["name"])
	_type_row.visible = false
	_name_dlg.popup_centered()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _on_name_ok() -> void:
	var nm := _name_edit.text.strip_edges()
	if not _dlg_target.is_empty():
		if nm != "":
			_dlg_target["name"] = nm
			(_dlg_target["name_l"] as Label).text = nm
			_save_custom()
		return
	var type: String = Effects.TYPES[_type_pick.selected]
	var effect := {"name": nm if nm != "" else String(Effects.TYPE_NAMES[type]), "parts": [Effects.new_part(type)], "on": true}
	_add_custom(effect)
	_save_custom()


## Builds the section for an effect and adds it to the list.
func _add_custom(effect: Dictionary) -> void:
	_custom.append(effect)
	_build_custom_section(effect)
	var on := bool(effect.get("on", false))
	((effect["switch"]) as CheckButton).set_pressed_no_signal(on)
	_set_custom_open(effect, on)
	_refresh_custom_fx()


func _build_custom_section(effect: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_box.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var arrow := Button.new()
	arrow.flat = true
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.custom_minimum_size.x = 24
	head.add_child(arrow)
	var name_l := Label.new()
	name_l.text = String(effect["name"])
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	head.add_child(name_l)
	var mb := MenuButton.new()
	mb.text = "..."
	mb.flat = true
	mb.focus_mode = Control.FOCUS_NONE
	mb.tooltip_text = "Rename, add a part, or delete this effect"
	head.add_child(mb)
	var pm := mb.get_popup()
	pm.add_item("Rename...", 0)
	var sub := PopupMenu.new()
	sub.name = "addpart"
	for i in range(Effects.TYPES.size()):
		sub.add_item(String(Effects.TYPE_NAMES[Effects.TYPES[i]]), i)
	pm.add_child(sub)
	pm.add_submenu_item("Add part", "addpart")
	pm.add_separator()
	pm.add_item("Delete", 2)
	pm.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			_open_rename(effect)
		elif id == 2:
			_delete_custom(effect))
	sub.id_pressed.connect(func(id: int) -> void:
		(effect["parts"] as Array).append(Effects.new_part(Effects.TYPES[id]))
		_rebuild_parts(effect)
		_refresh_custom_fx()
		_fit())
	var sw := CheckButton.new()
	sw.focus_mode = Control.FOCUS_NONE
	sw.tooltip_text = "Turn %s on or off" % String(effect["name"])
	head.add_child(sw)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.visible = false
	v.add_child(body)
	effect["panel"] = panel
	effect["body"] = body
	effect["arrow"] = arrow
	effect["name_l"] = name_l
	effect["switch"] = sw
	_rebuild_parts(effect)
	sw.toggled.connect(func(on: bool) -> void:
		effect["on"] = on
		_set_custom_open(effect, on)
		_refresh_custom_fx())
	arrow.pressed.connect(func() -> void:
		_set_custom_open(effect, not (body as Control).visible))


func _set_custom_open(effect: Dictionary, open: bool) -> void:
	(effect["body"] as Control).visible = open
	var arrow := effect["arrow"] as Button
	var icon := EditorInterface.get_editor_theme().get_icon("GuiTreeArrowDown" if open else "GuiTreeArrowRight", "EditorIcons")
	if icon != null:
		arrow.icon = icon
		arrow.text = ""
	else:
		arrow.text = "v" if open else ">"
	_fit()


func _delete_custom(effect: Dictionary) -> void:
	_custom.erase(effect)
	(effect["panel"] as Control).queue_free()
	_refresh_custom_fx()
	_save_custom()
	_fit()


## The settings of every part, as widgets, inside the effect's section.
func _rebuild_parts(effect: Dictionary) -> void:
	var body := effect["body"] as VBoxContainer
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	var parts: Array = effect["parts"]
	for part in parts:
		var type := String((part as Dictionary)["type"])
		var p: Dictionary = (part as Dictionary)["p"]
		var head := HBoxContainer.new()
		body.add_child(head)
		var tl := Label.new()
		tl.text = String(Effects.TYPE_NAMES[type])
		tl.modulate = Color(1, 1, 1, 0.7)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(tl)
		if parts.size() > 1:
			var rm := Button.new()
			rm.text = "x"
			rm.flat = true
			rm.focus_mode = Control.FOCUS_NONE
			rm.tooltip_text = "Remove this part"
			rm.pressed.connect(func() -> void:
				parts.erase(part)
				_rebuild_parts(effect)
				_refresh_custom_fx()
				_fit())
			head.add_child(rm)
		for d in (Effects.SCHEMA[type] as Array):
			_param_widget(body, p, d as Array)
	_fit()


func _param_widget(parent: Control, p: Dictionary, e: Array) -> void:
	var key := String(e[0])
	var label := String(e[1])
	match String(e[2]):
		"slider":
			var suffix := String(e[7])
			var row := HBoxContainer.new()
			parent.add_child(row)
			var l := Label.new()
			l.text = label
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var vl := Label.new()
			vl.text = "%d%s" % [int(round(float(p[key]))), suffix]
			row.add_child(vl)
			var sl := HSlider.new()
			sl.min_value = float(e[3])
			sl.max_value = float(e[4])
			sl.step = float(e[5])
			sl.value = float(p[key])
			sl.focus_mode = Control.FOCUS_NONE
			sl.value_changed.connect(func(v: float) -> void:
				p[key] = v
				vl.text = "%d%s" % [int(round(v)), suffix])
			parent.add_child(sl)
		"color":
			var crow := HBoxContainer.new()
			parent.add_child(crow)
			var cl := Label.new()
			cl.text = label
			cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			crow.add_child(cl)
			crow.add_child(_color_btn(p[key] as Color, func(c: Color) -> void:
				p[key] = Color(c.r, c.g, c.b, 1.0)))
		"enum":
			var erow := HBoxContainer.new()
			parent.add_child(erow)
			var el := Label.new()
			el.text = label
			el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			erow.add_child(el)
			var ob := OptionButton.new()
			for nm in (e[4] as Array):
				ob.add_item(String(nm))
			ob.select((e[3] as Array).find(String(p[key])))
			ob.item_selected.connect(func(i: int) -> void:
				p[key] = String((e[3] as Array)[i]))
			erow.add_child(ob)
		"bool":
			var cb := CheckBox.new()
			cb.text = label
			cb.button_pressed = bool(p[key])
			cb.focus_mode = Control.FOCUS_NONE
			cb.toggled.connect(func(on: bool) -> void:
				p[key] = on)
			parent.add_child(cb)
		"gradient":
			var grow := HBoxContainer.new()
			parent.add_child(grow)
			var gl := Label.new()
			gl.text = label
			gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grow.add_child(gl)
			var stops: Array = p["stops"]
			grow.add_child(_color_btn((stops[0] as Array)[1] as Color, func(c: Color) -> void:
				(stops[0] as Array)[1] = Color(c.r, c.g, c.b, 1.0)))
			var arrow_l := Label.new()
			arrow_l.text = ">"
			grow.add_child(arrow_l)
			grow.add_child(_color_btn((stops[stops.size() - 1] as Array)[1] as Color, func(c: Color) -> void:
				(stops[stops.size() - 1] as Array)[1] = Color(c.r, c.g, c.b, 1.0)))


func _color_btn(c: Color, on_change: Callable) -> ColorPickerButton:
	var cp := ColorPickerButton.new()
	cp.edit_alpha = false
	cp.custom_minimum_size = Vector2(60, 24)
	cp.color = c
	cp.color_changed.connect(on_change)
	return cp


## The parts of every switched-on custom effect, for the text renderer.
func _refresh_custom_fx() -> void:
	var list: Array = []
	for effect in _custom:
		if bool((effect as Dictionary).get("on", false)):
			list.append_array((effect as Dictionary)["parts"] as Array)
	fx["custom"] = list


# --- saving, loading and Photoshop .asl -------------------------------------------------------

func _save_custom() -> void:
	var data: Array = []
	for effect in _custom:
		var parts: Array = []
		for part in ((effect as Dictionary)["parts"] as Array):
			parts.append(Effects.part_to_json(part as Dictionary))
		data.append({"name": String((effect as Dictionary)["name"]), "parts": parts})
	var f := FileAccess.open(CUSTOM_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


func _load_custom() -> void:
	if not FileAccess.file_exists(CUSTOM_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CUSTOM_PATH))
	if not (parsed is Array):
		return
	for item in (parsed as Array):
		if not (item is Dictionary):
			continue
		var parts: Array = []
		for pj in ((item as Dictionary).get("parts", []) as Array):
			var part := Effects.part_from_json(pj as Dictionary)
			if not part.is_empty():
				parts.append(part)
		if not parts.is_empty():
			_add_custom({"name": String((item as Dictionary).get("name", "Effect")), "parts": parts, "on": false})


func _open_import() -> void:
	if _asl_files == null:
		_asl_files = EditorFileDialog.new()
		_asl_files.access = EditorFileDialog.ACCESS_FILESYSTEM
		_asl_files.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_asl_files.title = "Import Photoshop styles"
		_asl_files.add_filter("*.asl", "Photoshop styles")
		_asl_files.file_selected.connect(_import_asl)
		ed.add_child(_asl_files)
	_asl_files.popup_centered_ratio(0.6)


func _import_asl(path: String) -> void:
	var r := Asl.read(path)
	if not bool(r.get("ok", false)):
		ed._set_status(String(r.get("msg", "Could not read the styles file.")))
		return
	for st in (r["styles"] as Array):
		_add_custom({"name": String((st as Dictionary)["name"]), "parts": (st as Dictionary)["parts"], "on": false})
	_save_custom()
	ed._set_status(String(r.get("note", "")))


# --- used when a placed text layer is edited again --------------------------------------------

## Names of the custom effects that are switched on.
func custom_on_names() -> Array:
	var names: Array = []
	for effect in _custom:
		if bool((effect as Dictionary).get("on", false)):
			names.append(String((effect as Dictionary)["name"]))
	return names


## Puts the Format and Styles settings back to what a text layer was placed with.
func load_fx(snap: Dictionary, custom_names: Array) -> void:
	for k in snap:
		if fx.has(k) and k != "custom":
			fx[k] = snap[k]
	for effect in _custom:
		var on := custom_names.has(String((effect as Dictionary)["name"]))
		(effect as Dictionary)["on"] = on
		((effect as Dictionary)["switch"] as CheckButton).set_pressed_no_signal(on)
		_set_custom_open(effect as Dictionary, on)
	_refresh_custom_fx()
	for sec in SECTIONS:
		var key: String = (sec as Array)[0]
		_set_open(key, bool(fx[key + "_on"]))
	sync()
