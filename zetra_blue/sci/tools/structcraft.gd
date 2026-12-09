@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## StructCraft (Zetra Purple > Engineering): a 2D truss solver (direct stiffness method).
## Nodes:    id x y support        support = free, pin (fixed), rollerx (free to slide in x), rollery (free to slide in y)
## Members:  node1 node2 [E] [A]   E in Pa (default 200e9), A in m2 (default 0.001)
## Loads:    node fx fy             in newtons (y is up)
## Red members are in tension, blue in compression. This is for learning and quick checks, not for certified design.

var _nodes: TextEdit
var _members: TextEdit
var _loads: TextEdit
var _out: TextEdit
var _canvas: Control
var _model: Dictionary = {}
var _result: Dictionary = {}
var _show_def: CheckBox


func _get_id() -> String:
	return "structcraft"


func _get_title() -> String:
	return "StructCraft"


func _get_icon_name() -> String:
	return "Skeleton2D"


func _register() -> void:
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	split.add_child(left)
	_label(left, "Nodes (id x y support)")
	_nodes = _box(left, "1 0 0 pin\n2 4 0 rollerx\n3 2 3 free")
	_label(left, "Members (n1 n2 [E] [A])")
	_members = _box(left, "1 2\n1 3\n2 3")
	_label(left, "Loads (node fx fy)")
	_loads = _box(left, "3 0 -10000")
	var bar := HFlowContainer.new()
	left.add_child(bar)
	_btn(bar, "Solve", _solve_pressed)
	_show_def = CheckBox.new()
	_show_def.text = "Show deformation"
	_show_def.button_pressed = true
	_show_def.toggled.connect(_on_toggle)
	bar.add_child(_show_def)
	_out = TextEdit.new()
	_out.editable = false
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_out)
	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(360, 300)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.draw.connect(_on_draw)
	split.add_child(_canvas)
	_make_status()
	_solve_pressed()


func _box(parent: Node, text: String) -> TextEdit:
	var t := TextEdit.new()
	t.text = text
	t.custom_minimum_size = Vector2(0, 80)
	parent.add_child(t)
	return t


func _on_toggle(_on: bool) -> void:
	_canvas.queue_redraw()


func _rows(t: TextEdit) -> Array:
	var out: Array = []
	for line in t.text.split("\n"):
		var p := line.replace(",", " ").split(" ", false)
		if not p.is_empty() and not p[0].begins_with("#"):
			out.append(p)
	return out


## Solves a x = b by Gaussian elimination. Returns [] if the matrix is singular.
func _gauss(a: Array, b: Array) -> Array:
	var n := b.size()
	var m: Array = []
	for i in n:
		var row: Array = (a[i] as Array).duplicate()
		row.append(b[i])
		m.append(row)
	for c in n:
		var piv := c
		for r in range(c + 1, n):
			if absf(float((m[r] as Array)[c])) > absf(float((m[piv] as Array)[c])):
				piv = r
		var prow: Array = m[piv]
		if absf(float(prow[c])) < 1e-9:
			return []
		m[piv] = m[c]
		m[c] = prow
		for r in range(c + 1, n):
			var rr: Array = m[r]
			var f := float(rr[c]) / float(prow[c])
			if f != 0.0:
				for j in range(c, n + 1):
					rr[j] = float(rr[j]) - f * float(prow[j])
	var x: Array = []
	x.resize(n)
	for i in range(n - 1, -1, -1):
		var ri: Array = m[i]
		var s := float(ri[n])
		for j in range(i + 1, n):
			s -= float(ri[j]) * float(x[j])
		x[i] = s / float(ri[i])
	return x


