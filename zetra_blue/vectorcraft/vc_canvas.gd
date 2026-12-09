@tool
extends Control
## The VectorCraft canvas: draws the document and handles every tool.
## State lives in the editor (`ed`); this control owns only the interaction in progress (`_drag`) and its overlays.

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")
const G := preload("res://addons/zetra_blue/vectorcraft/vc_geo.gd")
const R := preload("res://addons/zetra_blue/vectorcraft/vc_render.gd")
const I := preload("res://addons/zetra_blue/vectorcraft/vc_icons.gd")
const W := preload("res://addons/zetra_blue/vectorcraft/vc_widgets.gd")
const Cmds := preload("res://addons/zetra_blue/vectorcraft/vc_cmds.gd")

const RULER := 18.0
const HANDLE := 4.0
const TEMP_ID := -9999
const COL_SEL := Color(0.22, 0.52, 1.0)
const COL_SNAP := Color(1.0, 0.25, 0.75)
const COL_GUIDE := Color(0.2, 0.8, 0.9)

var ed
var _drag: Dictionary = {}
var _mouse := Vector2.ZERO
var _space := false
var _preview: Dictionary = {}
var _stroke_pts := PackedVector2Array()
var _pen_id := -1
var _pen_drag := false
var _snap_marks: Array = []
var _anchor_cache: Array = []
var _anchor_rev := -1
var _snap_targets: Dictionary = {}
var _origin: Variant = null
var _text_edit: TextEdit
var _text_id := -1
var _dimst := 0
var _dim: Dictionary = {}
var _blend_first := -1
var _mesh_sel := Vector2i(-1, -1)
var _rev_seen := -1
var _ctx_bar: HBoxContainer
var _shape_sides := 6
var _last_click_ms := 0
var _last_click_pos := Vector2.ZERO


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(300, 200)


func _ready() -> void:
	_text_edit = TextEdit.new()
	_text_edit.visible = false
	_text_edit.custom_minimum_size = Vector2(160, 40)
	_text_edit.text_changed.connect(_on_text_changed)
	add_child(_text_edit)
	_ctx_bar = HBoxContainer.new()
	_ctx_bar.visible = false
	var bg := PanelContainer.new()
	bg.visible = true
	add_child(_ctx_bar)
	var defs: Array = [["convert", "Convert to corner point", "corner"], ["curv", "Convert to smooth point", "smooth"], ["addpt", "Add anchor point", "add"],
		["delpt", "Remove anchor point", "del"], ["scissors", "Cut path at anchor", "cut"], ["link", "Join selected end points", "join"]]
	for d in defs:
		var b := W.IcoButton.new(String(d[0]), String(d[1]), Vector2(26, 26))
		b.flat_look = false
		b.pressed.connect(_ctx_action.bind(String(d[2])))
		_ctx_bar.add_child(b)
	resized.connect(queue_redraw)


func tool_entered(id: String) -> void:
	_drag = {}
	_preview = {}
	_stroke_pts = PackedVector2Array()
	_dimst = 0
	_blend_first = -1
	if id not in ["rotate", "scale", "reflect"]:
		_origin = null
	if id == "persp":
		var p: Dictionary = ed.doc.get("persp", {})
		if p.is_empty() or not bool(p.get("show", false)):
			if p.is_empty():
				ed.doc["persp"] = Cmds.persp_default(ed)
			else:
				p["show"] = true
			ed.touch()
	match id:
		"hand", "rview":
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		"select", "direct", "pselect", "lasso":
			mouse_default_cursor_shape = Control.CURSOR_ARROW
		"zoom":
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_:
			mouse_default_cursor_shape = Control.CURSOR_CROSS


func tool_leaving(_old: String, _new: String) -> void:
	_finish_pen()
	_finish_text()


# --- drawing ---------------------------------------------------------------------------------------------------------

func _dctx() -> Dictionary:
	return ed.dctx()


func _st(alpha: float = 1.0) -> Dictionary:
	return {"alpha": alpha, "outline": ed.outline_mode, "zoom": ed.zoom, "base": ed.view_xf(), "images": ed.images, "dctx": _dctx()}


