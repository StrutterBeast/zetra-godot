@tool
extends RefCounted
## The right-hand dock of VectorCraft: Properties (document, tool options, transform, appearance, align, quick actions),
## Layers and Libraries, plus the colour popup.

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")
const G := preload("res://addons/zetra_blue/vectorcraft/vc_geo.gd")
const I := preload("res://addons/zetra_blue/vectorcraft/vc_icons.gd")
const W := preload("res://addons/zetra_blue/vectorcraft/vc_widgets.gd")
const Cmds := preload("res://addons/zetra_blue/vectorcraft/vc_cmds.gd")

const PALETTE: Array[String] = ["#000000", "#ffffff", "#e03131", "#f08c00", "#fcc419", "#40c057", "#15aabf", "#228be6", "#7048e8", "#e64980", "#868e96", "#4f8cff",
	"#2b2d42", "#8d99ae", "#edf2f4", "#ef233c", "#2a9d8f", "#e9c46a", "#f4a261", "#264653"]
const GRADIENT_PRESETS: Array = [
	["Sunset", [[0.0, "#ff512f"], [1.0, "#f09819"]]], ["Ocean", [[0.0, "#2193b0"], [1.0, "#6dd5ed"]]], ["Violet", [[0.0, "#8e2de2"], [1.0, "#4a00e0"]]],
	["Mint", [[0.0, "#00b09b"], [1.0, "#96c93d"]]], ["Fire", [[0.0, "#f12711"], [0.5, "#f5af19"], [1.0, "#fff1a8"]]], ["Steel", [[0.0, "#e0e6ee"], [0.5, "#8d99ae"], [1.0, "#2b2d42"]]],
	["Candy", [[0.0, "#ff9a9e"], [1.0, "#fad0c4"]]], ["Night", [[0.0, "#0f2027"], [0.5, "#203a43"], [1.0, "#2c5364"]]],
]
const DASH_PRESETS: Array = [["Solid", []], ["Dashed", [8.0, 4.0]], ["Dotted", [1.0, 4.0]], ["Dash dot", [10.0, 4.0, 1.0, 4.0]], ["Long dash", [16.0, 6.0]]]

var ed
var _props_root: VBoxContainer
var _layers_root: VBoxContainer
var _libs_root: VBoxContainer
var _prefs_dialog: AcceptDialog
var _color_popup: PopupPanel
var _skip_frame := -1
var _last_tag := ""
var _last_ms := 0
var _open_sections := {"Transform": true, "Appearance": true, "Align": true, "Quick Actions": true, "Document": true, "Tool Options": true}
var _layer_open := {}
var _layer_filter := ""
var _ref := Vector2i(1, 1)
var _link := true
var _rot_last := 0.0


func build() -> Array:
	var pages: Array = []
	for i in 3:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 6)
		sc.add_child(v)
		pages.append(sc)
		match i:
			0:
				_props_root = v
			1:
				_layers_root = v
			2:
				_libs_root = v
	return pages


func refresh_all() -> void:
	refresh_props()
	_refresh_layers()
	_refresh_libs()


func refresh_props() -> void:
	if _props_root == null or ed == null or ed.doc.is_empty():
		return
	if Engine.get_process_frames() == _skip_frame:
		return
	if not _props_root.is_visible_in_tree():
		return
	for c in _props_root.get_children():
		_props_root.remove_child(c)
		c.queue_free()
	_build_props()


## Runs an edit from a control: one undo step per burst of changes with the same tag.
func _edit(tag: String, fn: Callable) -> void:
	var now: int = Time.get_ticks_msec()
	if tag != _last_tag or now - _last_ms > 900:
		ed.push_undo()
	_last_tag = tag
	_last_ms = now
	fn.call()
	_skip_frame = Engine.get_process_frames()
	ed.touch()
	ed.refresh_chips()


# --- small builders -------------------------------------------------------------------------------------------------------------

func _section(title: String, parent: Control = null) -> VBoxContainer:
	var root: Control = parent if parent != null else _props_root
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var head := Button.new()
	head.flat = true
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.focus_mode = Control.FOCUS_NONE
	var opened: bool = bool(_open_sections.get(title, true))
	head.text = ("▾ " if opened else "▸ ") + title
	head.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	root.add_child(head)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	body.visible = opened
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_child(body)
	margin.visible = opened
	root.add_child(margin)
	head.pressed.connect(func() -> void:
		var now_open: bool = not margin.visible
		margin.visible = now_open
		_open_sections[title] = now_open
		head.text = ("▾ " if now_open else "▸ ") + title)
	var sep := HSeparator.new()
	sep.modulate = Color(1, 1, 1, 0.25)
	root.add_child(sep)
	box.free()
	return body


