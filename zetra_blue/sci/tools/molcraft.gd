@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## MolCraft (Zetra Purple > Biology): view a molecule from XYZ or PDB text.
## Drag to rotate, mouse wheel to zoom, click two atoms to measure the distance between them.
## Bonds are guessed from distances between covalent radii, so treat them as a picture, not a structure proof.

# element: [colour, covalent radius in angstrom, display radius]
const ELEMENTS := {
	"H": [Color("f0f0f0"), 0.31, 0.25], "C": [Color("909090"), 0.76, 0.4], "N": [Color("4060ff"), 0.71, 0.38], "O": [Color("ff3030"), 0.66, 0.37],
	"F": [Color("90e050"), 0.57, 0.35], "P": [Color("ff8000"), 1.07, 0.5], "S": [Color("ffff30"), 1.05, 0.5], "CL": [Color("1ff01f"), 1.02, 0.5],
	"BR": [Color("a62929"), 1.20, 0.55], "I": [Color("940094"), 1.39, 0.6], "NA": [Color("ab5cf2"), 1.66, 0.6], "K": [Color("8f40d4"), 2.03, 0.7],
	"CA": [Color("3dff00"), 1.76, 0.65], "MG": [Color("8aff00"), 1.41, 0.6], "FE": [Color("e06633"), 1.32, 0.6], "ZN": [Color("7d80b0"), 1.22, 0.55],
}
const SAMPLES := {
	"Water": "3\nwater\nO 0.000 0.000 0.117\nH 0.000 0.757 -0.469\nH 0.000 -0.757 -0.469",
	"Methane": "5\nmethane\nC 0.000 0.000 0.000\nH 0.629 0.629 0.629\nH -0.629 -0.629 0.629\nH -0.629 0.629 -0.629\nH 0.629 -0.629 -0.629",
	"Ethanol": "9\nethanol\nC -0.748 -0.015 0.024\nC 0.558 0.744 -0.024\nO 1.604 -0.208 -0.158\nH -0.806 -0.744 0.835\nH -0.806 -0.527 -0.941\nH -1.590 0.676 0.103\nH 0.620 1.331 -0.943\nH 0.636 1.426 0.828\nH 2.397 0.289 -0.185",
	"Benzene": "12\nbenzene\nC 0.000 1.396 0.000\nC 1.209 0.698 0.000\nC 1.209 -0.698 0.000\nC 0.000 -1.396 0.000\nC -1.209 -0.698 0.000\nC -1.209 0.698 0.000\nH 0.000 2.479 0.000\nH 2.147 1.240 0.000\nH 2.147 -1.240 0.000\nH 0.000 -2.479 0.000\nH -2.147 -1.240 0.000\nH -2.147 1.240 0.000",
}

var _in: TextEdit
var _path: LineEdit
var _canvas: Control
var _sample: OptionButton
var _labels: CheckBox
var _atoms: Array = []      # {"el": String, "p": Vector3}
var _bonds: Array = []      # [i, j]
var _yaw := 0.4
var _pitch := 0.3
var _zoom := 60.0
var _drag := false
var _picked: Array = []
var _press := Vector2.ZERO


func _get_id() -> String:
	return "molcraft"


func _get_title() -> String:
	return "MolCraft"


func _get_icon_name() -> String:
	return "Node3D"


func _register() -> void:
	var r1 := _hflow()
	_sample = OptionButton.new()
	for k in SAMPLES:
		_sample.add_item(String(k))
	_sample.item_selected.connect(_on_sample)
	r1.add_child(_sample)
	_label(r1, "File")
	_path = _edit(r1, "", "res://molecule.pdb or .xyz")
	_btn(r1, "Load file", _load_file)
	_btn(r1, "Show text", _parse_text)
	_labels = CheckBox.new()
	_labels.text = "Labels"
	_labels.toggled.connect(_on_labels)
	r1.add_child(_labels)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_in = TextEdit.new()
	_in.custom_minimum_size = Vector2(220, 0)
	split.add_child(_in)
	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(320, 300)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_input)
	split.add_child(_canvas)
	_make_status()
	_on_sample(0)


func _on_labels(_on: bool) -> void:
	_canvas.queue_redraw()


func _on_sample(_i: int) -> void:
	_in.text = String(SAMPLES[_sample.get_item_text(_sample.selected)])
	_parse_text()


func _load_file() -> void:
	if not FileAccess.file_exists(_path.text):
		_say("That file does not exist.")
		return
	_in.text = FileAccess.get_file_as_string(_path.text)
	_parse_text()


func _element(s: String) -> String:
	var letters := ""
	for c in s:
		if (c >= "A" and c <= "Z") or (c >= "a" and c <= "z"):
			letters += c
		else:
			break
	letters = letters.to_upper()
	if letters.length() >= 2 and not ELEMENTS.has(letters):
		letters = letters.substr(0, 1)
	return letters