func _draw() -> void:
	if ed == null or ed.doc.is_empty():
		return
	var t0: int = Time.get_ticks_usec()
	if _rev_seen != ed.rev:
		_rev_seen = ed.rev
		G.prune_cache(ed.idx)
	var xf: Transform2D = ed.view_xf()
	_draw_artboards(xf)
	draw_set_transform_matrix(xf)
	_draw_doc()
	if not _preview.is_empty():
		_draw_node(_preview, 1.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if ed.show_grid:
		_draw_grid()
	if ed.show_guides:
		_draw_guides()
	_draw_persp()
	_draw_overlays()
	_draw_tool_overlay()
	for m in _snap_marks:
		_draw_snap_mark(m)
	if ed.show_rulers and is_zero_approx(ed.vrot):
		_draw_rulers()
	_update_ctx_bar()
	ed.note_frame_ms(float(Time.get_ticks_usec() - t0) / 1000.0)


func _draw_artboards(xf: Transform2D) -> void:
	var abs_: Array = ed.doc["artboards"]
	var active: int = int(ed.doc.get("active_ab", 0))
	var font: Font = get_theme_default_font()
	for i in abs_.size():
		var a: Dictionary = abs_[i]
		var corners: Array = [Vector2(a["x"], a["y"]), Vector2(float(a["x"]) + float(a["w"]), a["y"]), Vector2(float(a["x"]) + float(a["w"]), float(a["y"]) + float(a["h"])), Vector2(a["x"], float(a["y"]) + float(a["h"]))]
		var pts := PackedVector2Array()
		for c in corners:
			pts.append(xf * (c as Vector2))
		var sh := PackedVector2Array()
		for c in pts:
			sh.append(c + Vector2(3, 3))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.28))
		draw_colored_polygon(pts, Color.WHITE)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed, Color(0, 0, 0, 0.55) if i != active or not ed.edit_artboards else COL_SEL, 1.0)
		var label_pos: Vector2 = xf * (corners[0] as Vector2) + Vector2(0, -5)
		if is_zero_approx(ed.vrot):
			draw_string(font, label_pos, String(a["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6))


func _draw_doc() -> void:
	var dc: Dictionary = _dctx()
	var iso_top: int = -1
	if ed.isolate >= 0:
		iso_top = int(ed._top_of(ed.node_of(ed.isolate)).get("id", -1))
	for layer in ed.doc["layers"]:
		if not bool(layer.get("vis", true)):
			continue
		for node in layer["items"]:
			var a := 1.0
			if iso_top >= 0 and D.nid(node) != iso_top:
				a = 0.3
			_draw_node(node, a, dc)


func _draw_node(node: Dictionary, alpha: float, dc: Dictionary = {}) -> void:
	if dc.is_empty():
		dc = _dctx()
	var st: Dictionary = _st(alpha)
	for leaf in G.leaves_of(node, dc):
		R.draw_leaf(self, leaf, st)


func _draw_grid() -> void:
	var step: float = ed.grid_size
	var px: float = step * ed.zoom
	if px < 4.0:
		return
	var inv: Transform2D = ed.view_xf().affine_inverse()
	var corners: Array = [inv * Vector2.ZERO, inv * Vector2(size.x, 0), inv * size, inv * Vector2(0, size.y)]
	var r := Rect2(corners[0], Vector2.ZERO)
	for c in corners:
		r = r.expand(c)
	var col := Color(0.5, 0.6, 0.8, 0.22)
	var x0: float = floorf(r.position.x / step) * step
	var y0: float = floorf(r.position.y / step) * step
	var xs: int = mini(int(r.size.x / step) + 2, 600)
	var ys: int = mini(int(r.size.y / step) + 2, 600)
	for i in xs:
		var x: float = x0 + i * step
		draw_line(ed.to_screen(Vector2(x, r.position.y)), ed.to_screen(Vector2(x, r.end.y)), col, 1.0)
	for j in ys:
		var y: float = y0 + j * step
		draw_line(ed.to_screen(Vector2(r.position.x, y)), ed.to_screen(Vector2(r.end.x, y)), col, 1.0)


func _draw_guides() -> void:
	var inv: Transform2D = ed.view_xf().affine_inverse()
	var corners: Array = [inv * Vector2.ZERO, inv * Vector2(size.x, 0), inv * size, inv * Vector2(0, size.y)]
	var r := Rect2(corners[0], Vector2.ZERO)
	for c in corners:
		r = r.expand(c)
	for g in ed.doc["guides"]:
		var kind: String = String(g.get("kind", ""))
		if kind == "h":
			draw_line(ed.to_screen(Vector2(r.position.x - 10, float(g["pos"]))), ed.to_screen(Vector2(r.end.x + 10, float(g["pos"]))), COL_GUIDE, 1.0)
		elif kind == "v":
			draw_line(ed.to_screen(Vector2(float(g["pos"]), r.position.y - 10)), ed.to_screen(Vector2(float(g["pos"]), r.end.y + 10)), COL_GUIDE, 1.0)
		elif kind == "path":
			var pl := PackedVector2Array()
			for q in g["poly"]:
				pl.append(ed.to_screen(Vector2(float(q[0]), float(q[1]))))
			if bool(g.get("closed", false)) and pl.size() > 0:
				pl.append(pl[0])
			if pl.size() >= 2:
				draw_polyline(pl, COL_GUIDE, 1.0)


func _draw_persp() -> void:
	var p: Dictionary = ed.doc.get("persp", {})
	if p.is_empty() or not bool(p.get("show", false)):
		return
	var planes: Dictionary = G.persp_planes(p)
	var active: String = String(p.get("active", "left"))
	var cols := {"left": Color(0.95, 0.5, 0.15), "right": Color(0.2, 0.7, 0.35), "floor": Color(0.35, 0.55, 1.0)}
	for pname in ["floor", "left", "right"]:
		var pl: Dictionary = planes[pname]
		var col: Color = cols[pname]
		col.a = 0.55 if pname == active else 0.22
		var m: Array = pl["m"]
		var n := 10
		for i in range(n + 1):
			var t: float = float(i) / n
			draw_line(ed.to_screen(M.proj_apply(m, t, 0.0)), ed.to_screen(M.proj_apply(m, t, 1.0)), col, 1.0)
			draw_line(ed.to_screen(M.proj_apply(m, 0.0, t)), ed.to_screen(M.proj_apply(m, 1.0, t)), col, 1.0)
	var hy: float = float(p.get("hy", 280.0))
	draw_line(ed.to_screen(Vector2(float(p["vpl"]) - 400.0, hy)), ed.to_screen(Vector2(float(p["vpr"]) + 400.0, hy)), Color(1, 0.4, 0.4, 0.55), 1.0)
	if ed.tool == "persp":
		for h in _persp_handles(p):
			var sp: Vector2 = ed.to_screen(h["p"])
			draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color.WHITE)
			draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color(0.8, 0.2, 0.2), false, 1.5)
	if ed.tool in ["persp", "pselect"]:
		_draw_plane_widget(active)


func _draw_plane_widget(active: String) -> void:
	var o := Vector2(size.x - 70.0, 24.0)
	var s := 18.0
	var top := PackedVector2Array([o + Vector2(0, 0), o + Vector2(s * 1.0, -s * 0.5), o + Vector2(0, -s), o + Vector2(-s, -s * 0.5)])
	var left := PackedVector2Array([o + Vector2(-s, -s * 0.5), o + Vector2(0, 0), o + Vector2(0, s), o + Vector2(-s, s * 0.5)])
	var right := PackedVector2Array([o + Vector2(0, 0), o + Vector2(s, -s * 0.5), o + Vector2(s, s * 0.5), o + Vector2(0, s)])
	var faces := {"floor": top, "left": left, "right": right}
	var cols := {"left": Color(0.95, 0.5, 0.15), "right": Color(0.2, 0.7, 0.35), "floor": Color(0.35, 0.55, 1.0)}
	for k in faces:
		var c: Color = cols[k]
		c.a = 0.9 if k == active else 0.35
		draw_colored_polygon(faces[k], c)
		var pl: PackedVector2Array = faces[k]
		draw_polyline(PackedVector2Array([pl[0], pl[1], pl[2], pl[3], pl[0]]), Color(0, 0, 0, 0.6), 1.0)


func _plane_widget_hit(pos: Vector2) -> String:
	var o := Vector2(size.x - 70.0, 24.0)
	var s := 18.0
	var faces := {"floor": PackedVector2Array([o, o + Vector2(s, -s * 0.5), o + Vector2(0, -s), o + Vector2(-s, -s * 0.5)]),
		"left": PackedVector2Array([o + Vector2(-s, -s * 0.5), o, o + Vector2(0, s), o + Vector2(-s, s * 0.5)]),
		"right": PackedVector2Array([o, o + Vector2(s, -s * 0.5), o + Vector2(s, s * 0.5), o + Vector2(0, s)])}
	for k in faces:
		if Geometry2D.is_point_in_polygon(pos, faces[k]):
			return String(k)
	return ""


func _persp_handles(p: Dictionary) -> Array:
	var cx: float = float(p.get("cx", 400.0))
	var gy: float = float(p.get("gy", 520.0))
	var hy: float = float(p.get("hy", 280.0))
	var h: float = float(p.get("h", 300.0))
	var g := Vector2(cx, gy)
	var fl: Vector2 = g + (Vector2(float(p["vpl"]), hy) - g) * float(p.get("sl", 0.55))
	var fr: Vector2 = g + (Vector2(float(p["vpr"]), hy) - g) * float(p.get("sr", 0.55))
	return [{"k": "vpl", "p": Vector2(float(p["vpl"]), hy)}, {"k": "vpr", "p": Vector2(float(p["vpr"]), hy)}, {"k": "ground", "p": g},
		{"k": "height", "p": Vector2(cx, gy - h)}, {"k": "sl", "p": fl}, {"k": "sr", "p": fr}, {"k": "horizon", "p": Vector2(cx, hy)}]


func _draw_snap_mark(m: Dictionary) -> void:
	if String(m["axis"]) == "x":
		var sx: Vector2 = ed.to_screen(Vector2(float(m["v"]), 0.0))
		draw_line(Vector2(sx.x, 0), Vector2(sx.x, size.y), COL_SNAP, 1.0)
	else:
		var sy: Vector2 = ed.to_screen(Vector2(0.0, float(m["v"])))
		draw_line(Vector2(0, sy.y), Vector2(size.x, sy.y), COL_SNAP, 1.0)


func _poly_screen(poly: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(ed.to_screen(p))
	if closed and out.size() > 0:
		out.append(out[0])
	return out


func _draw_overlays() -> void:
	var nodes: Array = ed.sel_nodes()
	var dc: Dictionary = _dctx()
	for n in nodes:
		var nid_: int = D.nid(n)
		var top: Dictionary = ed._top_of(n)
		for leaf in G.leaves_of(top, dc):
			if bool(leaf.get("shadow", false)) or not (leaf["path"] as Array).has(nid_):
				continue
			if String(leaf["kind"]) == "shape" or String(leaf["kind"]) == "image":
				for o in leaf["outs"]:
					var pl: PackedVector2Array = _poly_screen(o["poly"], bool(o["closed"]))
					if pl.size() >= 2:
						draw_polyline(pl, COL_SEL, 1.0)
			else:
				var b: Rect2 = leaf.get("bounds", Rect2())
				draw_rect(Rect2(ed.to_screen(b.position), b.size * ed.zoom), COL_SEL, false, 1.0)
	if ed.tool in ["select", "scale", "rotate", "reflect", "pselect"] and not nodes.is_empty() and ed.show_bbox:
		_draw_bbox()
	if ed.tool == "direct" or ed.tool == "convert" or ed.tool == "addpt" or ed.tool == "delpt" or ed.tool == "scissors":
		_draw_anchors()
	if ed.tool in ["direct", "mesh"]:
		_draw_mesh_points()
	if ed.tool == "direct":
		_draw_env_points()
	if ed.tool in ["rotate", "scale", "reflect"] and not nodes.is_empty():
		var o: Vector2 = ed.to_screen(_xf_origin())
		draw_circle(o, 5.0, Color(1, 1, 1, 0.9))
		draw_arc(o, 5.0, 0, TAU, 16, Color(0, 0, 0, 0.8), 1.5)
		draw_line(o + Vector2(-9, 0), o + Vector2(9, 0), Color(0, 0, 0, 0.8), 1.0)
		draw_line(o + Vector2(0, -9), o + Vector2(0, 9), Color(0, 0, 0, 0.8), 1.0)
	_draw_repeat_handle()


func _bbox_info() -> Dictionary:
	var b: Rect2 = ed.sel_bounds(false)
	if b.size == Vector2.ZERO and b.position == Vector2.ZERO:
		return {}
	var pts: Array = [b.position, Vector2(b.get_center().x, b.position.y), Vector2(b.end.x, b.position.y), Vector2(b.end.x, b.get_center().y),
		b.end, Vector2(b.get_center().x, b.end.y), Vector2(b.position.x, b.end.y), Vector2(b.position.x, b.get_center().y)]
	return {"rect": b, "pts": pts}


func _draw_bbox() -> void:
	var info: Dictionary = _bbox_info()
	if info.is_empty():
		return
	var pts: Array = info["pts"]
	var sp: Array = []
	for p in pts:
		sp.append(ed.to_screen(p))
	var loop := PackedVector2Array([sp[0], sp[2], sp[4], sp[6], sp[0]])
	draw_polyline(loop, COL_SEL, 1.0)
	var show_handles: bool = ed.tool in ["select", "pselect"]
	if show_handles:
		for p in sp:
			draw_rect(Rect2(p - Vector2(HANDLE, HANDLE), Vector2(HANDLE, HANDLE) * 2.0), Color.WHITE)
			draw_rect(Rect2(p - Vector2(HANDLE, HANDLE), Vector2(HANDLE, HANDLE) * 2.0), COL_SEL, false, 1.0)


func _bbox_hit(pos: Vector2) -> Dictionary:
	var info: Dictionary = _bbox_info()
	if info.is_empty():
		return {}
	var pts: Array = info["pts"]
	for i in pts.size():
		var sp: Vector2 = ed.to_screen(pts[i])
		if sp.distance_to(pos) <= HANDLE + 3.0:
			return {"h": i, "rect": info["rect"]}
	for i in [0, 2, 4, 6]:
		var sp2: Vector2 = ed.to_screen(pts[i])
		if sp2.distance_to(pos) <= 16.0:
			return {"h": -1 - i, "rect": info["rect"]}
	return {}


func _xf_origin() -> Vector2:
	if _origin != null:
		return _origin
	return ed.sel_bounds(false).get_center()


# --- anchors ------------------------------------------------------------------------------------------------------------------------

func _subs_of(node: Dictionary) -> Array:
	match String(node.get("type", "")):
		"path":
			return node["subs"]
		"rect":
			return [M.sub_rect(float(node["x"]), float(node["y"]), float(node["w"]), float(node["h"]), float(node.get("r", 0.0)))]
		"ellipse":
			return [M.sub_ellipse(float(node["cx"]), float(node["cy"]), float(node["rx"]), float(node["ry"]))]
	return []


func _editable_nodes() -> Array:
	var out: Array = []
	for n in ed.sel_nodes():
		_collect_paths(n, out)
	return out


func _collect_paths(n: Dictionary, out: Array) -> void:
	var t: String = String(n.get("type", ""))
	if t in ["path", "rect", "ellipse"]:
		out.append(n)
	for k in n.get("kids", []):
		_collect_paths(k, out)


func _draw_anchors() -> void:
	for n in _editable_nodes():
		var id: int = D.nid(n)
		var subs: Array = _subs_of(n)
		var chosen: Dictionary = ed.asel.get(id, {})
		for si in subs.size():
			var pts: Array = subs[si]["pts"]
			for pi in pts.size():
				var a: Array = pts[pi]
				var key := "%d:%d" % [si, pi]
				var sp: Vector2 = ed.to_screen(Vector2(a[0], a[1]))
				var on: bool = chosen.has(key)
				var near_on := on
				if not near_on:
					# neighbours of a selected anchor show handles too
					for off in [-1, 1]:
						var nk := "%d:%d" % [si, posmod(pi + off, pts.size())]
						if chosen.has(nk):
							near_on = true
				if near_on:
					for hk in [[2, 3], [4, 5]]:
						var hx: float = float(a[hk[0]])
						var hy: float = float(a[hk[1]])
						if hx != 0.0 or hy != 0.0:
							var hp: Vector2 = ed.to_screen(Vector2(float(a[0]) + hx, float(a[1]) + hy))
							draw_line(sp, hp, Color(0.4, 0.4, 0.4, 0.9), 1.0)
							draw_circle(hp, 3.0, Color.WHITE)
							draw_arc(hp, 3.0, 0, TAU, 12, Color(0.2, 0.2, 0.2), 1.0)
				var r := Rect2(sp - Vector2(3.5, 3.5), Vector2(7, 7))
				draw_rect(r, COL_SEL if on else Color.WHITE)
				draw_rect(r, COL_SEL if not on else Color.WHITE, false, 1.0)
				if on:
					draw_rect(r, Color(0.05, 0.2, 0.55), false, 1.0)


func _anchor_hit(pos: Vector2) -> Dictionary:
	## handle dots of selected anchors first, then anchors
	for n in _editable_nodes():
		var id: int = D.nid(n)
		var chosen: Dictionary = ed.asel.get(id, {})
		var subs: Array = _subs_of(n)
		for si in subs.size():
			var pts: Array = subs[si]["pts"]
			for pi in pts.size():
				var a: Array = pts[pi]
				var near_on := false
				for off in [0, -1, 1]:
					if chosen.has("%d:%d" % [si, posmod(pi + off, pts.size())]):
						near_on = true
				if not near_on:
					continue
				for which in [["in", 2, 3], ["out", 4, 5]]:
					var hx: float = float(a[which[1]])
					var hy: float = float(a[which[2]])
					if hx == 0.0 and hy == 0.0:
						continue
					if ed.to_screen(Vector2(float(a[0]) + hx, float(a[1]) + hy)).distance_to(pos) <= 6.0:
						return {"kind": "handle", "id": id, "si": si, "pi": pi, "which": String(which[0])}
	for n in _editable_nodes():
		var id2: int = D.nid(n)
		var subs2: Array = _subs_of(n)
		for si in subs2.size():
			var pts2: Array = subs2[si]["pts"]
			for pi in range(pts2.size() - 1, -1, -1):
				var a2: Array = pts2[pi]
				if ed.to_screen(Vector2(a2[0], a2[1])).distance_to(pos) <= 7.0:
					return {"kind": "anchor", "id": id2, "si": si, "pi": pi}
	return {}


func _segment_hit(pos: Vector2) -> Dictionary:
	var p: Vector2 = ed.to_doc(pos)
	var best := {}
	var best_d: float = 6.0 / ed.zoom
	for n in _editable_nodes():
		var subs: Array = _subs_of(n)
		for si in subs.size():
			var res: Dictionary = M.nearest_on_sub(subs[si], p)
			if float(res["d"]) < best_d and int(res["seg"]) >= 0:
				best_d = float(res["d"])
				best = {"kind": "segment", "id": D.nid(n), "si": si, "seg": int(res["seg"]), "t": float(res["t"]), "p": res["p"]}
	return best


func has_anchor_selection() -> bool:
	for k in ed.asel:
		if not (ed.asel[k] as Dictionary).is_empty():
			return true
	return false


func _ensure_path(node: Dictionary) -> void:
	if String(node.get("type", "")) in ["rect", "ellipse"]:
		D.to_path(node)


func delete_anchors() -> void:
	ed.push_undo()
	for key in ed.asel.keys():
		var node: Dictionary = ed.node_of(int(key))
		if node.is_empty():
			continue
		_ensure_path(node)
		var chosen: Dictionary = ed.asel[key]
		var subs: Array = node["subs"]
		for si in range(subs.size() - 1, -1, -1):
			var pts: Array = subs[si]["pts"]
			for pi in range(pts.size() - 1, -1, -1):
				if chosen.has("%d:%d" % [si, pi]):
					pts.remove_at(pi)
			if pts.size() < 2:
				subs.remove_at(si)
		if subs.is_empty():
			Cmds.remove_node(ed, int(key))
	ed.asel.clear()
	ed.touch()


func _ctx_action(what: String) -> void:
	if not has_anchor_selection():
		return
	if what == "del":
		delete_anchors()
		return
	ed.push_undo()
	for key in ed.asel.keys():
		var node: Dictionary = ed.node_of(int(key))
		if node.is_empty():
			continue
		_ensure_path(node)
		for ak in (ed.asel[key] as Dictionary).keys():
			var parts: PackedStringArray = String(ak).split(":")
			var si: int = int(parts[0])
			var pi: int = int(parts[1])
			var sub: Dictionary = node["subs"][si]
			match what:
				"corner":
					var a: Array = sub["pts"][pi]
					a[2] = 0.0
					a[3] = 0.0
					a[4] = 0.0
					a[5] = 0.0
				"smooth":
					_make_smooth(sub, pi)
				"add":
					pass
				"cut":
					_cut_at(node, si, pi)
					break
	if what == "join":
		Cmds.path_join(ed)
	ed.touch()


func _make_smooth(sub: Dictionary, pi: int) -> void:
	var pts: Array = sub["pts"]
	var n: int = pts.size()
	var a: Array = pts[pi]
	var prev: Array = pts[(pi - 1 + n) % n] if (bool(sub["closed"]) or pi > 0) else a
	var nxt: Array = pts[(pi + 1) % n] if (bool(sub["closed"]) or pi < n - 1) else a
	var v := Vector2(nxt[0], nxt[1]) - Vector2(prev[0], prev[1])
	if v.length() < 0.001:
		return
	var d: Vector2 = v.normalized()
	var lo: float = Vector2(a[0], a[1]).distance_to(Vector2(nxt[0], nxt[1])) / 3.0
	var li: float = Vector2(a[0], a[1]).distance_to(Vector2(prev[0], prev[1])) / 3.0
	a[2] = -d.x * li
	a[3] = -d.y * li
	a[4] = d.x * lo
	a[5] = d.y * lo


func _cut_at(node: Dictionary, si: int, pi: int) -> void:
	var sub: Dictionary = node["subs"][si]
	var pts: Array = sub["pts"]
	var made: Array = []
	if bool(sub["closed"]):
		var rot: Array = []
		for k in pts.size():
			rot.append((pts[(pi + k) % pts.size()] as Array).duplicate())
		var first: Array = (pts[pi] as Array).duplicate()
		rot.append(first)
		rot[0][2] = 0.0
		rot[0][3] = 0.0
		rot[rot.size() - 1][4] = 0.0
		rot[rot.size() - 1][5] = 0.0
		(node["subs"] as Array)[si] = {"closed": false, "pts": rot}
		return
	if pi == 0 or pi == pts.size() - 1:
		return
	var left: Array = []
	var right: Array = []
	for k in range(0, pi + 1):
		left.append((pts[k] as Array).duplicate())
	for k in range(pi, pts.size()):
		right.append((pts[k] as Array).duplicate())
	left[left.size() - 1][4] = 0.0
	left[left.size() - 1][5] = 0.0
	right[0][2] = 0.0
	right[0][3] = 0.0
	(node["subs"] as Array)[si] = {"closed": false, "pts": left}
	(node["subs"] as Array).insert(si + 1, {"closed": false, "pts": right})
	made.append(1)


func _update_ctx_bar() -> void:
	if _ctx_bar == null:
		return
	var show: bool = ed.tool == "direct" and has_anchor_selection()
	_ctx_bar.visible = show
	if not show:
		return
	var c := Vector2.ZERO
	var cnt := 0
	for key in ed.asel:
		var node: Dictionary = ed.node_of(int(key))
		if node.is_empty():
			continue
		var subs: Array = _subs_of(node)
		for ak in (ed.asel[key] as Dictionary):
			var parts: PackedStringArray = String(ak).split(":")
			if int(parts[0]) < subs.size() and int(parts[1]) < (subs[int(parts[0])]["pts"] as Array).size():
				var a: Array = subs[int(parts[0])]["pts"][int(parts[1])]
				c += Vector2(a[0], a[1])
				cnt += 1
	if cnt == 0:
		_ctx_bar.visible = false
		return
	c /= float(cnt)
	var sp: Vector2 = ed.to_screen(c)
	_ctx_bar.reset_size()
	var pos: Vector2 = sp + Vector2(-_ctx_bar.size.x * 0.5, 26.0)
	pos.x = clampf(pos.x, 4.0, maxf(4.0, size.x - _ctx_bar.size.x - 4.0))
	pos.y = clampf(pos.y, 4.0, maxf(4.0, size.y - _ctx_bar.size.y - 4.0))
	_ctx_bar.position = pos


# --- mesh and envelope points ---------------------------------------------------------------------------------------------------

func _mesh_nodes() -> Array:
	var out: Array = []
	for n in ed.sel_nodes():
		if String(n.get("type", "")) == "mesh":
			out.append(n)
	return out


func _draw_mesh_points() -> void:
	for n in _mesh_nodes():
		var rows: int = int(n["rows"])
		var cols: int = int(n["cols"])
		var pts: Array = n["pts"]
		for j in rows:
			for i in cols:
				var a: Array = pts[j * cols + i]
				var sp: Vector2 = ed.to_screen(Vector2(a[0], a[1]))
				if i < cols - 1:
					var b: Array = pts[j * cols + i + 1]
					draw_line(sp, ed.to_screen(Vector2(b[0], b[1])), Color(0.1, 0.1, 0.1, 0.55), 1.0)
				if j < rows - 1:
					var c: Array = pts[(j + 1) * cols + i]
					draw_line(sp, ed.to_screen(Vector2(c[0], c[1])), Color(0.1, 0.1, 0.1, 0.55), 1.0)
		for j in rows:
			for i in cols:
				var a2: Array = pts[j * cols + i]
				var sp2: Vector2 = ed.to_screen(Vector2(a2[0], a2[1]))
				var sel_here: bool = _mesh_sel == Vector2i(D.nid(n), j * cols + i)
				draw_rect(Rect2(sp2 - Vector2(4, 4), Vector2(8, 8)), M.col(a2[2]))
				draw_rect(Rect2(sp2 - Vector2(4, 4), Vector2(8, 8)), COL_SEL if sel_here else Color(0, 0, 0, 0.85), false, 2.0 if sel_here else 1.0)


func _mesh_hit(pos: Vector2) -> Vector2i:
	for n in _mesh_nodes():
		var pts: Array = n["pts"]
		for k in pts.size():
			if ed.to_screen(Vector2(pts[k][0], pts[k][1])).distance_to(pos) <= 7.0:
				return Vector2i(D.nid(n), k)
	return Vector2i(-1, -1)


func _env_nodes() -> Array:
	var out: Array = []
	for n in ed.sel_nodes():
		if not D.fx_of(n, "envmesh").is_empty():
			out.append(n)
	return out


func _env_pos(fx: Dictionary, i: int, j: int) -> Vector2:
	var box: Array = fx["box"]
	var rows: int = int(fx["rows"])
	var cols: int = int(fx["cols"])
	var u: float = float(i) / float(cols - 1)
	var v: float = float(j) / float(rows - 1)
	var d: Array = fx["disp"][j * cols + i]
	return Vector2(float(box[0]) + float(box[2]) * u + float(d[0]), float(box[1]) + float(box[3]) * v + float(d[1]))


func _draw_env_points() -> void:
	for n in _env_nodes():
		var fx: Dictionary = D.fx_of(n, "envmesh")
		var rows: int = int(fx["rows"])
		var cols: int = int(fx["cols"])
		for j in rows:
			for i in cols:
				var sp: Vector2 = ed.to_screen(_env_pos(fx, i, j))
				if i < cols - 1:
					draw_line(sp, ed.to_screen(_env_pos(fx, i + 1, j)), Color(0.9, 0.3, 0.7, 0.8), 1.0)
				if j < rows - 1:
					draw_line(sp, ed.to_screen(_env_pos(fx, i, j + 1)), Color(0.9, 0.3, 0.7, 0.8), 1.0)
		for j in rows:
			for i in cols:
				var sp2: Vector2 = ed.to_screen(_env_pos(fx, i, j))
				draw_rect(Rect2(sp2 - Vector2(3.5, 3.5), Vector2(7, 7)), Color.WHITE)
				draw_rect(Rect2(sp2 - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.9, 0.3, 0.7), false, 1.0)


func _env_hit(pos: Vector2) -> Dictionary:
	for n in _env_nodes():
		var fx: Dictionary = D.fx_of(n, "envmesh")
		for j in int(fx["rows"]):
			for i in int(fx["cols"]):
				if ed.to_screen(_env_pos(fx, i, j)).distance_to(pos) <= 7.0:
					return {"id": D.nid(n), "k": j * int(fx["cols"]) + i, "i": i, "j": j}
	return {}


func _draw_repeat_handle() -> void:
	for n in ed.sel_nodes():
		var rep: Dictionary = n.get("rep", {})
		if rep.is_empty():
			continue
		var c: Vector2 = ed.to_screen(Vector2(float(rep.get("cx", 0.0)), float(rep.get("cy", 0.0))))
		draw_circle(c, 6.0, Color(1, 0.5, 0.1, 0.9))
		draw_arc(c, 6.0, 0, TAU, 16, Color.WHITE, 1.5)
		draw_line(c + Vector2(-10, 0), c + Vector2(10, 0), Color(1, 0.5, 0.1), 1.0)
		draw_line(c + Vector2(0, -10), c + Vector2(0, 10), Color(1, 0.5, 0.1), 1.0)


func _repeat_hit(pos: Vector2) -> int:
	for n in ed.sel_nodes():
		var rep: Dictionary = n.get("rep", {})
		if rep.is_empty():
			continue
		if ed.to_screen(Vector2(float(rep.get("cx", 0.0)), float(rep.get("cy", 0.0)))).distance_to(pos) <= 9.0:
			return D.nid(n)
	return -1


# --- rulers ---------------------------------------------------------------------------------------------------------------------------

func _draw_rulers() -> void:
	var bg := Color(0.16, 0.17, 0.2, 0.96)
	var fg := Color(0.78, 0.8, 0.85)
	draw_rect(Rect2(0, 0, size.x, RULER), bg)
	draw_rect(Rect2(0, 0, RULER, size.y), bg)
	draw_rect(Rect2(0, 0, RULER, RULER), Color(0.12, 0.13, 0.15))
	var abs_: Array = ed.doc["artboards"]
	var a: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var per: float = float(D.PT_PER.get(String(ed.doc.get("units", "pt")), 1.0))
	var step_units: float = _nice_step(60.0 / (ed.zoom / per))
	var step: float = step_units * per
	var font: Font = get_theme_default_font()
	var ox: float = float(a["x"])
	var oy: float = float(a["y"])
	var x_min: float = (RULER - ed.pan.x) / ed.zoom
	var x_max: float = (size.x - ed.pan.x) / ed.zoom
	var k0: int = int(floorf((x_min - ox) / step))
	var k1: int = int(ceilf((x_max - ox) / step))
	for k in range(k0, k1 + 1):
		var x: float = ed.pan.x + (ox + k * step) * ed.zoom
		if x < RULER:
			continue
		draw_line(Vector2(x, RULER * 0.45), Vector2(x, RULER), fg, 1.0)
		draw_string(font, Vector2(x + 2, RULER * 0.62), _num(k * step_units), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fg)
		for s in range(1, 5):
			var mx: float = x + step * ed.zoom * s / 5.0
			draw_line(Vector2(mx, RULER * 0.78), Vector2(mx, RULER), Color(fg.r, fg.g, fg.b, 0.5), 1.0)
	var y_min: float = (RULER - ed.pan.y) / ed.zoom
	var y_max: float = (size.y - ed.pan.y) / ed.zoom
	var j0: int = int(floorf((y_min - oy) / step))
	var j1: int = int(ceilf((y_max - oy) / step))
	for k in range(j0, j1 + 1):
		var y: float = ed.pan.y + (oy + k * step) * ed.zoom
		if y < RULER:
			continue
		draw_line(Vector2(RULER * 0.45, y), Vector2(RULER, y), fg, 1.0)
		draw_set_transform(Vector2(RULER * 0.5, y + 3), -PI * 0.5, Vector2.ONE)
		draw_string(font, Vector2(0, 0), _num(k * step_units), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fg)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		for s in range(1, 5):
			var my: float = y + step * ed.zoom * s / 5.0
			draw_line(Vector2(RULER * 0.78, my), Vector2(RULER, my), Color(fg.r, fg.g, fg.b, 0.5), 1.0)
	var mp: Vector2 = _mouse
	draw_line(Vector2(mp.x, 0), Vector2(mp.x, RULER), COL_SEL, 1.0)
	draw_line(Vector2(0, mp.y), Vector2(RULER, mp.y), COL_SEL, 1.0)


func _num(v: float) -> String:
	if absf(v - roundf(v)) < 0.0001:
		return str(int(roundf(v)))
	return String.num(v, 2)


func _nice_step(raw: float) -> float:
	var e: float = pow(10.0, floorf(log(maxf(raw, 0.0001)) / log(10.0)))
	for m in [1.0, 2.0, 5.0, 10.0]:
		if e * m >= raw:
			return e * m
	return e * 10.0


# --- tool overlays (previews while a tool is active) -------------------------------------------------------------------------------

func _draw_tool_overlay() -> void:
	match ed.tool:
		"select", "direct", "lasso", "builder":
			if String(_drag.get("kind", "")) == "marquee":
				var r := Rect2(_drag["start_s"], Vector2.ZERO).expand(_mouse)
				draw_rect(r, Color(COL_SEL.r, COL_SEL.g, COL_SEL.b, 0.12))
				draw_rect(r, COL_SEL, false, 1.0)
			elif String(_drag.get("kind", "")) == "lasso":
				var pl: PackedVector2Array = _drag["pts"]
				if pl.size() >= 2:
					draw_polyline(_poly_screen(pl, false), COL_SEL, 1.0)
		"pen":
			_draw_pen_rubber()
		"pencil", "brush", "blob", "eraser":
			if _stroke_pts.size() >= 2:
				var col := Color(0.2, 0.6, 1.0, 0.9)
				var wpx: float = 1.5
				if ed.tool == "brush":
					wpx = float(ed.opt["brush_w"]) * ed.zoom
				elif ed.tool == "blob":
					wpx = float(ed.opt["blob_w"]) * ed.zoom
					col.a = 0.45
				elif ed.tool == "eraser":
					wpx = float(ed.opt["eraser_w"]) * ed.zoom
					col = Color(1, 0.3, 0.3, 0.35)
				draw_polyline(_poly_screen(_stroke_pts, false), col, wpx, true)
			if ed.tool in ["brush", "blob", "eraser"]:
				var rad: float = float(ed.opt["brush_w" if ed.tool == "brush" else ("blob_w" if ed.tool == "blob" else "eraser_w")]) * ed.zoom * 0.5
				draw_arc(_mouse, rad, 0, TAU, 24, Color(1, 1, 1, 0.6), 1.0)
		"gradient":
			_draw_gradient_handles()
		"dim":
			_draw_dim_state()
		"scale", "rotate", "reflect":
			if String(_drag.get("kind", "")) == "xf" and ed.tool == "reflect":
				var o: Vector2 = ed.to_screen(_drag["origin"])
				var dv: Vector2 = (_mouse - o)
				if dv.length() > 2.0:
					draw_line(o - dv.normalized() * 2000.0, o + dv.normalized() * 2000.0, COL_SNAP, 1.0)
		"blend":
			if _blend_first >= 0:
				var b: Rect2 = ed.bounds_of_nodes([ed.node_of(_blend_first)])
				draw_rect(Rect2(ed.to_screen(b.position), b.size * ed.zoom), COL_SNAP, false, 2.0)
		"artboard":
			_draw_artboard_handles()
		"zoom":
			if String(_drag.get("kind", "")) == "zoombox":
				draw_rect(Rect2(_drag["start_s"], Vector2.ZERO).expand(_mouse), COL_SEL, false, 1.0)
		"mesh":
			pass
		"persp":
			pass
	if String(_drag.get("kind", "")) == "newshape" and ed.tool in ["rect", "ellipse"]:
		pass


func _draw_pen_rubber() -> void:
	if _pen_id < 0:
		return
	var node: Dictionary = ed.node_of(_pen_id)
	if node.is_empty() or (node["subs"] as Array).is_empty():
		return
	var sub: Dictionary = (node["subs"] as Array)[0]
	var pts: Array = sub["pts"]
	if pts.is_empty():
		return
	var last: Array = pts[pts.size() - 1]
	var p0 := Vector2(last[0], last[1])
	var p3: Vector2 = ed.to_doc(_mouse)
	var c1: Vector2 = p0 + Vector2(last[4], last[5])
	var poly := PackedVector2Array()
	for k in range(0, 21):
		poly.append(M.bez_pt(p0, c1, p3, p3, float(k) / 20.0))
	draw_polyline(_poly_screen(poly, false), Color(0.3, 0.6, 1.0, 0.8), 1.0)
	# first anchor highlight for closing
	var f: Array = pts[0]
	if pts.size() >= 2 and ed.to_screen(Vector2(f[0], f[1])).distance_to(_mouse) <= 8.0:
		draw_arc(ed.to_screen(Vector2(f[0], f[1])), 7.0, 0, TAU, 16, COL_SEL, 2.0)
	for a in pts:
		var sp: Vector2 = ed.to_screen(Vector2(a[0], a[1]))
		draw_rect(Rect2(sp - Vector2(3.5, 3.5), Vector2(7, 7)), COL_SEL)
	if pts.size() > 0 and _pen_drag:
		var la: Array = pts[pts.size() - 1]
		var sp2: Vector2 = ed.to_screen(Vector2(la[0], la[1]))
		for hk in [[2, 3], [4, 5]]:
			var hp: Vector2 = ed.to_screen(Vector2(float(la[0]) + float(la[hk[0]]), float(la[1]) + float(la[hk[1]])))
			draw_line(sp2, hp, Color(0.3, 0.3, 0.3), 1.0)
			draw_circle(hp, 3.0, Color.WHITE)


func _gradient_target() -> Dictionary:
	var nodes: Array = ed.sel_nodes()
	if nodes.is_empty():
		return {}
	var n: Dictionary = nodes[nodes.size() - 1]
	var st: Dictionary = G.top_style(n, _dctx())
	var f: Dictionary = st["fill"]
	if String(f.get("k", "none")) not in ["lin", "rad"]:
		return {}
	var b: Rect2 = G.node_bounds(n, _dctx())
	var g: Array = f.get("g", [0.0, 0.5, 1.0, 0.5])
	return {"a": b.position + Vector2(float(g[0]), float(g[1])) * b.size, "b": b.position + Vector2(float(g[2]), float(g[3])) * b.size, "bounds": b, "fill": f}


func _draw_gradient_handles() -> void:
	var t: Dictionary = _gradient_target()
	if t.is_empty():
		return
	var a: Vector2 = ed.to_screen(t["a"])
	var b: Vector2 = ed.to_screen(t["b"])
	draw_line(a, b, Color(0, 0, 0, 0.8), 3.0)
	draw_line(a, b, Color.WHITE, 1.0)
	var stops: Array = (t["fill"] as Dictionary)["stops"]
	for s in stops:
		var p: Vector2 = a.lerp(b, float(s[0]))
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), I.col_of(s[1]))
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color.WHITE, false, 2.0)
	draw_circle(a, 6.0, Color.WHITE)
	draw_circle(b, 4.0, Color.WHITE)


