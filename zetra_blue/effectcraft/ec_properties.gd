@tool
extends VBoxContainer
## The Properties panel: transform, text, shape, effects of the selected layer.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")
const Props := preload("res://addons/zetra_blue/effectcraft/ec_props.gd")
const Txt := preload("res://addons/zetra_blue/effectcraft/ec_text.gd")

var ed
var _title: Label
var _box: VBoxContainer
var _updaters: Array = []
var _built_for := -1


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	var hp := PanelContainer.new()
	hp.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 6))
	_title = Label.new()
	_title.add_theme_color_override("font_color", Color.WHITE)
	hp.add_child(_title)
	add_child(hp)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 12)
	sc.add_child(m)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	m.add_child(_box)
	ed.selection_changed.connect(rebuild)
	ed.comp_changed.connect(rebuild)
	ed.time_changed.connect(_refresh)
	ed.doc_changed.connect(func(kind: String) -> void:
		if kind == "structure":
			rebuild()
		else:
			_refresh())
	rebuild()


func _refresh() -> void:
	for u in _updaters:
		(u as Callable).call()


func _section(title: String, reset: Callable = Callable()) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	if reset.is_valid():
		var b := Button.new()
		b.text = "Reset"
		b.flat = true
		b.add_theme_color_override("font_color", UI.ACCENT_TEXT)
		b.pressed.connect(reset)
		h.add_child(b)
	var wrap := VBoxContainer.new()
	wrap.add_child(HSeparator.new())
	wrap.add_child(h)
	_box.add_child(wrap)


func _prop(lid: int, path: String) -> void:
	var built := Props.make(ed, lid, path, true, 100.0)
	_box.add_child(built["box"])
	_updaters.append(built["update"])