func _row(parent: Control, label: String = "", label_w: float = 78.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	if label != "":
		var l := Label.new()
		l.text = label
		l.custom_minimum_size.x = label_w
		l.modulate = Color(1, 1, 1, 0.75)
		row.add_child(l)
	return row


func _spin(row: Control, value: float, lo: float, hi: float, step: float, suffix: String, fn: Callable, width: float = 78.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.allow_greater = true
	s.allow_lesser = true
	s.suffix = suffix
	s.custom_minimum_size.x = width
	s.set_value_no_signal(value)
	s.value_changed.connect(fn)
	row.add_child(s)
	return s


func _check(parent: Control, text: String, on: bool, fn: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(fn)
	parent.add_child(c)
	return c


func _btn(parent: Control, text: String, fn: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


func _ibtn(parent: Control, kind: String, tip: String, fn: Callable, size: Vector2 = Vector2(26, 26)) -> W.IcoButton:
	var b := W.IcoButton.new(kind, tip, size)
	b.flat_look = false
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


func _opt(row: Control, items: Array, current: Variant, fn: Callable, width: float = 110.0) -> OptionButton:
	var o := OptionButton.new()
	var sel_i := 0
	for i in items.size():
		o.add_item(String(items[i][0]))
		if items[i][1] == current:
			sel_i = i
	o.select(sel_i)
	o.custom_minimum_size.x = width
	o.item_selected.connect(func(i: int) -> void: fn.call(items[i][1]))
	row.add_child(o)
	return o


func _per() -> float:
	return float(D.PT_PER.get(String(ed.doc.get("units", "pt")), 1.0))


func _unit_suffix() -> String:
	return " " + String(ed.doc.get("units", "pt"))


func _styled_nodes() -> Array:
	var out: Array = []
	for n in ed.sel_nodes():
		_collect_styled(n, out)
	return out


func _collect_styled(n: Dictionary, out: Array) -> void:
	if n.has("kids"):
		for k in n["kids"]:
			_collect_styled(k, out)
	elif String(n.get("type", "")) in ["path", "rect", "ellipse", "text"]:
		out.append(n)


# --- Properties --------------------------------------------------------------------------------------------------------------------

func _build_props() -> void:
	var nodes: Array = ed.sel_nodes()
	if nodes.is_empty():
		_build_document_props()
	else:
		_build_selection_props(nodes)


func _build_tool_options() -> void:
	var t: String = ed.tool
	if t not in ["polygon", "star", "pencil", "brush", "blob", "eraser", "dim", "mesh", "blend", "gradient", "type", "align"]:
		return
	var sec: VBoxContainer = _section("Tool Options")
	match t:
		"polygon":
			_spin(_row(sec, "Sides"), float(ed.opt["sides"]), 3, 100, 1, "", func(v: float) -> void: ed.opt["sides"] = int(v))
		"star":
			_spin(_row(sec, "Points"), float(ed.opt["star_points"]), 3, 100, 1, "", func(v: float) -> void: ed.opt["star_points"] = int(v))
			_spin(_row(sec, "Inner ratio"), float(ed.opt["star_ratio"]), 0.05, 1.0, 0.05, "", func(v: float) -> void: ed.opt["star_ratio"] = v)
		"pencil":
			_spin(_row(sec, "Fidelity"), float(ed.opt["pencil_tol"]), 0.5, 20.0, 0.5, " px", func(v: float) -> void: ed.opt["pencil_tol"] = v)
		"brush":
			_spin(_row(sec, "Width"), float(ed.opt["brush_w"]), 0.5, 500.0, 0.5, " pt", func(v: float) -> void: ed.opt["brush_w"] = v)
		"blob":
			_spin(_row(sec, "Size"), float(ed.opt["blob_w"]), 1.0, 500.0, 1.0, " pt", func(v: float) -> void: ed.opt["blob_w"] = v)
		"eraser":
			_spin(_row(sec, "Size"), float(ed.opt["eraser_w"]), 1.0, 500.0, 1.0, " pt", func(v: float) -> void: ed.opt["eraser_w"] = v)
		"mesh":
			_spin(_row(sec, "Rows"), float(ed.opt["mesh_rows"]), 2, 20, 1, "", func(v: float) -> void: ed.opt["mesh_rows"] = int(v))
			_spin(_row(sec, "Columns"), float(ed.opt["mesh_cols"]), 2, 20, 1, "", func(v: float) -> void: ed.opt["mesh_cols"] = int(v))
			_label(sec, "Click a shape to turn it into a gradient mesh. Shift+click a point to paint it with the fill colour.")
		"blend":
			_spin(_row(sec, "Steps"), float(ed.opt["blend_steps"]), 0, 400, 1, "", func(v: float) -> void: ed.opt["blend_steps"] = int(v))
			_label(sec, "Click two objects to blend them.")
		"gradient":
			_opt(_row(sec, "Type"), [["Linear", "lin"], ["Radial", "rad"]], ed.opt["gradient_kind"], func(v: Variant) -> void: ed.opt["gradient_kind"] = String(v))
		"type":
			_spin(_row(sec, "Size"), float(ed.opt["text_size"]), 4, 1000, 1, " pt", func(v: float) -> void: ed.opt["text_size"] = v)
		"dim":
			_opt(_row(sec, "Kind"), [["Linear", "linear"], ["Angular", "angular"], ["Radial", "radial"]], ed.opt["dim_kind"], func(v: Variant) -> void:
				ed.opt["dim_kind"] = String(v)
				refresh_props())
			if String(ed.opt["dim_kind"]) == "linear":
				_opt(_row(sec, "Measure"), [["Aligned", "aligned"], ["Horizontal", "h"], ["Vertical", "v"]], ed.opt["dim_orient"], func(v: Variant) -> void: ed.opt["dim_orient"] = String(v))
			var hints := {"linear": "Drag out from an edge (or click two points), then click to place the dimension.", "angular": "Click the vertex, then one point on each arm, then click to place the arc.", "radial": "Click an ellipse, or click the centre and then a point on the circle."}
			_label(sec, String(hints[String(ed.opt["dim_kind"])]))


func _label(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.6)
	l.custom_minimum_size.x = 200
	parent.add_child(l)
	return l


func _build_document_props() -> void:
	var title := Label.new()
	title.text = "Document"
	title.add_theme_font_size_override("font_size", 15)
	_props_root.add_child(title)
	_build_tool_options()
	var sec: VBoxContainer = _section("Document")
	var units: Array = []
	for u in D.UNIT_ORDER:
		units.append([String(D.UNIT_NAMES[u]), u])
	_opt(_row(sec, "Units"), units, String(ed.doc.get("units", "pt")), func(v: Variant) -> void:
		_edit("units", func() -> void: ed.doc["units"] = String(v))
		refresh_props(), 150.0)
	var abs_: Array = ed.doc["artboards"]
	var a: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var per: float = _per()
	var sfx: String = _unit_suffix()
	_spin(_row(sec, "Width"), float(a["w"]) / per, 0.1, 100000.0, 0.1, sfx, func(v: float) -> void: _edit("abw", func() -> void: a["w"] = v * per), 110.0)
	_spin(_row(sec, "Height"), float(a["h"]) / per, 0.1, 100000.0, 0.1, sfx, func(v: float) -> void: _edit("abh", func() -> void: a["h"] = v * per), 110.0)
	_label(sec, "Artboards: %d" % abs_.size())
	var rowb: HBoxContainer = _row(sec)
	_btn(rowb, "Edit Artboards", func() -> void: ed.do_action("ab_edit"))
	_btn(rowb, "Rearrange All", func() -> void: ed.do_action("ab_rearrange"))
	var rowc: HBoxContainer = _row(sec)
	_btn(rowc, "Add Artboard", func() -> void: ed.do_action("ab_add"))
	_btn(rowc, "Document Setup", func() -> void: ed.do_action("setup"))
	var vs: VBoxContainer = _section("Rulers & Grids")
	_check(vs, "Rulers", ed.show_rulers, func(v: bool) -> void:
		ed.show_rulers = v
		ed.canvas.queue_redraw())
	_check(vs, "Show grid", ed.show_grid, func(v: bool) -> void:
		ed.show_grid = v
		ed.canvas.queue_redraw())
	_spin(_row(vs, "Grid size"), ed.grid_size, 1.0, 500.0, 1.0, " pt", func(v: float) -> void:
		ed.grid_size = v
		ed.canvas.queue_redraw())
	_check(vs, "Show guides", ed.show_guides, func(v: bool) -> void:
		ed.show_guides = v
		ed.canvas.queue_redraw())
	_check(vs, "Lock guides", ed.lock_guides, func(v: bool) -> void: ed.lock_guides = v)
	var rowg: HBoxContainer = _row(vs)
	_btn(rowg, "Clear Guides", func() -> void: ed.do_action("clear_guides"))
	var sn: VBoxContainer = _section("Snap Options")
	_check(sn, "Snap to Point", ed.snap_point, func(v: bool) -> void: ed.snap_point = v)
	_check(sn, "Snap to Grid", ed.snap_grid, func(v: bool) -> void: ed.snap_grid = v)
	_check(sn, "Snap to Guides", ed.snap_guides, func(v: bool) -> void: ed.snap_guides = v)
	var pf: VBoxContainer = _section("Preferences")
	_spin(_row(pf, "Keyboard increment", 120.0), ed.key_inc, 0.01, 1000.0, 0.5, sfx, func(v: float) -> void: ed.key_inc = v)
	_check(pf, "Scale Strokes & Effects", ed.scale_strokes, func(v: bool) -> void: ed.scale_strokes = v)
	var qa: VBoxContainer = _section("Quick Actions")
	var r1: HBoxContainer = _row(qa)
	_btn(r1, "Document Setup...", func() -> void: ed.do_action("setup"))
	_btn(r1, "Preferences...", func() -> void: show_prefs())
	var persp: VBoxContainer = _section("Perspective Grid")
	_check(persp, "Show perspective grid", bool((ed.doc.get("persp", {}) as Dictionary).get("show", false)), func(v: bool) -> void:
		Cmds.persp_toggle(ed) if bool((ed.doc.get("persp", {}) as Dictionary).get("show", false)) != v else null)
	var rp: HBoxContainer = _row(persp)
	_btn(rp, "Define...", func() -> void: ed.do_action("persp_define"))


func _build_selection_props(nodes: Array) -> void:
	var first: Dictionary = nodes[nodes.size() - 1]
	var t: String = String(first.get("type", ""))
	var name_s: String = String(first.get("name", t.capitalize()))
	var head := Label.new()
	head.text = name_s if nodes.size() == 1 else "%d objects" % nodes.size()
	head.add_theme_font_size_override("font_size", 15)
	_props_root.add_child(head)
	_build_tool_options()
	_build_transform(nodes)
	_build_appearance(nodes)
	_build_type_section(nodes)
	_build_special_sections(nodes)
	_build_align(nodes)
	if nodes.size() >= 2 or ed.sel.size() >= 1:
		_build_pathfinder(nodes)
	_build_anchor_section()
	_build_quick_actions(nodes)


func _build_transform(nodes: Array) -> void:
	var sec: VBoxContainer = _section("Transform")
	var b: Rect2 = ed.sel_bounds(false)
	var abs_: Array = ed.doc["artboards"]
	var ab: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var per: float = _per()
	var sfx: String = _unit_suffix()
	var ref_pt: Vector2 = b.position + b.size * Vector2(_ref) * 0.5
	var origin := Vector2(float(ab["x"]), float(ab["y"]))
	var row: HBoxContainer = _row(sec)
	var rg := W.RefGrid.new()
	rg.ref = _ref
	rg.changed.connect(func() -> void:
		_ref = rg.ref
		refresh_props())
	row.add_child(rg)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 3)
	row.add_child(grid)
	var cur: Dictionary = {"x": (ref_pt.x - origin.x) / per, "y": (ref_pt.y - origin.y) / per, "w": b.size.x / per, "h": b.size.y / per}
	var mk := func(key: String, label: String) -> void:
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = label
		l.modulate = Color(1, 1, 1, 0.7)
		l.custom_minimum_size.x = 14
		h.add_child(l)
		var s := SpinBox.new()
		s.min_value = -1000000.0
		s.max_value = 1000000.0
		s.step = 0.01
		s.allow_greater = true
		s.allow_lesser = true
		s.suffix = sfx
		s.custom_minimum_size.x = 98
		s.set_value_no_signal(float(cur[key]))
		s.value_changed.connect(func(v: float) -> void: _apply_transform_field(key, v, cur))
		h.add_child(s)
		grid.add_child(h)
	mk.call("x", "X")
	mk.call("y", "Y")
	mk.call("w", "W")
	mk.call("h", "H")
	var lock := W.IcoButton.new("link" if _link else "unlink", "Constrain width and height proportions", Vector2(24, 24))
	lock.pressed.connect(func() -> void:
		_link = not _link
		lock.kind = "link" if _link else "unlink"
		lock.queue_redraw())
	row.add_child(lock)
	var r2: HBoxContainer = _row(sec, "Rotate")
	_spin(r2, 0.0, -360.0, 360.0, 1.0, "°", func(v: float) -> void:
		var c: Vector2 = ed.sel_bounds(false).get_center()
		var dv: float = v - _rot_last
		_rot_last = v
		_edit("rot", func() -> void:
			var xf := Transform2D(0.0, c) * Transform2D(deg_to_rad(dv), Vector2.ZERO) * Transform2D(0.0, -c)
			for n in Cmds.ordered_sel(ed):
				D.apply_xf(n, xf, ed.scale_strokes)), 80.0)
	_rot_last = 0.0
	var r3: HBoxContainer = _row(sec, "Flip")
	_ibtn(r3, "flip_h", "Flip horizontal", func() -> void: ed.do_action("flip_h"))
	_ibtn(r3, "flip_v", "Flip vertical", func() -> void: ed.do_action("flip_v"))
	if nodes.size() == 1 and String(nodes[0].get("type", "")) == "rect":
		var n0: Dictionary = nodes[0]
		_spin(_row(sec, "Corner radius", 90.0), float(n0.get("r", 0.0)) / per, 0.0, 10000.0, 0.5, sfx, func(v: float) -> void: _edit("cr", func() -> void: n0["r"] = v * per), 100.0)


func _apply_transform_field(key: String, v: float, cur: Dictionary) -> void:
	var per: float = _per()
	var abs_: Array = ed.doc["artboards"]
	var ab: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var origin := Vector2(float(ab["x"]), float(ab["y"]))
	var b: Rect2 = ed.sel_bounds(false)
	var rf: Vector2 = Vector2(_ref) * 0.5
	var ref_pt: Vector2 = b.position + b.size * rf
	var anchor: Vector2 = b.position + b.size * (Vector2.ONE - rf)
	var xf := Transform2D.IDENTITY
	match key:
		"x":
			xf = Transform2D(0.0, Vector2(v * per + origin.x - ref_pt.x, 0.0))
		"y":
			xf = Transform2D(0.0, Vector2(0.0, v * per + origin.y - ref_pt.y))
		"w", "h":
			var sx := 1.0
			var sy := 1.0
			if key == "w" and b.size.x > 0.0001:
				sx = v * per / b.size.x
				if _link:
					sy = sx
			if key == "h" and b.size.y > 0.0001:
				sy = v * per / b.size.y
				if _link:
					sx = sy
			if absf(sx) < 0.0001 or absf(sy) < 0.0001:
				return
			var ap: Vector2 = anchor if (rf.x != 0.5 or rf.y != 0.5) else b.get_center()
			xf = Transform2D(0.0, ap) * Transform2D().scaled(Vector2(sx, sy)) * Transform2D(0.0, -ap)
	_edit("xf_" + key, func() -> void:
		for n in Cmds.ordered_sel(ed):
			D.apply_xf(n, xf, ed.scale_strokes))
	if key in ["w", "h"]:
		call_deferred("_refresh_force")


func _refresh_force() -> void:
	_skip_frame = -1
	refresh_props()


func _build_appearance(nodes: Array) -> void:
	var sec: VBoxContainer = _section("Appearance")
	var last: Dictionary = nodes[nodes.size() - 1]
	var st: Dictionary = G.top_style(last, ed.dctx())
	var fill: Dictionary = st["fill"]
	var stroke: Dictionary = st["stroke"]
	var has_style := false
	for n in nodes:
		var t: String = String(n.get("type", ""))
		if t in ["path", "rect", "ellipse", "text", "group"]:
			has_style = true
	if has_style:
		var rf: HBoxContainer = _row(sec, "Fill")
		var chip := W.Chip.new(Vector2(26, 26))
		chip.is_none = String(fill.get("k", "none")) == "none"
		chip.color = D.fill_color(fill)
		chip.gradient = fill.get("stops", []) if String(fill.get("k", "")) in ["lin", "rad"] else []
		chip.clicked.connect(func() -> void: popup_color("fill", chip))
		rf.add_child(chip)
		for k in [["none", "No fill", "none"], ["solid", "Solid", "solid"], ["lin", "Linear gradient", "lin"], ["rad", "Radial gradient", "rad"]]:
			var kk: String = String(k[2])
			var b := _btn(rf, {"none": "∅", "solid": "■", "lin": "▤", "rad": "◎"}[kk], func() -> void: _set_fill_kind(kk), String(k[1]))
			b.toggle_mode = true
			b.button_pressed = String(fill.get("k", "none")) == kk
			b.custom_minimum_size.x = 30
		var rs: HBoxContainer = _row(sec, "Stroke")
		var schip := W.Chip.new(Vector2(26, 26))
		schip.ring = true
		schip.is_none = String(stroke.get("k", "none")) == "none"
		schip.color = M.col(stroke.get("c", "#000000"))
		schip.clicked.connect(func() -> void: popup_color("stroke", schip))
		rs.add_child(schip)
		_spin(rs, float(stroke.get("w", 1.0)), 0.0, 1000.0, 0.25, " pt", func(v: float) -> void:
			_edit("sw", func() -> void:
				for n in _styled_nodes():
					if String(n["stroke"].get("k", "none")) == "none" and v > 0.0:
						n["stroke"] = D.stroke_def("#000000", v)
					n["stroke"]["w"] = v), 86.0)
		_btn(rs, "∅", func() -> void: ed.set_stroke(D.stroke_def(null, float(stroke.get("w", 1.0)))), "No stroke").custom_minimum_size.x = 30
		if String(stroke.get("k", "none")) != "none":
			var rc: HBoxContainer = _row(sec, "Cap / Join")
			_opt(rc, [["Butt", "butt"], ["Round", "round"], ["Square", "square"]], String(stroke.get("cap", "butt")), func(v: Variant) -> void: _stroke_field("cap", String(v)), 74.0)
			_opt(rc, [["Miter", "miter"], ["Round", "round"], ["Bevel", "square"]], String(stroke.get("join", "miter")), func(v: Variant) -> void: _stroke_field("join", String(v)), 74.0)
			var dash: Array = stroke.get("dash", [])
			var dl: Array = []
			for d in DASH_PRESETS:
				dl.append([String(d[0]), d[1]])
			var rd: HBoxContainer = _row(sec, "Dash")
			var cur_name := "Solid"
			for d in DASH_PRESETS:
				if (d[1] as Array) == dash:
					cur_name = String(d[0])
			var od := OptionButton.new()
			var sel_i := 0
			for i in DASH_PRESETS.size():
				od.add_item(String(DASH_PRESETS[i][0]))
				if String(DASH_PRESETS[i][0]) == cur_name:
					sel_i = i
			od.select(sel_i)
			od.custom_minimum_size.x = 110
			od.item_selected.connect(func(i: int) -> void:
				var w: float = float(stroke.get("w", 1.0))
				var arr: Array = []
				for q in (DASH_PRESETS[i][1] as Array):
					arr.append(float(q) * maxf(1.0, w))
				_stroke_field("dash", arr))
			rd.add_child(od)
	var ro: HBoxContainer = _row(sec, "Opacity")
	_spin(ro, float(last.get("op", 1.0)) * 100.0, 0.0, 100.0, 1.0, " %", func(v: float) -> void:
		_edit("op", func() -> void:
			for n in ed.sel_nodes():
				n["op"] = v / 100.0), 86.0)
	# effects
	var fxs: Array = []
	for n in nodes:
		for f in n.get("fx", []):
			fxs.append(f)
	if not fxs.is_empty() or not (last.get("rep", {}) as Dictionary).is_empty():
		var fh := Label.new()
		fh.text = "Effects"
		fh.modulate = Color(1, 1, 1, 0.75)
		sec.add_child(fh)
	for f in fxs:
		var fname: String = {"warp": "Warp", "envmesh": "Envelope Mesh", "zigzag": "Zig Zag", "roundc": "Round Corners", "persp": "Perspective", "shadow": "Drop Shadow", "revolve": "3D Revolve"}.get(String(f.get("type", "")), String(f.get("type", "")))
		var rr: HBoxContainer = _row(sec)
		var l := Label.new()
		l.text = fname
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rr.add_child(l)
		var ft: String = String(f.get("type", ""))
		if ft in ["revolve", "shadow", "roundc", "zigzag"]:
			_btn(rr, "Edit", func() -> void: Cmds.fx_dialog(ed, ft))
		elif ft == "warp":
			_btn(rr, "Edit", func() -> void: Cmds.envelope_warp(ed))
		_ibtn(rr, "trash", "Remove effect", func() -> void:
			_edit("fxdel", func() -> void:
				for n in ed.sel_nodes():
					D.remove_fx(n, ft)), Vector2(24, 24))
	var rfx: HBoxContainer = _row(sec)
	var mb := MenuButton.new()
	mb.text = "Add effect ▾"
	mb.flat = false
	var pop: PopupMenu = mb.get_popup()
	var items: Array = [["3D Revolve...", "fx_revolve"], ["Drop Shadow...", "fx_shadow"], ["Round Corners...", "fx_round"], ["Zig Zag...", "fx_zigzag"], ["Warp...", "env_warp"], ["Envelope Mesh...", "env_mesh"]]
	for i in items.size():
		pop.add_item(String(items[i][0]), i)
	pop.id_pressed.connect(func(i: int) -> void: ed.do_action(String(items[i][1])))
	rfx.add_child(mb)


func _set_fill_kind(kind: String) -> void:
	var nodes: Array = ed.sel_nodes()
	if nodes.is_empty():
		return
	var st: Dictionary = G.top_style(nodes[nodes.size() - 1], ed.dctx())
	var cur: Dictionary = st["fill"]
	var base: Color = D.fill_color(cur)
	if base.a <= 0.0:
		base = Color("#4f8cff")
	var f: Dictionary
	match kind:
		"none":
			f = D.no_fill()
		"solid":
			f = D.solid(base)
		_:
			var stops: Array = (cur.get("stops", []) as Array).duplicate(true) if String(cur.get("k", "")) in ["lin", "rad"] else D.default_stops(M.hexs(base), "#ffffff")
			f = D.make_gradient(kind, stops, float(cur.get("ang", 0.0)))
			if cur.has("g"):
				f["g"] = (cur["g"] as Array).duplicate()
	ed.set_fill(f)
	refresh_props()


func _stroke_field(key: String, value: Variant) -> void:
	_edit("sf_" + key, func() -> void:
		for n in _styled_nodes():
			if String(n["stroke"].get("k", "none")) != "none":
				n["stroke"][key] = value)


func _build_type_section(nodes: Array) -> void:
	var texts: Array = []
	for n in nodes:
		if String(n.get("type", "")) == "text":
			texts.append(n)
	if texts.is_empty():
		return
	var t: Dictionary = texts[texts.size() - 1]
	var sec: VBoxContainer = _section("Type")
	var rt: HBoxContainer = _row(sec, "Text")
	var le := LineEdit.new()
	le.text = String(t.get("text", ""))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(func(s: String) -> void: _edit("txt", func() -> void: t["text"] = s))
	le.focus_exited.connect(func() -> void:
		if le.text != String(t.get("text", "")):
			_edit("txt", func() -> void: t["text"] = le.text))
	rt.add_child(le)
	_opt(_row(sec, "Font"), [["Default", "default"], ["Monospace", "mono"]], String(t.get("font", "default")), func(v: Variant) -> void:
		_edit("font", func() -> void:
			for n in texts:
				n["font"] = String(v)), 130.0)
	_spin(_row(sec, "Size"), float(t.get("size", 24.0)), 1.0, 2000.0, 1.0, " pt", func(v: float) -> void:
		_edit("tsize", func() -> void:
			for n in texts:
				n["size"] = v), 100.0)
	var rs: HBoxContainer = _row(sec)
	var bold := _btn(rs, "B", func() -> void: Cmds.text_cmd(ed, "text_bold"), "Bold")
	bold.toggle_mode = true
	bold.button_pressed = bool(t.get("bold", false))
	var it := _btn(rs, "I", func() -> void: Cmds.text_cmd(ed, "text_italic"), "Italic")
	it.toggle_mode = true
	it.button_pressed = bool(t.get("italic", false))
	for a in [["L", "text_left"], ["C", "text_center"], ["R", "text_right"]]:
		var act: String = String(a[1])
		_btn(rs, String(a[0]), func() -> void: Cmds.text_cmd(ed, act))
	_btn(sec, "Create Outlines", func() -> void: Cmds.text_cmd(ed, "text_outlines"))


func _build_special_sections(nodes: Array) -> void:
	var n: Dictionary = nodes[nodes.size() - 1]
	var t: String = String(n.get("type", ""))
	if t == "dim":
		_build_dim(n)
	elif t == "blend":
		var sec: VBoxContainer = _section("Blend")
		_spin(_row(sec, "Steps"), float(n.get("steps", 10)), 0, 400, 1, "", func(v: float) -> void: _edit("bsteps", func() -> void: n["steps"] = int(v)))
		_check(sec, "Smooth colour", bool(n.get("smooth", false)), func(v: bool) -> void: _edit("bsmooth", func() -> void: n["smooth"] = v))
		var rr: HBoxContainer = _row(sec)
		_btn(rr, "Expand", func() -> void: ed.do_action("blend_expand"))
		_btn(rr, "Release", func() -> void: ed.do_action("blend_release"))
		_btn(rr, "Replace Spine", func() -> void: ed.do_action("blend_spine"))
	elif t == "mesh":
		var sec2: VBoxContainer = _section("Gradient Mesh")
		_label(sec2, "%d × %d points. Use the Gradient Mesh or Direct Selection tool to move points; Shift+click paints a point." % [int(n["cols"]), int(n["rows"])])
		_btn(sec2, "Release to shape", func() -> void: ed.do_action("mesh_release"))
	if not (n.get("rep", {}) as Dictionary).is_empty():
		var rep: Dictionary = n["rep"]
		var sec3: VBoxContainer = _section("Repeat")
		_opt(_row(sec3, "Type"), [["Radial", "radial"], ["Grid", "grid"], ["Mirror", "mirror"]], String(rep.get("mode", "radial")), func(v: Variant) -> void:
			_edit("repmode", func() -> void: rep["mode"] = String(v))
			refresh_props())
		match String(rep.get("mode", "radial")):
			"radial":
				_spin(_row(sec3, "Instances"), float(rep.get("n", 8)), 1, 200, 1, "", func(v: float) -> void: _edit("repn", func() -> void: rep["n"] = int(v)))
				_check(sec3, "Rotate instances", bool(rep.get("rot", true)), func(v: bool) -> void: _edit("reprot", func() -> void: rep["rot"] = v))
			"grid":
				_spin(_row(sec3, "Columns"), float(rep.get("cols", 3)), 1, 60, 1, "", func(v: float) -> void: _edit("repc", func() -> void: rep["cols"] = int(v)))
				_spin(_row(sec3, "Rows"), float(rep.get("rows", 3)), 1, 60, 1, "", func(v: float) -> void: _edit("repr", func() -> void: rep["rows"] = int(v)))
				_spin(_row(sec3, "Spacing X"), float(rep.get("dx", 40.0)), -5000, 5000, 1, " pt", func(v: float) -> void: _edit("repdx", func() -> void: rep["dx"] = v))
				_spin(_row(sec3, "Spacing Y"), float(rep.get("dy", 40.0)), -5000, 5000, 1, " pt", func(v: float) -> void: _edit("repdy", func() -> void: rep["dy"] = v))
			_:
				_check(sec3, "Mirror both ways", bool(rep.get("both", false)), func(v: bool) -> void: _edit("repb", func() -> void: rep["both"] = v))
		_btn(sec3, "Release repeat", func() -> void: ed.do_action("rep_release"))


func _build_dim(n: Dictionary) -> void:
	var sec: VBoxContainer = _section("Dimension")
	_opt(_row(sec, "Kind"), [["Linear", "linear"], ["Angular", "angular"], ["Radial", "radial"]], String(n.get("kind", "linear")), func(v: Variant) -> void:
		_edit("dk", func() -> void: n["kind"] = String(v))
		refresh_props(), 120.0)
	if String(n.get("kind", "linear")) == "linear":
		_opt(_row(sec, "Measure"), [["Aligned", "aligned"], ["Horizontal", "h"], ["Vertical", "v"]], String(n.get("orient", "aligned")), func(v: Variant) -> void: _edit("do", func() -> void: n["orient"] = String(v)), 120.0)
	if String(n.get("kind", "")) == "radial":
		_opt(_row(sec, "Show"), [["Diameter", "diameter"], ["Radius", "radius"]], String(n.get("mode", "diameter")), func(v: Variant) -> void: _edit("dm", func() -> void: n["mode"] = String(v)), 120.0)
	if String(n.get("kind", "")) != "angular":
		var units: Array = []
		for u in D.UNIT_ORDER:
			units.append([String(u), u])
		_opt(_row(sec, "Units"), units, String(n.get("units", ed.doc.get("units", "pt"))), func(v: Variant) -> void: _edit("du", func() -> void: n["units"] = String(v)), 120.0)
	_spin(_row(sec, "Precision"), float(n.get("prec", 1)), 0, 6, 1, " dp", func(v: float) -> void: _edit("dp", func() -> void: n["prec"] = int(v)))
	_spin(_row(sec, "Line weight"), float(n.get("w", 1.0)), 0.25, 20.0, 0.25, " pt", func(v: float) -> void: _edit("dw", func() -> void: n["w"] = v))
	_opt(_row(sec, "Arrow"), [["Filled", "filled"], ["Open", "open"], ["Dot", "dot"], ["None", "none"]], String(n.get("arrow", "filled")), func(v: Variant) -> void: _edit("da", func() -> void: n["arrow"] = String(v)), 120.0)
	_spin(_row(sec, "Arrow size"), float(n.get("asz", 7.0)), 2.0, 60.0, 1.0, " pt", func(v: float) -> void: _edit("das", func() -> void: n["asz"] = v))
	_spin(_row(sec, "Text size"), float(n.get("fsize", 12.0)), 4.0, 200.0, 1.0, " pt", func(v: float) -> void: _edit("dfs", func() -> void: n["fsize"] = v))
	_opt(_row(sec, "Text position"), [["Away from line", "away"], ["Over line", "on"]], String(n.get("pos", "away")), func(v: Variant) -> void: _edit("dpos", func() -> void: n["pos"] = String(v)), 130.0)
	_opt(_row(sec, "Alignment"), [["Center", "center"], ["Left", "left"], ["Right", "right"]], String(n.get("align", "center")), func(v: Variant) -> void: _edit("dal", func() -> void: n["align"] = String(v)), 120.0)
	var rc: HBoxContainer = _row(sec, "Colours")
	var c1 := ColorPickerButton.new()
	c1.color = M.col(n.get("c", "#e04a2f"))
	c1.custom_minimum_size = Vector2(60, 24)
	c1.tooltip_text = "Line colour"
	c1.color_changed.connect(func(c: Color) -> void: _edit("dc", func() -> void: n["c"] = M.hexs(c)))
	rc.add_child(c1)
	var c2 := ColorPickerButton.new()
	c2.color = M.col(n.get("tc", "#1b2a52"))
	c2.custom_minimum_size = Vector2(60, 24)
	c2.tooltip_text = "Text colour"
	c2.color_changed.connect(func(c: Color) -> void: _edit("dtc", func() -> void: n["tc"] = M.hexs(c)))
	rc.add_child(c2)


func _build_align(nodes: Array) -> void:
	var sec: VBoxContainer = _section("Align")
	var r1: HBoxContainer = _row(sec)
	for d in [["align_l", "Align left"], ["align_hc", "Align horizontal centre"], ["align_r", "Align right"], ["align_t", "Align top"], ["align_vc", "Align vertical centre"], ["align_b", "Align bottom"]]:
		var a: String = String(d[0])
		_ibtn(r1, a, String(d[1]), func() -> void: ed.do_action(a))
	var r2: HBoxContainer = _row(sec)
	_ibtn(r2, "dist_h", "Distribute horizontally", func() -> void: ed.do_action("dist_h"))
	_ibtn(r2, "dist_v", "Distribute vertically", func() -> void: ed.do_action("dist_v"))
	_opt(r2, [["Align to Selection", "selection"], ["Align to Artboard", "artboard"]], String(ed.opt["align_to"]), func(v: Variant) -> void: ed.opt["align_to"] = String(v), 150.0)


func _build_pathfinder(nodes: Array) -> void:
	if ed.sel.size() < 2:
		return
	var sec: VBoxContainer = _section("Pathfinder")
	var r1: HBoxContainer = _row(sec)
	var r2: HBoxContainer = _row(sec)
	var defs: Array = [["pf_unite", "Unite"], ["pf_minus_front", "Minus Front"], ["pf_intersect", "Intersect"], ["pf_exclude", "Exclude"], ["pf_divide", "Divide"],
		["pf_trim", "Trim"], ["pf_merge", "Merge"], ["pf_crop", "Crop"], ["pf_outline", "Outline"], ["pf_minus_back", "Minus Back"]]
	for i in defs.size():
		var a: String = String(defs[i][0])
		_ibtn(r1 if i < 5 else r2, a, String(defs[i][1]), func() -> void: ed.do_action(a), Vector2(30, 28))


func _build_anchor_section() -> void:
	if ed.tool != "direct" or not ed.canvas.has_anchor_selection():
		return
	var sec: VBoxContainer = _section("Anchor Point")
	var r: HBoxContainer = _row(sec, "Convert")
	_ibtn(r, "convert", "Convert to corner", func() -> void: ed.canvas._ctx_action("corner"))
	_ibtn(r, "curv", "Convert to smooth", func() -> void: ed.canvas._ctx_action("smooth"))
	var r2: HBoxContainer = _row(sec, "Anchors")
	_ibtn(r2, "delpt", "Remove selected anchors", func() -> void: ed.canvas._ctx_action("del"))
	_ibtn(r2, "scissors", "Cut path at anchor", func() -> void: ed.canvas._ctx_action("cut"))
	_ibtn(r2, "link", "Join end points", func() -> void: ed.do_action("path_join"))


func _build_quick_actions(nodes: Array) -> void:
	var sec: VBoxContainer = _section("Quick Actions")
	var single: Dictionary = nodes[0] if nodes.size() == 1 else {}
	var is_group: bool = not single.is_empty() and String(single.get("type", "")) in ["group", "blend"]
	var items: Array = []
	if is_group:
		items.append(["Ungroup", "ungroup"])
		items.append(["Isolate Group", "isolate"])
	else:
		items.append(["Group", "group"])
	items.append(["Recolor", "recolor"])
	items.append(["Offset Path", "offset_path"])
	items.append(["Simplify", "simplify"])
	items.append(["Arrange ▸ Front", "arr_front"])
	items.append(["Arrange ▸ Back", "arr_back"])
	items.append(["Lock", "lock"])
	items.append(["Hide", "hide"])
	items.append(["Expand", "expand_appearance"])
	items.append(["Outline Stroke", "outline_stroke"])
	if ed.sel.size() >= 2:
		items.append(["Clipping Mask", "clip_make"])
		items.append(["Compound Path", "compound_make"])
		items.append(["Blend", "blend_make"])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	sec.add_child(grid)
	for it in items:
		var a: String = String(it[1])
		var b := Button.new()
		b.text = String(it[0])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.pressed.connect(func() -> void:
			if a == "isolate":
				ed.isolate = D.nid(single)
				ed.select_ids([])
				ed.touch()
			else:
				ed.do_action(a))
		grid.add_child(b)
	var rr: HBoxContainer = _row(sec)
	_btn(rr, "Duplicate", func() -> void: ed.do_action("duplicate"))
	_btn(rr, "Delete", func() -> void: ed.do_action("delete"))


# --- colour popup ------------------------------------------------------------------------------------------------------------------------------

func popup_color(which: String, anchor: Control) -> void:
	if _color_popup != null:
		_color_popup.queue_free()
	_color_popup = PopupPanel.new()
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 280
	box.add_theme_constant_override("separation", 6)
	_color_popup.add_child(box)
	var nodes: Array = ed.sel_nodes()
	var cur: Dictionary
	if which == "fill":
		cur = ed.fill_style
		if not nodes.is_empty():
			cur = G.top_style(nodes[nodes.size() - 1], ed.dctx())["fill"]
	else:
		cur = ed.stroke_style
		if not nodes.is_empty():
			cur = G.top_style(nodes[nodes.size() - 1], ed.dctx())["stroke"]
	var state := {"cur": cur.duplicate(true), "stop": 0}
	var picker := ColorPicker.new()
	picker.edit_alpha = true
	picker.sampler_visible = false
	picker.color_modes_visible = false
	picker.presets_visible = false
	var grad := W.GradBar.new()
	var apply := func() -> void:
		var f: Dictionary = state["cur"]
		if which == "fill":
			ed.set_fill(f)
		else:
			ed.set_stroke(f)
	var load_picker := func() -> void:
		var f: Dictionary = state["cur"]
		var k: String = String(f.get("k", "none"))
		if k in ["lin", "rad"]:
			var stops: Array = f["stops"]
			picker.set_pick_color(I.col_of(stops[clampi(int(state["stop"]), 0, stops.size() - 1)][1]))
		elif k == "solid" or (which == "stroke" and k != "none"):
			picker.set_pick_color(M.col(f.get("c", "#000000")))
	var kinds := HBoxContainer.new()
	box.add_child(kinds)
	var defs: Array = [["None", "none"], ["Solid", "solid"]]
	if which == "fill":
		defs.append(["Linear", "lin"])
		defs.append(["Radial", "rad"])
	for d in defs:
		var kind: String = String(d[1])
		var b := Button.new()
		b.text = String(d[0])
		b.toggle_mode = true
		b.button_pressed = String(cur.get("k", "none")) == kind
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			var f: Dictionary = state["cur"]
			var base: Color = D.fill_color(f) if which == "fill" else M.col(f.get("c", "#000000"))
			if base.a <= 0.0:
				base = Color("#4f8cff") if which == "fill" else Color.BLACK
			if which == "fill":
				match kind:
					"none":
						state["cur"] = D.no_fill()
					"solid":
						state["cur"] = D.solid(base)
					_:
						var stops: Array = (f.get("stops", []) as Array).duplicate(true) if String(f.get("k", "")) in ["lin", "rad"] else D.default_stops(M.hexs(base), "#ffffff")
						state["cur"] = D.make_gradient(kind, stops, float(f.get("ang", 0.0)))
						if f.has("g"):
							state["cur"]["g"] = (f["g"] as Array).duplicate()
			else:
				if kind == "none":
					state["cur"] = D.stroke_def(null, float(f.get("w", 1.0)))
				else:
					var ns: Dictionary = f.duplicate(true)
					ns["k"] = "solid"
					ns["c"] = M.hexs(base)
					state["cur"] = ns
			apply.call()
			popup_color(which, anchor))
		kinds.add_child(b)
	if String(cur.get("k", "none")) in ["lin", "rad"]:
		grad.stops = (state["cur"] as Dictionary)["stops"]
		grad.custom_minimum_size = Vector2(264, 34)
		grad.changed.connect(func() -> void: apply.call())
		grad.picked.connect(func(i: int) -> void:
			state["stop"] = i
			load_picker.call())
		box.add_child(grad)
		var ra := HBoxContainer.new()
		box.add_child(ra)
		var al := Label.new()
		al.text = "Angle"
		ra.add_child(al)
		var asp := SpinBox.new()
		asp.min_value = -360.0
		asp.max_value = 360.0
		asp.suffix = "°"
		asp.set_value_no_signal(float((state["cur"] as Dictionary).get("ang", 0.0)))
		asp.value_changed.connect(func(v: float) -> void:
			D.set_gradient_angle(state["cur"], v)
			if String(state["cur"].get("k", "")) == "rad":
				state["cur"]["g"] = [0.5, 0.5, 1.0, 0.5]
			apply.call())
		ra.add_child(asp)
	if String(cur.get("k", "none")) != "none":
		picker.color_changed.connect(func(c: Color) -> void:
			var f: Dictionary = state["cur"]
			var k: String = String(f.get("k", "none"))
			if k in ["lin", "rad"]:
				var stops: Array = f["stops"]
				stops[clampi(int(state["stop"]), 0, stops.size() - 1)][1] = M.hexs(c)
				grad.queue_redraw()
			else:
				f["c"] = M.hexs(c)
			apply.call())
		box.add_child(picker)
		load_picker.call()
	var sw := GridContainer.new()
	sw.columns = 10
	sw.add_theme_constant_override("h_separation", 3)
	sw.add_theme_constant_override("v_separation", 3)
	box.add_child(sw)
	var cols: Array = PALETTE.duplicate()
	for s in ed.doc.get("swatches", []):
		cols.append(String(s))
	for hexc in cols:
		var ch := W.Chip.new(Vector2(22, 22))
		ch.color = M.col(hexc)
		var hc: String = String(hexc)
		ch.clicked.connect(func() -> void:
			if which == "fill":
				ed.set_fill(D.solid(hc))
			else:
				var ns: Dictionary = (ed.stroke_style if String(cur.get("k", "none")) == "none" else cur).duplicate(true)
				ns["k"] = "solid"
				ns["c"] = hc
				ed.set_stroke(ns)
			popup_color(which, anchor))
		sw.add_child(ch)
	ed.add_child(_color_popup)
	var gp: Vector2 = anchor.get_screen_position() + Vector2(anchor.size.x + 6.0, 0.0)
	_color_popup.popup(Rect2i(Vector2i(gp), Vector2i(10, 10)))


# --- Layers ----------------------------------------------------------------------------------------------------------------------------------------

func _refresh_layers() -> void:
	if _layers_root == null or ed == null or ed.doc.is_empty() or not _layers_root.is_visible_in_tree():
		return
	for c in _layers_root.get_children():
		_layers_root.remove_child(c)
		c.queue_free()
	var top := HBoxContainer.new()
	_layers_root.add_child(top)
	var search := LineEdit.new()
	search.placeholder_text = "Search layers"
	search.text = _layer_filter
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(t: String) -> void:
		_layer_filter = t
		_refresh_layers())
	top.add_child(search)
	var layers: Array = ed.doc["layers"]
	for li in range(layers.size() - 1, -1, -1):
		_layer_row(layers[li], li)
	var bar := HBoxContainer.new()
	_layers_root.add_child(bar)
	_ibtn(bar, "plus", "New layer", func() -> void:
		ed.push_undo()
		D.add_layer(ed.doc, "Layer %d" % (layers.size() + 1), ed.active_layer + 1)
		ed.active_layer = ed.active_layer + 1
		ed.touch())
	_ibtn(bar, "mask", "Make clipping mask from selection", func() -> void: ed.do_action("clip_make"))
	_ibtn(bar, "locate", "Locate selected object", func() -> void: _locate())
	_ibtn(bar, "dup", "Duplicate layer", func() -> void:
		ed.push_undo()
		var src: Dictionary = layers[ed.active_layer]
		var copy: Dictionary = src.duplicate(true)
		copy["id"] = D.new_id(ed.doc)
		copy["name"] = String(src["name"]) + " copy"
		for n in copy["items"]:
			D.fresh_ids(ed.doc, n)
		layers.insert(ed.active_layer + 1, copy)
		ed.touch())
	_ibtn(bar, "trash", "Delete layer", func() -> void:
		if layers.size() <= 1:
			return
		ed.push_undo()
		layers.remove_at(ed.active_layer)
		ed.active_layer = maxi(0, ed.active_layer - 1)
		ed.sel = []
		ed.touch())
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	var cnt := Label.new()
	cnt.text = "%d Layer%s" % [layers.size(), "" if layers.size() == 1 else "s"]
	cnt.modulate = Color(1, 1, 1, 0.6)
	bar.add_child(cnt)


func _locate() -> void:
	if ed.sel.is_empty():
		return
	var id: int = int(ed.sel[0])
	var e: Dictionary = ed.idx[id]
	var p: int = int(e["parent"])
	while p >= 0:
		_layer_open[p] = true
		p = int(ed.idx[p]["parent"])
	_layer_open["L%d" % int((ed.doc["layers"][int(e["layer"])] as Dictionary)["id"])] = true
	_refresh_layers()


func _matches(node: Dictionary) -> bool:
	if _layer_filter == "":
		return true
	if String(node.get("name", "")).to_lower().contains(_layer_filter.to_lower()):
		return true
	for k in node.get("kids", []):
		if _matches(k):
			return true
	return false


func _layer_row(layer: Dictionary, li: int) -> void:
	var lid := "L%d" % int(layer["id"])
	var opened: bool = bool(_layer_open.get(lid, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.1) if li == ed.active_layer else Color(1, 1, 1, 0.04)
	sb.set_corner_radius_all(3)
	bg.add_theme_stylebox_override("panel", sb)
	bg.add_child(row)
	_layers_root.add_child(bg)
	var eye := W.IcoButton.new("eye" if bool(layer.get("vis", true)) else "eye_off", "Show / hide layer", Vector2(22, 22))
	eye.pressed.connect(func() -> void:
		ed.push_undo()
		layer["vis"] = not bool(layer.get("vis", true))
		ed.touch())
	row.add_child(eye)
	var lock := W.IcoButton.new("lock" if bool(layer.get("lock", false)) else "unlock", "Lock / unlock layer", Vector2(22, 22))
	lock.pressed.connect(func() -> void:
		ed.push_undo()
		layer["lock"] = not bool(layer.get("lock", false))
		ed.touch())
	row.add_child(lock)
	var arrow := W.IcoButton.new("chevron_d" if opened else "chevron_r", "Expand", Vector2(20, 22))
	arrow.pressed.connect(func() -> void:
		_layer_open[lid] = not opened
		_refresh_layers())
	row.add_child(arrow)
	var col := ColorRect.new()
	col.color = M.col(layer.get("col", "#4f80ff"))
	col.custom_minimum_size = Vector2(5, 18)
	row.add_child(col)
	var name_btn := Button.new()
	name_btn.text = String(layer.get("name", "Layer"))
	name_btn.flat = true
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.clip_text = true
	name_btn.focus_mode = Control.FOCUS_NONE
	name_btn.pressed.connect(func() -> void:
		ed.active_layer = li
		ed._flush_panels())
	name_btn.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).double_click and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_rename(name_btn, layer))
	row.add_child(name_btn)
	var dot := W.IcoButton.new("", "Select everything on this layer", Vector2(20, 22))
	dot.label = "○"
	dot.pressed.connect(func() -> void:
		var ids: Array = []
		for n in layer["items"]:
			ids.append(D.nid(n))
		ed.select_ids(ids))
	row.add_child(dot)
	if opened:
		var items: Array = layer["items"]
		for i in range(items.size() - 1, -1, -1):
			_node_row(items[i], 1, bool(layer.get("lock", false)), li)


