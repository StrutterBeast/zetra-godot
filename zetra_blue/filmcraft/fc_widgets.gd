@tool
extends RefCounted
## FilmCraft's small custom controls: icon buttons and the underlined panel tabs.

const UI := preload("res://addons/zetra_blue/filmcraft/fc_ui.gd")

static var _glyphs: Dictionary = {}

## A small drawn thumbnail for items that have no picture (audio, mattes, titles, sequences).
static func glyph(kind: String, color: Color = Color.WHITE) -> Texture2D:
	var key := kind + color.to_html()
	if _glyphs.has(key):
		return _glyphs[key]
	var w := 96
	var h := 54
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := UI.VIDEO
	match kind:
		"audio":
			base = UI.AUDIO
		"title":
			base = UI.TITLE
		"matte":
			base = color
		"image":
			base = UI.IMAGE
		"sequence":
			base = Color("#3b6f9b")
	img.fill(base.darkened(0.45) if kind != "matte" else base)
	var fg := Color(1, 1, 1, 0.85)
	match kind:
		"audio":
			for i in 14:
				var bh := int(6 + 18.0 * absf(sin(float(i) * 0.9 + 0.7)))
				for y in range(h / 2 - bh / 2, h / 2 + bh / 2):
					for x in range(10 + i * 5, 13 + i * 5):
						img.set_pixel(x, y, fg)
		"title":
			for x in range(30, 66):
				for y in range(14, 20):
					img.set_pixel(x, y, fg)
			for x in range(45, 51):
				for y in range(14, 42):
					img.set_pixel(x, y, fg)
		"sequence":
			for r in 4:
				for x in range(12 + r * 4, 84 - r * 6):
					for y in range(12 + r * 9, 18 + r * 9):
						img.set_pixel(x, y, fg)
		"video", "image":
			for x in range(40, 56):
				for y in range(18, 36):
					if x - 40 < (16 - absi(y - 27) * 16 / 10):
						img.set_pixel(x, y, fg)
	var tex := ImageTexture.create_from_image(img)
	_glyphs[key] = tex
	return tex

static func spin(min_v: float, max_v: float, step: float, suffix: String = "") -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = step
	sb.suffix = suffix
	sb.allow_greater = true
	sb.allow_lesser = min_v < 0.0
	sb.custom_minimum_size = Vector2(110, 0)
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sb

static func centered_note(text: String) -> Control:
	var c := CenterContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var l := UI.label(text, Color("#8a8a8a"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 160
	c.add_child(l)
	return c



## A button that draws a procedural icon. Toggle buttons light up in the accent colour while pressed.
class IconButton extends Button:
	var kind := ""
	var icon_color := Color("#c4c4c4")
	var on_color := Color("#5b9bff")
	var pad := 4.0

	func _init(k: String = "", tip: String = "", toggle: bool = false) -> void:
		kind = k
		tooltip_text = tip
		toggle_mode = toggle
		flat = true
		custom_minimum_size = Vector2(28, 26)
		focus_mode = Control.FOCUS_NONE
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		var hv := StyleBoxFlat.new()
		hv.bg_color = Color(1, 1, 1, 0.08)
		hv.set_corner_radius_all(4)
		add_theme_stylebox_override("hover", hv)
		add_theme_stylebox_override("pressed", hv)
		add_theme_stylebox_override("hover_pressed", hv)
		add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	func _draw() -> void:
		var c := icon_color
		if toggle_mode and button_pressed:
			c = on_color
		elif disabled:
			c = Color(c, 0.3)
		elif is_hovered():
			c = Color.WHITE
		var r := Rect2(Vector2(pad, pad), size - Vector2(pad, pad) * 2.0)
		UI.draw_icon(self, kind, r, c)


## Panel tabs in the style of the reference: plain words, the active one underlined with a menu glyph.
## Each tab body is built once; switching just shows another child.
class TabGroup extends VBoxContainer:
	signal tab_changed(index: int)
	var _head := HFlowContainer.new()
	var _body := PanelContainer.new()
	var _titles: Array = []
	var _buttons: Array = []
	var _bodies: Array = []
	var current := 0

	func _init() -> void:
		add_theme_constant_override("separation", 0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		_head.add_theme_constant_override("h_separation", 2)
		_head.add_theme_constant_override("v_separation", 2)
		var hp := PanelContainer.new()
		hp.add_theme_stylebox_override("panel", UI.sb(Color("#1e1e1e"), Color(0, 0, 0, 0), 0, 0, 8, 4))
		hp.add_child(_head)
		add_child(hp)
		_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.add_theme_stylebox_override("panel", UI.sb(Color("#1e1e1e"), Color(0, 0, 0, 0), 0))
		add_child(_body)

	func add_tab(title: String, body: Control) -> void:
		var b := Button.new()
		b.theme_type_variation = "Flat"
		b.focus_mode = Control.FOCUS_NONE
		b.text = title
		var idx := _titles.size()
		b.pressed.connect(func() -> void: select(idx))
		_head.add_child(b)
		_titles.append(title)
		_buttons.append(b)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(body)
		_bodies.append(body)
		body.visible = false
		if _titles.size() == 1:
			select(0)

	func select(i: int) -> void:
		if i < 0 or i >= _bodies.size():
			return
		current = i
		for k in _bodies.size():
			(_bodies[k] as Control).visible = k == i
		_restyle()
		tab_changed.emit(i)

	func set_title(i: int, text: String) -> void:
		if i >= 0 and i < _titles.size():
			_titles[i] = text
			_restyle()

	func _restyle() -> void:
		for k in _bodies.size():
			var b: Button = _buttons[k]
			var on := k == current
			b.text = String(_titles[k]) + (" \u2261" if on else "")
			b.add_theme_color_override("font_color", Color.WHITE if on else Color("#9a9a9a"))
			if on:
				var u := UI.sb(Color(0, 0, 0, 0), Color("#d6d6d6"), 0, 0, 8, 3)
				u.border_width_bottom = 2
				b.add_theme_stylebox_override("normal", u)
			else:
				b.add_theme_stylebox_override("normal", UI.sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 8, 3))

	func tab_title(i: int) -> String:
		return String(_titles[i])

	func tab_body(i: int) -> Control:
		return _bodies[i]
