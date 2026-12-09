@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## MatrixCraft (Zetra Purple > Math): small matrix calculator with a 2x2 transform preview.
## Type a matrix one row per line, numbers separated by spaces or commas. Matrix B is also used as the
## right-hand side (a column) when solving A x = b.

var _a: TextEdit
var _b: TextEdit
var _out: TextEdit
var _view: Control


func _get_id() -> String:
	return "matrixcraft"


func _get_title() -> String:
	return "MatrixCraft"


func _get_icon_name() -> String:
	return "GridContainer"


func _register() -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	_label(left, "Matrix A")
	_a = TextEdit.new()
	_a.text = "2 1\n1 3"
	_a.custom_minimum_size = Vector2(0, 100)
	left.add_child(_a)
	_label(left, "Matrix B (or the column b)")
	_b = TextEdit.new()
	_b.text = "1\n2"
	_b.custom_minimum_size = Vector2(0, 100)
	left.add_child(_b)
	var bar := HFlowContainer.new()
	left.add_child(bar)
	for pair in [["det A", "det"], ["Inverse A", "inv"], ["Transpose A", "tr"], ["A x B", "mul"], ["Solve A x = b", "solve"], ["Eigenvalues A", "eig"], ["Rank A", "rank"]]:
		_btn(bar, String(pair[0]), _run.bind(String(pair[1])))
	_out = TextEdit.new()
	_out.editable = false
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_out)
	_view = Control.new()
	_view.custom_minimum_size = Vector2(260, 260)
	_view.draw.connect(_on_draw)
	row.add_child(_view)
	_make_status()
	_say("The picture on the right shows what a 2x2 matrix A does to the unit square (blue) and the axes.")
	_view.queue_redraw()


func _parse(t: TextEdit) -> Array:
	var rows: Array = []
	for line in t.text.split("\n"):
		var cells := line.replace(",", " ").split(" ", false)
		if cells.is_empty():
			continue
		var r := PackedFloat64Array()
		for c in cells:
			r.append(c.to_float())
		rows.append(r)
	return rows


func _fmt(m: Array) -> String:
	var lines := PackedStringArray()
	for r in m:
		var cells := PackedStringArray()
		for v in (r as PackedFloat64Array):
			cells.append(String.num(v, 6))
		lines.append("  ".join(cells))
	return "\n".join(lines)


func _square(m: Array) -> bool:
	for r in m:
		if (r as PackedFloat64Array).size() != m.size():
			return false
	return not m.is_empty()


func _copy(m: Array) -> Array:
	var out: Array = []
	for r in m:
		out.append((r as PackedFloat64Array).duplicate())
	return out


## Gauss-Jordan. Returns {"det": float, "inv": Array or null, "rank": int}.
func _gauss(m: Array) -> Dictionary:
	var n := m.size()
	var a := _copy(m)
	var inv: Array = []
	for i in n:
		var row := PackedFloat64Array()
		row.resize(n)
		row[i] = 1.0
		inv.append(row)
	var det := 1.0
	var rank := 0
	for col in n:
		var piv := rank
		var best := 0.0
		for r in range(rank, n):
			var rr: PackedFloat64Array = a[r]
			if absf(rr[col]) > best:
				best = absf(rr[col])
				piv = r
		if best < 1e-12:
			det = 0.0
			continue
		if piv != rank:
			var t = a[piv]
			a[piv] = a[rank]
			a[rank] = t
			var t2 = inv[piv]
			inv[piv] = inv[rank]
			inv[rank] = t2
			det = -det
		var arow: PackedFloat64Array = a[rank]
		var irow: PackedFloat64Array = inv[rank]
		var pv: float = arow[col]
		det *= pv
		for j in n:
			arow[j] = arow[j] / pv
			irow[j] = irow[j] / pv
		for r in n:
			if r == rank:
				continue
			var ar: PackedFloat64Array = a[r]
			var ir: PackedFloat64Array = inv[r]
			var f: float = ar[col]
			if f != 0.0:
				for j in n:
					ar[j] = ar[j] - f * arow[j]
					ir[j] = ir[j] - f * irow[j]
		rank += 1
	return {"det": det if rank == n else 0.0, "inv": inv if rank == n else null, "rank": rank}


func _mul(a: Array, b: Array) -> Array:
	var out: Array = []
	for r in a:
		var row := PackedFloat64Array()
		for j in (b[0] as PackedFloat64Array).size():
			var s := 0.0
			for k in (r as PackedFloat64Array).size():
				s += (r as PackedFloat64Array)[k] * (b[k] as PackedFloat64Array)[j]
			row.append(s)
		out.append(row)
	return out


func _run(op: String) -> void:
	var a := _parse(_a)
	var b := _parse(_b)
	if a.is_empty():
		_out.text = "Matrix A is empty."
		return
	var res := ""
	if op == "tr":
		var t: Array = []
		for j in (a[0] as PackedFloat64Array).size():
			var row := PackedFloat64Array()
			for r in a:
				row.append((r as PackedFloat64Array)[j])
			t.append(row)
		res = _fmt(t)
	elif op == "mul":
		if b.is_empty() or (a[0] as PackedFloat64Array).size() != b.size():
			res = "A has %d columns, so B needs %d rows." % [(a[0] as PackedFloat64Array).size(), (a[0] as PackedFloat64Array).size()]
		else:
			res = _fmt(_mul(a, b))
	elif not _square(a) and op != "rank":
		res = "A must be square for this."
	elif op == "det":
		res = "det A = %s" % String.num(float(_gauss(a)["det"]), 8)
	elif op == "inv":
		var g := _gauss(a)
		res = "A is singular (no inverse)." if g["inv"] == null else _fmt(g["inv"])
	elif op == "rank":
		res = "rank A = %d" % _rank(a)
	elif op == "solve":
		var g2 := _gauss(a)
		if g2["inv"] == null:
			res = "A is singular, so there is no single solution."
		elif b.size() != a.size() or (b[0] as PackedFloat64Array).size() < 1:
			res = "b must be a column with %d numbers." % a.size()
		else:
			res = "x =\n" + _fmt(_mul(g2["inv"], b))
	elif op == "eig":
		res = _eigen(a)
	_out.text = res
	_view.queue_redraw()