func _rename(btn: Button, target: Dictionary) -> void:
	var le := LineEdit.new()
	le.text = String(target.get("name", ""))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var parent: Node = btn.get_parent()
	var at: int = btn.get_index()
	parent.add_child(le)
	parent.move_child(le, at)
	btn.visible = false
	le.grab_focus()
	le.select_all()
	var done := func() -> void:
		if not is_instance_valid(le):
			return
		ed.push_undo()
		target["name"] = le.text
		ed.touch()
	le.text_submitted.connect(func(_t: String) -> void: done.call())
	le.focus_exited.connect(func() -> void: done.call())


func _node_row(node: Dictionary, depth: int, locked_layer: bool, li: int) -> void:
	if not _matches(node):
		return
	var id: int = D.nid(node)
	var has_kids: bool = node.has("kids") and not (node["kids"] as Array).is_empty()
	var opened: bool = bool(_layer_open.get(id, false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(COL_SEL_BG) if ed.sel.has(id) else Color(0, 0, 0, 0)
	sb.set_corner_radius_all(3)
	bg.add_theme_stylebox_override("panel", sb)
	bg.add_child(row)
	_layers_root.add_child(bg)
	var eye := W.IcoButton.new("eye" if bool(node.get("vis", true)) else "eye_off", "Show / hide", Vector2(22, 22))
	eye.pressed.connect(func() -> void:
		ed.push_undo()
		node["vis"] = not bool(node.get("vis", true))
		ed.touch())
	row.add_child(eye)
	var lock := W.IcoButton.new("lock" if bool(node.get("lock", false)) else "unlock", "Lock / unlock", Vector2(22, 22))
	lock.pressed.connect(func() -> void:
		ed.push_undo()
		node["lock"] = not bool(node.get("lock", false))
		ed.touch())
	row.add_child(lock)
	var indent := Control.new()
	indent.custom_minimum_size.x = 12.0 * depth
	row.add_child(indent)
	if has_kids:
		var arrow := W.IcoButton.new("chevron_d" if opened else "chevron_r", "Expand", Vector2(18, 22))
		arrow.pressed.connect(func() -> void:
			_layer_open[id] = not opened
			_refresh_layers())
		row.add_child(arrow)
	else:
		var gap := Control.new()
		gap.custom_minimum_size.x = 18
		row.add_child(gap)
	var thumb := LayerThumb.new()
	thumb.node = node
	thumb.ed = ed
	row.add_child(thumb)
	var label: String = String(node.get("name", ""))
	if label == "":
		label = String(node.get("type", "")).capitalize()
	if String(node.get("type", "")) == "group" and bool(node.get("clip", false)):
		label = "<Clip Group>" if label in ["Group", "Clip Group"] else label
	elif String(node.get("type", "")) == "text":
		label = String(node.get("text", label)).substr(0, 24)
	var btn := Button.new()
	btn.text = label
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func() -> void:
		var additive: bool = Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL)
		ed.active_layer = li
		ed.select_ids([id], additive))
	btn.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).double_click and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_rename(btn, node))
	row.add_child(btn)
	var tgt := W.IcoButton.new("", "Selected", Vector2(20, 22))
	tgt.label = "●" if ed.sel.has(id) else "○"
	tgt.pressed.connect(func() -> void: ed.select_ids([id]))
	row.add_child(tgt)
	if has_kids and opened:
		var kids: Array = node["kids"]
		for i in range(kids.size() - 1, -1, -1):
			_node_row(kids[i], depth + 1, locked_layer, li)