func _parse_text() -> void:
	_atoms = []
	_bonds = []
	_picked = []
	var lines := _in.text.split("\n")
	var pdb := false
	for l in lines:
		if l.begins_with("ATOM") or l.begins_with("HETATM"):
			pdb = true
			break
	if pdb:
		for l in lines:
			if (l.begins_with("ATOM") or l.begins_with("HETATM")) and l.length() >= 54:
				var el := l.substr(76, 2).strip_edges() if l.length() >= 78 else ""
				if el == "":
					el = _element(l.substr(12, 4).strip_edges())
				_atoms.append({"el": el.to_upper(), "p": Vector3(l.substr(30, 8).to_float(), l.substr(38, 8).to_float(), l.substr(46, 8).to_float())})
	else:
		for li in range(2 if lines.size() > 2 and lines[0].strip_edges().is_valid_int() else 0, lines.size()):
			var p := lines[li].replace(",", " ").split(" ", false)
			if p.size() >= 4 and p[1].is_valid_float() and p[2].is_valid_float() and p[3].is_valid_float():
				_atoms.append({"el": _element(p[0]), "p": Vector3(p[1].to_float(), p[2].to_float(), p[3].to_float())})
	if _atoms.is_empty():
		_say("No atoms found. Use XYZ (symbol x y z per line) or PDB ATOM lines.")
		_canvas.queue_redraw()
		return
	var c := Vector3.ZERO
	for a in _atoms:
		c += a["p"] as Vector3
	c /= _atoms.size()
	var far := 0.1
	for a in _atoms:
		a["p"] = (a["p"] as Vector3) - c
		far = maxf(far, (a["p"] as Vector3).length())
	_zoom = 120.0 / far
	if _atoms.size() <= 3000:
		for i in _atoms.size():
			for j in range(i + 1, _atoms.size()):
				var d := ((_atoms[i]["p"] as Vector3) - (_atoms[j]["p"] as Vector3)).length()
				var ri := float((ELEMENTS.get(_atoms[i]["el"], [null, 0.8]) as Array)[1])
				var rj := float((ELEMENTS.get(_atoms[j]["el"], [null, 0.8]) as Array)[1])
				if d > 0.4 and d < (ri + rj) * 1.2:
					_bonds.append([i, j])
	var formula := {}
	for a in _atoms:
		formula[a["el"]] = int(formula.get(a["el"], 0)) + 1
	var parts := PackedStringArray()
	for k in formula:
		parts.append("%s%s" % [k, str(formula[k]) if int(formula[k]) > 1 else ""])
	_say("%d atoms, %d bonds. Formula: %s. Click two atoms to measure." % [_atoms.size(), _bonds.size(), " ".join(parts)])
	_canvas.queue_redraw()


func _rot(p: Vector3) -> Vector3:
	return p.rotated(Vector3.UP, _yaw).rotated(Vector3.RIGHT, _pitch)


func _screen(p: Vector3) -> Vector2:
	var r := _rot(p)
	var persp := 1.0 + r.z * 0.04 / maxf(0.5, 1.0)
	return _canvas.size / 2.0 + Vector2(r.x, -r.y) * _zoom * persp


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			if not mb.pressed and mb.position.distance_to(_press) < 4.0:
				_pick(mb.position)
			if mb.pressed:
				_press = mb.position
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom *= 1.1
			_canvas.queue_redraw()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom /= 1.1
			_canvas.queue_redraw()
	elif event is InputEventMouseMotion and _drag:
		var rel := (event as InputEventMouseMotion).relative
		_yaw += rel.x * 0.01
		_pitch = clampf(_pitch + rel.y * 0.01, -1.5, 1.5)
		_canvas.queue_redraw()


func _pick(pos: Vector2) -> void:
	var best := -1
	var bd := 14.0
	for i in _atoms.size():
		var d := _screen(_atoms[i]["p"] as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = i
	if best < 0:
		_picked = []
	else:
		_picked.append(best)
		if _picked.size() > 2:
			_picked = [best]
		if _picked.size() == 2:
			var d3 := ((_atoms[_picked[0]]["p"] as Vector3) - (_atoms[_picked[1]]["p"] as Vector3)).length()
			_say("%s%d to %s%d: %.3f angstrom" % [_atoms[_picked[0]]["el"], _picked[0] + 1, _atoms[_picked[1]]["el"], _picked[1] + 1, d3])
	_canvas.queue_redraw()


func _on_draw() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.07, 0.08, 0.1), true)
	var order: Array = []
	for i in _atoms.size():
		order.append([_rot(_atoms[i]["p"] as Vector3).z, i])
	order.sort_custom(_by_depth)
	for b in _bonds:
		_canvas.draw_line(_screen(_atoms[b[0]]["p"] as Vector3), _screen(_atoms[b[1]]["p"] as Vector3), Color(0.7, 0.7, 0.75), 2.0)
	var font := ThemeDB.fallback_font
	for item in order:
		var i := int(item[1])
		var el := String(_atoms[i]["el"])
		var info: Array = ELEMENTS.get(el, [Color("c080c0"), 0.8, 0.45])
		var pos := _screen(_atoms[i]["p"] as Vector3)
		var radius := maxf(3.0, float(info[2]) * _zoom * 0.5)
		_canvas.draw_circle(pos, radius, info[0] as Color)
		if _picked.has(i):
			_canvas.draw_arc(pos, radius + 3.0, 0.0, TAU, 24, Color.WHITE, 2.0)
		if _labels.button_pressed:
			_canvas.draw_string(font, pos + Vector2(radius, -radius), "%s%d" % [el, i + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 0.7))


func _by_depth(a: Array, b: Array) -> bool:
	return float(a[0]) < float(b[0])