func _solve_pressed() -> void:
	_result = {}
	var ids: Array = []
	var pos: Array = []
	var fix: Array = []        # [fixed_x, fixed_y]
	for p in _rows(_nodes):
		if p.size() < 3:
			continue
		ids.append(String(p[0]))
		pos.append(Vector2(float(p[1]), float(p[2])))
		var sup := String(p[3]).to_lower() if p.size() > 3 else "free"
		fix.append([sup == "pin" or sup == "rollery", sup == "pin" or sup == "rollerx"])
	var n := ids.size()
	if n < 2:
		_out.text = "Add at least two nodes."
		return
	var members: Array = []
	for p in _rows(_members):
		if p.size() < 2 or not ids.has(String(p[0])) or not ids.has(String(p[1])):
			_out.text = "A member refers to a node that does not exist: %s" % " ".join(p)
			return
		members.append({"i": ids.find(String(p[0])), "j": ids.find(String(p[1])), "E": float(p[2]) if p.size() > 2 else 200e9, "A": float(p[3]) if p.size() > 3 else 0.001})
	var f: Array = []
	f.resize(2 * n)
	f.fill(0.0)
	for p in _rows(_loads):
		if p.size() >= 3 and ids.has(String(p[0])):
			var k := ids.find(String(p[0]))
			f[2 * k] = float(f[2 * k]) + float(p[1])
			f[2 * k + 1] = float(f[2 * k + 1]) + float(p[2])
	var kmat: Array = []
	for i in 2 * n:
		var row: Array = []
		row.resize(2 * n)
		row.fill(0.0)
		kmat.append(row)
	for mem in members:
		var i: int = mem["i"]
		var j: int = mem["j"]
		var d: Vector2 = (pos[j] as Vector2) - (pos[i] as Vector2)
		var length := d.length()
		if length < 1e-9:
			_out.text = "A member has zero length."
			return
		var c := d.x / length
		var s := d.y / length
		var k := float(mem["E"]) * float(mem["A"]) / length
		mem["L"] = length
		mem["c"] = c
		mem["s"] = s
		mem["k"] = k
		var dofs := [2 * i, 2 * i + 1, 2 * j, 2 * j + 1]
		var cs := [c, s, -c, -s]
		for a in 4:
			for b in 4:
				var kr: Array = kmat[dofs[a]]
				kr[dofs[b]] = float(kr[dofs[b]]) + k * float(cs[a]) * float(cs[b])
	var free_dofs: Array = []
	for k in n:
		if not bool((fix[k] as Array)[0]):
			free_dofs.append(2 * k)
		if not bool((fix[k] as Array)[1]):
			free_dofs.append(2 * k + 1)
	if free_dofs.is_empty():
		_out.text = "Everything is fixed, nothing can move."
		return
	var kff: Array = []
	var ff: Array = []
	for a in free_dofs:
		var row2: Array = []
		for b in free_dofs:
			row2.append((kmat[a] as Array)[b])
		kff.append(row2)
		ff.append(f[a])
	var uf := _gauss(kff, ff)
	if uf.is_empty():
		_out.text = "The structure is unstable: it can move without stretching any member (add supports or members)."
		_model = {"ids": ids, "pos": pos, "members": members, "fix": fix, "f": f}
		_canvas.queue_redraw()
		return
	var u: Array = []
	u.resize(2 * n)
	u.fill(0.0)
	for a in free_dofs.size():
		u[free_dofs[a]] = uf[a]
	var lines := PackedStringArray()
	lines.append("Displacements (m):")
	for k in n:
		lines.append("  node %s: dx = %s, dy = %s" % [ids[k], String.num(float(u[2 * k]), 6), String.num(float(u[2 * k + 1]), 6)])
	lines.append("Member forces (N, + tension, - compression):")
	var peak_force := 1.0
	for mem in members:
		var i2: int = mem["i"]
		var j2: int = mem["j"]
		var ext := (float(u[2 * j2]) - float(u[2 * i2])) * float(mem["c"]) + (float(u[2 * j2 + 1]) - float(u[2 * i2 + 1])) * float(mem["s"])
		mem["force"] = float(mem["k"]) * ext
		peak_force = maxf(peak_force, absf(float(mem["force"])))
		lines.append("  %s-%s: %s  (stress %s Pa)" % [ids[i2], ids[j2], String.num(float(mem["force"]), 5), String.num(float(mem["force"]) / float(mem["A"]), 5)])
	lines.append("Reactions (N):")
	for k in n:
		var rx := 0.0
		var ry := 0.0
		for col in 2 * n:
			rx += float((kmat[2 * k] as Array)[col]) * float(u[col])
			ry += float((kmat[2 * k + 1] as Array)[col]) * float(u[col])
		if bool((fix[k] as Array)[0]) or bool((fix[k] as Array)[1]):
			lines.append("  node %s: Rx = %s, Ry = %s" % [ids[k], String.num(rx - float(f[2 * k]) if bool((fix[k] as Array)[0]) else 0.0, 5), String.num(ry - float(f[2 * k + 1]) if bool((fix[k] as Array)[1]) else 0.0, 5)])
	_out.text = "\n".join(lines)
	_model = {"ids": ids, "pos": pos, "members": members, "fix": fix, "f": f}
	_result = {"u": u, "max": peak_force}
	_say("Solved: %d nodes, %d members." % [n, members.size()])
	_canvas.queue_redraw()