func _draw_dim_state() -> void:
	if _dimst == 0:
		return
	var pts: Array = []
	for k in ["o", "a", "b"]:
		if _dim.has(k):
			pts.append(ed.to_screen(Vector2(_dim[k][0], _dim[k][1])))
	for p in pts:
		draw_circle(p, 4.0, COL_SNAP)
	if pts.size() >= 1:
		draw_line(pts[pts.size() - 1], _mouse, COL_SNAP, 1.0)


func _draw_artboard_handles() -> void:
	var abs_: Array = ed.doc["artboards"]
	var i: int = clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)
	var a: Dictionary = abs_[i]
	var r := Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
	for h in _ab_handle_points(r):
		var sp: Vector2 = ed.to_screen(h)
		draw_rect(Rect2(sp - Vector2(4, 4), Vector2(8, 8)), Color.WHITE)
		draw_rect(Rect2(sp - Vector2(4, 4), Vector2(8, 8)), COL_SEL, false, 1.0)


func _ab_handle_points(r: Rect2) -> Array:
	return [r.position, Vector2(r.get_center().x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.get_center().y), r.end,
		Vector2(r.get_center().x, r.end.y), Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.get_center().y)]


# --- snapping --------------------------------------------------------------------------------------------------------------------------

func _collect_snap_targets(skip: Array) -> void:
	var xs: Array = []
	var ys: Array = []
	for g in ed.doc["guides"]:
		if String(g.get("kind", "")) == "v":
			xs.append(float(g["pos"]))
		elif String(g.get("kind", "")) == "h":
			ys.append(float(g["pos"]))
	if ed.snap_point:
		for a in ed.doc["artboards"]:
			xs.append_array([float(a["x"]), float(a["x"]) + float(a["w"]) * 0.5, float(a["x"]) + float(a["w"])])
			ys.append_array([float(a["y"]), float(a["y"]) + float(a["h"]) * 0.5, float(a["y"]) + float(a["h"])])
		for n in ed.scope_items():
			if skip.has(D.nid(n)) or not ed.selectable(n):
				continue
			var b: Rect2 = ed.bounds_of_nodes([n])
			xs.append_array([b.position.x, b.get_center().x, b.end.x])
			ys.append_array([b.position.y, b.get_center().y, b.end.y])
	_snap_targets = {"xs": xs, "ys": ys}


func _snap_axis(vals: Array, targets: Array, axis: String) -> float:
	## returns the shift (doc units) that brings the closest of vals onto a target, or INF
	var th: float = 6.0 / ed.zoom
	var best: float = INF
	var mark: Variant = null
	for v in vals:
		for t in targets:
			var d: float = float(t) - float(v)
			if absf(d) < absf(best) and absf(d) <= th:
				best = d
				mark = float(t)
		if ed.snap_grid:
			var gs: float = ed.grid_size
			var snapped: float = roundf(float(v) / gs) * gs
			var dg: float = snapped - float(v)
			if absf(dg) < absf(best) and absf(dg) <= th:
				best = dg
				mark = null
	if mark != null and best != INF:
		_snap_marks.append({"axis": axis, "v": mark})
	return best


func _snap_box_delta(box: Rect2, delta: Vector2) -> Vector2:
	_snap_marks = []
	if not (ed.snap_point or ed.snap_grid or not (ed.doc["guides"] as Array).is_empty()):
		return delta
	var xs: Array = [box.position.x + delta.x, box.get_center().x + delta.x, box.end.x + delta.x]
	var ys: Array = [box.position.y + delta.y, box.get_center().y + delta.y, box.end.y + delta.y]
	var dx: float = _snap_axis(xs, _snap_targets.get("xs", []), "x")
	var dy: float = _snap_axis(ys, _snap_targets.get("ys", []), "y")
	return delta + Vector2(dx if dx != INF else 0.0, dy if dy != INF else 0.0)


func _anchors_list() -> Array:
	if _anchor_rev == ed.rev:
		return _anchor_cache
	_anchor_rev = ed.rev
	_anchor_cache = []
	for n in D.all_nodes(ed.doc):
		if not bool(n.get("vis", true)):
			continue
		for s in _subs_of(n):
			for a in s["pts"]:
				_anchor_cache.append(Vector2(a[0], a[1]))
	return _anchor_cache