const COL_SEL_BG := Color(0.22, 0.45, 0.95, 0.35)


## A tiny preview of an object in the Layers panel.
class LayerThumb extends Control:
	var node: Dictionary = {}
	var ed

	func _init() -> void:
		custom_minimum_size = Vector2(26, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.95, 0.95, 0.95))
		if ed == null or node.is_empty():
			return
		var dc: Dictionary = ed.dctx()
		var b: Rect2 = G.node_bounds(node, dc)
		if b.size.x < 0.001 or b.size.y < 0.001:
			return
		var s: float = minf((size.x - 4.0) / b.size.x, (size.y - 4.0) / b.size.y)
		var xf := Transform2D(0.0, size * 0.5) * Transform2D().scaled(Vector2(s, s)) * Transform2D(0.0, -b.get_center())
		for leaf in G.leaves_of(node, dc):
			if String(leaf["kind"]) != "shape" or bool(leaf.get("shadow", false)):
				continue
			var fc: Color = D.fill_color(leaf["fill"])
			for o in leaf["outs"]:
				var pts := PackedVector2Array()
				for p in (o["poly"] as PackedVector2Array):
					pts.append(xf * p)
				if pts.size() < 2:
					continue
				if bool(o["closed"]) and fc.a > 0.0 and pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
					draw_colored_polygon(pts, fc)
				var sc: Color = M.col((leaf["stroke"] as Dictionary).get("c", "#000000"))
				if String((leaf["stroke"] as Dictionary).get("k", "none")) != "none":
					draw_polyline(pts, sc, 1.0)
				elif fc.a <= 0.0:
					draw_polyline(pts, Color(0.3, 0.3, 0.3), 1.0)


