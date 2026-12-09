@tool
extends RefCounted
## EffectCraft's look: colours, the dark theme, procedural icons and the small custom controls
## (icon buttons, number fields you drag, ...). Nothing here knows about documents.

# --- colours (taken from the reference screenshot) ----------------------------------------------------
const Icons := preload("res://addons/zetra_blue/effectcraft/ec_icons.gd")
const BG0 := Color("#1a1a1a")      # deepest: viewer surround, inputs, tree
const BG1 := Color("#232323")      # panels
const BG2 := Color("#2c2c2c")      # raised: buttons, rows
const BG3 := Color("#383838")      # hover
const LINE := Color("#0f0f0f")     # gaps between panels
const EDGE := Color("#3d3d3d")     # thin borders
const TEXT := Color("#d4d4d4")
const MUTED := Color("#8b8b8b")
const ACCENT := Color("#2d8ceb")
const ACCENT_TEXT := Color("#57a6ff")
const SEL := Color("#2a4670")
const PLAYHEAD := Color("#3b9bff")
const GREEN := Color("#3fae55")


# --- theme -----------------------------------------------------------------------------------------------

static func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 3, bw: int = 0, mx: float = 0.0, my: float = 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


static func make_theme(font: Font) -> Theme:
	var t := Theme.new()
	if font != null:
		t.default_font = font
	t.default_font_size = 13
	var empty := StyleBoxEmpty.new()

	t.set_color("font_color", "Label", TEXT)
	for typ in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton", "ColorPickerButton"]:
		t.set_color("font_color", typ, TEXT)
		t.set_color("font_hover_color", typ, Color.WHITE)
		t.set_color("font_pressed_color", typ, Color.WHITE)
		t.set_color("font_hover_pressed_color", typ, Color.WHITE)
		t.set_color("font_focus_color", typ, TEXT)
		t.set_color("font_disabled_color", typ, Color("#5d5d5d"))
	for typ in ["Button", "OptionButton", "ColorPickerButton"]:
		t.set_stylebox("normal", typ, _sb(BG2, EDGE, 3, 1, 8, 3))
		t.set_stylebox("hover", typ, _sb(BG3, Color("#505050"), 3, 1, 8, 3))
		t.set_stylebox("pressed", typ, _sb(Color("#245fa8"), ACCENT, 3, 1, 8, 3))
		t.set_stylebox("hover_pressed", typ, _sb(Color("#2a6dbd"), ACCENT, 3, 1, 8, 3))
		t.set_stylebox("disabled", typ, _sb(Color("#262626"), Color("#303030"), 3, 1, 8, 3))
		t.set_stylebox("focus", typ, empty)
	t.set_stylebox("normal", "MenuButton", empty)
	t.set_stylebox("hover", "MenuButton", _sb(BG3, Color(0, 0, 0, 0), 3, 0, 8, 3))
	t.set_stylebox("pressed", "MenuButton", _sb(BG3, Color(0, 0, 0, 0), 3, 0, 8, 3))
	t.set_stylebox("hover_pressed", "MenuButton", _sb(BG3, Color(0, 0, 0, 0), 3, 0, 8, 3))
	t.set_stylebox("disabled", "MenuButton", empty)
	t.set_stylebox("focus", "MenuButton", empty)

	t.set_stylebox("normal", "LineEdit", _sb(BG0, EDGE, 3, 1, 6, 3))
	t.set_stylebox("focus", "LineEdit", _sb(BG0, ACCENT, 3, 1, 6, 3))
	t.set_stylebox("read_only", "LineEdit", _sb(BG1, EDGE, 3, 1, 6, 3))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color("#6b6b6b"))
	t.set_color("caret_color", "LineEdit", Color.WHITE)
	t.set_color("selection_color", "LineEdit", SEL)
	t.set_stylebox("normal", "TextEdit", _sb(BG0, EDGE, 3, 1, 6, 4))
	t.set_stylebox("focus", "TextEdit", _sb(BG0, ACCENT, 3, 1, 6, 4))
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_color("caret_color", "TextEdit", Color.WHITE)
	t.set_color("selection_color", "TextEdit", SEL)

	t.set_stylebox("panel", "PanelContainer", _sb(BG1, Color(0, 0, 0, 0), 0))
	t.set_stylebox("panel", "Panel", _sb(BG1, Color(0, 0, 0, 0), 0))

	t.set_stylebox("panel", "PopupMenu", _sb(Color("#262626"), Color("#4a4a4a"), 3, 1, 4, 4))
	t.set_stylebox("hover", "PopupMenu", _sb(Color("#2a6dbd"), Color(0, 0, 0, 0), 2))
	t.set_stylebox("separator", "PopupMenu", _sb(Color("#3d3d3d"), Color(0, 0, 0, 0), 0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color("#606060"))
	t.set_color("font_separator_color", "PopupMenu", MUTED)
	t.set_color("font_accelerator_color", "PopupMenu", MUTED)
	t.set_constant("v_separation", "PopupMenu", 5)

	t.set_stylebox("panel", "Tree", _sb(BG0, Color(0, 0, 0, 0), 0))
	t.set_stylebox("selected", "Tree", _sb(SEL, Color(0, 0, 0, 0), 0))
	t.set_stylebox("selected_focus", "Tree", _sb(SEL, Color(0, 0, 0, 0), 0))
	t.set_stylebox("focus", "Tree", empty)
	t.set_stylebox("button_hover", "Tree", _sb(BG3))
	t.set_color("font_color", "Tree", TEXT)
	t.set_color("font_selected_color", "Tree", Color.WHITE)
	t.set_color("guide_color", "Tree", Color(1, 1, 1, 0.05))
	t.set_color("title_button_color", "Tree", MUTED)
	t.set_stylebox("title_button_normal", "Tree", _sb(BG0))
	t.set_stylebox("title_button_hover", "Tree", _sb(BG0))
	t.set_stylebox("title_button_pressed", "Tree", _sb(BG0))
	t.set_constant("v_separation", "Tree", 3)
	t.set_constant("item_margin", "Tree", 14)

	t.set_stylebox("tab_selected", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 10, 4))
	t.set_stylebox("tab_unselected", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 10, 4))
	t.set_stylebox("tab_hovered", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 10, 4))
	t.set_stylebox("tab_disabled", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 10, 4))
	t.set_stylebox("panel", "TabContainer", _sb(BG1, Color(0, 0, 0, 0), 0))
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", Color("#9a9a9a"))
	t.set_color("font_hovered_color", "TabContainer", Color.WHITE)

	t.set_stylebox("slider", "HSlider", _sb(Color("#3a3a3a"), Color(0, 0, 0, 0), 2, 0, 0, 2))
	t.set_stylebox("grabber_area", "HSlider", _sb(Color("#6f6f6f"), Color(0, 0, 0, 0), 2, 0, 0, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", _sb(ACCENT, Color(0, 0, 0, 0), 2, 0, 0, 2))

	for typ in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", typ, _sb(Color(0, 0, 0, 0.15), Color(0, 0, 0, 0), 3))
		t.set_stylebox("scroll_focus", typ, _sb(Color(0, 0, 0, 0.15), Color(0, 0, 0, 0), 3))
		t.set_stylebox("grabber", typ, _sb(Color("#4b4b4b"), Color(0, 0, 0, 0), 3, 0, 4, 4))
		t.set_stylebox("grabber_highlight", typ, _sb(Color("#606060"), Color(0, 0, 0, 0), 3, 0, 4, 4))
		t.set_stylebox("grabber_pressed", typ, _sb(Color("#707070"), Color(0, 0, 0, 0), 3, 0, 4, 4))

	t.set_stylebox("background", "ProgressBar", _sb(Color("#151515"), EDGE, 3, 1))
	t.set_stylebox("fill", "ProgressBar", _sb(GREEN, Color(0, 0, 0, 0), 3))
	t.set_color("font_color", "ProgressBar", TEXT)

	t.set_constant("separation", "HSplitContainer", 3)
	t.set_constant("separation", "VSplitContainer", 3)
	t.set_constant("minimum_grab_thickness", "HSplitContainer", 5)
	t.set_constant("minimum_grab_thickness", "VSplitContainer", 5)
	t.set_constant("separation", "HBoxContainer", 4)
	t.set_constant("separation", "VBoxContainer", 4)

	t.set_stylebox("panel", "AcceptDialog", _sb(Color("#262626"), Color("#4a4a4a"), 3, 1, 8, 8))
	t.set_stylebox("embedded_border", "Window", _sb(Color("#262626"), Color("#4a4a4a"), 3, 1))
	t.set_color("title_color", "Window", TEXT)
	return t


# --- icons ---------------------------------------------------------------------------------------------------

## Draws icon `kind` into rect r (24 x 24 design grid).
static func draw_icon(ci: CanvasItem, kind: String, r: Rect2, col: Color) -> void:
	Icons.draw_icon(ci, kind, r, col)


class IcoBtn extends Control:
	signal pressed
	signal right_pressed
	var kind := ""
	var text := ""
	var toggle := false
	var on := false
	var flat_look := true
	var icon_color := TEXT
	var on_color := ACCENT
	var corner := 3
	var pad := 4.0
	var _hover := false
	var _down := false

	func _init(k: String = "", tip: String = "", min_size: Vector2 = Vector2(26, 26)) -> void:
		kind = k
		tooltip_text = tip
		custom_minimum_size = min_size
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_on(v: bool) -> void:
		if on != v:
			on = v
			queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_hover = true
			queue_redraw()
		elif what == NOTIFICATION_MOUSE_EXIT:
			_hover = false
			_down = false
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_down = true
				else:
					if _down and Rect2(Vector2.ZERO, size).has_point(mb.position):
						if toggle:
							on = not on
						pressed.emit()
					_down = false
				queue_redraw()
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				right_pressed.emit()
				accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := Color(0, 0, 0, 0)
		if on:
			bg = Color(on_color.r, on_color.g, on_color.b, 0.9)
		elif _down:
			bg = Color(1, 1, 1, 0.16)
		elif _hover:
			bg = Color(1, 1, 1, 0.09)
		elif not flat_look:
			bg = Color(1, 1, 1, 0.05)
		if bg.a > 0.0:
			var sb := StyleBoxFlat.new()
			sb.bg_color = bg
			sb.set_corner_radius_all(corner)
			draw_style_box(sb, r)
		var col: Color = icon_color
		if on:
			col = Color.WHITE
		if text != "":
			var font: Font = get_theme_default_font()
			var fs: int = get_theme_default_font_size()
			var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, Vector2((size.x - ts.x) * 0.5, (size.y + ts.y) * 0.5 - 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if kind != "":
			var rr := Rect2(Vector2(pad, pad), size - Vector2(pad, pad) * 2.0)
			Icons.draw_icon(self, kind, rr, col)


## A small toggle that shows an icon only while it is on (eye, solo, lock ... in the timeline).
class Tog extends Control:
	signal toggled(on: bool)
	var kind := ""
	var on := false
	var show_off := false      # draw a faint icon while off
	var on_color := TEXT

	func _init(k: String, tip: String, w: float = 20.0) -> void:
		kind = k
		tooltip_text = tip
		custom_minimum_size = Vector2(w, 22)
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_on(v: bool) -> void:
		if on != v:
			on = v
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				on = not on
				queue_redraw()
				toggled.emit(on)
				accept_event()

	func _draw() -> void:
		if on:
			Icons.draw_icon(self, kind, Rect2(Vector2(3, 3), size - Vector2(6, 6)), on_color)
		elif show_off:
			Icons.draw_icon(self, kind, Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color(1, 1, 1, 0.14))


## A number you drag (like After Effects): drag sideways to scrub, click to type.
## Shift = 10x, Ctrl = 0.1x. mode: "float", "int", "angle" (revolutions x degrees).
class Scrub extends Control:
	signal changed(value: float)
	signal committed
	var value := 0.0
	var step := 0.1
	var min_v := -1.0e9
	var max_v := 1.0e9
	var suffix := ""
	var mode := "float"
	var editable := true
	var _press := false
	var _moved := false
	var _x0 := 0.0
	var _v0 := 0.0
	var _edit: LineEdit = null

	func _init(min_w: float = 56.0) -> void:
		custom_minimum_size = Vector2(min_w, 20)
		mouse_default_cursor_shape = Control.CURSOR_HSIZE
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_value_silent(v: float) -> void:
		if v != value:
			value = v
			queue_redraw()

	func _decimals() -> int:
		if mode == "int" or step >= 1.0:
			return 0
		if step >= 0.1:
			return 1
		return 2

	func text_of(v: float) -> String:
		if mode == "angle":
			var revs := int(v / 360.0)
			var deg := v - float(revs) * 360.0
			var ds := ("%+." + str(_decimals()) + "f") % deg
			if ds.ends_with(".0"):
				ds = ds.substr(0, ds.length() - 2)
			return "%dx%s°" % [revs, ds]
		var s := ("%." + str(_decimals()) + "f") % v
		return s + suffix

	func _unit() -> float:
		if step < 0.1:
			return 0.1
		if step < 1.0:
			return 1.0
		return step

	func _draw() -> void:
		var font: Font = get_theme_default_font()
		var fs: int = get_theme_default_font_size()
		var txt := text_of(value)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var col := ACCENT_TEXT if editable else MUTED
		var y := (size.y + ts.y) * 0.5 - 3
		draw_string(font, Vector2(2, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if editable:
			draw_dashed_line(Vector2(2, y + 2), Vector2(2 + ts.x, y + 2), Color(col.r, col.g, col.b, 0.8), 1.0, 2.0)

	func _gui_input(event: InputEvent) -> void:
		if not editable:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_press = true
					_moved = false
					_x0 = mb.global_position.x
					_v0 = value
					accept_event()
				else:
					if _press:
						_press = false
						if _moved:
							committed.emit()
						else:
							_open_editor()
						accept_event()
		elif event is InputEventMouseMotion and _press:
			var mm := event as InputEventMouseMotion
			var dx := mm.global_position.x - _x0
			if absf(dx) > 2.0 or _moved:
				_moved = true
				var mult := 1.0
				if mm.shift_pressed:
					mult = 10.0
				elif mm.ctrl_pressed:
					mult = 0.1
				var v := clampf(_v0 + dx * _unit() * mult * 0.5, min_v, max_v)
				if mode == "int":
					v = roundf(v)
				else:
					var q := pow(10.0, -float(_decimals()))
					v = snappedf(v, q)
				if v != value:
					value = v
					queue_redraw()
					changed.emit(v)

	func _open_editor() -> void:
		if _edit != null:
			return
		_edit = LineEdit.new()
		_edit.text = text_of(value).replace(suffix, "") if mode != "angle" else str(value)
		_edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_edit.select_all_on_focus = true
		_edit.text_submitted.connect(_on_submit)
		_edit.focus_exited.connect(_close_editor)
		_edit.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
				_close_editor())
		add_child(_edit)
		_edit.grab_focus()

	func _on_submit(txt: String) -> void:
		var v := _parse(txt)
		_close_editor()
		if not is_nan(v):
			v = clampf(v, min_v, max_v)
			if mode == "int":
				v = roundf(v)
			value = v
			queue_redraw()
			changed.emit(v)
			committed.emit()

	func _parse(txt: String) -> float:
		var s := txt.strip_edges().replace("°", "").replace(suffix.strip_edges(), "")
		if mode == "angle" and s.find("x") >= 0:
			var parts := s.split("x")
			if parts.size() == 2:
				var rv := parts[0].to_float()
				var dv := parts[1].to_float()
				return rv * 360.0 + (dv if rv >= 0.0 else -absf(dv))
		var ex := Expression.new()
		if ex.parse(s) == OK:
			var r = ex.execute([], null, false)
			if (r is float or r is int) and not ex.has_execute_failed():
				return float(r)
		if s.is_valid_float():
			return s.to_float()
		return NAN

	func _close_editor() -> void:
		if _edit != null:
			var e := _edit
			_edit = null
			e.queue_free()


## A tiny filled swatch drawn with a checkerboard behind transparent colours.
static func checker(ci: CanvasItem, r: Rect2, cell: float = 6.0) -> void:
	var nx := int(ceil(r.size.x / cell))
	var ny := int(ceil(r.size.y / cell))
	for j in ny:
		for i in nx:
			var c := Color(0.62, 0.62, 0.62) if (i + j) % 2 == 0 else Color(0.38, 0.38, 0.38)
			ci.draw_rect(Rect2(r.position + Vector2(i, j) * cell, Vector2(cell, cell)).intersection(r), c)


static func make_checker_texture() -> Texture2D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var light := ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, Color(0.34, 0.34, 0.34) if light else Color(0.24, 0.24, 0.24))
	return ImageTexture.create_from_image(img)