## Snaps a doc-space point to anchors, the grid, guides and artboard edges.
func snap_pt(p: Vector2, store_marks: bool = true) -> Vector2:
	if store_marks:
		_snap_marks = []
	var th: float = 8.0 / ed.zoom
	if ed.snap_point:
		var best: float = th
		var hit: Variant = null
		for a in _anchors_list():
			var d: float = (a as Vector2).distance_to(p)
			if d < best:
				best = d
				hit = a
		if hit != null:
			return hit
	var out: Vector2 = p
	var xs: Array = []
	var ys: Array = []
	for g in ed.doc["guides"]:
		if String(g.get("kind", "")) == "v":
			xs.append(float(g["pos"]))
		elif String(g.get("kind", "")) == "h":
			ys.append(float(g["pos"]))
	if ed.snap_point:
		for a in ed.doc["artboards"]:
			xs.append_array([float(a["x"]), float(a["x"]) + float(a["w"]) * 0.5, float(a["x"]) + float(a["w"])])
			ys.append_array([float(a["y"]), float(a["y"]) + float(a["h"]) * 0.5, float(a["y"]) + float(a["h"])])
	var dx: float = _snap_axis([p.x], xs, "x") if store_marks else INF
	var dy: float = _snap_axis([p.y], ys, "y") if store_marks else INF
	if dx != INF:
		out.x += dx
	if dy != INF:
		out.y += dy
	return out


# --- input ----------------------------------------------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if ed == null:
		return
	if event is InputEventMouseButton:
		_on_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_on_motion(event as InputEventMouseMotion)
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		ed.pan -= pg.delta * 12.0
		ed._after_view_change()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		ed.zoom_at(mg.position, mg.factor)


func _on_button(mb: InputEventMouseButton) -> void:
	_mouse = mb.position
	if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up: bool = mb.button_index == MOUSE_BUTTON_WHEEL_UP
		if mb.shift_pressed:
			ed.pan.x += (40.0 if up else -40.0)
			ed._after_view_change()
		elif mb.ctrl_pressed:
			ed.pan.y += (40.0 if up else -40.0)
			ed._after_view_change()
		else:
			ed.zoom_at(mb.position, 1.12 if up else 1.0 / 1.12)
		accept_event()
		return
	if mb.button_index == MOUSE_BUTTON_MIDDLE:
		if mb.pressed:
			_drag = {"kind": "pan", "last": mb.position}
		else:
			_drag = {}
		accept_event()
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		if ed.tool == "pen" and _pen_id >= 0:
			_finish_pen()
		accept_event()
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		grab_focus()
		var now: int = Time.get_ticks_msec()
		var dbl: bool = now - _last_click_ms < 350 and _last_click_pos.distance_to(mb.position) < 5.0
		_last_click_ms = now
		_last_click_pos = mb.position
		_press(mb, dbl)
	else:
		_release(mb)
	accept_event()


func _on_motion(mm: InputEventMouseMotion) -> void:
	_mouse = mm.position
	var p: Vector2 = ed.to_doc(mm.position)
	_update_coords(p)
	if _drag.is_empty():
		queue_redraw()
		_hover_cursor(mm.position)
		return
	_motion(mm, p)
	queue_redraw()


func _update_coords(p: Vector2) -> void:
	var abs_: Array = ed.doc["artboards"]
	var a: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var per: float = float(D.PT_PER.get(String(ed.doc.get("units", "pt")), 1.0))
	ed._coords.text = "%s, %s %s" % [String.num((p.x - float(a["x"])) / per, 1), String.num((p.y - float(a["y"])) / per, 1), String(ed.doc.get("units", "pt"))]


func _hover_cursor(pos: Vector2) -> void:
	if ed.tool == "select":
		var h: Dictionary = _bbox_hit(pos)
		if h.is_empty():
			mouse_default_cursor_shape = Control.CURSOR_ARROW
		elif int(h["h"]) >= 0:
			mouse_default_cursor_shape = [Control.CURSOR_FDIAGSIZE, Control.CURSOR_VSIZE, Control.CURSOR_BDIAGSIZE, Control.CURSOR_HSIZE, Control.CURSOR_FDIAGSIZE, Control.CURSOR_VSIZE, Control.CURSOR_BDIAGSIZE, Control.CURSOR_HSIZE][int(h["h"])]
		else:
			mouse_default_cursor_shape = Control.CURSOR_MOVE


# ---- press / motion / release dispatch -------------------------------------------------------------------------------------------

func _press(mb: InputEventMouseButton, dbl: bool) -> void:
	var pos: Vector2 = mb.position
	var p: Vector2 = ed.to_doc(pos)
	if _text_edit.visible:
		_finish_text()
	if _space or ed.tool == "hand":
		_drag = {"kind": "pan", "last": pos}
		return
	if ed.tool == "rview":
		_drag = {"kind": "rview", "start": pos, "rot0": ed.vrot, "c": size * 0.5}
		return
	if ed.tool == "zoom":
		_drag = {"kind": "zoombox", "start_s": pos, "alt": mb.alt_pressed}
		return
	# rulers: drag out a guide
	if ed.show_rulers and is_zero_approx(ed.vrot) and (pos.x < RULER or pos.y < RULER) and not ed.lock_guides:
		var horiz: bool = pos.y < RULER and pos.x >= RULER
		if pos.x < RULER and pos.y < RULER:
			return
		ed.push_undo()
		var g := {"kind": "h" if horiz else "v", "pos": p.y if horiz else p.x}
		ed.doc["guides"].append(g)
		_drag = {"kind": "guide", "g": g}
		return
	# existing guides
	if ed.show_guides and not ed.lock_guides and ed.tool in ["select", "direct", "pselect"]:
		var gi: Dictionary = _guide_at(pos)
		if not gi.is_empty():
			ed.push_undo()
			_drag = {"kind": "guide", "g": gi}
			return
	if ed.tool in ["persp", "pselect"]:
		var face: String = _plane_widget_hit(pos)
		if face != "":
			if (ed.doc.get("persp", {}) as Dictionary).is_empty():
				ed.doc["persp"] = Cmds.persp_default(ed)
			ed.doc["persp"]["active"] = face
			queue_redraw()
			return
	match ed.tool:
		"select":
			_press_select(mb, p, dbl)
		"direct":
			_press_direct(mb, p, dbl)
		"lasso":
			_drag = {"kind": "lasso", "pts": PackedVector2Array([p]), "add": mb.shift_pressed}
		"rect", "ellipse", "polygon", "star", "line":
			var sp: Vector2 = snap_pt(p)
			_drag = {"kind": "newshape", "a": sp, "alt": mb.alt_pressed, "moved": false, "start_s": pos}
			_shape_sides = int(ed.opt["star_points" if ed.tool == "star" else "sides"])
		"pen":
			_press_pen(mb, p)
		"addpt":
			_press_addpt(p, pos)
		"delpt":
			_press_delpt(pos)
		"convert":
			_press_convert(pos, p)
		"pencil", "brush", "blob", "eraser":
			_stroke_pts = PackedVector2Array([p])
			_drag = {"kind": "freehand"}
		"scissors":
			_press_scissors(p)
		"rotate", "scale", "reflect":
			_press_xf(mb, p)
		"type":
			_press_type(p, dbl)
		"dim":
			_press_dim(mb, p)
		"gradient":
			_press_gradient(mb, p)
		"mesh":
			_press_mesh(mb, p, pos)
		"eyedrop":
			_press_eyedrop(mb, p)
		"blend":
			_press_blend(p)
		"persp":
			_press_persp(pos)
		"pselect":
			_press_pselect(mb, p)
		"builder":
			_drag = {"kind": "builder", "pts": PackedVector2Array([p]), "alt": mb.alt_pressed}
		"artboard":
			_press_artboard(p)


func _motion(mm: InputEventMouseMotion, p: Vector2) -> void:
	var kind: String = String(_drag.get("kind", ""))
	match kind:
		"pan":
			ed.pan += mm.position - Vector2(_drag["last"])
			_drag["last"] = mm.position
			ed._after_view_change()
		"rview":
			var c: Vector2 = _drag["c"]
			var a1: float = (Vector2(_drag["start"]) - c).angle()
			var a2: float = (mm.position - c).angle()
			var rot: float = float(_drag["rot0"]) + (a2 - a1)
			if mm.shift_pressed:
				rot = roundf(rot / deg_to_rad(15.0)) * deg_to_rad(15.0)
			var before: Vector2 = ed.to_doc(c)
			ed.vrot = rot
			ed.pan += c - ed.to_screen(before)
			ed._after_view_change()
		"guide":
			var g: Dictionary = _drag["g"]
			g["pos"] = (p.y if String(g["kind"]) == "h" else p.x)
		"marquee":
			_drag["end_s"] = mm.position
		"lasso":
			(_drag["pts"] as PackedVector2Array).append(p)
		"move":
			_motion_move(mm, p)
		"scale_h":
			_motion_scale(mm, p)
		"rotate_h":
			_motion_rotate(mm, p)
		"newshape":
			_motion_newshape(mm, p)
		"freehand":
			if _stroke_pts.size() == 0 or _stroke_pts[_stroke_pts.size() - 1].distance_to(p) > 1.5 / ed.zoom:
				_stroke_pts.append(p)
		"xf":
			_motion_xf(mm, p)
		"anchor_move":
			_motion_anchor(mm, p)
		"handle_move":
			_motion_handle(mm, p)
		"pen_handle":
			_motion_pen_handle(p)
		"convert_pull":
			_motion_convert_pull(p)
		"gradient_new":
			_drag["b"] = snap_pt(p, false)
			_apply_gradient_drag()
		"gradient_a", "gradient_b":
			_motion_gradient_move(p)
		"dimdrag":
			if _drag["a"].distance_to(p) * ed.zoom > 3.0:
				_dim["b"] = [p.x, p.y]
		"mesh_move":
			_motion_mesh_move(p)
		"env_move":
			_motion_env_move(p)
		"repeat_move":
			var n: Dictionary = ed.node_of(int(_drag["id"]))
			if not n.is_empty():
				n["rep"]["cx"] = p.x
				n["rep"]["cy"] = p.y
				ed.rev += 1
		"persp_h":
			_motion_persp_handle(p)
		"pmove":
			_motion_pmove(p)
		"artboard_move", "artboard_size", "artboard_new":
			_motion_artboard(p)
		"zoombox":
			pass
		"builder":
			(_drag["pts"] as PackedVector2Array).append(p)


func _release(mb: InputEventMouseButton) -> void:
	var kind: String = String(_drag.get("kind", ""))
	var p: Vector2 = ed.to_doc(mb.position)
	var d: Dictionary = _drag
	_drag = {}
	_snap_marks = []
	match kind:
		"pan", "rview":
			pass
		"guide":
			var g: Dictionary = d["g"]
			# dragged back onto the ruler: remove it
			var sp: Vector2 = mb.position
			if (String(g["kind"]) == "h" and sp.y < RULER and ed.show_rulers) or (String(g["kind"]) == "v" and sp.x < RULER and ed.show_rulers):
				(ed.doc["guides"] as Array).erase(g)
			ed.touch()
		"marquee":
			_finish_marquee(d, mb)
		"lasso":
			_finish_lasso(d)
		"move":
			_finish_move(d, mb)
		"scale_h", "rotate_h", "xf":
			_finish_xf(d, mb)
		"newshape":
			_finish_newshape(d, p, mb)
		"freehand":
			_finish_freehand()
		"anchor_move", "handle_move", "convert_pull", "env_move", "persp_h", "repeat_move", "mesh_move":
			ed.touch()
			if kind == "persp_h":
				ed.panels.refresh_props()
		"pen_handle":
			_pen_drag = false
			ed.touch()
		"gradient_new", "gradient_a", "gradient_b":
			ed.touch()
		"dimdrag":
			var da: Vector2 = d["a"]
			if da.distance_to(p) * ed.zoom > 3.0:
				_dim["b"] = [p.x, p.y]
				_dimst = 2
				_drag = {}
			else:
				_dimst = 1
		"pmove":
			ed.touch()
		"artboard_move", "artboard_size", "artboard_new":
			_finish_artboard()
		"zoombox":
			var a: Vector2 = d["start_s"]
			if a.distance_to(mb.position) < 4.0:
				ed.zoom_at(mb.position, 0.5 if bool(d["alt"]) else 2.0)
			else:
				var r := Rect2(ed.to_doc(a), Vector2.ZERO).expand(ed.to_doc(mb.position))
				ed.fit_rect(r, 20.0)
		"builder":
			_finish_builder(d)
	queue_redraw()


func _guide_at(pos: Vector2) -> Dictionary:
	for g in ed.doc["guides"]:
		var k: String = String(g.get("kind", ""))
		if k == "h":
			if absf(ed.to_screen(Vector2(0.0, float(g["pos"]))).y - pos.y) < 4.0 and is_zero_approx(ed.vrot):
				return g
		elif k == "v":
			if absf(ed.to_screen(Vector2(float(g["pos"]), 0.0)).x - pos.x) < 4.0 and is_zero_approx(ed.vrot):
				return g
	return {}


# --- selection tool -------------------------------------------------------------------------------------------------------------------------

func _snapshot_selection() -> Dictionary:
	var orig := {}
	for n in Cmds.ordered_sel(ed):
		orig[D.nid(n)] = n.duplicate(true)
	return orig


func _restore_orig(orig: Dictionary) -> void:
	for id in orig:
		var n: Dictionary = ed.node_of(int(id))
		if n.is_empty():
			continue
		var src: Dictionary = (orig[id] as Dictionary).duplicate(true)
		n.clear()
		for k in src:
			n[k] = src[k]


func _press_select(mb: InputEventMouseButton, p: Vector2, dbl: bool) -> void:
	var pos: Vector2 = mb.position
	if not ed.sel.is_empty():
		var rid: int = _repeat_hit(pos)
		if rid >= 0:
			ed.push_undo()
			_drag = {"kind": "repeat_move", "id": rid}
			return
		var h: Dictionary = _bbox_hit(pos)
		if not h.is_empty():
			ed.push_undo()
			var r: Rect2 = h["rect"]
			var hi: int = int(h["h"])
			if hi >= 0:
				_drag = {"kind": "scale_h", "h": hi, "rect": r, "orig": _snapshot_selection(), "alt": mb.alt_pressed}
			else:
				_drag = {"kind": "rotate_h", "rect": r, "orig": _snapshot_selection(), "center": r.get_center(), "a0": (p - r.get_center()).angle()}
			return
	var id: int = ed.pick(p, mb.ctrl_pressed)
	if dbl:
		if id >= 0:
			var node: Dictionary = ed.node_of(id)
			if String(node.get("type", "")) == "text":
				_begin_text_edit(id)
				return
			var parent: int = int(ed.idx[id]["parent"])
			if parent >= 0:
				ed.isolate = parent
				ed.select_ids([id])
				ed.touch()
				return
			if String(node.get("type", "")) in ["group", "blend"]:
				ed.isolate = id
				ed.select_ids([])
				ed.touch()
				return
		elif ed.isolate >= 0:
			ed.isolate = int(ed.idx[ed.isolate]["parent"]) if ed.idx.has(ed.isolate) else -1
			ed.select_ids([])
			ed.touch()
			return
	if id < 0:
		if not mb.shift_pressed:
			ed.deselect()
		_drag = {"kind": "marquee", "start_s": pos, "end_s": pos, "add": mb.shift_pressed}
		return
	var was_selected: bool = ed.sel.has(id)
	if mb.shift_pressed:
		if was_selected:
			_drag = {"kind": "move", "toggle": id, "pending": true}
		else:
			ed.select_ids([id], true)
	elif not was_selected:
		ed.select_ids([id])
	_begin_move(p, mb.alt_pressed)
	if mb.shift_pressed and was_selected:
		_drag["toggle"] = id


