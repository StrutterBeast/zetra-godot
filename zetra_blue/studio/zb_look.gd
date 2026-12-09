@tool
extends RefCounted
## The shared Zetra look, taken from ObCraft (the OBS-style tab): dark bordered panels with a slightly lighter
## title bar, flat buttons that light up on hover, dark input boxes with a thin edge, tidy lists and trees.
## studio_main.gd puts this theme on the area where every Zetra editor lives, so editors that were plain
## Godot defaults pick it up with no change, and ObCraft (which draws the same colours itself) is unchanged.
## Original code.

const PANEL_BG := Color(0.15, 0.16, 0.19)
const HEAD_BG := Color(0.21, 0.22, 0.27)
const EDGE := Color(0.32, 0.33, 0.40)
const FIELD_BG := Color(0.11, 0.12, 0.14)
const HOVER_BG := Color(0.27, 0.29, 0.35)


static func _box(bg: Color, border: Color = EDGE, border_w: int = 1, radius: int = 3, margin_h: int = 8, margin_v: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


static func _base_theme() -> Theme:
	if Engine.is_editor_hint():
		var et := EditorInterface.get_editor_theme()
		if et != null:
			return et
	return ThemeDB.get_default_theme()


## Builds the theme. `accent` is the colour of the current Zetra tab. With `compact` the colours, borders and
## highlights change but every padding is copied from the editor's own theme, so nothing moves or gets bigger:
## this is for the tools with a finished layout (PhotoCraft, PaintCraft, VectorCraft, BleCraft).
static func make_theme(accent: Color = Color("#5aa9ff"), compact: bool = false) -> Theme:
	var t := Theme.new()
	# Buttons
	for kind in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", kind, _box(HEAD_BG, EDGE))
		t.set_stylebox("hover", kind, _box(HOVER_BG, accent.darkened(0.2)))
		t.set_stylebox("pressed", kind, _box(accent.darkened(0.55), accent))
		t.set_stylebox("disabled", kind, _box(PANEL_BG, EDGE.darkened(0.3)))
		t.set_stylebox("focus", kind, StyleBoxEmpty.new())
	# Check boxes and toggles keep Godot's own look but get a quieter hover
	# Panels: bordered like an OBS dock
	t.set_stylebox("panel", "PanelContainer", _box(PANEL_BG, EDGE, 1, 0, 6, 6))
	t.set_stylebox("panel", "Panel", _box(PANEL_BG, EDGE, 1, 0))
	# Input boxes
	for kind in ["LineEdit", "TextEdit", "CodeEdit"]:
		t.set_stylebox("normal", kind, _box(FIELD_BG, EDGE, 1, 3))
		t.set_stylebox("focus", kind, _box(FIELD_BG, accent, 1, 3))
		t.set_stylebox("read_only", kind, _box(PANEL_BG, EDGE.darkened(0.2), 1, 3))
	# Lists and trees
	for kind in ["ItemList", "Tree"]:
		t.set_stylebox("panel", kind, _box(FIELD_BG, EDGE, 1, 0, 4, 4))
		t.set_stylebox("focus", kind, StyleBoxEmpty.new())
		t.set_stylebox("selected", kind, _box(accent.darkened(0.45), accent.darkened(0.2), 1, 2, 4, 2))
		t.set_stylebox("selected_focus", kind, _box(accent.darkened(0.45), accent, 1, 2, 4, 2))
	# Tabs
	t.set_stylebox("tab_selected", "TabContainer", _box(PANEL_BG, accent, 1, 0, 10, 5))
	t.set_stylebox("tab_unselected", "TabContainer", _box(HEAD_BG, EDGE, 1, 0, 10, 5))
	t.set_stylebox("tab_hovered", "TabContainer", _box(HOVER_BG, EDGE, 1, 0, 10, 5))
	t.set_stylebox("panel", "TabContainer", _box(PANEL_BG, EDGE, 1, 0, 6, 6))
	t.set_stylebox("tab_selected", "TabBar", _box(PANEL_BG, accent, 1, 0, 10, 5))
	t.set_stylebox("tab_unselected", "TabBar", _box(HEAD_BG, EDGE, 1, 0, 10, 5))
	t.set_stylebox("tab_hovered", "TabBar", _box(HOVER_BG, EDGE, 1, 0, 10, 5))
	# Pop-up menus and dialogs
	t.set_stylebox("panel", "PopupMenu", _box(PANEL_BG, EDGE, 1, 2, 4, 4))
	t.set_stylebox("hover", "PopupMenu", _box(accent.darkened(0.45), accent.darkened(0.3), 1, 2, 4, 2))
	t.set_stylebox("panel", "PopupPanel", _box(PANEL_BG, EDGE, 1, 2, 4, 4))
	# Check boxes and switches are buttons too; without this a ticked one turned into a blue bar.
	for kind in ["CheckBox", "CheckButton"]:
		for state in ["normal", "pressed", "hover", "hover_pressed", "disabled", "focus"]:
			var eb := StyleBoxEmpty.new()
			eb.content_margin_left = 4
			eb.content_margin_right = 4
			eb.content_margin_top = 2
			eb.content_margin_bottom = 2
			t.set_stylebox(state, kind, eb)
	# The strip behind the tabs of a tab container (was a black bar beside the tabs)
	t.set_stylebox("tabbar_background", "TabContainer", _box(HEAD_BG, HEAD_BG, 0, 0, 0, 0))
	if compact:
		_copy_paddings(t)
	return t


## Gives every style in `t` the padding the editor's own theme uses for the same thing.
static func _copy_paddings(t: Theme) -> void:
	var ref := _base_theme()
	var fallback := ThemeDB.get_default_theme()
	for kind in t.get_stylebox_type_list():
		for state in t.get_stylebox_list(kind):
			var sb := t.get_stylebox(state, kind)
			if sb == null:
				continue
			var r: StyleBox = null
			if ref != null and ref.has_stylebox(state, kind):
				r = ref.get_stylebox(state, kind)
			elif fallback != null and fallback.has_stylebox(state, kind):
				r = fallback.get_stylebox(state, kind)
			if r != null:
				sb.set_content_margin(SIDE_LEFT, maxf(r.get_margin(SIDE_LEFT), 0.0))
				sb.set_content_margin(SIDE_RIGHT, maxf(r.get_margin(SIDE_RIGHT), 0.0))
				sb.set_content_margin(SIDE_TOP, maxf(r.get_margin(SIDE_TOP), 0.0))
				sb.set_content_margin(SIDE_BOTTOM, maxf(r.get_margin(SIDE_BOTTOM), 0.0))
			elif kind == "PanelContainer" or kind == "Panel":
				sb.set_content_margin_all(0.0)


## A bordered panel with a title bar, like an OBS dock. Editors can use this to group their controls.
static func dock(title: String, body: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(PANEL_BG, EDGE, 1, 0, 0, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", _box(HEAD_BG, HEAD_BG, 0, 0, 8, 3))
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 13)
	head.add_child(l)
	v.add_child(head)
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 4)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(body)
	v.add_child(m)
	return p


# --- Automatic tidy-up for editors that are plain stacks of controls ----------------------------

## Editors that already have a finished, hand-built layout (docks, ribbons, panels). They are left alone.
const FINISHED := ["photocraft", "paintcraft", "vectorcraft", "effectcraft", "filmcraft", "lightcraft", "blecraft",
	"soundcraft", "obcraft", "dotcraft", "dazcraft", "deckcraft", "vn_builder", "zia", "godoban", "animator"]


## Finished tools that get the shared colours without any change of layout or size.
const COMPACT := ["photocraft", "paintcraft", "vectorcraft", "blecraft", "lightcraft"]


static func _is_toolbar(c: Control) -> bool:
	if not (c is HBoxContainer or c is FlowContainer):
		return false
	var n := 0
	var ctl := 0
	for k in c.get_children():
		if k is Control:
			n += 1
			if k is Button or k is OptionButton or k is SpinBox or k is LineEdit or k is CheckBox or k is Label or k is ColorPickerButton or k is HSlider:
				ctl += 1
	return n > 0 and ctl == n


## Gives a plain editor the ObCraft look in its layout: a title bar on top, rows of buttons as toolbars,
## big blocks (lists, text boxes, previews, forms) in bordered docks and long help text as a quiet note strip.
## It only wraps the editor's direct children, in order, so nothing changes in what the editor does.
## A child can set the meta "zb_title" to get a title bar of its own.
static func organize(ed: Control, title: String) -> void:
	if ed.has_meta("zb_organized") or not (ed is BoxContainer):
		return
	ed.set_meta("zb_organized", true)
	ed.add_theme_constant_override("separation", 6)
	var kids: Array = ed.get_children()
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _box(HEAD_BG, EDGE, 1, 0, 10, 5))
	var hl := Label.new()
	hl.text = title
	hl.add_theme_font_size_override("font_size", 15)
	header.add_child(hl)
	ed.add_child(header)
	ed.move_child(header, 0)
	for c in kids:
		if not (c is Control) or c is PanelContainer or c is TabContainer or c is Separator or c is Window:
			continue
		var ctl := c as Control
		var min_h := ctl.get_combined_minimum_size().y
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = ctl.size_flags_horizontal
		frame.size_flags_vertical = ctl.size_flags_vertical
		frame.size_flags_stretch_ratio = ctl.size_flags_stretch_ratio
		var inner: Control = ctl
		if ctl is Label:
			frame.add_theme_stylebox_override("panel", _box(PANEL_BG.darkened(0.1), EDGE.darkened(0.3), 1, 0, 10, 6))
			(ctl as Label).modulate = Color(1, 1, 1, 0.8)
		elif _is_toolbar(ctl):
			frame.add_theme_stylebox_override("panel", _box(HEAD_BG, EDGE, 1, 0, 6, 4))
		else:
			frame.add_theme_stylebox_override("panel", _box(PANEL_BG, EDGE, 1, 0, 4, 4))
		var idx := ctl.get_index()
		ed.remove_child(ctl)
		if ctl.has_meta("zb_title"):
			var wrapped := dock(String(ctl.get_meta("zb_title")), ctl)
			wrapped.size_flags_horizontal = ctl.size_flags_horizontal
			wrapped.size_flags_vertical = ctl.size_flags_vertical
			ed.add_child(wrapped)
			ed.move_child(wrapped, idx)
			continue
		frame.add_child(inner)
		ed.add_child(frame)
		ed.move_child(frame, idx)
