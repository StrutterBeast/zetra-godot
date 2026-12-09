@tool
extends VBoxContainer
## The composition viewer: tabs, comp navigator, the canvas (picture, selection boxes, tools) and the bottom bar.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")
const Geo := preload("res://addons/zetra_blue/effectcraft/ec_geom.gd")

var ed                      # the EffectCraft editor
var canvas: Canvas
var _tabs: HBoxContainer
var _crumbs: HBoxContainer
var _zoom_opt: OptionButton
var _res_opt: OptionButton
var _chan_opt: OptionButton
var _tc_btn: Button
var _ms_label: Label
var _grid_btn: UI.IcoBtn
var _safe_btn: UI.IcoBtn
var _checker_btn: UI.IcoBtn
var _snap_btn: UI.IcoBtn
var _show_snap_btn: UI.IcoBtn
var _snapshot: Texture2D = null
const ZOOMS: Array[float] = [0.125, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 4.0, 8.0]


func setup(editor) -> void:
	ed = editor
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 14)
	var tab_bg := PanelContainer.new()
	tab_bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 5))
	tab_bg.add_child(_tabs)
	add_child(tab_bg)
	_crumbs = HBoxContainer.new()
	_crumbs.add_theme_constant_override("separation", 4)
	var cr_bg := PanelContainer.new()
	cr_bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 3))
	cr_bg.add_child(_crumbs)
	add_child(cr_bg)
	canvas = Canvas.new()
	canvas.v = self
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	add_child(canvas)
	add_child(_build_bar())
	ed.comp_changed.connect(_rebuild_tabs)
	ed.time_changed.connect(_update_tc)
	ed.tool_changed.connect(func() -> void: canvas.queue_redraw())
	ed.selection_changed.connect(func() -> void: canvas.queue_redraw())
	ed.doc_changed.connect(func(_k: String) -> void: canvas.queue_redraw())
	_rebuild_tabs()


func _build_bar() -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 8, 3))
	var h := HBoxContainer.new()
	bg.add_child(h)
	_zoom_opt = OptionButton.new()
	_zoom_opt.add_item("Fit")
	for z in ZOOMS:
		_zoom_opt.add_item("%d%%" % int(z * 100.0))
	_zoom_opt.item_selected.connect(func(i: int) -> void:
		if i == 0:
			canvas.fit()
		else:
			canvas.set_zoom(ZOOMS[i - 1], canvas.size * 0.5)
		_zoom_opt.release_focus())
	h.add_child(_zoom_opt)
	_grid_btn = UI.IcoBtn.new("grid", "Show grid")
	_grid_btn.toggle = true
	_grid_btn.pressed.connect(func() -> void: canvas.show_grid = _grid_btn.on; canvas.queue_redraw())
	h.add_child(_grid_btn)
	_safe_btn = UI.IcoBtn.new("safe", "Title / action safe margins")
	_safe_btn.toggle = true
	_safe_btn.pressed.connect(func() -> void: canvas.show_safe = _safe_btn.on; canvas.queue_redraw())
	h.add_child(_safe_btn)
	_checker_btn = UI.IcoBtn.new("checker", "Transparency grid")
	_checker_btn.toggle = true
	_checker_btn.pressed.connect(func() -> void: canvas.show_checker = _checker_btn.on; canvas.queue_redraw())
	h.add_child(_checker_btn)
	_tc_btn = Button.new()
	_tc_btn.flat = true
	_tc_btn.add_theme_color_override("font_color", UI.ACCENT_TEXT)
	_tc_btn.add_theme_font_override("font", ThemeDB.fallback_font)
	_tc_btn.tooltip_text = "Current time. Click to type a time or frame."
	_tc_btn.pressed.connect(func() -> void: ed.ask_go_to_time())
	h.add_child(_tc_btn)
	h.add_child(_spacer())
	var snap := UI.IcoBtn.new("camera", "Take snapshot (saves the current frame for comparing)")
	snap.pressed.connect(func() -> void:
		_snapshot = ed.grab_frame_texture()
		ed.status("Snapshot taken. Use the eye button to compare.")
		)
	h.add_child(snap)
	_show_snap_btn = UI.IcoBtn.new("eye", "Show snapshot")
	_show_snap_btn.toggle = true
	_show_snap_btn.pressed.connect(func() -> void: canvas.queue_redraw())
	h.add_child(_show_snap_btn)
	_chan_opt = OptionButton.new()
	for n in ["RGB", "Alpha", "Red", "Green", "Blue"]:
		_chan_opt.add_item(n)
	_chan_opt.tooltip_text = "Show channel"
	_chan_opt.item_selected.connect(func(_i: int) -> void: canvas.queue_redraw())
	h.add_child(_chan_opt)
	_res_opt = OptionButton.new()
	for n in ["Auto", "Full", "Half", "Third", "Quarter"]:
		_res_opt.add_item(n)
	_res_opt.tooltip_text = "Preview resolution"
	_res_opt.item_selected.connect(func(i: int) -> void: ed.set_res_mode(["auto", "full", "half", "third", "quarter"][i]))
	h.add_child(_res_opt)
	h.add_child(_spacer())
	_ms_label = Label.new()
	_ms_label.add_theme_color_override("font_color", UI.MUTED)
	h.add_child(_ms_label)
	return bg


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func set_render_ms(ms: float) -> void:
	_ms_label.text = "%d ms" % int(ms)


