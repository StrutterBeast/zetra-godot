@tool
extends RefCounted
## VectorCraft object commands: everything the menus and the panels do to the selection. All functions are static and
## take the editor (vectorcraft_editor.gd) as `ed`. Each one pushes an undo step, edits the document and calls ed.touch().

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")
const G := preload("res://addons/zetra_blue/vectorcraft/vc_geo.gd")

const PF_OPS := {"pf_unite": "unite", "pf_minus_front": "minus_front", "pf_intersect": "intersect", "pf_exclude": "exclude", "pf_divide": "divide",
	"pf_trim": "trim", "pf_merge": "merge", "pf_crop": "crop", "pf_outline": "outline", "pf_minus_back": "minus_back"}


# --- helpers ---------------------------------------------------------------------------------------------

## Selected nodes in stacking order (back to front), skipping nodes whose ancestor is also selected.
static func ordered_sel(ed) -> Array:
	var out: Array = []
	var sel: Array = ed.sel
	for n in D.all_nodes(ed.doc):
		var id: int = D.nid(n)
		if not sel.has(id):
			continue
		var e: Dictionary = ed.idx[id]
		var p: int = int(e["parent"])
		var skip := false
		while p >= 0:
			if sel.has(p):
				skip = true
				break
			p = int(ed.idx[p]["parent"])
		if not skip:
			out.append(n)
	return out


static func remove_node(ed, id: int) -> void:
	var e: Variant = ed.idx.get(id)
	if e == null:
		return
	var arr: Array = (e as Dictionary)["arr"]
	var i: int = D.index_in(arr, id)
	if i >= 0:
		arr.remove_at(i)


## Replaces a set of nodes (already in the doc) with new nodes placed where the topmost of them was.
static func replace_nodes(ed, old_nodes: Array, new_nodes: Array) -> void:
	if old_nodes.is_empty():
		return
	var top: Dictionary = old_nodes[old_nodes.size() - 1]
	var e: Dictionary = ed.idx[D.nid(top)]
	var arr: Array = e["arr"]
	var at: int = D.index_in(arr, D.nid(top))
	for n in old_nodes:
		remove_node(ed, D.nid(n))
	at = clampi(at - (old_nodes.size() - 1) if old_nodes.size() > 1 and _same_arr(ed, old_nodes) else at, 0, arr.size())
	for i in new_nodes.size():
		arr.insert(clampi(at + i, 0, arr.size()), new_nodes[i])


static func _same_arr(ed, nodes: Array) -> bool:
	var first: Array = ed.idx[D.nid(nodes[0])]["arr"]
	for n in nodes:
		if ed.idx[D.nid(n)]["arr"] != first:
			return false
	return true


static func ids_of(nodes: Array) -> Array:
	var out: Array = []
	for n in nodes:
		out.append(D.nid(n))
	return out


static func dctx(ed) -> Dictionary:
	return ed.dctx()


static func center_of(ed, nodes: Array) -> Vector2:
	return ed.bounds_of_nodes(nodes).get_center()


## A small modal dialog of labelled fields with a live preview. fields: [{key, label, type: float|int|bool|opt|color|text, value, min, max, step, options}].
## apply(values) edits the document (idempotent). Cancel restores the document as it was.
static func param_dialog(ed, title: String, fields: Array, apply: Callable, live: bool = true) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = title
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	dlg.add_child(v)
	var values := {}
	var controls := {}
	var snap: String = ed.snapshot()
	var was_dirty: bool = ed.dirty
	var run := func() -> void:
		if live:
			var data: Variant = JSON.parse_string(snap)
			if data is Dictionary:
				ed.doc = data
				ed.touch()
			apply.call(values)
			ed.touch()
	for f in fields:
		var fd: Dictionary = f
		var key: String = String(fd["key"])
		values[key] = fd.get("value")
		var row := HBoxContainer.new()
		v.add_child(row)
		var typ: String = String(fd.get("type", "float"))
		if typ != "bool":
			var l := Label.new()
			l.text = String(fd.get("label", key))
			l.custom_minimum_size.x = 130
			row.add_child(l)
		match typ:
			"float", "int":
				var s := SpinBox.new()
				s.min_value = float(fd.get("min", -10000.0))
				s.max_value = float(fd.get("max", 10000.0))
				s.step = float(fd.get("step", 1.0 if typ == "int" else 0.1))
				s.allow_greater = true
				s.allow_lesser = true
				s.suffix = String(fd.get("suffix", ""))
				s.custom_minimum_size.x = 150
				s.value = float(fd.get("value", 0.0))
				s.value_changed.connect(func(x: float) -> void:
					values[key] = int(x) if typ == "int" else x
					run.call())
				row.add_child(s)
				controls[key] = s
			"bool":
				var c := CheckBox.new()
				c.text = String(fd.get("label", key))
				c.button_pressed = bool(fd.get("value", false))
				c.toggled.connect(func(x: bool) -> void:
					values[key] = x
					run.call())
				row.add_child(c)
			"opt":
				var o := OptionButton.new()
				var opts: Array = fd["options"]
				var sel_i := 0
				for i in opts.size():
					o.add_item(String(opts[i][0]))
					if opts[i][1] == fd.get("value"):
						sel_i = i
				o.select(sel_i)
				o.custom_minimum_size.x = 150
				o.item_selected.connect(func(i: int) -> void:
					values[key] = opts[i][1]
					run.call())
				row.add_child(o)
			"color":
				var cp := ColorPickerButton.new()
				cp.color = M.col(fd.get("value", "#000000"))
				cp.custom_minimum_size = Vector2(150, 24)
				cp.color_changed.connect(func(c2: Color) -> void:
					values[key] = M.hexs(c2)
					run.call())
				row.add_child(cp)
			"text":
				var le := LineEdit.new()
				le.text = String(fd.get("value", ""))
				le.custom_minimum_size.x = 200
				le.text_changed.connect(func(t: String) -> void:
					values[key] = t
					run.call())
				row.add_child(le)
	ed.add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		if live:
			var data: Variant = JSON.parse_string(snap)
			if data is Dictionary:
				ed.doc = data
				ed.touch()
		ed.push_undo()
		apply.call(values)
		ed.touch()
		dlg.queue_free())
	dlg.canceled.connect(func() -> void:
		var data: Variant = JSON.parse_string(snap)
		if data is Dictionary:
			ed.doc = data
			ed.dirty = was_dirty
			ed.touch()
		dlg.queue_free())
	if live:
		run.call()
	dlg.popup_centered()


# --- selection commands ------------------------------------------------------------------------------------

static func select_on_artboard(ed) -> void:
	var abs_: Array = ed.doc["artboards"]
	var a: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var box := Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
	var ids: Array = []
	for n in ed.scope_items():
		if ed.selectable(n) and box.intersects(ed.bounds_of_nodes([n])):
			ids.append(D.nid(n))
	ed.select_ids(ids)


static func select_neighbor(ed, dir: int) -> void:
	if ed.sel.is_empty():
		return
	var e: Dictionary = ed.idx[int(ed.sel[0])]
	var arr: Array = e["arr"]
	var i: int = D.index_in(arr, int(ed.sel[0])) + dir
	if i >= 0 and i < arr.size():
		ed.select_ids([D.nid(arr[i])])