func _begin_move(p: Vector2, alt: bool) -> void:
	ed.push_undo()
	var copied := false
	if alt:
		var nodes: Array = Cmds.ordered_sel(ed)
		var made: Array = []
		for n in nodes:
			var c: Dictionary = D.clone(ed.doc, n)
			var arr: Array = ed.idx[D.nid(n)]["arr"]
			arr.insert(D.index_in(arr, D.nid(n)) + 1, c)
			made.append(c)
		ed.touch()
		ed.select_ids(Cmds.ids_of(made))
		copied = true
	var box: Rect2 = ed.sel_bounds(false)
	_collect_snap_targets(ed.sel)
	var toggle: int = int(_drag.get("toggle", -1))
	_drag = {"kind": "move", "start": p, "orig": _snapshot_selection(), "box": box, "moved": false, "toggle": toggle, "copied": copied, "stamp": ed.undo_stack.size()}


func _motion_move(mm: InputEventMouseMotion, p: Vector2) -> void:
	if not _drag.has("start"):
		return
	var delta: Vector2 = p - Vector2(_drag["start"])
	if not bool(_drag["moved"]) and delta.length() * ed.zoom < 3.0:
		return
	_drag["moved"] = true
	if mm.shift_pressed:
		if absf(delta.x) > absf(delta.y):
			delta.y = 0.0
		else:
			delta.x = 0.0
	delta = _snap_box_delta(_drag["box"], delta)
	_restore_orig(_drag["orig"])
	for n in Cmds.ordered_sel(ed):
		D.apply_xf(n, Transform2D(0.0, delta))
	ed.rev += 1
	ed.set_status("dX %s  dY %s" % [String.num(delta.x, 1), String.num(delta.y, 1)])


func _finish_move(d: Dictionary, mb: InputEventMouseButton) -> void:
	if not bool(d.get("moved", false)):
		# a click: undo the undo step we pushed, apply toggle
		if ed.undo_stack.size() > 0 and not bool(d.get("copied", false)):
			ed.undo_stack.pop_back()
		var t: int = int(d.get("toggle", -1))
		if t >= 0 and mb.shift_pressed:
			ed.sel.erase(t)
			ed.select_ids(ed.sel.duplicate())
		return
	ed.touch()
	ed.panels.refresh_props()


func _motion_scale(mm: InputEventMouseMotion, p: Vector2) -> void:
	var r: Rect2 = _drag["rect"]
	var h: int = int(_drag["h"])
	var pts: Array = [r.position, Vector2(r.get_center().x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.get_center().y), r.end,
		Vector2(r.get_center().x, r.end.y), Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.get_center().y)]
	var handle_pt: Vector2 = pts[h]
	var anchor: Vector2 = pts[(h + 4) % 8]
	if bool(_drag["alt"]) or mm.alt_pressed:
		anchor = r.get_center()
	var q: Vector2 = snap_pt(p)
	var sx := 1.0
	var sy := 1.0
	var dx: float = handle_pt.x - anchor.x
	var dy: float = handle_pt.y - anchor.y
	if absf(dx) > 0.0001 and h not in [1, 5]:
		sx = (q.x - anchor.x) / dx
	if absf(dy) > 0.0001 and h not in [3, 7]:
		sy = (q.y - anchor.y) / dy
	if mm.shift_pressed or (h in [0, 2, 4, 6] and false):
		var s: float = maxf(absf(sx), absf(sy)) if h in [0, 2, 4, 6] else (absf(sx) if h in [3, 7] else absf(sy))
		if h in [1, 5]:
			sx = signf(sy) * s
			sy = signf(sy) * s
		elif h in [3, 7]:
			sx = signf(sx) * s
			sy = signf(sx) * s
		else:
			sx = signf(sx) * s
			sy = signf(sy) * s
	_restore_orig(_drag["orig"])
	var xf := Transform2D(0.0, anchor) * Transform2D().scaled(Vector2(sx, sy)) * Transform2D(0.0, -anchor)
	for n in Cmds.ordered_sel(ed):
		D.apply_xf(n, xf, ed.scale_strokes)
	ed.rev += 1
	ed.set_status("W %s  H %s" % [String.num(r.size.x * absf(sx), 1), String.num(r.size.y * absf(sy), 1)])


func _motion_rotate(mm: InputEventMouseMotion, p: Vector2) -> void:
	var c: Vector2 = _drag["center"]
	var ang: float = (p - c).angle() - float(_drag["a0"])
	if mm.shift_pressed:
		ang = roundf(ang / deg_to_rad(15.0)) * deg_to_rad(15.0)
	_restore_orig(_drag["orig"])
	var xf := Transform2D(0.0, c) * Transform2D(ang, Vector2.ZERO) * Transform2D(0.0, -c)
	for n in Cmds.ordered_sel(ed):
		D.apply_xf(n, xf, ed.scale_strokes)
	ed.rev += 1
	ed.set_status("Rotate %s°" % String.num(rad_to_deg(ang), 1))


func _finish_xf(d: Dictionary, mb: InputEventMouseButton) -> void:
	if String(d.get("kind", "")) == "xf" and not bool(d.get("moved", false)):
		# a click sets the origin
		if ed.undo_stack.size() > 0:
			ed.undo_stack.pop_back()
		_origin = ed.to_doc(mb.position)
		queue_redraw()
		return
	ed.touch()
	ed.panels.refresh_props()


func _finish_marquee(d: Dictionary, mb: InputEventMouseButton) -> void:
	var a: Vector2 = d["start_s"]
	if a.distance_to(mb.position) < 3.0:
		return
	var pa: Vector2 = ed.to_doc(a)
	var pb: Vector2 = ed.to_doc(mb.position)
	var pc: Vector2 = ed.to_doc(Vector2(a.x, mb.position.y))
	var pd: Vector2 = ed.to_doc(Vector2(mb.position.x, a.y))
	var r := Rect2(pa, Vector2.ZERO).expand(pb).expand(pc).expand(pd)
	if ed.tool == "direct":
		var sel_nodes: Array = []
		for sn in ed.scope_items():
			if ed.selectable(sn):
				_collect_paths(sn, sel_nodes)
		var any := false
		if not bool(d["add"]):
			ed.asel.clear()
		for n in sel_nodes:
			var subs: Array = _subs_of(n)
			for si in subs.size():
				var pts: Array = subs[si]["pts"]
				for pi in pts.size():
					if r.has_point(Vector2(pts[pi][0], pts[pi][1])):
						if not ed.asel.has(D.nid(n)):
							ed.asel[D.nid(n)] = {}
						ed.asel[D.nid(n)]["%d:%d" % [si, pi]] = true
						any = true
		if any:
			var keep: Array = ed.sel.duplicate() if bool(d["add"]) else []
			for k in ed.asel:
				if not keep.has(int(k)):
					keep.append(int(k))
			var saved: Dictionary = ed.asel.duplicate(true)
			ed.select_ids(keep)
			ed.asel = saved
		if not any and not bool(d["add"]):
			var ids: Array = []
			for n in ed.scope_items():
				if ed.selectable(n) and r.intersects(ed.bounds_of_nodes([n])):
					ids.append(D.nid(n))
			ed.select_ids(ids)
		queue_redraw()
		return
	var ids2: Array = []
	for n in ed.scope_items():
		if ed.selectable(n) and r.intersects(ed.bounds_of_nodes([n])):
			ids2.append(D.nid(n))
	ed.select_ids(ids2, bool(d["add"]))


func _finish_lasso(d: Dictionary) -> void:
	var poly: PackedVector2Array = d["pts"]
	if poly.size() < 3:
		return
	var ids: Array = []
	for n in ed.scope_items():
		if not ed.selectable(n):
			continue
		var hit := false
		for leaf in G.leaves_of(n, _dctx()):
			if String(leaf["kind"]) == "shape":
				for o in leaf["outs"]:
					for q in (o["poly"] as PackedVector2Array):
						if Geometry2D.is_point_in_polygon(q, poly):
							hit = true
							break
					if hit:
						break
			if hit:
				break
		if not hit and Geometry2D.is_point_in_polygon(ed.bounds_of_nodes([n]).get_center(), poly):
			hit = true
		if hit:
			ids.append(D.nid(n))
	ed.select_ids(ids, bool(d["add"]))


# --- direct selection ---------------------------------------------------------------------------------------------------------------

func _press_direct(mb: InputEventMouseButton, p: Vector2, _dbl: bool) -> void:
	var pos: Vector2 = mb.position
	var rid: int = _repeat_hit(pos)
	if rid >= 0:
		ed.push_undo()
		_drag = {"kind": "repeat_move", "id": rid}
		return
	var eh: Dictionary = _env_hit(pos)
	if not eh.is_empty():
		ed.push_undo()
		_drag = {"kind": "env_move", "id": eh["id"], "k": eh["k"], "start": p, "orig": (D.fx_of(ed.node_of(int(eh["id"])), "envmesh")["disp"][int(eh["k"])] as Array).duplicate()}
		return
	var mh: Vector2i = _mesh_hit(pos)
	if mh.x >= 0:
		_mesh_sel = mh
		ed.push_undo()
		_drag = {"kind": "mesh_move", "id": mh.x, "k": mh.y, "start": p, "orig": (ed.node_of(mh.x)["pts"][mh.y] as Array).duplicate()}
		if mb.shift_pressed:
			ed.node_of(mh.x)["pts"][mh.y][2] = M.hexs(D.fill_color(ed.fill_style))
			_drag = {}
			ed.touch()
		return
	var hit: Dictionary = _anchor_hit(pos)
	if hit.is_empty():
		hit = _segment_hit(pos)
	if not hit.is_empty():
		_start_anchor_edit(hit, mb, p)
		return
	# nothing under the cursor: pick an object (deep) or start a marquee
	var id: int = ed.pick(p, true)
	if id >= 0:
		if not ed.sel.has(id):
			ed.select_ids([id], mb.shift_pressed)
			ed.asel.clear()
		else:
			pass
		return
	if not mb.shift_pressed:
		ed.asel.clear()
		ed.deselect()
	_drag = {"kind": "marquee", "start_s": pos, "end_s": pos, "add": mb.shift_pressed}


func _start_anchor_edit(hit: Dictionary, mb: InputEventMouseButton, p: Vector2) -> void:
	var id: int = int(hit["id"])
	var node: Dictionary = ed.node_of(id)
	var kind: String = String(hit["kind"])
	ed.push_undo()
	_ensure_path(node)
	if kind == "handle":
		_drag = {"kind": "handle_move", "id": id, "si": hit["si"], "pi": hit["pi"], "which": hit["which"], "orig": node["subs"].duplicate(true), "alt": mb.alt_pressed}
		return
	if kind == "segment":
		var si: int = int(hit["si"])
		var pts: Array = node["subs"][si]["pts"]
		var seg: int = int(hit["seg"])
		var a2: int = (seg + 1) % pts.size()
		if not mb.shift_pressed:
			ed.asel.clear()
		ed.asel[id] = {"%d:%d" % [si, seg]: true, "%d:%d" % [si, a2]: true}
		_drag = {"kind": "anchor_move", "start": p, "orig": _orig_subs(), "moved": false}
		return
	var key := "%d:%d" % [int(hit["si"]), int(hit["pi"])]
	if mb.alt_pressed:
		var sub: Dictionary = node["subs"][int(hit["si"])]
		var a: Array = sub["pts"][int(hit["pi"])]
		if a[2] != 0.0 or a[3] != 0.0 or a[4] != 0.0 or a[5] != 0.0:
			a[2] = 0.0
			a[3] = 0.0
			a[4] = 0.0
			a[5] = 0.0
		else:
			_make_smooth(sub, int(hit["pi"]))
		ed.touch()
		return
	if not ed.sel.has(id):
		ed.select_ids([id], true)
	var chosen: Dictionary = ed.asel.get(id, {})
	if mb.shift_pressed:
		if chosen.has(key):
			chosen.erase(key)
		else:
			chosen[key] = true
		ed.asel[id] = chosen
	elif not chosen.has(key):
		ed.asel.clear()
		ed.asel[id] = {key: true}
	_drag = {"kind": "anchor_move", "start": p, "orig": _orig_subs(), "moved": false}


func _orig_subs() -> Dictionary:
	var o := {}
	for key in ed.asel:
		var n: Dictionary = ed.node_of(int(key))
		if not n.is_empty() and n.has("subs"):
			o[int(key)] = (n["subs"] as Array).duplicate(true)
	return o


func _motion_anchor(mm: InputEventMouseMotion, p: Vector2) -> void:
	var delta: Vector2 = p - Vector2(_drag["start"])
	if not bool(_drag["moved"]) and delta.length() * ed.zoom < 2.0:
		return
	_drag["moved"] = true
	if mm.shift_pressed:
		if absf(delta.x) > absf(delta.y):
			delta.y = 0.0
		else:
			delta.x = 0.0
	var orig: Dictionary = _drag["orig"]
	for key in orig:
		var node: Dictionary = ed.node_of(int(key))
		if node.is_empty():
			continue
		node["subs"] = (orig[key] as Array).duplicate(true)
		for ak in (ed.asel.get(key, {}) as Dictionary):
			var parts: PackedStringArray = String(ak).split(":")
			var a: Array = node["subs"][int(parts[0])]["pts"][int(parts[1])]
			a[0] = float(a[0]) + delta.x
			a[1] = float(a[1]) + delta.y
	ed.rev += 1


func _motion_handle(mm: InputEventMouseMotion, p: Vector2) -> void:
	var node: Dictionary = ed.node_of(int(_drag["id"]))
	if node.is_empty():
		return
	var a: Array = node["subs"][int(_drag["si"])]["pts"][int(_drag["pi"])]
	var off: Vector2 = snap_pt(p, false) - Vector2(a[0], a[1])
	if mm.shift_pressed:
		off = off.snapped(Vector2(1e-6, 1e-6))
		var ang: float = roundf(off.angle() / deg_to_rad(45.0)) * deg_to_rad(45.0)
		off = Vector2.from_angle(ang) * off.length()
	if String(_drag["which"]) == "in":
		a[2] = off.x
		a[3] = off.y
		var ol: float = Vector2(a[4], a[5]).length()
		if ol > 0.0 and not mm.alt_pressed:
			var o: Vector2 = -off.normalized() * ol
			a[4] = o.x
			a[5] = o.y
	else:
		a[4] = off.x
		a[5] = off.y
		var il: float = Vector2(a[2], a[3]).length()
		if il > 0.0 and not mm.alt_pressed:
			var i2: Vector2 = -off.normalized() * il
			a[2] = i2.x
			a[3] = i2.y
	ed.rev += 1


func _motion_env_move(p: Vector2) -> void:
	var node: Dictionary = ed.node_of(int(_drag["id"]))
	var fx: Dictionary = D.fx_of(node, "envmesh")
	if fx.is_empty():
		return
	var delta: Vector2 = p - Vector2(_drag["start"])
	var o: Array = _drag["orig"]
	fx["disp"][int(_drag["k"])] = [float(o[0]) + delta.x, float(o[1]) + delta.y]
	ed.rev += 1


func _motion_mesh_move(p: Vector2) -> void:
	var node: Dictionary = ed.node_of(int(_drag["id"]))
	if node.is_empty():
		return
	var delta: Vector2 = p - Vector2(_drag["start"])
	var o: Array = _drag["orig"]
	var a: Array = node["pts"][int(_drag["k"])]
	a[0] = float(o[0]) + delta.x
	a[1] = float(o[1]) + delta.y
	ed.rev += 1


# --- shape tools --------------------------------------------------------------------------------------------------------------------------

func _default_stroke(for_line: bool) -> Dictionary:
	var s: Dictionary = ed.new_style_stroke()
	if for_line and String(s.get("k", "none")) == "none":
		s = D.stroke_def("#000000", 1.0)
	return s