func _rank(m: Array) -> int:
	var a := _copy(m)
	var rows := a.size()
	var cols := (a[0] as PackedFloat64Array).size()
	var rank := 0
	for c in cols:
		var piv := -1
		for r in range(rank, rows):
			var rr: PackedFloat64Array = a[r]
			if absf(rr[c]) > 1e-10:
				piv = r
				break
		if piv < 0:
			continue
		var t = a[piv]
		a[piv] = a[rank]
		a[rank] = t
		var prow: PackedFloat64Array = a[rank]
		for r in range(rank + 1, rows):
			var ar: PackedFloat64Array = a[r]
			var f: float = ar[c] / prow[c]
			for j in cols:
				ar[j] = ar[j] - f * prow[j]
		rank += 1
		if rank == rows:
			break
	return rank


## Real eigenvalues by repeated QR steps (good for symmetric matrices). 2x2 uses the exact formula.
func _eigen(m: Array) -> String:
	var n := m.size()
	if n == 2:
		var a := float((m[0] as PackedFloat64Array)[0])
		var b := float((m[0] as PackedFloat64Array)[1])
		var c := float((m[1] as PackedFloat64Array)[0])
		var d := float((m[1] as PackedFloat64Array)[1])
		var tr := a + d
		var disc := tr * tr / 4.0 - (a * d - b * c)
		if disc >= 0.0:
			return "eigenvalues: %s, %s" % [String.num(tr / 2.0 + sqrt(disc), 8), String.num(tr / 2.0 - sqrt(disc), 8)]
		return "complex eigenvalues: %s +/- %si" % [String.num(tr / 2.0, 6), String.num(sqrt(-disc), 6)]
	var a2 := _copy(m)
	for it in 300:
		var q: Array = []
		var r: Array = []
		_qr(a2, q, r)
		a2 = _mul(r, q)
	var vals := PackedStringArray()
	for i in n:
		vals.append(String.num((a2[i] as PackedFloat64Array)[i], 6))
	return "eigenvalues (approximate, real case): " + ", ".join(vals) + "\nIf the matrix is not symmetric some may be complex and this will not converge."


func _qr(a: Array, q_out: Array, r_out: Array) -> void:
	var n := a.size()
	var q: Array = []
	var r: Array = []
	for i in n:
		var row := PackedFloat64Array()
		row.resize(n)
		q.append(row)
		var row2 := PackedFloat64Array()
		row2.resize(n)
		r.append(row2)
	for j in n:
		var v := PackedFloat64Array()
		for i in n:
			var ai: PackedFloat64Array = a[i]
			v.append(ai[j])
		var u := v.duplicate()
		for k in j:
			var dotp := 0.0
			for i in n:
				var qi: PackedFloat64Array = q[i]
				dotp += qi[k] * v[i]
			var rk: PackedFloat64Array = r[k]
			rk[j] = dotp
			for i in n:
				var qi2: PackedFloat64Array = q[i]
				u[i] = u[i] - dotp * qi2[k]
		var length := 0.0
		for i in n:
			length += u[i] * u[i]
		length = sqrt(length)
		var rj: PackedFloat64Array = r[j]
		rj[j] = length
		for i in n:
			var qi3: PackedFloat64Array = q[i]
			qi3[j] = u[i] / length if length > 1e-14 else 0.0
	q_out.append_array(q)
	r_out.append_array(r)


func _on_draw() -> void:
	var m := _parse(_a)
	var c := _view.size / 2.0
	var s := minf(_view.size.x, _view.size.y) / 9.0
	_view.draw_line(Vector2(0, c.y), Vector2(_view.size.x, c.y), Color(1, 1, 1, 0.25))
	_view.draw_line(Vector2(c.x, 0), Vector2(c.x, _view.size.y), Color(1, 1, 1, 0.25))
	var unit := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var sq := PackedVector2Array()
	for p in unit:
		sq.append(c + Vector2((p as Vector2).x, -(p as Vector2).y) * s)
	sq.append(sq[0])
	_view.draw_polyline(sq, Color(0.5, 0.5, 0.55), 1.5)
	if m.size() != 2 or (m[0] as PackedFloat64Array).size() != 2:
		return
	var tq := PackedVector2Array()
	for p in unit:
		var q := p as Vector2
		var tx := (m[0] as PackedFloat64Array)[0] * q.x + (m[0] as PackedFloat64Array)[1] * q.y
		var ty := (m[1] as PackedFloat64Array)[0] * q.x + (m[1] as PackedFloat64Array)[1] * q.y
		tq.append(c + Vector2(tx, -ty) * s)
	tq.append(tq[0])
	_view.draw_polyline(tq, Color("5aa9ff"), 2.5)
	_view.draw_line(c, c + Vector2((m[0] as PackedFloat64Array)[0], -(m[1] as PackedFloat64Array)[0]) * s, Color("ff7a7a"), 2.0)
	_view.draw_line(c, c + Vector2((m[0] as PackedFloat64Array)[1], -(m[1] as PackedFloat64Array)[1]) * s, Color("6fe08a"), 2.0)