func _update_tc() -> void:
	if _tc_btn != null:
		_tc_btn.text = Doc.timecode(ed.time, ed.fps())


func snapshot_texture() -> Texture2D:
	return _snapshot if _show_snap_btn != null and _show_snap_btn.on else null


func channel() -> int:
	return _chan_opt.selected if _chan_opt != null else 0


func set_zoom_label(z: float, fit: bool) -> void:
	if _zoom_opt == null:
		return
	if fit:
		_zoom_opt.select(0)
		_zoom_opt.set_item_text(0, "Fit (%d%%)" % int(z * 100.0))
	else:
		_zoom_opt.set_item_text(0, "Fit")
		var best := 0
		for i in ZOOMS.size():
			if absf(ZOOMS[i] - z) < 0.001:
				best = i + 1
		_zoom_opt.select(best)


func _rebuild_tabs() -> void:
	for c in _tabs.get_children():
		c.queue_free()
	for c in _crumbs.get_children():
		c.queue_free()
	var comp: Dictionary = ed.comp()
	var t1 := Button.new()
	t1.flat = true
	t1.text = "Composition  %s" % String(comp.get("name", ""))
	t1.add_theme_stylebox_override("normal", UI._sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t1.add_theme_stylebox_override("hover", UI._sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t1.add_theme_color_override("font_color", Color.WHITE)
	_tabs.add_child(t1)
	var t2 := Button.new()
	t2.flat = true
	t2.text = "Layer"
	t2.toggle_mode = true
	t2.button_pressed = canvas != null and canvas.layer_mode
	t2.tooltip_text = "Show only the selected layer"
	t2.add_theme_stylebox_override("normal", UI._sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t2.add_theme_stylebox_override("hover", UI._sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t2.add_theme_stylebox_override("pressed", UI._sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t2.add_theme_color_override("font_color", UI.MUTED)
	t2.add_theme_color_override("font_pressed_color", Color.WHITE)
	t2.toggled.connect(func(on: bool) -> void:
		canvas.layer_mode = on
		ed.mark_dirty())
	_tabs.add_child(t2)
	for cid in ed.open_comps:
		var c: Dictionary = ed.doc.item(int(cid))
		if c.is_empty():
			continue
		var b := Button.new()
		b.text = String(c["name"])
		b.toggle_mode = true
		b.button_pressed = int(cid) == ed.comp_id
		b.add_theme_stylebox_override("normal", UI._sb(Color("#2d2d2d"), Color(0, 0, 0, 0), 10, 0, 10, 1))
		b.add_theme_stylebox_override("hover", UI._sb(Color("#383838"), Color(0, 0, 0, 0), 10, 0, 10, 1))
		b.add_theme_stylebox_override("pressed", UI._sb(Color("#3a3a3a"), Color(0, 0, 0, 0), 10, 0, 10, 1))
		b.add_theme_stylebox_override("hover_pressed", UI._sb(Color("#444444"), Color(0, 0, 0, 0), 10, 0, 10, 1))
		var id := int(cid)
		b.pressed.connect(func() -> void: ed.open_comp(id))
		_crumbs.add_child(b)
	_update_tc()


# --- the canvas ----------------------------------------------------------------------------------------------

class TexLayer extends Control:
	var cv: Canvas

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var sm := ShaderMaterial.new()
		sm.shader = Fx.blend_shader("normal")
		material = sm

	func _draw() -> void:
		cv.draw_picture(self)


class Overlay extends Control:
	var cv: Canvas

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		cv.draw_overlay(self)


class Canvas extends Control:
	var v                     # the Viewer
	var zoom := 0.5
	var pan := Vector2.ZERO
	var fit_mode := true
	var show_grid := false
	var show_safe := false
	var show_checker := false
	var layer_mode := false
	var _tex_layer: TexLayer
	var _overlay: Overlay
	var _checker_tex: Texture2D
	var _drag := ""               # "", "pan", "move", "scale", "rotate", "anchor", "shape", "marquee"
	var _drag_from := Vector2.ZERO
	var _drag_now := Vector2.ZERO
	var _drag_data: Dictionary = {}
	var _hover_layer := 0
	var _pen_pts: Array = []
	var _text_edit: TextEdit = null
	var _text_layer := 0
	var _space := false
	var mouse_comp := Vector2.ZERO

	func _init() -> void:
		focus_mode = Control.FOCUS_CLICK
		mouse_filter = Control.MOUSE_FILTER_STOP
		_checker_tex = UI.make_checker_texture()
		_tex_layer = TexLayer.new()
		_tex_layer.cv = self
		add_child(_tex_layer)
		_overlay = Overlay.new()
		_overlay.cv = self
		add_child(_overlay)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and fit_mode and v != null and v.ed != null:
			fit()

	# --- view math
	func comp_size() -> Vector2:
		var c: Dictionary = v.ed.comp()
		if c.is_empty():
			return Vector2(1920, 1080)
		return Vector2(float(c["w"]), float(c["h"]))

	func comp_rect() -> Rect2:
		var cs := comp_size() * zoom
		return Rect2(size * 0.5 + pan - cs * 0.5, cs)

	func to_comp(p: Vector2) -> Vector2:
		return (p - comp_rect().position) / zoom

	func to_screen(p: Vector2) -> Vector2:
		return comp_rect().position + p * zoom

	func fit() -> void:
		var cs := comp_size()
		if size.x < 60 or size.y < 60:
			return
		zoom = clampf(minf((size.x - 40.0) / cs.x, (size.y - 40.0) / cs.y), 0.02, 16.0)
		pan = Vector2.ZERO
		fit_mode = true
		_after_zoom()

	func set_zoom(z: float, around: Vector2) -> void:
		var before := to_comp(around)
		zoom = clampf(z, 0.02, 16.0)
		pan += around - to_screen(before)
		fit_mode = false
		_after_zoom()

	func _after_zoom() -> void:
		v.set_zoom_label(zoom, fit_mode)
		v.ed.update_auto_res(zoom)
		queue_redraw()
		_tex_layer.queue_redraw()
		_overlay.queue_redraw()

	func queue_all() -> void:
		queue_redraw()
		_tex_layer.queue_redraw()
		_overlay.queue_redraw()

	func _process(_d: float) -> void:
		pass

	# --- drawing
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.BG0)
		var r := comp_rect()
		draw_rect(r.grow(2), Color(0, 0, 0, 0.5))
		var c: Dictionary = v.ed.comp()
		if not c.is_empty():
			var bg: Color = c["bg"]
			if show_checker or bg.a < 1.0:
				draw_texture_rect(_checker_tex, r, true)

	func draw_picture(ci: CanvasItem) -> void:
		var tex: Texture2D = v.ed.view_texture()
		if tex == null:
			return
		var snap: Texture2D = v.snapshot_texture()
		if snap != null:
			tex = snap
		var r := comp_rect()
		var ch: int = v.channel()
		if ch == 0:
			ci.draw_texture_rect(tex, r, false)
		else:
			var mods := [Color.WHITE, Color.WHITE, Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1)]
			var col: Color = mods[ch]
			if ch == 1:
				ci.draw_rect(r, Color.BLACK)
			ci.draw_texture_rect(tex, r, false, col)

	func draw_overlay(ci: CanvasItem) -> void:
		var r := comp_rect()
		ci.draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
		var cs := comp_size()
		if show_grid:
			var step := 50.0
			var gx := 0.0
			while gx <= cs.x:
				ci.draw_line(to_screen(Vector2(gx, 0)), to_screen(Vector2(gx, cs.y)), Color(1, 1, 1, 0.09 if int(gx / step) % 4 != 0 else 0.18))
				gx += step
			var gy := 0.0
			while gy <= cs.y:
				ci.draw_line(to_screen(Vector2(0, gy)), to_screen(Vector2(cs.x, gy)), Color(1, 1, 1, 0.09 if int(gy / step) % 4 != 0 else 0.18))
				gy += step
		if show_safe:
			ci.draw_rect(Rect2(r.position + r.size * 0.035, r.size * 0.93), Color(1, 1, 1, 0.4), false, 1.0)
			ci.draw_rect(Rect2(r.position + r.size * 0.05, r.size * 0.9), Color(1, 1, 1, 0.4), false, 1.0)
		var comp: Dictionary = v.ed.comp()
		if comp.is_empty():
			return
		var t: float = v.ed.time
		# hover outline
		if _hover_layer != 0 and not v.ed.sel.has(_hover_layer) and _drag == "":
			_draw_layer_box(ci, comp, _hover_layer, t, Color(1, 1, 1, 0.5), false)
		for lid in v.ed.sel:
			_draw_layer_box(ci, comp, int(lid), t, Doc.LABELS[int(v.ed.doc.find_layer(comp, int(lid)).get("label", 1))][1].lightened(0.2), true)
		match _drag:
			"shape":
				var a := _drag_from
				var b := _drag_now
				var rr := Rect2(a, b - a).abs()
				if v.ed.shape_kind == "ellipse":
					ci.draw_arc(rr.get_center(), maxf(1.0, rr.size.x * 0.5), 0, TAU, 40, UI.ACCENT_TEXT, 1.5, true)
				else:
					ci.draw_rect(rr, UI.ACCENT_TEXT, false, 1.5)
			"marquee":
				ci.draw_rect(Rect2(_drag_from, _drag_now - _drag_from).abs(), UI.ACCENT_TEXT, false, 1.0)
		if not _pen_pts.is_empty():
			var pts := PackedVector2Array()
			for p in _pen_pts:
				pts.append(to_screen(p))
			pts.append(_drag_now)
			ci.draw_polyline(pts, UI.ACCENT_TEXT, 1.5, true)
			for p in _pen_pts:
				ci.draw_rect(Rect2(to_screen(p) - Vector2(3, 3), Vector2(6, 6)), Color.WHITE)

	func _draw_layer_box(ci: CanvasItem, comp: Dictionary, lid: int, t: float, col: Color, handles: bool) -> void:
		var l: Dictionary = v.ed.doc.find_layer(comp, lid)
		if l.is_empty() or not Geo.layer_active(l, t, false) or String(l["type"]) == "audio":
			return
		var ev: Dictionary = v.ed.doc.eval_layer(l, t)
		var rect := Geo.layer_rect(v.ed.doc, l, ev)
		if rect.size == Vector2.ZERO:
			return
		var xf := Geo.world_xf(v.ed.doc, comp, l, t)
		var pts := PackedVector2Array()
		for p in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.position]:
			pts.append(to_screen(xf * p))
		ci.draw_polyline(pts, col, 1.5, true)
		if handles:
			for hp in handle_points(rect):
				var sp := to_screen(xf * hp)
				ci.draw_rect(Rect2(sp - Vector2(4, 4), Vector2(8, 8)), col)
			var a := to_screen(xf * (ev["anchor"] as Vector2))
			ci.draw_arc(a, 7.0, 0, TAU, 20, col, 1.5, true)
			ci.draw_line(a - Vector2(11, 0), a + Vector2(11, 0), col, 1.5)
			ci.draw_line(a - Vector2(0, 11), a + Vector2(0, 11), col, 1.5)

	static func handle_points(rect: Rect2) -> Array:
		var c := rect.get_center()
		return [rect.position, Vector2(c.x, rect.position.y), Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, c.y),
			rect.end, Vector2(c.x, rect.end.y), Vector2(rect.position.x, rect.end.y), Vector2(rect.position.x, c.y)]

	# --- hit testing
	func pick(pos: Vector2) -> int:
		var comp: Dictionary = v.ed.comp()
		var t: float = v.ed.time
		var solo := Geo.any_solo(comp)
		for l in comp.get("layers", []):
			if bool(l["locked"]) or not Geo.layer_active(l, t, solo) or String(l["type"]) == "audio":
				continue
			var ev: Dictionary = v.ed.doc.eval_layer(l, t)
			var rect := Geo.layer_rect(v.ed.doc, l, ev)
			if rect.size == Vector2.ZERO:
				continue
			var local := Geo.world_xf(v.ed.doc, comp, l, t).affine_inverse() * pos
			if rect.grow(4.0 / zoom).has_point(local):
				return int(l["id"])
		return 0

	func _handle_at(spos: Vector2) -> int:
		if v.ed.sel.size() != 1:
			return -1
		var comp: Dictionary = v.ed.comp()
		var l: Dictionary = v.ed.doc.find_layer(comp, int(v.ed.sel[0]))
		if l.is_empty() or bool(l["locked"]):
			return -1
		var ev: Dictionary = v.ed.doc.eval_layer(l, v.ed.time)
		var rect := Geo.layer_rect(v.ed.doc, l, ev)
		var xf := Geo.world_xf(v.ed.doc, comp, l, v.ed.time)
		var hs := handle_points(rect)
		for i in hs.size():
			if to_screen(xf * hs[i]).distance_to(spos) < 7.0:
				return i
		return -1

	# --- input
	func _gui_input(event: InputEvent) -> void:
		if v.ed.comp().is_empty():
			return
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			mouse_comp = to_comp(mm.position)
			v.ed.set_pointer(mouse_comp)
			_drag_now = mm.position
			if _drag != "":
				_on_drag(mm)
			else:
				var h := pick(mouse_comp) if v.ed.tool == "select" else 0
				if h != _hover_layer:
					_hover_layer = h
					_overlay.queue_redraw()
				if not _pen_pts.is_empty():
					_overlay.queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				var f := 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
				set_zoom(zoom * f, mb.position)
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					_drag = "pan"
					_drag_from = mb.position
					_drag_data = {"pan": pan}
				else:
					_drag = ""
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				if mb.pressed:
					_on_press(mb)
				else:
					_on_release(mb)
				accept_event()

	func _on_press(mb: InputEventMouseButton) -> void:
		var ed = v.ed
		var tool: String = ed.tool
		if _space or tool == "hand":
			_drag = "pan"
			_drag_from = mb.position
			_drag_data = {"pan": pan}
			return
		var cp := to_comp(mb.position)
		match tool:
			"zoom":
				set_zoom(zoom * (0.5 if mb.alt_pressed else 2.0), mb.position)
			"select":
				var h := _handle_at(mb.position)
				if h >= 0:
					_begin_transform("scale", cp, h)
					return
				if mb.double_click:
					var dl := pick(cp)
					if dl != 0 and String(ed.doc.find_layer(ed.comp(), dl)["type"]) == "text":
						edit_text(dl)
						return
				var hit := pick(cp)
				if hit == 0:
					if not mb.shift_pressed:
						ed.select_layers([])
					_drag = "marquee"
					_drag_from = mb.position
					_drag_now = mb.position
					return
				if mb.shift_pressed or mb.ctrl_pressed:
					ed.toggle_select(hit)
				elif not ed.sel.has(hit):
					ed.select_layers([hit])
				_begin_transform("move", cp, -1)
			"rotate":
				if ed.sel.is_empty():
					var rh := pick(cp)
					if rh != 0:
						ed.select_layers([rh])
				_begin_transform("rotate", cp, -1)
			"anchor":
				if ed.sel.is_empty():
					var ah := pick(cp)
					if ah != 0:
						ed.select_layers([ah])
				_begin_transform("anchor", cp, -1)
			"shape":
				_drag = "shape"
				_drag_from = mb.position
				_drag_now = mb.position
			"pen":
				if not _pen_pts.is_empty() and to_screen(_pen_pts[0]).distance_to(mb.position) < 8.0 and _pen_pts.size() >= 3:
					finish_pen(true)
				else:
					_pen_pts.append(cp)
					_overlay.queue_redraw()
			"text":
				var tl := pick(cp)
				if tl != 0 and String(ed.doc.find_layer(ed.comp(), tl)["type"]) == "text":
					ed.select_layers([tl])
					edit_text(tl)
				else:
					var nl: Dictionary = ed.add_layer("text", {"position": cp, "text": "Text"})
					if not nl.is_empty():
						edit_text(int(nl["id"]))

	func _begin_transform(kind: String, cp: Vector2, handle: int) -> void:
		var ed = v.ed
		var comp: Dictionary = ed.comp()
		_drag = kind
		_drag_from = cp
		_drag_data = {"handle": handle, "items": []}
		ed.push_undo("xform")
		for lid in ed.sel:
			var l: Dictionary = ed.doc.find_layer(comp, int(lid))
			if l.is_empty() or bool(l["locked"]):
				continue
			var ev: Dictionary = ed.doc.eval_layer(l, ed.time)
			var pxf := Transform2D.IDENTITY
			var pid := int(l["parent"])
			if pid != 0:
				var par: Dictionary = ed.doc.find_layer(comp, pid)
				if not par.is_empty():
					pxf = Geo.world_xf(ed.doc, comp, par, ed.time)
			(_drag_data["items"] as Array).append({"id": int(lid), "ev": ev, "world": Geo.world_xf(ed.doc, comp, l, ed.time), "pxf": pxf,
				"rect": Geo.layer_rect(ed.doc, l, ev)})

	func _on_drag(mm: InputEventMouseMotion) -> void:
		var ed = v.ed
		var cp := to_comp(mm.position)
		match _drag:
			"pan":
				pan = (_drag_data["pan"] as Vector2) + (mm.position - _drag_from)
				fit_mode = false
				_after_zoom()
			"move":
				var d := cp - _drag_from
				if mm.shift_pressed:
					if absf(d.x) > absf(d.y):
						d.y = 0
					else:
						d.x = 0
				for it in _drag_data["items"]:
					var pd: Vector2 = (it["pxf"] as Transform2D).affine_inverse().basis_xform(d)
					ed.set_prop_live(int(it["id"]), "position", (it["ev"]["position"] as Vector2) + pd)
			"scale":
				var h: int = _drag_data["handle"]
				for it in _drag_data["items"]:
					var rect: Rect2 = it["rect"]
					var hp: Vector2 = handle_points(rect)[h]
					var inv: Transform2D = (it["world"] as Transform2D).affine_inverse()
					var a: Vector2 = it["ev"]["anchor"]
					var m: Vector2 = inv * cp
					var den := hp - a
					var sc: Vector2 = it["ev"]["scale"]
					var k := Vector2(1, 1)
					if absf(den.x) > 0.001 and h not in [1, 5]:
						k.x = (m.x - a.x) / den.x
					if absf(den.y) > 0.001 and h not in [3, 7]:
						k.y = (m.y - a.y) / den.y
					if mm.shift_pressed or h in [0, 2, 4, 6]:
						if mm.shift_pressed:
							var u := maxf(absf(k.x), absf(k.y))
							k = Vector2(signf(k.x) * u, signf(k.y) * u)
					ed.set_prop_live(int(it["id"]), "scale", Vector2(sc.x * k.x, sc.y * k.y))
			"rotate":
				for it in _drag_data["items"]:
					var w: Transform2D = it["world"]
					var center: Vector2 = w * (it["ev"]["anchor"] as Vector2)
					var a0 := (_drag_from - center).angle()
					var a1 := (cp - center).angle()
					var dd := rad_to_deg(a1 - a0)
					if mm.shift_pressed:
						dd = snappedf(dd, 45.0)
					ed.set_prop_live(int(it["id"]), "rotation", float(it["ev"]["rotation"]) + dd)
			"anchor":
				for it in _drag_data["items"]:
					var inv2: Transform2D = (it["world"] as Transform2D).affine_inverse()
					var dl: Vector2 = inv2 * cp - inv2 * _drag_from
					var ev: Dictionary = it["ev"]
					var na: Vector2 = (ev["anchor"] as Vector2) + dl
					var local_move: Vector2 = Geo.local_xf(ev).basis_xform(dl)
					ed.set_prop_live(int(it["id"]), "anchor", na)
					ed.set_prop_live(int(it["id"]), "position", (ev["position"] as Vector2) + local_move)
			"shape", "marquee":
				_overlay.queue_redraw()

	func _on_release(mb: InputEventMouseButton) -> void:
		var ed = v.ed
		var was := _drag
		_drag = ""
		match was:
			"shape":
				var a := to_comp(_drag_from)
				var b := to_comp(mb.position)
				var rr := Rect2(a, b - a).abs()
				var kind: String = ed.shape_kind
				if rr.size.x < 3 and rr.size.y < 3:
					rr = Rect2(a - Vector2(100, 100), Vector2(200, 200))
				var sz := rr.size
				if mb.shift_pressed or kind in ["polygon", "star", "ticks"]:
					var u := maxf(sz.x, sz.y)
					sz = Vector2(u, u)
				if kind == "line":
					sz = Vector2(maxf(sz.x, 20.0), 0)
				ed.add_layer("shape", {"kind": kind, "size": sz, "position": rr.get_center()})
			"marquee":
				var rect := Rect2(_drag_from, mb.position - _drag_from).abs()
				if rect.size.length() > 3.0:
					var hits: Array = []
					var comp: Dictionary = ed.comp()
					var solo := Geo.any_solo(comp)
					for l in comp["layers"]:
						if bool(l["locked"]) or not Geo.layer_active(l, ed.time, solo):
							continue
						var ev: Dictionary = ed.doc.eval_layer(l, ed.time)
						var lr := Geo.layer_rect(ed.doc, l, ev)
						if lr.size == Vector2.ZERO:
							continue
						var c := to_screen(Geo.world_xf(ed.doc, comp, l, ed.time) * lr.get_center())
						if rect.has_point(c):
							hits.append(int(l["id"]))
					ed.select_layers(hits)
			"move", "scale", "rotate", "anchor":
				ed.commit_edit()
		_overlay.queue_redraw()

	func finish_pen(closed: bool) -> void:
		if _pen_pts.size() >= 2:
			var c := Vector2.ZERO
			for p in _pen_pts:
				c += p
			c /= float(_pen_pts.size())
			var rel: Array = []
			for p in _pen_pts:
				rel.append(p - c)
			v.ed.add_layer("shape", {"kind": "path", "pts": rel, "closed": closed, "position": c})
		_pen_pts = []
		_overlay.queue_redraw()

	func cancel_pen() -> void:
		_pen_pts = []
		_overlay.queue_redraw()

	func edit_text(lid: int) -> void:
		var ed = v.ed
		var l: Dictionary = ed.doc.find_layer(ed.comp(), lid)
		if l.is_empty() or _text_edit != null:
			return
		_text_layer = lid
		_text_edit = TextEdit.new()
		_text_edit.text = String(l["text"]["text"])
		var ev: Dictionary = ed.doc.eval_layer(l, ed.time)
		var p := to_screen(Geo.world_xf(ed.doc, ed.comp(), l, ed.time) * Vector2.ZERO)
		_text_edit.position = p - Vector2(100, 24)
		_text_edit.custom_minimum_size = Vector2(260, 70)
		_text_edit.size = Vector2(260, 70)
		_text_edit.focus_exited.connect(end_text_edit)
		_text_edit.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
				end_text_edit())
		add_child(_text_edit)
		_text_edit.grab_focus()
		_text_edit.select_all()

	func end_text_edit() -> void:
		if _text_edit == null:
			return
		var te := _text_edit
		_text_edit = null
		var ed = v.ed
		var txt := te.text
		te.queue_free()
		var l: Dictionary = ed.doc.find_layer(ed.comp(), _text_layer)
		if not l.is_empty() and txt != String(l["text"]["text"]):
			ed.push_undo("")
			l["text"]["text"] = txt
			if String(l["name"]).begins_with("Text "):
				l["name"] = txt.split("\n")[0].substr(0, 40)
			ed.layer_changed("structure")

	func _unhandled_key_input(event: InputEvent) -> void:
		pass

	func set_space(on: bool) -> void:
		_space = on
		mouse_default_cursor_shape = Control.CURSOR_DRAG if on else Control.CURSOR_ARROW

	# --- drop from the project panel
	func _can_drop_data(_pos: Vector2, data) -> bool:
		return data is Dictionary and data.has("ec_item")

	func _drop_data(pos: Vector2, data) -> void:
		v.ed.add_item_layer(int(data["ec_item"]), to_comp(pos))