func _build_shape(a: Vector2, b: Vector2, alt: bool, shift: bool) -> Dictionary:
	var fill: Dictionary = ed.new_style_fill()
	var stroke: Dictionary = ed.new_style_stroke()
	var t: String = ed.tool
	match t:
		"rect", "ellipse":
			var r: Rect2 = _drag_rect(a, b, alt, shift)
			if r.size.x < 0.01 or r.size.y < 0.01:
				return {}
			if t == "rect":
				return D.make_rect(ed.doc, r.position.x, r.position.y, r.size.x, r.size.y, fill, stroke, 0.0)
			return D.make_ellipse(ed.doc, r.get_center().x, r.get_center().y, r.size.x * 0.5, r.size.y * 0.5, fill, stroke)
		"polygon", "star":
			var rad: float = a.distance_to(b)
			if rad < 0.5:
				return {}
			var ang: float = (b - a).angle()
			if shift:
				ang = roundf(ang / deg_to_rad(15.0)) * deg_to_rad(15.0)
			var poly := PackedVector2Array()
			var n: int = maxi(3, _shape_sides)
			if t == "polygon":
				for i in n:
					poly.append(a + Vector2.from_angle(ang + TAU * i / n) * rad)
			else:
				var ratio: float = float(ed.opt["star_ratio"])
				for i in n * 2:
					var rr: float = rad if i % 2 == 0 else rad * ratio
					poly.append(a + Vector2.from_angle(ang + PI * i / n) * rr)
			var node: Dictionary = D.make_path(ed.doc, [M.sub_from_poly(poly, true)], fill, stroke, "Polygon" if t == "polygon" else "Star")
			return node
		"line":
			var bb: Vector2 = b
			if shift:
				var d: Vector2 = b - a
				var ang2: float = roundf(d.angle() / deg_to_rad(45.0)) * deg_to_rad(45.0)
				bb = a + Vector2.from_angle(ang2) * d.length()
			if a.distance_to(bb) < 0.01:
				return {}
			return D.make_path(ed.doc, [M.sub_from_poly(PackedVector2Array([a, bb]), false)], D.no_fill(), _default_stroke(true), "Line")
	return {}


func _drag_rect(a: Vector2, b: Vector2, alt: bool, shift: bool) -> Rect2:
	var d: Vector2 = b - a
	if shift:
		var m: float = maxf(absf(d.x), absf(d.y))
		d = Vector2(signf(d.x) * m if d.x != 0.0 else m, signf(d.y) * m if d.y != 0.0 else m)
	if alt:
		return Rect2(a - d.abs(), d.abs() * 2.0)
	return Rect2(a, Vector2.ZERO).expand(a + d)


func _motion_newshape(mm: InputEventMouseMotion, p: Vector2) -> void:
	var a: Vector2 = _drag["a"]
	var sp: Vector2 = snap_pt(p)
	if Vector2(_drag["start_s"]).distance_to(mm.position) > 3.0:
		_drag["moved"] = true
	if not bool(_drag["moved"]):
		return
	_drag["b"] = sp
	_preview = _build_shape(a, sp, mm.alt_pressed, mm.shift_pressed)
	_preview["id"] = TEMP_ID
	ed.set_status(_shape_status(a, sp))


func _shape_status(a: Vector2, b: Vector2) -> String:
	var per: float = float(D.PT_PER.get(String(ed.doc.get("units", "pt")), 1.0))
	return "W %s  H %s %s" % [String.num(absf(b.x - a.x) / per, 1), String.num(absf(b.y - a.y) / per, 1), String(ed.doc.get("units", "pt"))]


func _finish_newshape(d: Dictionary, p: Vector2, mb: InputEventMouseButton) -> void:
	_preview = {}
	if not bool(d["moved"]):
		_shape_dialog(d["a"])
		return
	var b: Vector2 = d.get("b", snap_pt(p))
	var node: Dictionary = _build_shape(d["a"], b, mb.alt_pressed, mb.shift_pressed)
	if node.is_empty():
		return
	ed.push_undo()
	ed.add_node(node)


func _shape_dialog(at: Vector2) -> void:
	var t: String = ed.tool
	var fields: Array = []
	match t:
		"rect":
			fields = [{"key": "w", "label": "Width", "type": "float", "value": 100.0, "min": 0.1, "max": 100000.0}, {"key": "h", "label": "Height", "type": "float", "value": 100.0, "min": 0.1, "max": 100000.0}, {"key": "r", "label": "Corner radius", "type": "float", "value": 0.0, "min": 0.0, "max": 10000.0}]
		"ellipse":
			fields = [{"key": "w", "label": "Width", "type": "float", "value": 100.0, "min": 0.1, "max": 100000.0}, {"key": "h", "label": "Height", "type": "float", "value": 100.0, "min": 0.1, "max": 100000.0}]
		"polygon":
			fields = [{"key": "rad", "label": "Radius", "type": "float", "value": 60.0, "min": 0.1, "max": 100000.0}, {"key": "sides", "label": "Sides", "type": "int", "value": int(ed.opt["sides"]), "min": 3, "max": 100}]
		"star":
			fields = [{"key": "rad", "label": "Radius", "type": "float", "value": 60.0, "min": 0.1, "max": 100000.0}, {"key": "pts", "label": "Points", "type": "int", "value": int(ed.opt["star_points"]), "min": 3, "max": 100},
				{"key": "ratio", "label": "Inner radius ratio", "type": "float", "value": float(ed.opt["star_ratio"]), "min": 0.05, "max": 1.0, "step": 0.05}]
		_:
			return
	Cmds.param_dialog(ed, "Create " + String(ed.TOOL_NAMES.get(t, t)), fields, func(v: Dictionary) -> void:
		var node: Dictionary = {}
		var fill: Dictionary = ed.new_style_fill()
		var stroke: Dictionary = ed.new_style_stroke()
		match t:
			"rect":
				node = D.make_rect(ed.doc, at.x, at.y, float(v["w"]), float(v["h"]), fill, stroke, float(v["r"]))
			"ellipse":
				node = D.make_ellipse(ed.doc, at.x + float(v["w"]) * 0.5, at.y + float(v["h"]) * 0.5, float(v["w"]) * 0.5, float(v["h"]) * 0.5, fill, stroke)
			"polygon":
				ed.opt["sides"] = int(v["sides"])
				var poly := PackedVector2Array()
				for i in int(v["sides"]):
					poly.append(at + Vector2.from_angle(-PI * 0.5 + TAU * i / float(v["sides"])) * float(v["rad"]))
				node = D.make_path(ed.doc, [M.sub_from_poly(poly, true)], fill, stroke, "Polygon")
			"star":
				ed.opt["star_points"] = int(v["pts"])
				ed.opt["star_ratio"] = float(v["ratio"])
				var sp := PackedVector2Array()
				for i in int(v["pts"]) * 2:
					var rr: float = float(v["rad"]) if i % 2 == 0 else float(v["rad"]) * float(v["ratio"])
					sp.append(at + Vector2.from_angle(-PI * 0.5 + PI * i / float(v["pts"])) * rr)
				node = D.make_path(ed.doc, [M.sub_from_poly(sp, true)], fill, stroke, "Star")
		if not node.is_empty():
			ed.add_node(node), false)


# --- pen -------------------------------------------------------------------------------------------------------------------------------

func _press_pen(mb: InputEventMouseButton, p: Vector2) -> void:
	var sp: Vector2 = snap_pt(p)
	if _pen_id >= 0 and ed.idx.has(_pen_id):
		var node: Dictionary = ed.node_of(_pen_id)
		var sub: Dictionary = node["subs"][0]
		var pts: Array = sub["pts"]
		var f: Array = pts[0]
		if pts.size() >= 2 and ed.to_screen(Vector2(f[0], f[1])).distance_to(mb.position) <= 8.0:
			sub["closed"] = true
			if node.get("fill", {}).get("k", "none") == "none" and String(ed.fill_style.get("k", "none")) != "none":
				node["fill"] = ed.new_style_fill()
			_finish_pen()
			return
		pts.append([sp.x, sp.y, 0.0, 0.0, 0.0, 0.0])
		_pen_drag = true
		_drag = {"kind": "pen_handle", "id": _pen_id}
		ed.rev += 1
		return
	# continue an existing open path from its end anchor
	for n in _editable_nodes():
		if String(n.get("type", "")) != "path":
			continue
		for si in (n["subs"] as Array).size():
			var s: Dictionary = n["subs"][si]
			if bool(s["closed"]) or (s["pts"] as Array).is_empty():
				continue
			var last: Array = s["pts"][(s["pts"] as Array).size() - 1]
			if ed.to_screen(Vector2(last[0], last[1])).distance_to(mb.position) <= 8.0 and (n["subs"] as Array).size() == 1:
				ed.push_undo()
				_pen_id = D.nid(n)
				_pen_drag = false
				return
	ed.push_undo()
	var fill: Dictionary = D.no_fill()
	var node2: Dictionary = D.make_path(ed.doc, [{"closed": false, "pts": [[sp.x, sp.y, 0.0, 0.0, 0.0, 0.0]]}], fill, _default_stroke(true), "Path")
	ed.add_node(node2)
	_pen_id = D.nid(node2)
	_pen_drag = true
	_drag = {"kind": "pen_handle", "id": _pen_id}


func _motion_pen_handle(p: Vector2) -> void:
	var node: Dictionary = ed.node_of(int(_drag["id"]))
	if node.is_empty():
		return
	var pts: Array = node["subs"][0]["pts"]
	var a: Array = pts[pts.size() - 1]
	var off: Vector2 = p - Vector2(a[0], a[1])
	if off.length() * ed.zoom < 3.0:
		return
	a[4] = off.x
	a[5] = off.y
	a[2] = -off.x
	a[3] = -off.y
	ed.rev += 1


func _finish_pen() -> void:
	if _pen_id < 0:
		return
	var node: Dictionary = ed.node_of(_pen_id)
	_pen_id = -1
	_pen_drag = false
	if node.is_empty():
		return
	if (node["subs"][0]["pts"] as Array).size() < 2:
		Cmds.remove_node(ed, D.nid(node))
		ed.sel = []
	ed.touch()


# --- add / delete / convert anchor ---------------------------------------------------------------------------------------------------

func _path_under(pos: Vector2) -> Dictionary:
	var id: int = ed.pick(ed.to_doc(pos), true)
	if id < 0:
		return {}
	var n: Dictionary = ed.node_of(id)
	if String(n.get("type", "")) in ["path", "rect", "ellipse"]:
		return n
	return {}


func _press_addpt(p: Vector2, pos: Vector2) -> void:
	var nodes: Array = _editable_nodes()
	var n: Dictionary = {}
	if nodes.is_empty():
		n = _path_under(pos)
	else:
		n = nodes[0]
		for cand in nodes:
			if not _segment_hit_node(cand, p).is_empty():
				n = cand
	if n.is_empty():
		return
	var hit: Dictionary = _segment_hit_node(n, p)
	if hit.is_empty():
		return
	ed.push_undo()
	_ensure_path(n)
	var sub: Dictionary = n["subs"][int(hit["si"])]
	var pts: Array = sub["pts"]
	var seg: int = int(hit["seg"])
	var sp: Array = M.split_segment(pts[seg], pts[(seg + 1) % pts.size()], float(hit["t"]))
	pts[seg] = sp[0]
	pts.insert(seg + 1, sp[1])
	pts[(seg + 2) % pts.size()] = sp[2]
	if not ed.sel.has(D.nid(n)):
		ed.select_ids([D.nid(n)])
	ed.touch()


func _segment_hit_node(n: Dictionary, p: Vector2) -> Dictionary:
	var best := {}
	var best_d: float = 7.0 / ed.zoom
	var subs: Array = _subs_of(n)
	for si in subs.size():
		var res: Dictionary = M.nearest_on_sub(subs[si], p)
		if float(res["d"]) < best_d and int(res["seg"]) >= 0:
			best_d = float(res["d"])
			best = {"si": si, "seg": int(res["seg"]), "t": float(res["t"])}
	return best


func _press_delpt(pos: Vector2) -> void:
	var nodes: Array = _editable_nodes()
	if nodes.is_empty():
		var n0: Dictionary = _path_under(pos)
		if not n0.is_empty():
			ed.select_ids([D.nid(n0)])
			nodes = [n0]
	var hit: Dictionary = _anchor_hit(pos)
	if hit.is_empty():
		return
	ed.push_undo()
	var node: Dictionary = ed.node_of(int(hit["id"]))
	_ensure_path(node)
	var sub: Dictionary = node["subs"][int(hit["si"])]
	(sub["pts"] as Array).remove_at(int(hit["pi"]))
	if (sub["pts"] as Array).size() < 2:
		(node["subs"] as Array).remove_at(int(hit["si"]))
	if (node["subs"] as Array).is_empty():
		Cmds.remove_node(ed, D.nid(node))
	ed.asel.clear()
	ed.touch()


func _press_convert(pos: Vector2, p: Vector2) -> void:
	if _editable_nodes().is_empty():
		var n0: Dictionary = _path_under(pos)
		if n0.is_empty():
			return
		ed.select_ids([D.nid(n0)])
	var hit: Dictionary = _anchor_hit(pos)
	if hit.is_empty() or String(hit["kind"]) != "anchor":
		return
	ed.push_undo()
	var node: Dictionary = ed.node_of(int(hit["id"]))
	_ensure_path(node)
	var sub: Dictionary = node["subs"][int(hit["si"])]
	var a: Array = sub["pts"][int(hit["pi"])]
	if a[2] != 0.0 or a[3] != 0.0 or a[4] != 0.0 or a[5] != 0.0:
		a[2] = 0.0
		a[3] = 0.0
		a[4] = 0.0
		a[5] = 0.0
		ed.touch()
		return
	_drag = {"kind": "convert_pull", "id": int(hit["id"]), "si": int(hit["si"]), "pi": int(hit["pi"])}


func _motion_convert_pull(p: Vector2) -> void:
	var node: Dictionary = ed.node_of(int(_drag["id"]))
	var a: Array = node["subs"][int(_drag["si"])]["pts"][int(_drag["pi"])]
	var off: Vector2 = p - Vector2(a[0], a[1])
	a[4] = off.x
	a[5] = off.y
	a[2] = -off.x
	a[3] = -off.y
	ed.rev += 1


func _press_scissors(p: Vector2) -> void:
	var nodes: Array = _editable_nodes()
	if nodes.is_empty():
		var id: int = ed.pick(p, true)
		if id >= 0:
			nodes = []
			_collect_paths(ed.node_of(id), nodes)
	for n in nodes:
		var hit: Dictionary = _segment_hit_node(n, p)
		if hit.is_empty():
			continue
		ed.push_undo()
		_ensure_path(n)
		var si: int = int(hit["si"])
		var sub: Dictionary = n["subs"][si]
		var pts: Array = sub["pts"]
		var seg: int = int(hit["seg"])
		var t: float = float(hit["t"])
		var cut_idx: int
		if t < 0.02:
			cut_idx = seg
		elif t > 0.98:
			cut_idx = (seg + 1) % pts.size()
		else:
			var sp: Array = M.split_segment(pts[seg], pts[(seg + 1) % pts.size()], t)
			pts[seg] = sp[0]
			pts.insert(seg + 1, sp[1])
			pts[(seg + 2) % pts.size()] = sp[2]
			cut_idx = seg + 1
		_cut_at(n, si, cut_idx)
		# split multi-sub results into separate nodes so each half can be moved
		if (n["subs"] as Array).size() > 1:
			var extra: Array = []
			var keep: Array = [n["subs"][0]]
			for k in range(1, (n["subs"] as Array).size()):
				extra.append(D.make_path(ed.doc, [n["subs"][k]], (n["fill"] as Dictionary).duplicate(true), (n["stroke"] as Dictionary).duplicate(true), "Path"))
			n["subs"] = keep
			var arr: Array = ed.idx[D.nid(n)]["arr"]
			var at: int = D.index_in(arr, D.nid(n))
			for k in extra.size():
				arr.insert(at + 1 + k, extra[k])
		ed.touch()
		return


# --- freehand tools ---------------------------------------------------------------------------------------------------------------------

