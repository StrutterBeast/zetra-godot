@tool
extends RefCounted
## FilmCraft's look: colours, the dark theme, procedural icons and the small custom controls.
## Nothing here knows about projects or clips.

const BG0 := Color("#161616")      # deepest: monitors, inputs, lists
const BG1 := Color("#1e1e1e")      # panels
const BG2 := Color("#2a2a2a")      # raised: buttons, rows
const BG3 := Color("#383838")      # hover
const GAP := Color("#050505")      # the black gaps between panels
const EDGE := Color("#3a3a3a")
const TEXT := Color("#d6d6d6")
const MUTED := Color("#8a8a8a")
const ACCENT := Color("#2f6fe0")
const ACCENT_TEXT := Color("#5b9bff")
const SEL := Color("#2a4670")
const PLAYHEAD := Color("#4a9bff")
const VIDEO := Color("#4f6bd6")
const AUDIO := Color("#2e9e72")
const TITLE := Color("#b85c9e")
const MATTE := Color("#c28a2c")
const IMAGE := Color("#6a5acd")
const RED := Color("#e0534a")


static func sb(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 3, bw: int = 0, mx: float = 0.0, my: float = 0.0) -> StyleBoxFlat:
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
	var clear := Color(0, 0, 0, 0)
	t.set_color("font_color", "Label", TEXT)
	for typ in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		t.set_color("font_color", typ, TEXT)
		t.set_color("font_hover_color", typ, Color.WHITE)
		t.set_color("font_pressed_color", typ, Color.WHITE)
		t.set_color("font_hover_pressed_color", typ, Color.WHITE)
		t.set_color("font_focus_color", typ, TEXT)
		t.set_color("font_disabled_color", typ, Color("#5d5d5d"))
	for typ in ["Button", "OptionButton"]:
		t.set_stylebox("normal", typ, sb(BG2, EDGE, 4, 1, 9, 3))
		t.set_stylebox("hover", typ, sb(BG3, Color("#505050"), 4, 1, 9, 3))
		t.set_stylebox("pressed", typ, sb(Color("#245fa8"), ACCENT, 4, 1, 9, 3))
		t.set_stylebox("hover_pressed", typ, sb(Color("#2a6dbd"), ACCENT, 4, 1, 9, 3))
		t.set_stylebox("disabled", typ, sb(Color("#222222"), Color("#2d2d2d"), 4, 1, 9, 3))
		t.set_stylebox("focus", typ, empty)
	# "Accent" is the blue pill button (Open Demo Project, Export...)
	t.set_type_variation("Accent", "Button")
	t.set_stylebox("normal", "Accent", sb(ACCENT, clear, 14, 0, 16, 5))
	t.set_stylebox("hover", "Accent", sb(Color("#4283f0"), clear, 14, 0, 16, 5))
	t.set_stylebox("pressed", "Accent", sb(Color("#2257b8"), clear, 14, 0, 16, 5))
	t.set_stylebox("disabled", "Accent", sb(Color("#2a3a58"), clear, 14, 0, 16, 5))
	t.set_color("font_color", "Accent", Color.WHITE)
	t.set_color("font_disabled_color", "Accent", Color("#7f8da8"))
	# "Flat" has no frame until hovered (menu bar, panel tabs)
	t.set_type_variation("Flat", "Button")
	t.set_stylebox("normal", "Flat", empty)
	t.set_stylebox("hover", "Flat", sb(BG3, clear, 3, 0, 8, 3))
	t.set_stylebox("pressed", "Flat", sb(BG3, clear, 3, 0, 8, 3))
	t.set_stylebox("hover_pressed", "Flat", sb(BG3, clear, 3, 0, 8, 3))
	t.set_stylebox("focus", "Flat", empty)
	t.set_stylebox("normal", "MenuButton", empty)
	t.set_stylebox("hover", "MenuButton", sb(BG3, clear, 3, 0, 8, 3))
	t.set_stylebox("pressed", "MenuButton", sb(BG3, clear, 3, 0, 8, 3))
	t.set_stylebox("hover_pressed", "MenuButton", sb(BG3, clear, 3, 0, 8, 3))
	t.set_stylebox("disabled", "MenuButton", empty)
	t.set_stylebox("focus", "MenuButton", empty)

	t.set_stylebox("normal", "LineEdit", sb(BG0, EDGE, 4, 1, 7, 3))
	t.set_stylebox("focus", "LineEdit", sb(BG0, ACCENT, 4, 1, 7, 3))
	t.set_stylebox("read_only", "LineEdit", sb(BG1, EDGE, 4, 1, 7, 3))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color("#6b6b6b"))
	t.set_color("caret_color", "LineEdit", Color.WHITE)
	t.set_color("selection_color", "LineEdit", SEL)
	t.set_stylebox("normal", "TextEdit", sb(BG0, EDGE, 4, 1, 7, 4))
	t.set_stylebox("focus", "TextEdit", sb(BG0, ACCENT, 4, 1, 7, 4))
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_color("caret_color", "TextEdit", Color.WHITE)
	t.set_color("selection_color", "TextEdit", SEL)

	t.set_stylebox("panel", "PanelContainer", sb(BG1, clear, 0))
	t.set_stylebox("panel", "Panel", sb(BG1, clear, 0))
	t.set_stylebox("panel", "PopupMenu", sb(Color("#232323"), Color("#4a4a4a"), 4, 1, 4, 4))
	t.set_stylebox("hover", "PopupMenu", sb(Color("#2a6dbd"), clear, 3))
	t.set_stylebox("separator", "PopupMenu", sb(Color("#3d3d3d"), clear, 0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color("#606060"))
	t.set_color("font_accelerator_color", "PopupMenu", MUTED)
	t.set_constant("v_separation", "PopupMenu", 5)
	t.set_stylebox("panel", "PopupPanel", sb(Color("#232323"), Color("#4a4a4a"), 4, 1, 6, 6))

	for typ in ["Tree", "ItemList"]:
		t.set_stylebox("panel", typ, sb(BG0, clear, 0))
		t.set_stylebox("focus", typ, empty)
		t.set_color("font_color", typ, TEXT)
		t.set_color("font_selected_color", typ, Color.WHITE)
		t.set_color("guide_color", typ, Color(1, 1, 1, 0.05))
	t.set_stylebox("selected", "Tree", sb(SEL, clear, 0))
	t.set_stylebox("selected_focus", "Tree", sb(SEL, clear, 0))
	t.set_stylebox("selected", "ItemList", sb(SEL, clear, 3))
	t.set_stylebox("selected_focus", "ItemList", sb(SEL, clear, 3))
	t.set_stylebox("hovered", "ItemList", sb(Color(1, 1, 1, 0.06), clear, 3))
	t.set_constant("v_separation", "Tree", 3)
	t.set_constant("v_separation", "ItemList", 4)
	t.set_constant("h_separation", "ItemList", 6)
	t.set_constant("icon_margin", "ItemList", 4)

	t.set_stylebox("slider", "HSlider", sb(Color("#3a3a3a"), clear, 2, 0, 0, 2))
	t.set_stylebox("grabber_area", "HSlider", sb(Color("#6f6f6f"), clear, 2, 0, 0, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", sb(ACCENT, clear, 2, 0, 0, 2))
	t.set_stylebox("scroll", "HScrollBar", sb(BG0, clear, 3))
	t.set_stylebox("grabber", "HScrollBar", sb(Color("#4a4a4a"), clear, 3))
	t.set_stylebox("grabber_highlight", "HScrollBar", sb(Color("#5e5e5e"), clear, 3))
	t.set_stylebox("grabber_pressed", "HScrollBar", sb(Color("#6e6e6e"), clear, 3))
	t.set_stylebox("scroll", "VScrollBar", sb(BG0, clear, 3))
	t.set_stylebox("grabber", "VScrollBar", sb(Color("#4a4a4a"), clear, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", sb(Color("#5e5e5e"), clear, 3))
	t.set_stylebox("grabber_pressed", "VScrollBar", sb(Color("#6e6e6e"), clear, 3))
	t.set_constant("separation", "HSplitContainer", 4)
	t.set_constant("separation", "VSplitContainer", 4)
	t.set_stylebox("panel", "AcceptDialog", sb(BG1, Color("#4a4a4a"), 6, 1, 10, 10))
	t.set_stylebox("embedded_border", "Window", sb(BG1, Color("#4a4a4a"), 6, 1, 10, 10))
	return t


# --- text -----------------------------------------------------------------------------------------------------------------------------------------------------------

static func label(text: String, color: Color = TEXT, size: int = 13) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	return l


static func spacer(expand: bool = true, w: float = 0.0) -> Control:
	var c := Control.new()
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(w, 0)
	return c


static func panel(color: Color = BG1) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(color, Color(0, 0, 0, 0), 0))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return p


static func margin(child: Control, m: int = 6) -> MarginContainer:
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, m)
	mc.add_child(child)
	return mc


# --- icons -------------------------------------------------------------------------------------------------------------------------------------------------------

static func draw_icon(ci: CanvasItem, kind: String, r: Rect2, col: Color) -> void:
	var s: float = minf(r.size.x, r.size.y) / 24.0
	var o: Vector2 = r.position + (r.size - Vector2(24, 24) * s) * 0.5
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var w: float = maxf(1.0, 1.7 * s)
	match kind:
		"select":
			ci.draw_colored_polygon(PackedVector2Array([P.call(6, 3), P.call(6, 19), P.call(10.5, 15), P.call(14, 21.5), P.call(16.5, 20.3), P.call(13, 14), P.call(18.5, 14)]), col)
		"trackfwd":
			ci.draw_line(P.call(3, 6), P.call(3, 18), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(7, 7), P.call(7, 17), P.call(13, 12)]), col)
			ci.draw_line(P.call(14, 12), P.call(21, 12), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(21, 8), P.call(21, 16), P.call(23.5, 12)]), col)
		"ripple":
			ci.draw_line(P.call(12, 3), P.call(12, 21), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(3, 12), P.call(9, 7), P.call(9, 17)]), col)
			ci.draw_rect(Rect2(P.call(14, 7), Vector2(7, 10) * s), col, false, w)
		"razor":
			ci.draw_line(P.call(12, 3), P.call(12, 21), col, w, true)
			ci.draw_line(P.call(12, 3), P.call(12, 21), col, w, true)
			ci.draw_rect(Rect2(P.call(3, 9), Vector2(18, 6) * s), col, false, w)
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 9), P.call(15, 15), P.call(9, 15)]), col)
		"slip":
			ci.draw_rect(Rect2(P.call(3, 7), Vector2(18, 10) * s), col, false, w)
			ci.draw_line(P.call(8, 12), P.call(16, 12), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(6.5, 12), P.call(9.5, 9.5), P.call(9.5, 14.5)]), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(17.5, 12), P.call(14.5, 9.5), P.call(14.5, 14.5)]), col)
		"pen":
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 3), P.call(18, 12), P.call(14, 17), P.call(10, 17), P.call(6, 12)]), col)
			ci.draw_rect(Rect2(P.call(9, 19), Vector2(6, 2.5) * s), col)
		"hand":
			ci.draw_rect(Rect2(P.call(7, 10), Vector2(10, 10) * s), col, false, w)
			for i in 4:
				ci.draw_line(P.call(8.6 + i * 2.6, 10), P.call(8.6 + i * 2.6, 4 + (i % 2) * 1.5), col, w, true)
		"type":
			ci.draw_line(P.call(5, 5), P.call(19, 5), col, w * 1.2, true)
			ci.draw_line(P.call(12, 5), P.call(12, 20), col, w * 1.2, true)
			ci.draw_line(P.call(9, 20), P.call(15, 20), col, w * 1.2, true)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([P.call(7, 4), P.call(7, 20), P.call(20, 12)]), col)
		"pause":
			ci.draw_rect(Rect2(P.call(6, 4), Vector2(4, 16) * s), col)
			ci.draw_rect(Rect2(P.call(14, 4), Vector2(4, 16) * s), col)
		"stepb":
			ci.draw_line(P.call(6, 5), P.call(6, 19), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(19, 5), P.call(19, 19), P.call(9, 12)]), col)
		"stepf":
			ci.draw_line(P.call(18, 5), P.call(18, 19), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 5), P.call(5, 19), P.call(15, 12)]), col)
		"tostart":
			ci.draw_line(P.call(4, 5), P.call(4, 19), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 12), P.call(20, 5), P.call(20, 19)]), col)
		"toend":
			ci.draw_line(P.call(20, 5), P.call(20, 19), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 12), P.call(4, 5), P.call(4, 19)]), col)
		"markin":
			ci.draw_polyline(PackedVector2Array([P.call(16, 4), P.call(8, 4), P.call(8, 20), P.call(16, 20)]), col, w * 1.3, true)
		"markout":
			ci.draw_polyline(PackedVector2Array([P.call(8, 4), P.call(16, 4), P.call(16, 20), P.call(8, 20)]), col, w * 1.3, true)
		"insert":
			ci.draw_rect(Rect2(P.call(3, 14), Vector2(18, 6) * s), col, false, w)
			ci.draw_line(P.call(12, 3), P.call(12, 12), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(8, 8), P.call(16, 8), P.call(12, 13)]), col)
		"overwrite":
			ci.draw_rect(Rect2(P.call(3, 14), Vector2(18, 6) * s), col)
			ci.draw_line(P.call(12, 3), P.call(12, 12), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(8, 8), P.call(16, 8), P.call(12, 13)]), col)
		"camera":
			ci.draw_rect(Rect2(P.call(3, 7), Vector2(18, 12) * s), col, false, w)
			ci.draw_arc(P.call(12, 13), 3.4 * s, 0, TAU, 16, col, w, true)
			ci.draw_rect(Rect2(P.call(8, 4), Vector2(8, 3) * s), col)
		"eye":
			ci.draw_arc(P.call(12, 12), 8.0 * s, deg_to_rad(215), deg_to_rad(325), 12, col, w, true)
			ci.draw_arc(P.call(12, 12), 8.0 * s, deg_to_rad(35), deg_to_rad(145), 12, col, w, true)
			ci.draw_circle(P.call(12, 12), 2.6 * s, col)
		"mute":
			ci.draw_colored_polygon(PackedVector2Array([P.call(4, 9), P.call(8, 9), P.call(13, 5), P.call(13, 19), P.call(8, 15), P.call(4, 15)]), col)
			ci.draw_arc(P.call(14, 12), 5.0 * s, deg_to_rad(-45), deg_to_rad(45), 8, col, w, true)
		"volume":
			ci.draw_colored_polygon(PackedVector2Array([P.call(3, 9), P.call(7, 9), P.call(12, 5), P.call(12, 19), P.call(7, 15), P.call(3, 15)]), col)
			ci.draw_arc(P.call(12, 12), 5.0 * s, deg_to_rad(-45), deg_to_rad(45), 8, col, w, true)
			ci.draw_arc(P.call(12, 12), 8.5 * s, deg_to_rad(-45), deg_to_rad(45), 8, col, w, true)
		"lock":
			ci.draw_rect(Rect2(P.call(6, 11), Vector2(12, 9) * s), col)
			ci.draw_arc(P.call(12, 11), 4.0 * s, PI, TAU, 10, col, w, true)
		"snap":
			ci.draw_arc(P.call(12, 12), 7.0 * s, deg_to_rad(180), deg_to_rad(360), 14, col, w * 1.6, true)
			ci.draw_line(P.call(5, 12), P.call(5, 19), col, w * 1.6, true)
			ci.draw_line(P.call(19, 12), P.call(19, 19), col, w * 1.6, true)
		"link":
			ci.draw_rect(Rect2(P.call(3, 9), Vector2(10, 6) * s), col, false, w, true)
			ci.draw_rect(Rect2(P.call(11, 9), Vector2(10, 6) * s), col, false, w, true)
		"list":
			for i in 3:
				ci.draw_line(P.call(4, 6 + i * 6), P.call(20, 6 + i * 6), col, w * 1.2, true)
		"grid":
			for gx in 2:
				for gy in 2:
					ci.draw_rect(Rect2(P.call(4 + gx * 9, 4 + gy * 9), Vector2(7, 7) * s), col)
		"free":
			ci.draw_rect(Rect2(P.call(3, 4), Vector2(9, 7) * s), col)
			ci.draw_rect(Rect2(P.call(13, 9), Vector2(8, 11) * s), col)
			ci.draw_rect(Rect2(P.call(3, 14), Vector2(7, 6) * s), col)
		"search":
			ci.draw_arc(P.call(10, 10), 6.0 * s, 0, TAU, 20, col, w, true)
			ci.draw_line(P.call(14.5, 14.5), P.call(20, 20), col, w * 1.4, true)
		"folder":
			ci.draw_rect(Rect2(P.call(3, 7), Vector2(18, 12) * s), col, false, w)
			ci.draw_rect(Rect2(P.call(3, 5), Vector2(7, 3) * s), col)
		"newitem":
			ci.draw_rect(Rect2(P.call(6, 3), Vector2(12, 18) * s), col, false, w)
			ci.draw_line(P.call(12, 8), P.call(12, 16), col, w, true)
			ci.draw_line(P.call(8, 12), P.call(16, 12), col, w, true)
		"trash":
			ci.draw_line(P.call(5, 7), P.call(19, 7), col, w, true)
			ci.draw_polyline(PackedVector2Array([P.call(7, 7), P.call(8, 20), P.call(16, 20), P.call(17, 7)]), col, w, true)
			ci.draw_line(P.call(9, 7), P.call(9, 4), col, w, true)
			ci.draw_line(P.call(15, 7), P.call(15, 4), col, w, true)
			ci.draw_line(P.call(9, 4), P.call(15, 4), col, w, true)
		"sort":
			for i in 3:
				ci.draw_line(P.call(4, 7 + i * 5), P.call(20 - i * 4, 7 + i * 5), col, w * 1.2, true)
		"home":
			ci.draw_polyline(PackedVector2Array([P.call(3, 12), P.call(12, 4), P.call(21, 12)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([P.call(6, 11), P.call(6, 20), P.call(18, 20), P.call(18, 11)]), col, w, true)
		"bell":
			ci.draw_arc(P.call(12, 11), 6.0 * s, PI, TAU, 12, col, w, true)
			ci.draw_line(P.call(6, 11), P.call(5, 17), col, w, true)
			ci.draw_line(P.call(18, 11), P.call(19, 17), col, w, true)
			ci.draw_line(P.call(4, 17), P.call(20, 17), col, w, true)
			ci.draw_circle(P.call(12, 20), 1.6 * s, col)
		"share":
			ci.draw_polyline(PackedVector2Array([P.call(7, 12), P.call(7, 19), P.call(17, 19), P.call(17, 12)]), col, w, true)
			ci.draw_line(P.call(12, 14), P.call(12, 4), col, w, true)
			ci.draw_polyline(PackedVector2Array([P.call(8, 8), P.call(12, 4), P.call(16, 8)]), col, w, true)
		"fullscreen":
			for c in [Vector2(4, 4), Vector2(20, 4), Vector2(4, 20), Vector2(20, 20)]:
				var cx: float = (c as Vector2).x
				var cy: float = (c as Vector2).y
				var dx := 5.0 if cx < 12 else -5.0
				var dy := 5.0 if cy < 12 else -5.0
				ci.draw_polyline(PackedVector2Array([P.call(cx + dx, cy), P.call(cx, cy), P.call(cx, cy + dy)]), col, w, true)
		"menu":
			for i in 3:
				ci.draw_line(P.call(5, 7 + i * 5), P.call(19, 7 + i * 5), col, w, true)
		"plus":
			ci.draw_line(P.call(12, 5), P.call(12, 19), col, w * 1.2, true)
			ci.draw_line(P.call(5, 12), P.call(19, 12), col, w * 1.2, true)
		"minus":
			ci.draw_line(P.call(5, 12), P.call(19, 12), col, w * 1.2, true)
		"video":
			ci.draw_rect(Rect2(P.call(3, 6), Vector2(18, 12) * s), col, false, w)
			ci.draw_colored_polygon(PackedVector2Array([P.call(10, 9), P.call(10, 15), P.call(15, 12)]), col)
		"audio":
			for i in 5:
				var hh := [4.0, 9.0, 14.0, 8.0, 5.0][i] as float
				ci.draw_line(P.call(5 + i * 3.5, 12 - hh / 2), P.call(5 + i * 3.5, 12 + hh / 2), col, w * 1.3, true)
		"image":
			ci.draw_rect(Rect2(P.call(3, 5), Vector2(18, 14) * s), col, false, w)
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 17), P.call(10, 10), P.call(14, 15), P.call(16, 12), P.call(19, 17)]), col)
		"sequence":
			ci.draw_rect(Rect2(P.call(3, 5), Vector2(18, 14) * s), col, false, w)
			ci.draw_line(P.call(3, 10), P.call(21, 10), col, w, true)
			ci.draw_line(P.call(3, 14.5), P.call(21, 14.5), col, w, true)
		"matte":
			ci.draw_rect(Rect2(P.call(4, 5), Vector2(16, 14) * s), col)
		"marker":
			ci.draw_colored_polygon(PackedVector2Array([P.call(6, 4), P.call(18, 4), P.call(18, 14), P.call(12, 20), P.call(6, 14)]), col)
		_:
			ci.draw_rect(Rect2(P.call(5, 5), Vector2(14, 14) * s), col, false, w)