func _plain_row(label: String, w: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 100
	h.add_child(l)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(w)
	_box.add_child(h)


func rebuild() -> void:
	if _box == null:
		return
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_updaters.clear()
	var comp: Dictionary = ed.comp()
	if comp.is_empty():
		_title.text = "Properties"
		return
	if ed.sel.size() != 1:
		_comp_view(comp)
		return
	var l: Dictionary = ed.doc.find_layer(comp, int(ed.sel[0]))
	if l.is_empty():
		_comp_view(comp)
		return
	var lid := int(l["id"])
	_title.text = "Properties: %s  ≡" % String(l["name"])
	_section("Layer Transform", func() -> void: ed.reset_transform(lid))
	for n in Doc.TRANSFORM:
		_prop(lid, n)
	var bo := OptionButton.new()
	for n in Doc.BLEND_NAMES:
		bo.add_item(n)
	bo.select(maxi(0, Doc.BLEND_IDS.find(String(l["blend"]))))
	bo.focus_mode = Control.FOCUS_NONE
	bo.item_selected.connect(func(i: int) -> void: ed.set_layer_value(lid, "blend", Doc.BLEND_IDS[i]))
	_plain_row("Blending Mode", bo)
	match String(l["type"]):
		"text":
			_text_section(l)
		"shape":
			_shape_section(l)
		"solid":
			_section("Solid")
			_prop(lid, "color")
			var sw := UI.Scrub.new()
			sw.mode = "int"
			sw.step = 1.0
			sw.min_v = 1.0
			sw.value = float(l["w"])
			sw.changed.connect(func(v: float) -> void: ed.set_layer_value(lid, "w", int(v)))
			_plain_row("Width", sw)
			var sh := UI.Scrub.new()
			sh.mode = "int"
			sh.step = 1.0
			sh.min_v = 1.0
			sh.value = float(l["h"])
			sh.changed.connect(func(v: float) -> void: ed.set_layer_value(lid, "h", int(v)))
			_plain_row("Height", sh)
		"comp":
			_section("Composition Layer")
			var src: Dictionary = ed.doc.item(int(l["source"]))
			var lab := Label.new()
			lab.text = String(src.get("name", "(missing)"))
			_plain_row("Source", lab)
			var ob := Button.new()
			ob.text = "Open Composition"
			ob.pressed.connect(func() -> void: ed.open_item(int(l["source"])))
			_box.add_child(ob)
		"audio":
			_section("Audio")
			_prop(lid, "level")
	_effects_section(l)


func _comp_view(comp: Dictionary) -> void:
	_title.text = "Properties: %s  ≡" % String(comp["name"])
	_section("Composition")
	var info := Label.new()
	info.text = "%d x %d px\n%s fps\nDuration %s" % [int(comp["w"]), int(comp["h"]), ("%.2f" % float(comp["fps"])).trim_suffix("0").trim_suffix(".0"), Doc.timecode(float(comp["dur"]), float(comp["fps"]))]
	info.add_theme_color_override("font_color", UI.MUTED)
	_box.add_child(info)
	var b := Button.new()
	b.text = "Composition Settings..."
	b.pressed.connect(func() -> void: ed.comp_settings_dialog())
	_box.add_child(b)
	var hint := Label.new()
	hint.text = "Select a layer to edit it, or use the Layer menu to add text, solids, shapes and null objects."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", UI.MUTED)
	_box.add_child(hint)


func _text_section(l: Dictionary) -> void:
	var lid := int(l["id"])
	var tx: Dictionary = l["text"]
	_section("Text")
	var font := OptionButton.new()
	var fams := Txt.families()
	var sel := 0
	for i in fams.size():
		font.add_item(fams[i])
		if fams[i] == String(tx["font"]):
			sel = i
	font.select(sel)
	font.focus_mode = Control.FOCUS_NONE
	font.item_selected.connect(func(i: int) -> void: ed.set_text_value(lid, "font", fams[i]))
	_box.add_child(font)
	var style := OptionButton.new()
	for s in Txt.STYLES:
		style.add_item(s)
	style.select(maxi(0, Txt.STYLES.find(String(tx["style"]))))
	style.focus_mode = Control.FOCUS_NONE
	style.item_selected.connect(func(i: int) -> void: ed.set_text_value(lid, "style", Txt.STYLES[i]))
	_box.add_child(style)
	var row := HBoxContainer.new()
	_box.add_child(row)
	for it in [["T", "Font size", "size", 1.0, 1.0, 2000.0], ["A", "Leading (0 = auto)", "leading", 1.0, 0.0, 2000.0], ["VA", "Tracking", "tracking", 1.0, -1000.0, 5000.0], ["W", "Stroke width", "stroke_w", 0.5, 0.0, 200.0]]:
		var key := String(it[2])
		var s := UI.Scrub.new(48.0)
		s.step = float(it[3])
		s.min_v = float(it[4])
		s.max_v = float(it[5])
		s.value = float(tx[key])
		s.suffix = " px" if key != "tracking" else ""
		s.changed.connect(func(v: float) -> void: ed.set_text_value(lid, key, v))
		var lb := Label.new()
		lb.text = String(it[0])
		lb.tooltip_text = String(it[1])
		lb.add_theme_color_override("font_color", UI.MUTED)
		row.add_child(lb)
		row.add_child(s)
	var fr := HBoxContainer.new()
	_box.add_child(fr)
	var fc := CheckBox.new()
	fc.text = "Fill"
	fc.button_pressed = bool(tx["fill_on"])
	fc.focus_mode = Control.FOCUS_NONE
	fc.toggled.connect(func(on: bool) -> void: ed.set_text_value(lid, "fill_on", on))
	fr.add_child(fc)
	var fcp := ColorPickerButton.new()
	fcp.color = tx["fill"]
	fcp.custom_minimum_size = Vector2(40, 18)
	fcp.edit_alpha = true
	fcp.color_changed.connect(func(c: Color) -> void: ed.set_text_value(lid, "fill", c))
	fr.add_child(fcp)
	var sc := CheckBox.new()
	sc.text = "Stroke"
	sc.button_pressed = bool(tx["stroke_on"])
	sc.focus_mode = Control.FOCUS_NONE
	sc.toggled.connect(func(on: bool) -> void: ed.set_text_value(lid, "stroke_on", on))
	fr.add_child(sc)
	var scp := ColorPickerButton.new()
	scp.color = tx["stroke"]
	scp.custom_minimum_size = Vector2(40, 18)
	scp.edit_alpha = true
	scp.color_changed.connect(func(c: Color) -> void: ed.set_text_value(lid, "stroke", c))
	fr.add_child(scp)
	_section("Paragraph")
	var jr := HBoxContainer.new()
	_box.add_child(jr)
	for j in Txt.JUSTIFY:
		var b := Button.new()
		b.text = String(j).capitalize()
		b.toggle_mode = true
		b.button_pressed = String(tx["justify"]) == j
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: ed.set_text_value(lid, "justify", j))
		jr.add_child(b)
	_section("Text Animation")
	var mb := MenuButton.new()
	mb.text = "+ Add Animator"
	mb.flat = false
	var pop := mb.get_popup()
	for i in Doc.ANIM_PROPS.size():
		pop.add_item(String(Doc.PMETA[Doc.ANIM_PROPS[i]]["label"]), i)
	pop.id_pressed.connect(func(i: int) -> void: ed.add_animator(lid, Doc.ANIM_PROPS[i]))
	_box.add_child(mb)
	var hint := Label.new()
	hint.text = "An animator changes the characters inside its Range (Start / End / Offset in %). Animate Offset to move the range across the text."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", UI.MUTED)
	hint.add_theme_font_size_override("font_size", 11)
	_box.add_child(hint)