# --- Libraries -------------------------------------------------------------------------------------------------------------------------------------

func _refresh_libs() -> void:
	if _libs_root == null or ed == null or ed.doc.is_empty() or not _libs_root.is_visible_in_tree():
		return
	for c in _libs_root.get_children():
		_libs_root.remove_child(c)
		c.queue_free()
	var sw: VBoxContainer = _section("Swatches", _libs_root)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	sw.add_child(grid)
	var all: Array = PALETTE.duplicate()
	var doc_sw: Array = ed.doc.get("swatches", [])
	all.append_array(doc_sw)
	for hexc in all:
		var hc: String = String(hexc)
		var ch := W.Chip.new(Vector2(26, 26))
		ch.color = M.col(hc)
		ch.tooltip_text = "%s\nClick: fill   Shift+click: stroke" % hc
		ch.clicked.connect(func() -> void:
			if Input.is_key_pressed(KEY_SHIFT):
				var ns: Dictionary = ed.stroke_style.duplicate(true)
				ns["k"] = "solid"
				ns["c"] = hc
				ed.set_stroke(ns)
			else:
				ed.set_fill(D.solid(hc)))
		grid.add_child(ch)
	var rr: HBoxContainer = _row(sw)
	_btn(rr, "+ Add current fill", func() -> void:
		var c: String = M.hexs(D.fill_color(ed.fill_style))
		if not doc_sw.has(c):
			ed.push_undo()
			doc_sw.append(c)
			ed.doc["swatches"] = doc_sw
			ed.touch())
	_btn(rr, "Clear mine", func() -> void:
		ed.push_undo()
		ed.doc["swatches"] = []
		ed.touch())
	var gr: VBoxContainer = _section("Gradients", _libs_root)
	var gg := GridContainer.new()
	gg.columns = 2
	gg.add_theme_constant_override("h_separation", 4)
	gg.add_theme_constant_override("v_separation", 4)
	gr.add_child(gg)
	for gp in GRADIENT_PRESETS:
		var stops: Array = gp[1]
		var chip := W.Chip.new(Vector2(120, 26))
		chip.gradient = stops
		chip.tooltip_text = String(gp[0])
		chip.clicked.connect(func() -> void: ed.set_fill(D.make_gradient("lin", stops.duplicate(true), 0.0)))
		gg.add_child(chip)
	var st: VBoxContainer = _section("Stroke Styles", _libs_root)
	for d in DASH_PRESETS:
		var dash: Array = d[1]
		var b := Button.new()
		b.text = String(d[0])
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void:
			var ns: Dictionary = ed.stroke_style.duplicate(true)
			var w: float = maxf(1.0, float(ns.get("w", 1.0)))
			var arr: Array = []
			for q in dash:
				arr.append(float(q) * w)
			ns["dash"] = arr
			if String(ns.get("k", "none")) == "none":
				ns["k"] = "solid"
			ed.set_stroke(ns))
		st.add_child(b)
	var lb: VBoxContainer = _section("Selection as Symbol", _libs_root)
	_label(lb, "Save the selected objects to reuse them in any document.")
	var rl: HBoxContainer = _row(lb)
	_btn(rl, "Save selection", func() -> void:
		var nodes: Array = Cmds.ordered_sel(ed)
		if nodes.is_empty():
			return
		var list: Array = []
		for n in nodes:
			list.append(JSON.stringify(n))
		(ed.libs["strokes"] as Array).append({"name": "Symbol %d" % ((ed.libs["strokes"] as Array).size() + 1), "nodes": list})
		ed._save_settings()
		_refresh_libs())
	for s in ed.libs["strokes"]:
		if not (s is Dictionary):
			continue
		var sym: Dictionary = s
		var rs: HBoxContainer = _row(lb)
		_btn(rs, String(sym.get("name", "Symbol")), func() -> void:
			ed.clipboard = (sym["nodes"] as Array).duplicate()
			Cmds.paste(ed, "paste"))