func _on_draw() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.08, 0.09, 0.12), true)
	if _model.is_empty():
		return
	var pos: Array = _model["pos"]
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pos:
		lo = lo.min(p as Vector2)
		hi = hi.max(p as Vector2)
	var span := maxf(maxf(hi.x - lo.x, hi.y - lo.y), 1e-6)
	var scale_px := minf((_canvas.size.x - 80.0) / maxf(hi.x - lo.x, 1e-6), (_canvas.size.y - 80.0) / maxf(hi.y - lo.y, 1e-6))
	scale_px = minf(scale_px, 200.0) if hi.y - lo.y > 1e-6 else (_canvas.size.x - 80.0) / span
	var origin := Vector2(40, _canvas.size.y - 40)
	var amp := 0.0
	var u: Array = _result.get("u", [])
	if not u.is_empty():
		var big := 1e-12
		for v in u:
			big = maxf(big, absf(float(v)))
		amp = span * 0.08 / big
	for mem in (_model["members"] as Array):
		var a: Vector2 = pos[mem["i"]]
		var b: Vector2 = pos[mem["j"]]
		var pa := origin + Vector2(a.x - lo.x, -(a.y - lo.y)) * scale_px
		var pb := origin + Vector2(b.x - lo.x, -(b.y - lo.y)) * scale_px
		var col := Color(0.6, 0.6, 0.65)
		var w := 2.0
		if mem.has("force") and float(_result.get("max", 1.0)) > 0.0:
			var t := clampf(absf(float(mem["force"])) / float(_result["max"]), 0.0, 1.0)
			col = Color(1.0, 0.4, 0.35).lerp(Color(1, 0.8, 0.7), 1.0 - t) if float(mem["force"]) > 0.0 else Color(0.35, 0.55, 1.0).lerp(Color(0.8, 0.9, 1), 1.0 - t)
			w = 2.0 + 4.0 * t
		_canvas.draw_line(pa, pb, col, w)
		if _show_def.button_pressed and not u.is_empty():
			var da := Vector2(float(u[2 * int(mem["i"])]), float(u[2 * int(mem["i"]) + 1])) * amp
			var db := Vector2(float(u[2 * int(mem["j"])]), float(u[2 * int(mem["j"]) + 1])) * amp
			_canvas.draw_line(pa + Vector2(da.x, -da.y) * scale_px, pb + Vector2(db.x, -db.y) * scale_px, Color(1, 1, 1, 0.45), 1.5)
	var ids: Array = _model["ids"]
	var fix: Array = _model["fix"]
	var f: Array = _model["f"]
	for k in pos.size():
		var p := origin + Vector2((pos[k] as Vector2).x - lo.x, -((pos[k] as Vector2).y - lo.y)) * scale_px
		_canvas.draw_circle(p, 4.0, Color.WHITE)
		_canvas.draw_string(ThemeDB.fallback_font, p + Vector2(6, -6), String(ids[k]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 0.7))
		if bool((fix[k] as Array)[0]) or bool((fix[k] as Array)[1]):
			_canvas.draw_colored_polygon(PackedVector2Array([p, p + Vector2(-9, 16), p + Vector2(9, 16)]), Color(0.5, 0.8, 0.5, 0.8))
		var fx := float(f[2 * k])
		var fy := float(f[2 * k + 1])
		if absf(fx) + absf(fy) > 0.0:
			var dir := Vector2(fx, -fy).normalized()
			_canvas.draw_line(p - dir * 34.0, p - dir * 6.0, Color("ffc857"), 2.5)
			_canvas.draw_line(p - dir * 6.0, p - dir * 14.0 + dir.orthogonal() * 5.0, Color("ffc857"), 2.5)
			_canvas.draw_line(p - dir * 6.0, p - dir * 14.0 - dir.orthogonal() * 5.0, Color("ffc857"), 2.5)