func _shape_section(l: Dictionary) -> void:
	var lid := int(l["id"])
	var sh: Dictionary = l["shape"]
	_section("Contents")
	var kind := OptionButton.new()
	for k in Doc.SHAPE_KINDS:
		kind.add_item(String(Doc.SHAPE_NAMES[k]))
	kind.select(Doc.SHAPE_KINDS.find(String(sh["kind"])))
	kind.focus_mode = Control.FOCUS_NONE
	kind.item_selected.connect(func(i: int) -> void: ed.set_shape_kind(lid, Doc.SHAPE_KINDS[i]))
	_plain_row("Shape", kind)
	var fr := HBoxContainer.new()
	_box.add_child(fr)
	var fc := CheckBox.new()
	fc.text = "Fill"
	fc.button_pressed = bool(sh["fill_on"])
	fc.focus_mode = Control.FOCUS_NONE
	fc.toggled.connect(func(on: bool) -> void: ed.set_shape_flag(lid, "fill_on", on))
	fr.add_child(fc)
	var sc := CheckBox.new()
	sc.text = "Stroke"
	sc.button_pressed = bool(sh["stroke_on"])
	sc.focus_mode = Control.FOCUS_NONE
	sc.toggled.connect(func(on: bool) -> void: ed.set_shape_flag(lid, "stroke_on", on))
	fr.add_child(sc)
	for n in ed.doc.content_props(l):
		_prop(lid, String(n))


func _effects_section(l: Dictionary) -> void:
	var lid := int(l["id"])
	_section("Effects")
	for e in l["effects"]:
		var eid := int(e["id"])
		var h := HBoxContainer.new()
		var en := CheckBox.new()
		en.button_pressed = bool(e["enabled"])
		en.focus_mode = Control.FOCUS_NONE
		en.toggled.connect(func(on: bool) -> void: ed.set_effect_enabled(lid, eid, on))
		h.add_child(en)
		var t := Label.new()
		t.text = String((Fx.REG[String(e["type"])] as Dictionary)["title"])
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_color_override("font_color", Color.WHITE)
		h.add_child(t)
		var rm := UI.IcoBtn.new("x", "Remove this effect", Vector2(22, 22))
		rm.pressed.connect(func() -> void: ed.remove_effect(lid, eid))
		h.add_child(rm)
		_box.add_child(h)
		for p in (Fx.REG[String(e["type"])] as Dictionary)["params"]:
			_prop(lid, "fx%d.%s" % [eid, p["name"]])
	var mb: MenuButton = ed.make_effect_menu_button(lid)
	_box.add_child(mb)