# --- preferences ----------------------------------------------------------------------------------------------------------------------------------------

func show_prefs() -> void:
	if _prefs_dialog != null:
		_prefs_dialog.queue_free()
	_prefs_dialog = AcceptDialog.new()
	_prefs_dialog.title = "VectorCraft Preferences"
	var v := VBoxContainer.new()
	_prefs_dialog.add_child(v)
	_spin(_row(v, "Keyboard increment", 150.0), ed.key_inc, 0.01, 1000.0, 0.5, _unit_suffix(), func(x: float) -> void: ed.key_inc = x, 110.0)
	_check(v, "Scale Strokes & Effects", ed.scale_strokes, func(x: bool) -> void: ed.scale_strokes = x)
	_check(v, "Snap to Point", ed.snap_point, func(x: bool) -> void: ed.snap_point = x)
	_check(v, "Snap to Grid", ed.snap_grid, func(x: bool) -> void: ed.snap_grid = x)
	_check(v, "Show Rulers", ed.show_rulers, func(x: bool) -> void:
		ed.show_rulers = x
		ed.canvas.queue_redraw())
	_spin(_row(v, "Grid size", 150.0), ed.grid_size, 1.0, 500.0, 1.0, " pt", func(x: float) -> void:
		ed.grid_size = x
		ed.canvas.queue_redraw(), 110.0)
	_prefs_dialog.confirmed.connect(func() -> void: ed._save_settings())
	ed.add_child(_prefs_dialog)
	_prefs_dialog.popup_centered(Vector2i(380, 0))