static func select_same(ed, what: String) -> void:
	var nodes: Array = ed.sel_nodes()
	if nodes.is_empty():
		return
	var ref: Dictionary = G.top_style(nodes[0], dctx(ed))
	var ref_node: Dictionary = nodes[0]
	var ids: Array = []
	for n in D.all_nodes(ed.doc):
		if D.kids_of(n).size() > 0 or not ed.selectable(n):
			continue
		var st: Dictionary = G.top_style(n, dctx(ed))
		var ok := false
		match what:
			"fill":
				ok = D.fill_color(st["fill"]).is_equal_approx(D.fill_color(ref["fill"])) and String(st["fill"].get("k")) == String(ref["fill"].get("k"))
			"stroke":
				ok = String(st["stroke"].get("c", "")) == String(ref["stroke"].get("c", "")) and String(st["stroke"].get("k")) == String(ref["stroke"].get("k"))
			"weight":
				ok = is_equal_approx(float(st["stroke"].get("w", 1.0)), float(ref["stroke"].get("w", 1.0))) and String(st["stroke"].get("k")) != "none"
			"opacity":
				ok = is_equal_approx(float(n.get("op", 1.0)), float(ref_node.get("op", 1.0)))
		if ok:
			ids.append(D.nid(n))
	ed.select_ids(ids)


# --- artboards ------------------------------------------------------------------------------------------------

static func add_artboard(ed) -> void:
	var abs_: Array = ed.doc["artboards"]
	var last: Dictionary = abs_[abs_.size() - 1]
	var gap := 40.0
	abs_.append({"name": "Artboard %d" % (abs_.size() + 1), "x": float(last["x"]) + float(last["w"]) + gap, "y": float(last["y"]), "w": float(last["w"]), "h": float(last["h"])})
	ed.doc["active_ab"] = abs_.size() - 1
	ed.touch()
	ed._refresh_artboard_opt()


static func artboard_cmd(ed, action: String) -> void:
	var abs_: Array = ed.doc["artboards"]
	var cur_i: int = clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)
	match action:
		"ab_add":
			ed.push_undo()
			add_artboard(ed)
		"ab_delete":
			if abs_.size() > 1:
				ed.push_undo()
				abs_.remove_at(cur_i)
				ed.doc["active_ab"] = 0
				ed.touch()
				ed._refresh_artboard_opt()
		"ab_rearrange":
			ed.push_undo()
			var x := 0.0
			for a in abs_:
				a["x"] = x
				a["y"] = 0.0
				x += float(a["w"]) + 40.0
			ed.touch()
			ed.fit_all()
		"ab_fit":
			var r: Rect2 = ed.bounds_of_nodes(ed.scope_items())
			if r.size != Vector2.ZERO:
				ed.push_undo()
				var a2: Dictionary = abs_[cur_i]
				a2["x"] = r.position.x
				a2["y"] = r.position.y
				a2["w"] = r.size.x
				a2["h"] = r.size.y
				ed.touch()
				ed.fit_artboard()
		"ab_edit":
			ed.edit_artboards = not ed.edit_artboards
			if ed.edit_artboards:
				ed.set_tool("artboard")
			ed.canvas.queue_redraw()


# --- guides ------------------------------------------------------------------------------------------------------