func _finish_freehand() -> void:
	var pts: PackedVector2Array = _stroke_pts
	_stroke_pts = PackedVector2Array()
	if pts.size() < 2:
		return
	match ed.tool:
		"pencil", "brush":
			var closed: bool = false
			if ed.tool == "pencil" and pts.size() > 6 and pts[0].distance_to(pts[pts.size() - 1]) * ed.zoom < 10.0:
				closed = true
				pts.resize(pts.size() - 1)
			var sub: Dictionary = M.smooth_polyline(pts, closed, maxf(0.4, float(ed.opt["pencil_tol"]) / ed.zoom))
			var stroke: Dictionary = _default_stroke(true)
			var fill: Dictionary = D.no_fill()
			if closed and String(ed.fill_style.get("k", "none")) != "none":
				fill = ed.new_style_fill()
			if ed.tool == "brush":
				stroke["w"] = float(ed.opt["brush_w"])
				stroke["cap"] = "round"
				stroke["join"] = "round"
			var node: Dictionary = D.make_path(ed.doc, [sub], fill, stroke, "Brush Stroke" if ed.tool == "brush" else "Path")
			ed.push_undo()
			ed.add_node(node)
		"blob":
			_finish_blob(pts)
		"eraser":
			_finish_eraser(pts)


func _finish_blob(pts: PackedVector2Array) -> void:
	var region: Array = M.normalize(M.stroke_polys(pts, false, float(ed.opt["blob_w"]), "round", "round"))
	if region.is_empty():
		return
	ed.push_undo()
	var fill: Dictionary = ed.new_style_fill()
	if String(fill.get("k", "none")) == "none":
		fill = D.solid("#000000")
	# merge into a selected / touching shape with the same fill colour
	var target: Dictionary = {}
	for n in ed.scope_items():
		if String(n.get("type", "")) in ["path", "rect", "ellipse"] and String((n.get("fill", {}) as Dictionary).get("k", "")) == "solid" and D.fill_color(n["fill"]).is_equal_approx(D.fill_color(fill)):
			var reg: Array = G.node_region(n, _dctx())
			if not reg.is_empty() and not M.region_op("intersect", reg, region).is_empty():
				target = n
	if not target.is_empty():
		var merged: Array = M.region_op("union", G.node_region(target, _dctx()), region)
		D.to_path(target)
		target["subs"] = G.region_subs(merged)
		ed.touch()
		ed.select_ids([D.nid(target)])
		return
	var node: Dictionary = D.make_path(ed.doc, G.region_subs(region), fill, D.stroke_def(null), "Blob")
	ed.add_node(node)


func _finish_eraser(pts: PackedVector2Array) -> void:
	var ereg: Array = M.normalize(M.stroke_polys(pts, false, float(ed.opt["eraser_w"]), "round", "round"))
	if ereg.is_empty():
		return
	var eb: Rect2 = M.region_bounds(ereg)
	ed.push_undo()
	var targets: Array = []
	if ed.sel.is_empty():
		targets = ed.scope_items().duplicate()
	else:
		targets = Cmds.ordered_sel(ed)
	var changed: Array = []
	for n in targets:
		if not ed.selectable(n) or not eb.intersects(ed.bounds_of_nodes([n]).grow(2.0)):
			continue
		_erase_in(n, ereg)
		changed.append(n)
	ed.touch()


func _erase_in(node: Dictionary, ereg: Array) -> void:
	if node.has("kids"):
		for k in (node["kids"] as Array).duplicate():
			_erase_in(k, ereg)
		return
	var t: String = String(node.get("type", ""))
	if t not in ["path", "rect", "ellipse"]:
		return
	var reg: Array = G.node_region(node, _dctx())
	var has_fill: bool = String((node["fill"] as Dictionary).get("k", "none")) != "none"
	var has_stroke: bool = String((node["stroke"] as Dictionary).get("k", "none")) != "none"
	var region: Array = []
	if has_fill and not reg.is_empty():
		region = M.region_op("minus", reg, ereg)
	var arr: Array = ed.idx[D.nid(node)]["arr"]
	var at: int = D.index_in(arr, D.nid(node))
	var extra: Array = []
	if has_stroke:
		var st: Dictionary = node["stroke"]
		var sreg: Array = []
		for leaf in G.leaves_of(node, _dctx()):
			if String(leaf["kind"]) != "shape":
				continue
			for o in leaf["outs"]:
				var pieces: Array = M.stroke_polys(o["poly"], bool(o["closed"]), float(st.get("w", 1.0)), String(st.get("cap", "butt")), String(st.get("join", "miter")), st.get("dash", []), float(st.get("doff", 0.0)))
				sreg = pieces if sreg.is_empty() else M.region_op("union", sreg, pieces)
		var left: Array = M.region_op("minus", sreg, ereg)
		if not left.is_empty():
			extra.append(D.make_path(ed.doc, G.region_subs(left), D.solid(String(st.get("c", "#000000"))), D.stroke_def(null), "Erased stroke"))
	if has_fill:
		if region.is_empty():
			arr.remove_at(at)
		else:
			node["type"] = "path"
			for k in ["x", "y", "w", "h", "r", "cx", "cy", "rx", "ry"]:
				node.erase(k)
			node["subs"] = G.region_subs(region)
			node["stroke"] = D.stroke_def(null)
			at += 1
	else:
		arr.remove_at(at)
	for i in extra.size():
		arr.insert(clampi(at + i, 0, arr.size()), extra[i])


func _finish_builder(d: Dictionary) -> void:
	var pts: PackedVector2Array = d["pts"]
	var nodes: Array = Cmds.ordered_sel(ed)
	if nodes.size() < 2 or pts.size() < 2:
		return
	ed.push_undo()
	# merge: divide, then fuse the pieces the drag crossed (or delete them with Alt)
	var pieces: Array = G.pathfinder(ed.doc, "divide", nodes, _dctx())
	var hit: Array = []
	for pc in pieces:
		var reg: Array = G.node_region(pc, _dctx())
		for q in pts:
			if M.in_region(q, reg):
				hit.append(pc)
				break
	var rest: Array = []
	for pc in pieces:
		if not hit.has(pc):
			rest.append(pc)
	var result: Array = rest
	if not hit.is_empty() and not bool(d["alt"]):
		var u: Array = G.node_region(hit[0], _dctx())
		for k in range(1, hit.size()):
			u = M.region_op("union", u, G.node_region(hit[k], _dctx()))
		var st: Dictionary = G.top_style(hit[0], _dctx())
		result.append(D.make_path(ed.doc, G.region_subs(u), st["fill"], st["stroke"], "Shape Builder"))
	Cmds.replace_nodes(ed, nodes, result)
	ed.touch()
	ed.select_ids(Cmds.ids_of(result))


# --- rotate / scale / reflect -------------------------------------------------------------------------------------------------------------

func _press_xf(mb: InputEventMouseButton, p: Vector2) -> void:
	if ed.sel.is_empty():
		var id: int = ed.pick(p)
		if id >= 0:
			ed.select_ids([id])
		else:
			return
	var origin: Vector2 = _xf_origin()
	ed.push_undo()
	var copied := false
	if mb.alt_pressed:
		var made: Array = []
		for n in Cmds.ordered_sel(ed):
			var c: Dictionary = D.clone(ed.doc, n)
			var arr: Array = ed.idx[D.nid(n)]["arr"]
			arr.insert(D.index_in(arr, D.nid(n)) + 1, c)
			made.append(c)
		ed.touch()
		ed.select_ids(Cmds.ids_of(made))
		copied = true
	_drag = {"kind": "xf", "start": p, "origin": origin, "orig": _snapshot_selection(), "moved": copied, "start_s": mb.position}


func _motion_xf(mm: InputEventMouseMotion, p: Vector2) -> void:
	var o: Vector2 = _drag["origin"]
	if not bool(_drag["moved"]):
		if Vector2(_drag["start_s"]).distance_to(mm.position) < 3.0:
			return
	_drag["moved"] = true
	var s: Vector2 = _drag["start"]
	var xf := Transform2D.IDENTITY
	match ed.tool:
		"rotate":
			var ang: float = (p - o).angle() - (s - o).angle()
			if mm.shift_pressed:
				ang = roundf(ang / deg_to_rad(15.0)) * deg_to_rad(15.0)
			xf = Transform2D(0.0, o) * Transform2D(ang, Vector2.ZERO) * Transform2D(0.0, -o)
			ed.set_status("Rotate %s°" % String.num(rad_to_deg(ang), 1))
		"scale":
			var ds: Vector2 = s - o
			var dp: Vector2 = p - o
			var sx: float = dp.x / ds.x if absf(ds.x) > 0.5 else 1.0
			var sy: float = dp.y / ds.y if absf(ds.y) > 0.5 else 1.0
			if mm.shift_pressed:
				var k: float = dp.length() / maxf(ds.length(), 0.001)
				sx = k
				sy = k
			xf = Transform2D(0.0, o) * Transform2D().scaled(Vector2(sx, sy)) * Transform2D(0.0, -o)
			ed.set_status("Scale %s%%  %s%%" % [String.num(sx * 100.0, 1), String.num(sy * 100.0, 1)])
		"reflect":
			var dv: Vector2 = p - o
			if dv.length() < 2.0:
				return
			var th: float = dv.angle()
			if mm.shift_pressed:
				th = roundf(th / deg_to_rad(45.0)) * deg_to_rad(45.0)
			var rot := Transform2D(th, Vector2.ZERO)
			xf = Transform2D(0.0, o) * rot * Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2.ZERO) * rot.affine_inverse() * Transform2D(0.0, -o)
	_restore_orig(_drag["orig"])
	for n in Cmds.ordered_sel(ed):
		D.apply_xf(n, xf, ed.scale_strokes)
	ed.rev += 1


# --- type ---------------------------------------------------------------------------------------------------------------------------------

func _press_type(p: Vector2, _dbl: bool) -> void:
	var id: int = ed.pick(p, true)
	if id >= 0 and String(ed.node_of(id).get("type", "")) == "text":
		ed.select_ids([id])
		_begin_text_edit(id)
		return
	ed.push_undo()
	var fill: Dictionary = ed.new_style_fill()
	if String(fill.get("k", "none")) == "none":
		fill = D.solid("#000000")
	var node: Dictionary = D.make_text(ed.doc, p.x, p.y, "Text", float(ed.opt["text_size"]), fill)
	ed.add_node(node)
	_begin_text_edit(D.nid(node), true)


func _begin_text_edit(id: int, select_all: bool = false) -> void:
	var node: Dictionary = ed.node_of(id)
	if node.is_empty():
		return
	_text_id = id
	_text_edit.text = String(node.get("text", ""))
	var sp: Vector2 = ed.to_screen(Vector2(float(node["x"]), float(node["y"])))
	_text_edit.position = sp + Vector2(0, -float(node["size"]) * ed.zoom - 4.0)
	_text_edit.size = Vector2(maxf(180.0, 220.0), 70.0)
	_text_edit.visible = true
	_text_edit.grab_focus()
	if select_all:
		_text_edit.select_all()
	if not _text_edit.is_connected("focus_exited", _on_text_focus_lost):
		_text_edit.focus_exited.connect(_on_text_focus_lost)


func _on_text_focus_lost() -> void:
	if _text_edit.visible and not _text_edit.has_focus():
		call_deferred("_maybe_finish_text")


func _maybe_finish_text() -> void:
	if _text_edit.visible and not _text_edit.has_focus():
		_finish_text()


func _on_text_changed() -> void:
	var node: Dictionary = ed.node_of(_text_id)
	if node.is_empty():
		return
	node["text"] = _text_edit.text
	ed.rev += 1
	queue_redraw()


func _finish_text() -> void:
	if not _text_edit.visible:
		return
	_text_edit.visible = false
	var id: int = _text_id
	_text_id = -1
	var node: Dictionary = ed.node_of(id)
	if not node.is_empty() and String(node.get("text", "")).strip_edges() == "":
		Cmds.remove_node(ed, id)
		ed.sel = []
	ed.touch()


# --- dimension ----------------------------------------------------------------------------------------------------------------------------

func _press_dim(mb: InputEventMouseButton, p: Vector2) -> void:
	var kind: String = String(ed.opt["dim_kind"])
	var sp: Vector2 = snap_pt(p)
	if kind == "radial" and _dimst == 0:
		var id: int = ed.pick(p, true)
		if id >= 0 and String(ed.node_of(id).get("type", "")) == "ellipse":
			var e: Dictionary = ed.node_of(id)
			var c := Vector2(float(e["cx"]), float(e["cy"]))
			_commit_dim({"kind": "radial", "o": [c.x, c.y], "a": [c.x + float(e["rx"]), c.y], "p": [c.x, c.y]})
			return
	if _dimst == 0:
		_dim = {}
		if kind == "angular":
			_dim["o"] = [sp.x, sp.y]
			_dimst = 1
			return
		if kind == "radial":
			_dim["o"] = [sp.x, sp.y]
			_dimst = 1
			return
		_dim["a"] = [sp.x, sp.y]
		_drag = {"kind": "dimdrag", "a": sp}
		_dimst = 1
		return
	if kind == "angular":
		if not _dim.has("a"):
			_dim["a"] = [sp.x, sp.y]
		elif not _dim.has("b"):
			_dim["b"] = [sp.x, sp.y]
		else:
			_dim["p"] = [sp.x, sp.y]
			_commit_dim(_dim.duplicate())
		return
	if kind == "radial":
		_dim["a"] = [sp.x, sp.y]
		_commit_dim({"kind": "radial", "o": _dim["o"], "a": [sp.x, sp.y], "p": _dim["o"]})
		return
	if _dimst == 1 and not _dim.has("b"):
		_dim["b"] = [sp.x, sp.y]
		_dimst = 2
		return
	if _dimst == 2:
		_dim["p"] = [sp.x, sp.y]
		_commit_dim(_dim.duplicate())


func _commit_dim(src: Dictionary) -> void:
	ed.push_undo()
	var node: Dictionary = D.base_node(ed.doc, "dim", "Dimension")
	node["kind"] = String(src.get("kind", ed.opt["dim_kind"]))
	for k in ["a", "b", "o", "p"]:
		if src.has(k):
			node[k] = src[k]
	if not node.has("b"):
		node["b"] = node["a"]
	if not node.has("p"):
		node["p"] = node["b"]
	node["orient"] = String(ed.opt["dim_orient"])
	node["w"] = 1.0
	node["c"] = "#e04a2f"
	node["tc"] = "#1b2a52"
	node["arrow"] = "filled"
	node["asz"] = 7.0
	node["fsize"] = 12.0
	node["prec"] = 1
	node["pos"] = "away"
	node["align"] = "center"
	node["mode"] = "diameter"
	_dimst = 0
	_dim = {}
	ed.add_node(node)


# --- gradient tool --------------------------------------------------------------------------------------------------------------------------

func _press_gradient(mb: InputEventMouseButton, p: Vector2) -> void:
	if ed.sel.is_empty():
		var id: int = ed.pick(p)
		if id < 0:
			return
		ed.select_ids([id])
	var t: Dictionary = _gradient_target()
	if not t.is_empty():
		if ed.to_screen(t["a"]).distance_to(mb.position) <= 8.0:
			ed.push_undo()
			_drag = {"kind": "gradient_a"}
			return
		if ed.to_screen(t["b"]).distance_to(mb.position) <= 8.0:
			ed.push_undo()
			_drag = {"kind": "gradient_b"}
			return
	ed.push_undo()
	_drag = {"kind": "gradient_new", "a": snap_pt(p), "b": snap_pt(p), "stops": null}


func _apply_gradient_drag() -> void:
	var a: Vector2 = _drag["a"]
	var b: Vector2 = _drag["b"]
	if a.distance_to(b) < 0.5:
		return
	for n in ed.sel_nodes():
		_set_node_gradient(n, a, b)
	ed.rev += 1
	ed.refresh_chips()


