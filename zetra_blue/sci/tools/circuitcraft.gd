@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## CircuitCraft (Zetra Purple > Engineering): a DC circuit solver (modified nodal analysis) from a netlist.
## One part per line:   name node1 node2 value
##   R1 a b 1k       resistor (ohms)
##   V1 a 0 5        voltage source, node1 is the + side (volts)
##   I1 a b 2m       current source, current flows from node1 through the source to node2 (amps)
## Node 0 (or gnd) is the ground. Values accept k, M (mega), m (milli), u, n, p. Lines starting with # are ignored.
## DC only: no capacitors or inductors yet.

var _net: TextEdit
var _out: TextEdit


func _get_id() -> String:
	return "circuitcraft"


func _get_title() -> String:
	return "CircuitCraft"


func _get_icon_name() -> String:
	return "Node"


func _register() -> void:
	_label(self, "Netlist")
	_net = TextEdit.new()
	_net.custom_minimum_size = Vector2(0, 150)
	_net.text = "# voltage divider with a load\nV1 in 0 12\nR1 in out 1k\nR2 out 0 2k\nR3 out 0 2k"
	add_child(_net)
	var r1 := _hflow()
	_btn(r1, "Solve", _solve)
	_out = TextEdit.new()
	_out.editable = false
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_out)
	_make_status()
	_solve()


func _value(s: String) -> float:
	var t := s.strip_edges()
	var mult := 1.0
	if t.length() > 1:
		var last := t[t.length() - 1]
		var table := {"k": 1e3, "K": 1e3, "M": 1e6, "m": 1e-3, "u": 1e-6, "n": 1e-9, "p": 1e-12, "G": 1e9}
		if table.has(last) and not t.substr(0, t.length() - 1).is_empty():
			mult = float(table[last])
			t = t.substr(0, t.length() - 1)
	return t.to_float() * mult


func _solve() -> void:
	var parts: Array = []
	var nodes: Array = []
	for line in _net.text.split("\n"):
		var t := line.strip_edges()
		if t == "" or t.begins_with("#"):
			continue
		var p := t.split(" ", false)
		if p.size() < 4:
			_out.text = "Cannot read: %s" % t
			return
		var kind := String(p[0])[0].to_upper()
		if not (kind in ["R", "V", "I"]):
			_out.text = "Unsupported part '%s'. Use R, V or I." % p[0]
			return
		var a := _node(String(p[1]), nodes)
		var b := _node(String(p[2]), nodes)
		parts.append({"name": String(p[0]), "kind": kind, "a": a, "b": b, "v": _value(String(p[3]))})
	if parts.is_empty():
		_out.text = "Write at least one part."
		return
	var n := nodes.size()
	var vsrc: Array = []
	for pt in parts:
		if pt["kind"] == "V":
			vsrc.append(pt)
	var dim := n + vsrc.size()
	var a_mat: Array = []
	var rhs: Array = []
	for i in dim:
		var row: Array = []
		row.resize(dim)
		row.fill(0.0)
		a_mat.append(row)
		rhs.append(0.0)
	var vi := 0
	for pt in parts:
		var a: int = pt["a"]
		var b: int = pt["b"]
		var val := float(pt["v"])
		if pt["kind"] == "R":
			if absf(val) < 1e-12:
				_out.text = "%s has zero resistance. Use a very small value instead." % pt["name"]
				return
			var g := 1.0 / val
			_stamp(a_mat, a, a, g)
			_stamp(a_mat, b, b, g)
			_stamp(a_mat, a, b, -g)
			_stamp(a_mat, b, a, -g)
		elif pt["kind"] == "I":
			if a >= 0:
				rhs[a] = float(rhs[a]) - val
			if b >= 0:
				rhs[b] = float(rhs[b]) + val
		else:
			var k := n + vi
			_stamp(a_mat, a, k, 1.0)
			_stamp(a_mat, b, k, -1.0)
			_stamp(a_mat, k, a, 1.0)
			_stamp(a_mat, k, b, -1.0)
			rhs[k] = val
			pt["k"] = k
			vi += 1
	var x := _gauss(a_mat, rhs)
	if x.is_empty():
		_out.text = "The circuit cannot be solved. Check that every node connects to ground and no node is left floating, and that sources are not in a loop."
		return
	var lines := PackedStringArray()
	lines.append("Node voltages:")
	for i in n:
		lines.append("  %s = %s V" % [nodes[i], String.num(float(x[i]), 6)])
	lines.append("Parts:")
	for pt in parts:
		var va := 0.0 if int(pt["a"]) < 0 else float(x[int(pt["a"])])
		var vb := 0.0 if int(pt["b"]) < 0 else float(x[int(pt["b"])])
		if pt["kind"] == "R":
			var i := (va - vb) / float(pt["v"])
			lines.append("  %s: %s V across, %s A, %s W dissipated" % [pt["name"], String.num(va - vb, 5), String.num(i, 5), String.num(i * (va - vb), 5)])
		elif pt["kind"] == "I":
			lines.append("  %s: %s A, %s V across, %s W %s" % [pt["name"], String.num(float(pt["v"]), 5), String.num(va - vb, 5), String.num(absf((va - vb) * float(pt["v"])), 5), "delivered" if (va - vb) * float(pt["v"]) < 0.0 else "absorbed"])
		else:
			var cur := float(x[int(pt["k"])])
			lines.append("  %s: %s V, supplies %s A (%s W)" % [pt["name"], String.num(float(pt["v"]), 5), String.num(-cur, 5), String.num(-cur * float(pt["v"]), 5)])
	_out.text = "\n".join(lines)
	_say("Solved %d nodes." % n)


## Index of a node (ground is -1; other nodes are numbered from 0).
func _node(node_name: String, nodes: Array) -> int:
	if node_name == "0" or node_name.to_lower() == "gnd":
		return -1
	if not nodes.has(node_name):
		nodes.append(node_name)
	return nodes.find(node_name)


func _stamp(m: Array, r: int, c: int, v: float) -> void:
	if r < 0 or c < 0:
		return
	var row: Array = m[r]
	row[c] = float(row[c]) + v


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
		if absf(float(prow[c])) < 1e-12:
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