static func make_guides(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	for n in nodes:
		for leaf in G.leaves_of(n, dctx(ed)):
			if String(leaf["kind"]) != "shape":
				continue
			for o in leaf["outs"]:
				var poly: PackedVector2Array = o["poly"]
				ed.doc["guides"].append({"kind": "path", "poly": _poly_json(poly), "closed": bool(o["closed"])})
		remove_node(ed, D.nid(n))
	ed.sel = []
	ed.touch()


static func _poly_json(poly: PackedVector2Array) -> Array:
	var out: Array = []
	for p in poly:
		out.append([p.x, p.y])
	return out


static func release_guides(ed) -> void:
	var guides: Array = ed.doc["guides"]
	var keep: Array = []
	var made: Array = []
	ed.push_undo()
	for g in guides:
		if String(g.get("kind", "")) == "path":
			var poly := PackedVector2Array()
			for q in g["poly"]:
				poly.append(Vector2(float(q[0]), float(q[1])))
			var node: Dictionary = D.make_path(ed.doc, [M.sub_from_poly(poly, bool(g.get("closed", false)))], D.no_fill(), D.stroke_def("#000000", 1.0), "Released guide")
			made.append(node)
		else:
			keep.append(g)
	ed.doc["guides"] = keep
	var layer: Dictionary = (ed.doc["layers"] as Array)[ed.active_layer]
	for n in made:
		(layer["items"] as Array).append(n)
	ed.touch()
	ed.select_ids(ids_of(made))


# --- perspective grid ----------------------------------------------------------------------------------------------

static func persp_default(ed) -> Dictionary:
	var abs_: Array = ed.doc["artboards"]
	var a: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var w: float = float(a["w"])
	var h: float = float(a["h"])
	var x0: float = float(a["x"])
	var y0: float = float(a["y"])
	return {"show": true, "cx": x0 + w * 0.5, "gy": y0 + h * 0.85, "hy": y0 + h * 0.42, "vpl": x0 - w * 0.1, "vpr": x0 + w * 1.1, "h": h * 0.5, "sl": 0.55, "sr": 0.55, "kl": 1.2, "kr": 1.2, "active": "left"}


static func persp_toggle(ed) -> void:
	ed.push_undo()
	var p: Dictionary = ed.doc.get("persp", {})
	if p.is_empty():
		ed.doc["persp"] = persp_default(ed)
	else:
		p["show"] = not bool(p.get("show", false))
	ed.touch()


static func persp_define(ed) -> void:
	var p: Dictionary = ed.doc.get("persp", {})
	if p.is_empty():
		ed.push_undo()
		p = persp_default(ed)
		ed.doc["persp"] = p
		ed.touch()
	var fields: Array = [
		{"key": "kl", "label": "Left plane width", "type": "float", "value": float(p.get("kl", 1.2)), "min": 0.2, "max": 5.0, "step": 0.05},
		{"key": "kr", "label": "Right plane width", "type": "float", "value": float(p.get("kr", 1.2)), "min": 0.2, "max": 5.0, "step": 0.05},
		{"key": "h", "label": "Cube height", "type": "float", "value": float(p.get("h", 300.0)), "min": 20.0, "max": 5000.0, "step": 5.0, "suffix": " pt"},
		{"key": "sl", "label": "Left cell depth", "type": "float", "value": float(p.get("sl", 0.55)), "min": 0.1, "max": 0.95, "step": 0.01},
		{"key": "sr", "label": "Right cell depth", "type": "float", "value": float(p.get("sr", 0.55)), "min": 0.1, "max": 0.95, "step": 0.01},
	]
	param_dialog(ed, "Define Perspective Grid", fields, func(v: Dictionary) -> void:
		var pp: Dictionary = ed.doc.get("persp", {})
		for k in v:
			pp[k] = v[k]
		pp["show"] = true)


static func persp_attach(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var p: Dictionary = ed.doc.get("persp", {})
	if p.is_empty():
		ed.push_undo()
		ed.doc["persp"] = persp_default(ed)
		p = ed.doc["persp"]
		ed.touch()
	var plane_name: String = String(p.get("active", "left"))
	var planes: Dictionary = G.persp_planes(p)
	var plane: Dictionary = planes.get(plane_name, {})
	if plane.is_empty():
		return
	ed.push_undo()
	var target: Dictionary = _single(ed, nodes, "Group")
	var b: Rect2 = ed.bounds_of_nodes([target])
	var pw: float = float(plane["w"])
	var ph: float = float(plane["h"])
	var s: float = minf(pw * 0.5 / maxf(b.size.x, 1.0), ph * 0.5 / maxf(b.size.y, 1.0))
	s = minf(s, 1.0)
	var xf := Transform2D(0.0, Vector2(pw * 0.5, ph * 0.5)) * Transform2D().scaled(Vector2(s, s)) * Transform2D(0.0, -b.get_center())
	D.apply_xf(target, xf)
	D.remove_fx(target, "persp")
	D.set_fx(target, {"type": "persp", "plane": plane_name})
	ed.touch()
	ed.select_ids([D.nid(target)])


static func persp_release(ed) -> void:
	var out: Array = []
	var olds: Array = []
	ed.push_undo()
	for n in ordered_sel(ed):
		if D.fx_of(n, "persp").is_empty():
			continue
		var made: Array = G.expand(ed.doc, n, dctx(ed))
		var g: Dictionary = D.make_group(ed.doc, made, "Released perspective")
		replace_nodes(ed, [n], [g])
		out.append(g)
		olds.append(n)
	ed.touch()
	ed.select_ids(ids_of(out))


# --- grouping and arrange ---------------------------------------------------------------------------------------------------

## Puts several nodes into one group (inserted where the topmost was); a single node is returned as is.
static func _single(ed, nodes: Array, name: String) -> Dictionary:
	if nodes.size() == 1:
		return nodes[0]
	var copy: Array = []
	for n in nodes:
		copy.append(n)
	var g: Dictionary = D.make_group(ed.doc, copy, name)
	replace_nodes(ed, nodes, [g])
	ed.touch()
	return g


static func group(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.size() < 1:
		return
	ed.push_undo()
	var g: Dictionary = D.make_group(ed.doc, nodes.duplicate(), "Group")
	replace_nodes(ed, nodes, [g])
	ed.touch()
	ed.select_ids([D.nid(g)])


static func ungroup(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	var out: Array = []
	var changed := false
	ed.push_undo()
	for n in nodes:
		if String(n.get("type", "")) == "group" and not bool(n.get("clip", false)) and (D.fx_of(n, "shadow").is_empty()):
			var e: Dictionary = ed.idx[D.nid(n)]
			var arr: Array = e["arr"]
			var at: int = D.index_in(arr, D.nid(n))
			var kids: Array = (n["kids"] as Array).duplicate()
			arr.remove_at(at)
			for i in kids.size():
				var k: Dictionary = kids[i]
				if float(n.get("op", 1.0)) < 1.0:
					k["op"] = float(k.get("op", 1.0)) * float(n["op"])
				arr.insert(at + i, k)
				out.append(D.nid(k))
			changed = true
		elif String(n.get("type", "")) in ["group", "blend"]:
			# groups with a mask or effects: ungroup after expanding
			out.append(D.nid(n))
		else:
			out.append(D.nid(n))
	ed.touch()
	if changed:
		ed.select_ids(out)


static func arrange(ed, action: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	if action in ["arr_front", "arr_forward"]:
		nodes.reverse()
	for n in nodes:
		var e: Dictionary = ed.idx[D.nid(n)]
		var arr: Array = e["arr"]
		var i: int = D.index_in(arr, D.nid(n))
		arr.remove_at(i)
		match action:
			"arr_front":
				arr.append(n)
			"arr_back":
				arr.insert(0, n)
			"arr_forward":
				arr.insert(mini(arr.size(), i + 1), n)
			"arr_backward":
				arr.insert(maxi(0, i - 1), n)
	ed.touch()


static func lock(ed, state: bool, hide_instead: bool = false) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	for n in nodes:
		if hide_instead:
			n["vis"] = not state
		else:
			n["lock"] = state
	ed.sel = []
	ed.touch()


static func unlock_all(ed, show_only: bool) -> void:
	ed.push_undo()
	for n in D.all_nodes(ed.doc):
		if show_only:
			n["vis"] = true
		else:
			n["lock"] = false
	ed.touch()


static func duplicate(ed, offset: Vector2 = Vector2(12, 12)) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	var made: Array = []
	for n in nodes:
		var c: Dictionary = D.clone(ed.doc, n)
		D.apply_xf(c, Transform2D(0.0, offset))
		var e: Dictionary = ed.idx[D.nid(n)]
		var arr: Array = e["arr"]
		arr.insert(D.index_in(arr, D.nid(n)) + 1, c)
		made.append(c)
	ed.touch()
	ed.select_ids(ids_of(made))


static func delete_sel(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	for n in nodes:
		remove_node(ed, D.nid(n))
	ed.sel = []
	ed.asel.clear()
	ed.touch()


static func clear_all(ed) -> void:
	ed.push_undo()
	for layer in ed.doc["layers"]:
		(layer["items"] as Array).clear()
	ed.sel = []
	ed.touch()


static func copy(ed) -> void:
	ed.clipboard = []
	for n in ordered_sel(ed):
		ed.clipboard.append(JSON.stringify(n))


static func paste(ed, mode: String) -> void:
	if ed.clipboard.is_empty():
		return
	ed.push_undo()
	var made: Array = []
	var nodes: Array = []
	for t in ed.clipboard:
		var n: Variant = JSON.parse_string(String(t))
		if n is Dictionary:
			D.fresh_ids(ed.doc, n)
			nodes.append(n)
	if nodes.is_empty():
		return
	var b: Rect2 = ed.bounds_of_nodes(nodes) if false else _bounds_loose(ed, nodes)
	var shift := Vector2.ZERO
	if mode == "paste":
		var c: Vector2 = ed.to_doc(ed.canvas.size * 0.5)
		shift = c - b.get_center()
	for n in nodes:
		if shift != Vector2.ZERO:
			D.apply_xf(n, Transform2D(0.0, shift))
	var layer: Dictionary = (ed.doc["layers"] as Array)[ed.active_layer]
	var target: Array = layer["items"]
	if mode in ["paste_front", "paste_back"] and not ed.sel.is_empty():
		var e: Dictionary = ed.idx[int(ed.sel[0])]
		target = e["arr"]
		var at: int = D.index_in(target, int(ed.sel[0]))
		for i in nodes.size():
			target.insert(at + (1 if mode == "paste_front" else 0) + i, nodes[i])
	else:
		for n in nodes:
			target.append(n)
	for n in nodes:
		made.append(D.nid(n))
	ed.touch()
	ed.select_ids(made)


## Bounds of nodes that are not yet in the document.
static func _bounds_loose(ed, nodes: Array) -> Rect2:
	var have := false
	var r := Rect2()
	for n in nodes:
		var b: Rect2 = G.node_bounds(n, dctx(ed))
		r = b if not have else r.merge(b)
		have = true
	return r


static func flip(ed, horizontal: bool) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	var c: Vector2 = ed.bounds_of_nodes(nodes).get_center()
	var xf := Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(2.0 * c.x, 0.0)) if horizontal else Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2(0.0, 2.0 * c.y))
	for n in nodes:
		D.apply_xf(n, xf, ed.scale_strokes)
	ed.touch()


static func nudge(ed, d: Vector2) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	for n in nodes:
		D.apply_xf(n, Transform2D(0.0, d))
	ed.touch()


static func transform_dialog(ed, kind: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var c: Vector2 = ed.bounds_of_nodes(nodes).get_center()
	var fields: Array = []
	match kind:
		"xf_move":
			fields = [{"key": "dx", "label": "Horizontal", "type": "float", "value": 0.0, "suffix": " pt"}, {"key": "dy", "label": "Vertical", "type": "float", "value": 0.0, "suffix": " pt"}]
		"xf_rotate":
			fields = [{"key": "a", "label": "Angle", "type": "float", "value": 0.0, "min": -360.0, "max": 360.0, "suffix": "°"}]
		"xf_scale":
			fields = [{"key": "sx", "label": "Horizontal", "type": "float", "value": 100.0, "min": 0.01, "max": 100000.0, "suffix": " %"},
				{"key": "sy", "label": "Vertical", "type": "float", "value": 100.0, "min": 0.01, "max": 100000.0, "suffix": " %"},
				{"key": "uni", "label": "Uniform", "type": "bool", "value": true}]
	param_dialog(ed, "Transform", fields, func(v: Dictionary) -> void:
		var xf := Transform2D.IDENTITY
		match kind:
			"xf_move":
				xf = Transform2D(0.0, Vector2(float(v["dx"]), float(v["dy"])))
			"xf_rotate":
				xf = Transform2D(0.0, c) * Transform2D(deg_to_rad(float(v["a"])), Vector2.ZERO) * Transform2D(0.0, -c)
			"xf_scale":
				var sx: float = float(v["sx"]) / 100.0
				var sy: float = sx if bool(v["uni"]) else float(v["sy"]) / 100.0
				xf = Transform2D(0.0, c) * Transform2D().scaled(Vector2(sx, sy)) * Transform2D(0.0, -c)
		for id in ids_of(nodes):
			var nn: Dictionary = ed.node_of(id)
			if not nn.is_empty():
				D.apply_xf(nn, xf, ed.scale_strokes))


# --- align and distribute -----------------------------------------------------------------------------------------------------------

static func align(ed, how: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var key_rect: Rect2
	var to: String = String(ed.opt.get("align_to", "selection"))
	if to == "artboard":
		var abs_: Array = ed.doc["artboards"]
		var a: Dictionary = abs_[clampi(int(ed.doc.get("active_ab", 0)), 0, abs_.size() - 1)]
		key_rect = Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
	else:
		if nodes.size() < 2:
			return
		key_rect = ed.bounds_of_nodes(nodes)
	ed.push_undo()
	for n in nodes:
		var b: Rect2 = ed.bounds_of_nodes([n])
		var d := Vector2.ZERO
		match how:
			"align_l":
				d.x = key_rect.position.x - b.position.x
			"align_hc":
				d.x = key_rect.get_center().x - b.get_center().x
			"align_r":
				d.x = key_rect.end.x - b.end.x
			"align_t":
				d.y = key_rect.position.y - b.position.y
			"align_vc":
				d.y = key_rect.get_center().y - b.get_center().y
			"align_b":
				d.y = key_rect.end.y - b.end.y
		D.apply_xf(n, Transform2D(0.0, d))
	ed.touch()


static func distribute(ed, horizontal: bool) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.size() < 3:
		return
	ed.push_undo()
	var items: Array = []
	for n in nodes:
		items.append({"n": n, "b": ed.bounds_of_nodes([n])})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["b"] as Rect2).get_center().x < (b["b"] as Rect2).get_center().x if horizontal else (a["b"] as Rect2).get_center().y < (b["b"] as Rect2).get_center().y)
	var first: Rect2 = items[0]["b"]
	var last: Rect2 = items[items.size() - 1]["b"]
	var total := 0.0
	for it in items:
		total += (it["b"] as Rect2).size.x if horizontal else (it["b"] as Rect2).size.y
	var span: float = (last.end.x - first.position.x) if horizontal else (last.end.y - first.position.y)
	var gap: float = (span - total) / float(items.size() - 1)
	var pos: float = first.position.x if horizontal else first.position.y
	for it in items:
		var b: Rect2 = it["b"]
		var d: Vector2 = Vector2(pos - b.position.x, 0.0) if horizontal else Vector2(0.0, pos - b.position.y)
		D.apply_xf(it["n"], Transform2D(0.0, d))
		pos += (b.size.x if horizontal else b.size.y) + gap
	ed.touch()


# --- paths -----------------------------------------------------------------------------------------------------------------------------

static func pathfinder(ed, action: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.size() < (1 if action == "pf_outline" else 2):
		return
	ed.push_undo()
	var op: String = String(PF_OPS[action])
	var made: Array = G.pathfinder(ed.doc, op, nodes, dctx(ed))
	replace_nodes(ed, nodes, made)
	ed.touch()
	ed.select_ids(ids_of(made))


static func compound_make(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.size() < 2:
		return
	ed.push_undo()
	var subs: Array = []
	for n in nodes:
		var copy: Dictionary = n.duplicate(true)
		if String(copy.get("type", "")) in ["rect", "ellipse"]:
			D.to_path(copy)
		if String(copy.get("type", "")) == "path":
			subs.append_array(copy["subs"])
	if subs.is_empty():
		return
	var st: Dictionary = G.top_style(nodes[nodes.size() - 1], dctx(ed))
	var path_node: Dictionary = D.make_path(ed.doc, subs, st["fill"], st["stroke"], "Compound Path")
	path_node["compound"] = true
	replace_nodes(ed, nodes, [path_node])
	ed.touch()
	ed.select_ids([D.nid(path_node)])


static func compound_release(ed) -> void:
	var out: Array = []
	ed.push_undo()
	for n in ordered_sel(ed):
		if String(n.get("type", "")) == "path" and (n["subs"] as Array).size() > 1:
			var parts: Array = []
			for s in n["subs"]:
				var p: Dictionary = D.make_path(ed.doc, [s], (n["fill"] as Dictionary).duplicate(true), (n["stroke"] as Dictionary).duplicate(true), "Path")
				parts.append(p)
			replace_nodes(ed, [n], parts)
			for p in parts:
				out.append(D.nid(p))
	ed.touch()
	ed.select_ids(out)


static func clip_make(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.size() < 2:
		return
	ed.push_undo()
	var g: Dictionary = D.make_group(ed.doc, nodes.duplicate(), "Clip Group")
	g["clip"] = true
	replace_nodes(ed, nodes, [g])
	ed.touch()
	ed.select_ids([D.nid(g)])


static func clip_release(ed) -> void:
	var out: Array = []
	ed.push_undo()
	for n in ordered_sel(ed):
		if String(n.get("type", "")) == "group" and bool(n.get("clip", false)):
			n["clip"] = false
			var e: Dictionary = ed.idx[D.nid(n)]
			var arr: Array = e["arr"]
			var at: int = D.index_in(arr, D.nid(n))
			var kids: Array = (n["kids"] as Array).duplicate()
			arr.remove_at(at)
			for i in kids.size():
				arr.insert(at + i, kids[i])
				out.append(D.nid(kids[i]))
	ed.touch()
	ed.select_ids(out)


static func path_join(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	ed.push_undo()
	if nodes.size() == 1 and String(nodes[0].get("type", "")) == "path":
		for s in nodes[0]["subs"]:
			if not bool(s["closed"]) and (s["pts"] as Array).size() > 2:
				s["closed"] = true
		ed.touch()
		return
	var open_subs: Array = []
	var used: Array = []
	for n in nodes:
		if String(n.get("type", "")) == "path":
			for s in n["subs"]:
				if not bool(s["closed"]):
					open_subs.append(s)
					used.append(n)
	if open_subs.size() < 2:
		return
	var joined: Dictionary = open_subs[0]
	for i in range(1, open_subs.size()):
		var nxt: Dictionary = open_subs[i]
		var a_end := Vector2(joined["pts"][joined["pts"].size() - 1][0], joined["pts"][joined["pts"].size() - 1][1])
		var b0 := Vector2(nxt["pts"][0][0], nxt["pts"][0][1])
		var b1 := Vector2(nxt["pts"][nxt["pts"].size() - 1][0], nxt["pts"][nxt["pts"].size() - 1][1])
		if a_end.distance_to(b1) < a_end.distance_to(b0):
			nxt = M.reverse_sub(nxt)
		var merged: Array = (joined["pts"] as Array).duplicate(true)
		var tail: Array = (nxt["pts"] as Array).duplicate(true)
		var last: Array = merged[merged.size() - 1]
		var first: Array = tail[0]
		if Vector2(last[0], last[1]).distance_to(Vector2(first[0], first[1])) < 0.5:
			last[4] = first[4]
			last[5] = first[5]
			tail.remove_at(0)
		merged.append_array(tail)
		joined = {"closed": false, "pts": merged}
	var st: Dictionary = G.top_style(nodes[nodes.size() - 1], dctx(ed))
	var made: Dictionary = D.make_path(ed.doc, [joined], st["fill"], st["stroke"], "Joined Path")
	var olds: Array = []
	for n in nodes:
		if used.has(n) and not olds.has(n):
			olds.append(n)
	replace_nodes(ed, olds, [made])
	ed.touch()
	ed.select_ids([D.nid(made)])


static func path_edit(ed, action: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	for n in nodes:
		if String(n.get("type", "")) in ["rect", "ellipse"]:
			D.to_path(n)
		if String(n.get("type", "")) != "path":
			continue
		var subs: Array = []
		for s in n["subs"]:
			var sub: Dictionary = s
			match action:
				"path_reverse":
					sub = M.reverse_sub(s)
				"path_add_pts":
					var pts: Array = (s["pts"] as Array).duplicate(true)
					var cnt: int = pts.size()
					var segs: int = cnt if bool(s["closed"]) else cnt - 1
					for i in range(segs - 1, -1, -1):
						var sp: Array = M.split_segment(pts[i], pts[(i + 1) % pts.size()], 0.5)
						pts[i] = sp[0]
						pts.insert(i + 1, sp[1])
						pts[(i + 2) % pts.size()] = sp[2]
					sub = {"closed": s["closed"], "pts": pts}
				"path_remove_pts":
					sub = M.smooth_polyline(M.flatten_sub(s, 2.0), bool(s["closed"]), 1.5) if (s["pts"] as Array).size() > 3 else s
			subs.append(sub)
		n["subs"] = subs
	ed.touch()


static func offset_dialog(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var fields: Array = [{"key": "d", "label": "Offset", "type": "float", "value": 10.0, "min": -1000.0, "max": 1000.0, "step": 0.5, "suffix": " pt"},
		{"key": "join", "label": "Joins", "type": "opt", "value": "miter", "options": [["Miter", "miter"], ["Round", "round"], ["Bevel", "square"]]}]
	var ids: Array = ids_of(nodes)
	param_dialog(ed, "Offset Path", fields, func(v: Dictionary) -> void:
		var made: Array = []
		for id in ids:
			var nn: Dictionary = ed.node_of(id)
			if nn.is_empty():
				continue
			var res: Array = G.offset_path(ed.doc, nn, float(v["d"]), String(v["join"]), dctx(ed))
			var e: Dictionary = ed.idx[id]
			var arr: Array = e["arr"]
			var at: int = D.index_in(arr, id)
			for i in res.size():
				arr.insert(at + 1 + i, res[i])
				made.append(D.nid(res[i]))
		ed.touch()
		ed.sel = made)


static func simplify_dialog(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var ids: Array = ids_of(nodes)
	param_dialog(ed, "Simplify", [{"key": "tol", "label": "Curve precision", "type": "float", "value": 1.5, "min": 0.1, "max": 50.0, "step": 0.1}], func(v: Dictionary) -> void:
		for id in ids:
			var nn: Dictionary = ed.node_of(id)
			if not nn.is_empty():
				G.simplify_node(nn, float(v["tol"])))


static func outline_stroke(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	ed.push_undo()
	var made_all: Array = []
	for n in nodes:
		var made: Array = G.outline_stroke(ed.doc, n, dctx(ed))
		if made.is_empty():
			continue
		var parts: Array = []
		var st: Dictionary = G.top_style(n, dctx(ed))
		if String(st["fill"].get("k", "none")) != "none":
			var fp: Dictionary = n.duplicate(true)
			fp["stroke"] = D.stroke_def(null)
			D.fresh_ids(ed.doc, fp)
			parts.append(fp)
		parts.append_array(made)
		var res: Array = parts if parts.size() == 1 else [D.make_group(ed.doc, parts, "Outlined stroke")]
		replace_nodes(ed, [n], res)
		made_all.append_array(res)
	ed.touch()
	ed.select_ids(ids_of(made_all))


static func expand_appearance(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	var out: Array = []
	for n in nodes:
		var made: Array = G.expand(ed.doc, n, dctx(ed))
		if made.is_empty():
			out.append(n)
			continue
		var res: Array = made if made.size() == 1 else [D.make_group(ed.doc, made, "Expanded")]
		replace_nodes(ed, [n], res)
		out.append_array(res)
	ed.touch()
	ed.select_ids(ids_of(out))


# --- recolor --------------------------------------------------------------------------------------------------------------------------

static func recolor_dialog(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var fields: Array = [{"key": "h", "label": "Hue shift", "type": "float", "value": 0.0, "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
		{"key": "s", "label": "Saturation", "type": "float", "value": 0.0, "min": -100.0, "max": 100.0, "step": 1.0, "suffix": " %"},
		{"key": "v", "label": "Brightness", "type": "float", "value": 0.0, "min": -100.0, "max": 100.0, "step": 1.0, "suffix": " %"},
		{"key": "inv", "label": "Invert", "type": "bool", "value": false}]
	var ids: Array = ids_of(nodes)
	param_dialog(ed, "Recolor Artwork", fields, func(v: Dictionary) -> void:
		for id in ids:
			var nn: Dictionary = ed.node_of(id)
			if not nn.is_empty():
				_recolor_node(nn, v))


static func _shift(c: Variant, v: Dictionary) -> String:
	var col: Color = M.col(c)
	var h: float = fposmod(col.h + float(v["h"]) / 360.0, 1.0)
	var s: float = clampf(col.s + float(v["s"]) / 100.0, 0.0, 1.0)
	var b: float = clampf(col.v + float(v["v"]) / 100.0, 0.0, 1.0)
	var out := Color.from_hsv(h, s, b, col.a)
	if bool(v.get("inv", false)):
		out = Color(1.0 - out.r, 1.0 - out.g, 1.0 - out.b, out.a)
	return M.hexs(out)


static func _recolor_node(node: Dictionary, v: Dictionary) -> void:
	for k in node.get("kids", []):
		_recolor_node(k, v)
	for key in ["fill", "stroke"]:
		if node.has(key):
			var f: Dictionary = node[key]
			if String(f.get("k", "none")) == "solid":
				f["c"] = _shift(f.get("c", "#000000"), v)
			elif String(f.get("k", "none")) in ["lin", "rad"]:
				for st in f["stops"]:
					st[1] = _shift(st[1], v)
	if String(node.get("type", "")) == "mesh":
		for q in node["pts"]:
			q[2] = _shift(q[2], v)


# --- blend, envelope, repeat, mesh --------------------------------------------------------------------------------------------------------

static func blend_make(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.size() < 2:
		return
	ed.push_undo()
	var a: Dictionary = nodes[0]
	var b: Dictionary = nodes[nodes.size() - 1]
	var b_node: Dictionary = D.base_node(ed.doc, "blend", "Blend")
	b_node["kids"] = [a, b]
	b_node["steps"] = int(ed.opt.get("blend_steps", 10))
	b_node["smooth"] = false
	var olds: Array = [a, b]
	replace_nodes(ed, olds, [b_node])
	ed.touch()
	ed.select_ids([D.nid(b_node)])


static func blend_release(ed) -> void:
	var out: Array = []
	ed.push_undo()
	for n in ordered_sel(ed):
		if String(n.get("type", "")) == "blend":
			var e: Dictionary = ed.idx[D.nid(n)]
			var arr: Array = e["arr"]
			var at: int = D.index_in(arr, D.nid(n))
			var kids: Array = (n["kids"] as Array).duplicate()
			arr.remove_at(at)
			for i in kids.size():
				arr.insert(at + i, kids[i])
				out.append(D.nid(kids[i]))
	ed.touch()
	ed.select_ids(out)


static func blend_expand(ed) -> void:
	var out: Array = []
	ed.push_undo()
	for n in ordered_sel(ed):
		if String(n.get("type", "")) == "blend":
			var made: Array = G.expand(ed.doc, n, dctx(ed))
			var g: Dictionary = D.make_group(ed.doc, made, "Blend (expanded)")
			replace_nodes(ed, [n], [g])
			out.append(g)
	ed.touch()
	ed.select_ids(ids_of(out))


static func blend_options(ed) -> void:
	var targets: Array = []
	for n in ordered_sel(ed):
		if String(n.get("type", "")) == "blend":
			targets.append(D.nid(n))
	if targets.is_empty():
		return
	var cur: Dictionary = ed.node_of(int(targets[0]))
	var fields: Array = [{"key": "smooth", "label": "Smooth colour", "type": "bool", "value": bool(cur.get("smooth", false))},
		{"key": "steps", "label": "Specified steps", "type": "int", "value": int(cur.get("steps", 10)), "min": 0, "max": 400}]
	param_dialog(ed, "Blend Options", fields, func(v: Dictionary) -> void:
		for id in targets:
			var nn: Dictionary = ed.node_of(int(id))
			if not nn.is_empty():
				nn["smooth"] = bool(v["smooth"])
				nn["steps"] = int(v["steps"]) if not bool(v["smooth"]) else maxi(int(v["steps"]), 64))


static func blend_spine(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	var blend: Dictionary = {}
	var spine: Dictionary = {}
	for n in nodes:
		if String(n.get("type", "")) == "blend":
			blend = n
		elif String(n.get("type", "")) in ["path", "rect", "ellipse"]:
			spine = n
	if blend.is_empty() or spine.is_empty():
		ed.set_status("Select a blend and a path, then choose Replace Spine.")
		return
	ed.push_undo()
	remove_node(ed, D.nid(spine))
	var s: Dictionary = spine
	s["fill"] = D.no_fill()
	blend["spine"] = s
	ed.touch()
	ed.select_ids([D.nid(blend)])


static func envelope_warp(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var ids: Array = ids_of(nodes)
	var cur: Dictionary = D.fx_of(nodes[0], "warp")
	var opts: Array = []
	for st in M.WARP_STYLES:
		opts.append([String(M.WARP_NAMES[st]), st])
	var fields: Array = [{"key": "style", "label": "Style", "type": "opt", "value": String(cur.get("style", "arc")), "options": opts},
		{"key": "vertical", "label": "Vertical", "type": "bool", "value": bool(cur.get("vertical", false))},
		{"key": "bend", "label": "Bend", "type": "float", "value": float(cur.get("bend", 50.0)), "min": -100.0, "max": 100.0, "step": 1.0, "suffix": " %"},
		{"key": "hd", "label": "Horizontal distortion", "type": "float", "value": float(cur.get("hd", 0.0)), "min": -100.0, "max": 100.0, "step": 1.0, "suffix": " %"},
		{"key": "vd", "label": "Vertical distortion", "type": "float", "value": float(cur.get("vd", 0.0)), "min": -100.0, "max": 100.0, "step": 1.0, "suffix": " %"}]
	param_dialog(ed, "Warp Options", fields, func(v: Dictionary) -> void:
		for id in ids:
			var nn: Dictionary = ed.node_of(int(id))
			if nn.is_empty():
				continue
			D.remove_fx(nn, "envmesh")
			D.set_fx(nn, {"type": "warp", "style": v["style"], "vertical": v["vertical"], "bend": v["bend"], "hd": v["hd"], "vd": v["vd"]}))


static func envelope_mesh(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var ids: Array = ids_of(nodes)
	var fields: Array = [{"key": "rows", "label": "Rows", "type": "int", "value": 3, "min": 2, "max": 12}, {"key": "cols", "label": "Columns", "type": "int", "value": 3, "min": 2, "max": 12}]
	param_dialog(ed, "Envelope Mesh", fields, func(v: Dictionary) -> void:
		for id in ids:
			var nn: Dictionary = ed.node_of(int(id))
			if nn.is_empty():
				continue
			var b: Rect2 = G.raw_bounds(nn, dctx(ed))
			var n: int = int(v["rows"]) * int(v["cols"])
			var disp: Array = []
			for i in n:
				disp.append([0.0, 0.0])
			D.remove_fx(nn, "warp")
			D.set_fx(nn, {"type": "envmesh", "rows": int(v["rows"]), "cols": int(v["cols"]), "box": [b.position.x, b.position.y, b.size.x, b.size.y], "disp": disp}))


static func envelope_release(ed) -> void:
	ed.push_undo()
	for n in ordered_sel(ed):
		D.remove_fx(n, "warp")
		D.remove_fx(n, "envmesh")
	ed.touch()


static func envelope_expand(ed) -> void:
	expand_appearance(ed)


static func repeat_make(ed, mode: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	ed.push_undo()
	var target: Dictionary = _single(ed, nodes, "Repeat")
	if String(target.get("type", "")) != "group":
		var g: Dictionary = D.make_group(ed.doc, [target], "Repeat")
		replace_nodes(ed, [target], [g])
		target = g
	ed.touch()
	var b: Rect2 = ed.bounds_of_nodes([target])
	var rep := {"mode": mode, "n": int(ed.opt.get("repeat_n", 8)), "rot": true}
	match mode:
		"radial":
			var rad: float = maxf(b.size.x, b.size.y) * 0.9
			rep["cx"] = b.get_center().x
			rep["cy"] = b.end.y + rad * 0.15
			rep["cy"] = b.get_center().y + rad
		"grid":
			rep["cols"] = 3
			rep["rows"] = 3
			rep["dx"] = b.size.x + 10.0
			rep["dy"] = b.size.y + 10.0
			rep["cx"] = b.get_center().x
			rep["cy"] = b.get_center().y
		"mirror":
			rep["cx"] = b.end.x + 10.0
			rep["cy"] = b.get_center().y
			rep["both"] = false
	target["rep"] = rep
	ed.touch()
	ed.select_ids([D.nid(target)])


static func repeat_release(ed) -> void:
	ed.push_undo()
	for n in ordered_sel(ed):
		n.erase("rep")
	ed.touch()


static func repeat_options(ed) -> void:
	var targets: Array = []
	for n in ordered_sel(ed):
		if not (n.get("rep", {}) as Dictionary).is_empty():
			targets.append(D.nid(n))
	if targets.is_empty():
		return
	var cur: Dictionary = ed.node_of(int(targets[0]))["rep"]
	var mode: String = String(cur.get("mode", "radial"))
	var fields: Array = []
	match mode:
		"radial":
			fields = [{"key": "n", "label": "Instances", "type": "int", "value": int(cur.get("n", 8)), "min": 1, "max": 200},
				{"key": "cx", "label": "Centre X", "type": "float", "value": float(cur.get("cx", 0.0)), "step": 1.0},
				{"key": "cy", "label": "Centre Y", "type": "float", "value": float(cur.get("cy", 0.0)), "step": 1.0},
				{"key": "rot", "label": "Rotate instances", "type": "bool", "value": bool(cur.get("rot", true))}]
		"grid":
			fields = [{"key": "cols", "label": "Columns", "type": "int", "value": int(cur.get("cols", 3)), "min": 1, "max": 60},
				{"key": "rows", "label": "Rows", "type": "int", "value": int(cur.get("rows", 3)), "min": 1, "max": 60},
				{"key": "dx", "label": "Column spacing", "type": "float", "value": float(cur.get("dx", 40.0)), "step": 1.0},
				{"key": "dy", "label": "Row spacing", "type": "float", "value": float(cur.get("dy", 40.0)), "step": 1.0}]
		_:
			fields = [{"key": "cx", "label": "Axis X", "type": "float", "value": float(cur.get("cx", 0.0)), "step": 1.0},
				{"key": "cy", "label": "Axis Y", "type": "float", "value": float(cur.get("cy", 0.0)), "step": 1.0},
				{"key": "both", "label": "Mirror both ways", "type": "bool", "value": bool(cur.get("both", false))}]
	param_dialog(ed, "Repeat Options", fields, func(v: Dictionary) -> void:
		for id in targets:
			var nn: Dictionary = ed.node_of(int(id))
			if not nn.is_empty():
				for k in v:
					(nn["rep"] as Dictionary)[k] = v[k])


static func mesh_create(ed) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var ids: Array = ids_of(nodes)
	var fields: Array = [{"key": "rows", "label": "Rows", "type": "int", "value": int(ed.opt.get("mesh_rows", 4)), "min": 2, "max": 20},
		{"key": "cols", "label": "Columns", "type": "int", "value": int(ed.opt.get("mesh_cols", 4)), "min": 2, "max": 20}]
	param_dialog(ed, "Create Gradient Mesh", fields, func(v: Dictionary) -> void:
		for id in ids:
			var nn: Dictionary = ed.node_of(int(id))
			if nn.is_empty() or String(nn.get("type", "")) == "mesh":
				continue
			var src: Dictionary = nn.duplicate(true)
			var mesh: Dictionary = make_mesh(ed, src, int(v["rows"]), int(v["cols"]))
			if mesh.is_empty():
				continue
			nn.clear()
			for k in mesh:
				nn[k] = mesh[k]
			nn["id"] = id
		ed.opt["mesh_rows"] = int(v["rows"])
		ed.opt["mesh_cols"] = int(v["cols"]))


static func make_mesh(ed, src: Dictionary, rows: int, cols: int) -> Dictionary:
	var region: Array = G.node_region(src, dctx(ed))
	if region.is_empty():
		return {}
	var b: Rect2 = M.region_bounds(region)
	var st: Dictionary = G.top_style(src, dctx(ed))
	var base: Color = D.fill_color(st["fill"])
	if base.a <= 0.0:
		base = Color(0.7, 0.7, 0.75)
	var pts: Array = []
	for j in rows:
		for i in cols:
			var u: float = float(i) / float(cols - 1)
			var w: float = float(j) / float(rows - 1)
			var col: Color = D.fill_color_at(st["fill"], u if String(st["fill"].get("k", "")) in ["lin", "rad"] else 0.0) if String(st["fill"].get("k", "none")) != "none" else base
			pts.append([b.position.x + b.size.x * u, b.position.y + b.size.y * w, M.hexs(col)])
	var outline: Array = []
	for poly in region:
		var arr: Array = []
		for p in (poly as PackedVector2Array):
			arr.append([p.x, p.y])
		outline.append(arr)
	var node: Dictionary = {"id": D.nid(src), "type": "mesh", "name": "Gradient Mesh", "vis": true, "lock": false, "op": float(src.get("op", 1.0)), "fx": [],
		"rows": rows, "cols": cols, "pts": pts, "outline": outline}
	return node


static func mesh_release(ed) -> void:
	ed.push_undo()
	var out: Array = []
	for n in ordered_sel(ed):
		if String(n.get("type", "")) != "mesh":
			continue
		var subs: Array = []
		for poly in n.get("outline", []):
			var pp := PackedVector2Array()
			for q in poly:
				pp.append(Vector2(float(q[0]), float(q[1])))
			subs.append(M.sub_from_poly(pp, true))
		var mid: int = (int(n["rows"]) / 2) * int(n["cols"]) + int(n["cols"]) / 2
		var p: Dictionary = D.make_path(ed.doc, subs, D.solid(String(n["pts"][mid][2])), D.stroke_def(null), "Path")
		replace_nodes(ed, [n], [p])
		out.append(D.nid(p))
	ed.touch()
	ed.select_ids(out)


# --- effects --------------------------------------------------------------------------------------------------------------------------------

static func fx_dialog(ed, kind: String) -> void:
	var nodes: Array = ordered_sel(ed)
	if nodes.is_empty():
		return
	var ids: Array = ids_of(nodes)
	var cur: Dictionary = D.fx_of(nodes[0], kind)
	var fields: Array = []
	var title := ""
	match kind:
		"revolve":
			title = "3D Revolve Options"
			fields = [{"key": "side", "label": "Offset from", "type": "opt", "value": String(cur.get("side", "left")), "options": [["Left edge", "left"], ["Right edge", "right"]]},
				{"key": "off", "label": "Offset", "type": "float", "value": float(cur.get("off", 0.0)), "min": 0.0, "max": 2000.0, "step": 1.0, "suffix": " pt"},
				{"key": "angle", "label": "Angle", "type": "float", "value": float(cur.get("angle", 360.0)), "min": 1.0, "max": 360.0, "step": 1.0, "suffix": "°"},
				{"key": "rx", "label": "Rotation X", "type": "float", "value": float(cur.get("rx", -16.0)), "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
				{"key": "ry", "label": "Rotation Y", "type": "float", "value": float(cur.get("ry", 0.0)), "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
				{"key": "rz", "label": "Rotation Z", "type": "float", "value": float(cur.get("rz", 0.0)), "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
				{"key": "persp", "label": "Perspective", "type": "float", "value": float(cur.get("persp", 0.0)), "min": 0.0, "max": 160.0, "step": 1.0, "suffix": "°"},
				{"key": "cap", "label": "End cap", "type": "bool", "value": bool(cur.get("cap", true))},
				{"key": "amb", "label": "Ambient light", "type": "float", "value": float(cur.get("amb", 45.0)), "min": 0.0, "max": 100.0, "step": 1.0, "suffix": " %"},
				{"key": "int", "label": "Light intensity", "type": "float", "value": float(cur.get("int", 85.0)), "min": 0.0, "max": 100.0, "step": 1.0, "suffix": " %"},
				{"key": "az", "label": "Light azimuth", "type": "float", "value": float(cur.get("az", -35.0)), "min": -180.0, "max": 180.0, "step": 1.0, "suffix": "°"},
				{"key": "el", "label": "Light elevation", "type": "float", "value": float(cur.get("el", 35.0)), "min": -90.0, "max": 90.0, "step": 1.0, "suffix": "°"}]
		"shadow":
			title = "Drop Shadow"
			fields = [{"key": "dx", "label": "X offset", "type": "float", "value": float(cur.get("dx", 4.0)), "step": 0.5, "suffix": " pt"},
				{"key": "dy", "label": "Y offset", "type": "float", "value": float(cur.get("dy", 4.0)), "step": 0.5, "suffix": " pt"},
				{"key": "blur", "label": "Blur", "type": "float", "value": float(cur.get("blur", 3.0)), "min": 0.0, "max": 100.0, "step": 0.5, "suffix": " pt"},
				{"key": "op", "label": "Opacity", "type": "float", "value": float(cur.get("op", 0.5)), "min": 0.0, "max": 1.0, "step": 0.05},
				{"key": "c", "label": "Colour", "type": "color", "value": String(cur.get("c", "#000000"))}]
		"roundc":
			title = "Round Corners"
			fields = [{"key": "r", "label": "Radius", "type": "float", "value": float(cur.get("r", 10.0)), "min": 0.0, "max": 1000.0, "step": 0.5, "suffix": " pt"}]
		"zigzag":
			title = "Zig Zag"
			fields = [{"key": "size", "label": "Size", "type": "float", "value": float(cur.get("size", 6.0)), "min": 0.0, "max": 500.0, "step": 0.5, "suffix": " pt"},
				{"key": "ridges", "label": "Ridges per segment", "type": "int", "value": int(cur.get("ridges", 6)), "min": 1, "max": 200},
				{"key": "smooth", "label": "Smooth", "type": "bool", "value": bool(cur.get("smooth", false))}]
	param_dialog(ed, title, fields, func(v: Dictionary) -> void:
		for id in ids:
			var nn: Dictionary = ed.node_of(int(id))
			if nn.is_empty():
				continue
			var fx: Dictionary = {"type": kind}
			for k in v:
				fx[k] = v[k]
			D.set_fx(nn, fx))


static func fx_clear(ed) -> void:
	ed.push_undo()
	for n in ordered_sel(ed):
		n["fx"] = []
	ed.touch()


# --- text --------------------------------------------------------------------------------------------------------------------------------------

static func text_cmd(ed, action: String) -> void:
	var nodes: Array = ordered_sel(ed)
	var any := false
	for n in nodes:
		if String(n.get("type", "")) == "text":
			any = true
	if not any:
		return
	ed.push_undo()
	var out: Array = []
	for n in nodes:
		if String(n.get("type", "")) != "text":
			continue
		match action:
			"text_bold":
				n["bold"] = not bool(n.get("bold", false))
			"text_italic":
				n["italic"] = not bool(n.get("italic", false))
			"text_bigger":
				n["size"] = float(n["size"]) * 1.1
			"text_smaller":
				n["size"] = maxf(1.0, float(n["size"]) / 1.1)
			"text_left":
				n["align"] = "left"
			"text_center":
				n["align"] = "center"
			"text_right":
				n["align"] = "right"
			"font_default":
				n["font"] = "default"
			"font_mono":
				n["font"] = "mono"
			"text_unrotate":
				n["ang"] = 0.0
			"text_outlines":
				var made: Array = G.expand(ed.doc, n, dctx(ed))
				var res: Array = made if made.size() == 1 else [D.make_group(ed.doc, made, "Text outlines")]
				replace_nodes(ed, [n], res)
				out.append_array(res)
	ed.touch()
	if not out.is_empty():
		ed.select_ids(ids_of(out))


# --- dispatch ------------------------------------------------------------------------------------------------------------------------------------

static func run(ed, action: String) -> void:
	if PF_OPS.has(action):
		pathfinder(ed, action)
		return
	if action.begins_with("warp_"):
		var nodes: Array = ordered_sel(ed)
		if nodes.is_empty():
			return
		ed.push_undo()
		for n in nodes:
			D.remove_fx(n, "envmesh")
			D.set_fx(n, {"type": "warp", "style": action.trim_prefix("warp_"), "vertical": false, "bend": 50.0, "hd": 0.0, "vd": 0.0})
		ed.touch()
		return
	match action:
		"duplicate":
			duplicate(ed)
		"delete":
			if ed.tool == "direct" and ed.canvas.has_anchor_selection():
				ed.canvas.delete_anchors()
			else:
				delete_sel(ed)
		"cut":
			copy(ed)
			delete_sel(ed)
		"copy":
			copy(ed)
		"paste", "paste_place", "paste_front", "paste_back":
			paste(ed, action)
		"recolor":
			recolor_dialog(ed)
		"group":
			group(ed)
		"ungroup":
			ungroup(ed)
		"lock":
			lock(ed, true)
		"hide":
			lock(ed, false, true)
		"unlock_all":
			unlock_all(ed, false)
		"show_all":
			unlock_all(ed, true)
		"xf_move", "xf_rotate", "xf_scale":
			transform_dialog(ed, action)
		"flip_h":
			flip(ed, true)
		"flip_v":
			flip(ed, false)
		"arr_front", "arr_forward", "arr_backward", "arr_back":
			arrange(ed, action)
		"path_join":
			path_join(ed)
		"outline_stroke":
			outline_stroke(ed)
		"offset_path":
			offset_dialog(ed)
		"simplify":
			simplify_dialog(ed)
		"path_add_pts", "path_remove_pts", "path_reverse":
			path_edit(ed, action)
		"compound_make":
			compound_make(ed)
		"compound_release":
			compound_release(ed)
		"clip_make":
			clip_make(ed)
		"clip_release":
			clip_release(ed)
		"blend_make":
			blend_make(ed)
		"blend_release":
			blend_release(ed)
		"blend_expand":
			blend_expand(ed)
		"blend_options":
			blend_options(ed)
		"blend_spine":
			blend_spine(ed)
		"env_warp":
			envelope_warp(ed)
		"env_mesh":
			envelope_mesh(ed)
		"env_release":
			envelope_release(ed)
		"env_expand", "expand_appearance":
			expand_appearance(ed)
		"persp_attach":
			persp_attach(ed)
		"persp_release":
			persp_release(ed)
		"plane_left", "plane_right", "plane_floor":
			if (ed.doc.get("persp", {}) as Dictionary).is_empty():
				ed.doc["persp"] = persp_default(ed)
			ed.doc["persp"]["active"] = action.trim_prefix("plane_")
			ed.canvas.queue_redraw()
		"rep_radial":
			repeat_make(ed, "radial")
		"rep_grid":
			repeat_make(ed, "grid")
		"rep_mirror":
			repeat_make(ed, "mirror")
		"rep_options":
			repeat_options(ed)
		"rep_release":
			repeat_release(ed)
		"mesh_create":
			mesh_create(ed)
		"mesh_release":
			mesh_release(ed)
		"ab_add", "ab_delete", "ab_rearrange", "ab_fit", "ab_edit":
			artboard_cmd(ed, action)
		"fx_revolve":
			fx_dialog(ed, "revolve")
		"fx_shadow":
			fx_dialog(ed, "shadow")
		"fx_round":
			fx_dialog(ed, "roundc")
		"fx_zigzag":
			fx_dialog(ed, "zigzag")
		"fx_clear":
			fx_clear(ed)
		"text_bold", "text_italic", "text_bigger", "text_smaller", "text_left", "text_center", "text_right", "font_default", "font_mono", "text_unrotate", "text_outlines":
			text_cmd(ed, action)
		"align_l", "align_hc", "align_r", "align_t", "align_vc", "align_b":
			align(ed, action)
		"dist_h":
			distribute(ed, true)
		"dist_v":
			distribute(ed, false)
		_:
			ed.set_status("Unknown command: %s" % action)