func _set_node_gradient(n: Dictionary, a: Vector2, b: Vector2) -> void:
	var targets: Array = []
	_collect_styled(n, targets)
	for t in targets:
		var bb: Rect2 = G.node_bounds(t, _dctx())
		if bb.size.x < 0.001 or bb.size.y < 0.001:
			continue
		var f: Dictionary = t["fill"]
		var k: String = String(ed.opt["gradient_kind"])
		if String(f.get("k", "none")) in ["lin", "rad"]:
			k = String(f["k"]) if _drag.get("kind", "") != "gradient_new" else k
		var stops: Array = (f.get("stops", []) as Array).duplicate(true) if String(f.get("k", "none")) in ["lin", "rad"] else []
		if stops.is_empty():
			var c0: String = M.hexs(D.fill_color(f)) if String(f.get("k", "none")) == "solid" else "#ffffff"
			stops = D.default_stops(c0, "#000000" if c0 != "#000000ff" and c0.to_lower() != "#000000" else "#ffffff")
		var ng: Dictionary = {"k": k, "stops": stops, "ang": 0.0}
		ng["g"] = [(a.x - bb.position.x) / bb.size.x, (a.y - bb.position.y) / bb.size.y, (b.x - bb.position.x) / bb.size.x, (b.y - bb.position.y) / bb.size.y]
		t["fill"] = ng


func _collect_styled(n: Dictionary, out: Array) -> void:
	if n.has("kids"):
		for k in n["kids"]:
			_collect_styled(k, out)
	elif String(n.get("type", "")) in ["path", "rect", "ellipse", "text"]:
		out.append(n)


func _motion_gradient_move(p: Vector2) -> void:
	var t: Dictionary = _gradient_target()
	if t.is_empty():
		return
	var a: Vector2 = t["a"]
	var b: Vector2 = t["b"]
	if String(_drag["kind"]) == "gradient_a":
		a = snap_pt(p, false)
	else:
		b = snap_pt(p, false)
	_drag["a"] = a
	_drag["b"] = b
	var kind: String = String(_drag["kind"])
	_drag["kind"] = "gradient_edit"
	_apply_gradient_drag()
	_drag["kind"] = kind


# --- mesh, eyedropper, blend, perspective ---------------------------------------------------------------------------------------------------

func _press_mesh(mb: InputEventMouseButton, p: Vector2, pos: Vector2) -> void:
	var mh: Vector2i = _mesh_hit(pos)
	if mh.x >= 0:
		_mesh_sel = mh
		if mb.shift_pressed:
			ed.push_undo()
			ed.node_of(mh.x)["pts"][mh.y][2] = M.hexs(D.fill_color(ed.fill_style))
			ed.touch()
			return
		ed.push_undo()
		_drag = {"kind": "mesh_move", "id": mh.x, "k": mh.y, "start": p, "orig": (ed.node_of(mh.x)["pts"][mh.y] as Array).duplicate()}
		return
	var id: int = ed.pick(p, true)
	if id < 0:
		return
	var n: Dictionary = ed.node_of(id)
	if String(n.get("type", "")) == "mesh":
		ed.select_ids([id])
		return
	ed.push_undo()
	var mesh: Dictionary = Cmds.make_mesh(ed, n.duplicate(true), int(ed.opt["mesh_rows"]), int(ed.opt["mesh_cols"]))
	if mesh.is_empty():
		return
	n.clear()
	for k in mesh:
		n[k] = mesh[k]
	ed.touch()
	ed.select_ids([id])


func _press_eyedrop(mb: InputEventMouseButton, p: Vector2) -> void:
	var id: int = ed.pick(p, true)
	if id < 0:
		return
	var n: Dictionary = ed.node_of(id)
	if mb.alt_pressed:
		ed.push_undo()
		_apply_node_style(n, ed.fill_style, ed.stroke_style)
		ed.touch()
		return
	var st: Dictionary = G.top_style(n, _dctx())
	ed.fill_style = (st["fill"] as Dictionary).duplicate(true)
	ed.stroke_style = (st["stroke"] as Dictionary).duplicate(true)
	if not ed.sel.is_empty():
		ed.push_undo()
		for t in ed.sel_nodes():
			_apply_node_style(t, ed.fill_style, ed.stroke_style)
		ed.touch()
	ed.refresh_chips()
	ed.panels.refresh_props()


func _apply_node_style(n: Dictionary, fill: Dictionary, stroke: Dictionary) -> void:
	var targets: Array = []
	_collect_styled(n, targets)
	for t in targets:
		t["fill"] = fill.duplicate(true)
		t["stroke"] = stroke.duplicate(true)


func _press_blend(p: Vector2) -> void:
	var id: int = ed.pick(p)
	if id < 0:
		_blend_first = -1
		return
	var top: int = id
	if _blend_first < 0:
		_blend_first = top
		ed.select_ids([top])
		return
	if top == _blend_first:
		return
	ed.select_ids([_blend_first, top])
	_blend_first = -1
	Cmds.blend_make(ed)


func _press_persp(pos: Vector2) -> void:
	var p: Dictionary = ed.doc.get("persp", {})
	if p.is_empty():
		return
	for h in _persp_handles(p):
		if ed.to_screen(h["p"]).distance_to(pos) <= 9.0:
			ed.push_undo()
			_drag = {"kind": "persp_h", "h": h["k"]}
			return


func _motion_persp_handle(p: Vector2) -> void:
	var pp: Dictionary = ed.doc["persp"]
	var g := Vector2(float(pp["cx"]), float(pp["gy"]))
	match String(_drag["h"]):
		"vpl":
			pp["vpl"] = minf(p.x, float(pp["cx"]) - 20.0)
			pp["hy"] = p.y
		"vpr":
			pp["vpr"] = maxf(p.x, float(pp["cx"]) + 20.0)
			pp["hy"] = p.y
		"horizon":
			pp["hy"] = minf(p.y, float(pp["gy"]) - 20.0)
		"ground":
			pp["cx"] = p.x
			pp["gy"] = p.y
		"height":
			pp["h"] = maxf(20.0, g.y - p.y)
		"sl":
			var vl := Vector2(float(pp["vpl"]), float(pp["hy"]))
			var t: float = (p - g).dot(vl - g) / maxf((vl - g).length_squared(), 0.001)
			pp["sl"] = clampf(t, 0.1, 0.95)
		"sr":
			var vr := Vector2(float(pp["vpr"]), float(pp["hy"]))
			var t2: float = (p - g).dot(vr - g) / maxf((vr - g).length_squared(), 0.001)
			pp["sr"] = clampf(t2, 0.1, 0.95)
	ed.rev += 1
	G.clear_cache()


func _press_pselect(mb: InputEventMouseButton, p: Vector2) -> void:
	var pp: Dictionary = ed.doc.get("persp", {})
	if pp.is_empty() or not bool(pp.get("show", false)):
		return
	var id: int = ed.pick(p)
	if id >= 0 and not ed.sel.has(id):
		ed.select_ids([id], mb.shift_pressed)
	if ed.sel.is_empty():
		return
	ed.push_undo()
	if mb.alt_pressed:
		var made: Array = []
		for n in Cmds.ordered_sel(ed):
			var c: Dictionary = D.clone(ed.doc, n)
			var arr: Array = ed.idx[D.nid(n)]["arr"]
			arr.insert(D.index_in(arr, D.nid(n)) + 1, c)
			made.append(c)
		ed.touch()
		ed.select_ids(Cmds.ids_of(made))
	var plane_name: String = String(pp.get("active", "left"))
	var attached: bool = false
	for n in Cmds.ordered_sel(ed):
		var fx: Dictionary = D.fx_of(n, "persp")
		if not fx.is_empty():
			plane_name = String(fx["plane"])
			attached = true
	if not attached:
		Cmds.persp_attach(ed)
	var planes: Dictionary = G.persp_planes(pp)
	var plane: Dictionary = planes[plane_name]
	var inv: Basis = M.proj_invert(plane["m"])
	var uv: Vector2 = M.proj_apply_inv(inv, p)
	_drag = {"kind": "pmove", "plane": plane_name, "inv": inv, "w": float(plane["w"]), "h": float(plane["h"]), "start": uv, "orig": _snapshot_selection()}


func _motion_pmove(p: Vector2) -> void:
	var uv: Vector2 = M.proj_apply_inv(_drag["inv"], p)
	var d: Vector2 = (uv - Vector2(_drag["start"])) * Vector2(float(_drag["w"]), float(_drag["h"]))
	_restore_orig(_drag["orig"])
	for n in Cmds.ordered_sel(ed):
		D.apply_xf(n, Transform2D(0.0, d))
	ed.rev += 1


# --- artboards ------------------------------------------------------------------------------------------------------------------------------

func _press_artboard(p: Vector2) -> void:
	var abs_: Array = ed.doc["artboards"]
	var active: int = clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)
	var a: Dictionary = abs_[active]
	var r := Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
	var hp: Array = _ab_handle_points(r)
	for i in hp.size():
		if ed.to_screen(hp[i]).distance_to(_mouse) <= 8.0:
			ed.push_undo()
			_drag = {"kind": "artboard_size", "i": active, "h": i, "rect": r}
			return
	for i in range(abs_.size() - 1, -1, -1):
		var b: Dictionary = abs_[i]
		var br := Rect2(float(b["x"]), float(b["y"]), float(b["w"]), float(b["h"]))
		if br.has_point(p):
			ed.doc["active_ab"] = i
			ed._refresh_artboard_opt()
			ed.push_undo()
			var inside: Array = []
			for n in ed.scope_items():
				if br.has_point(ed.bounds_of_nodes([n]).get_center()):
					inside.append(D.nid(n))
			_drag = {"kind": "artboard_move", "i": i, "start": p, "rect": br, "orig": (abs_[i] as Dictionary).duplicate(), "nodes": inside, "snapshot": _snap_nodes(inside)}
			return
	ed.push_undo()
	var n_ab := {"name": "Artboard %d" % (abs_.size() + 1), "x": p.x, "y": p.y, "w": 1.0, "h": 1.0}
	abs_.append(n_ab)
	ed.doc["active_ab"] = abs_.size() - 1
	_drag = {"kind": "artboard_new", "i": abs_.size() - 1, "start": p}


func _snap_nodes(ids: Array) -> Dictionary:
	var o := {}
	for id in ids:
		var n: Dictionary = ed.node_of(int(id))
		if not n.is_empty():
			o[int(id)] = n.duplicate(true)
	return o


func _motion_artboard(p: Vector2) -> void:
	var abs_: Array = ed.doc["artboards"]
	var i: int = int(_drag["i"])
	var a: Dictionary = abs_[i]
	match String(_drag["kind"]):
		"artboard_move":
			var delta: Vector2 = p - Vector2(_drag["start"])
			var o: Dictionary = _drag["orig"]
			a["x"] = float(o["x"]) + delta.x
			a["y"] = float(o["y"]) + delta.y
			_restore_orig(_drag["snapshot"])
			for id in _drag["nodes"]:
				var n: Dictionary = ed.node_of(int(id))
				if not n.is_empty():
					D.apply_xf(n, Transform2D(0.0, delta))
		"artboard_size":
			var r: Rect2 = _drag["rect"]
			var h: int = int(_drag["h"])
			var l: float = r.position.x
			var t: float = r.position.y
			var rr: float = r.end.x
			var bt: float = r.end.y
			if h in [0, 6, 7]:
				l = p.x
			if h in [2, 3, 4]:
				rr = p.x
			if h in [0, 1, 2]:
				t = p.y
			if h in [4, 5, 6]:
				bt = p.y
			a["x"] = minf(l, rr)
			a["y"] = minf(t, bt)
			a["w"] = maxf(1.0, absf(rr - l))
			a["h"] = maxf(1.0, absf(bt - t))
		"artboard_new":
			var s: Vector2 = _drag["start"]
			a["x"] = minf(s.x, p.x)
			a["y"] = minf(s.y, p.y)
			a["w"] = maxf(1.0, absf(p.x - s.x))
			a["h"] = maxf(1.0, absf(p.y - s.y))
	ed.rev += 1


func _finish_artboard() -> void:
	var abs_: Array = ed.doc["artboards"]
	if abs_.size() > 0:
		var last: Dictionary = abs_[abs_.size() - 1]
		if float(last["w"]) < 4.0 and float(last["h"]) < 4.0 and String(last["name"]).begins_with("Artboard") and abs_.size() > 1 and float(last["w"]) <= 1.0:
			abs_.pop_back()
			ed.doc["active_ab"] = 0
	ed.touch()
	ed._refresh_artboard_opt()


# --- keyboard -------------------------------------------------------------------------------------------------------------------------------------

func key_event(k: InputEventKey) -> bool:
	if k.keycode == KEY_SPACE and not k.is_command_or_control_pressed():
		if k.pressed and not k.echo:
			if get_global_rect().has_point(get_global_mouse_position()):
				_space = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				return true
		elif not k.pressed:
			var was: bool = _space
			_space = false
			mouse_default_cursor_shape = Control.CURSOR_CROSS if ed.tool not in ["select", "direct"] else Control.CURSOR_ARROW
			return was
		return _space
	if not k.pressed:
		return false
	if not get_global_rect().has_point(get_global_mouse_position()) and not has_focus():
		return false
	match k.keycode:
		KEY_ESCAPE:
			if ed.tool == "pen" and _pen_id >= 0:
				_finish_pen()
				return true
			_dimst = 0
			_dim = {}
			_blend_first = -1
			if not _drag.is_empty():
				_drag = {}
				_preview = {}
				_stroke_pts = PackedVector2Array()
				queue_redraw()
				return true
			if ed.isolate >= 0:
				ed.isolate = int(ed.idx[ed.isolate]["parent"]) if ed.idx.has(ed.isolate) else -1
				ed.touch()
				return true
		KEY_ENTER, KEY_KP_ENTER:
			if ed.tool == "pen" and _pen_id >= 0:
				_finish_pen()
				return true
		KEY_BACKSPACE:
			if not (k.is_command_or_control_pressed()):
				ed.do_action("delete")
				return true
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
			if String(_drag.get("kind", "")) == "newshape" and ed.tool in ["polygon", "star"] and k.keycode in [KEY_UP, KEY_DOWN]:
				_shape_sides = clampi(_shape_sides + (1 if k.keycode == KEY_UP else -1), 3, 100)
				ed.opt["star_points" if ed.tool == "star" else "sides"] = _shape_sides
				if _drag.has("b"):
					_preview = _build_shape(_drag["a"], _drag["b"], false, false)
					_preview["id"] = TEMP_ID
				queue_redraw()
				return true
			if ed.tool in ["select", "direct"] and (not ed.sel.is_empty()):
				var step: float = ed.key_inc * float(D.PT_PER.get(String(ed.doc.get("units", "pt")), 1.0)) * (10.0 if k.shift_pressed else 1.0)
				var d := Vector2.ZERO
				match k.keycode:
					KEY_UP:
						d.y = -step
					KEY_DOWN:
						d.y = step
					KEY_LEFT:
						d.x = -step
					KEY_RIGHT:
						d.x = step
				if ed.tool == "direct" and has_anchor_selection():
					_nudge_anchors(d)
				else:
					Cmds.nudge(ed, d)
				return true
	return false


func _nudge_anchors(d: Vector2) -> void:
	ed.push_undo()
	for key in ed.asel:
		var node: Dictionary = ed.node_of(int(key))
		if node.is_empty():
			continue
		_ensure_path(node)
		for ak in (ed.asel[key] as Dictionary):
			var parts: PackedStringArray = String(ak).split(":")
			var a: Array = node["subs"][int(parts[0])]["pts"][int(parts[1])]
			a[0] = float(a[0]) + d.x
			a[1] = float(a[1]) + d.y
	ed.touch()


# --- PNG export view ------------------------------------------------------------------------------------------------------------------------------

class ExportView extends Control:
	var ed
	var box := Rect2()
	var scale_f := 1.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
		var xf := Transform2D(0.0, Vector2.ZERO) * Transform2D().scaled(Vector2(scale_f, scale_f)) * Transform2D(0.0, -box.position)
		draw_set_transform_matrix(xf)
		var dc: Dictionary = ed.dctx()
		var st := {"alpha": 1.0, "outline": false, "zoom": scale_f, "base": xf, "images": ed.images, "dctx": dc}
		for layer in ed.doc["layers"]:
			if not bool(layer.get("vis", true)):
				continue
			for node in layer["items"]:
				for leaf in G.leaves_of(node, dc):
					R.draw_leaf(self, leaf, st)
