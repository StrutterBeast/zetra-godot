extends "res://addons/zetra_blue/blecraft/ws/bc_graph.gd"
## Geometry Nodes tab: build a mesh from nodes (primitives, transform, subdivide, noise displacement, array,
## join) and see it on the selected object, with a spreadsheet of the result's points on the right.
## The object's own mesh is never changed until you press Apply.

const MAX_TRIS := 60000

var _cur_obj: Dictionary = {}
var _have_obj := false
var _enabled: CheckBox
var _sheet: Tree
var _info: Label
var _input_mesh: Variant = null
var _last: Variant = null


func node_types() -> Dictionary:
	return {
		"output": {"title": "Group Output", "inputs": [["Geometry", "geometry", null]], "outputs": []},
		"input": {"title": "Object Geometry", "outputs": [["Geometry", "geometry"]], "inputs": []},
		"primitive": {"title": "Mesh Primitive", "outputs": [["Mesh", "geometry"]], "inputs": [
			["Shape", "enum:Cube,UV Sphere,Cylinder,Grid", "Cube"], ["Size", "float", 2.0], ["Detail", "int", 16]]},
		"transform": {"title": "Transform Geometry", "outputs": [["Geometry", "geometry"]], "inputs": [
			["Geometry", "geometry", null], ["Translation", "vec3", Vector3.ZERO], ["Rotation", "vec3", Vector3.ZERO], ["Scale", "vec3", Vector3.ONE]]},
		"subdivide": {"title": "Subdivide Mesh", "outputs": [["Mesh", "geometry"]], "inputs": [["Mesh", "geometry", null], ["Level", "int", 1]]},
		"noise": {"title": "Set Position (Noise)", "outputs": [["Geometry", "geometry"]], "inputs": [
			["Geometry", "geometry", null], ["Strength", "float", 0.3], ["Scale", "float", 2.0], ["Direction", "enum:Normal,Up", "Normal"]]},
		"array": {"title": "Array", "outputs": [["Geometry", "geometry"]], "inputs": [
			["Geometry", "geometry", null], ["Count", "int", 3], ["Offset", "vec3", Vector3(2, 0, 0)]]},
		"join": {"title": "Join Geometry", "outputs": [["Geometry", "geometry"]], "inputs": [["A", "geometry", null], ["B", "geometry", null]]},
	}


func palette() -> Array:
	return [["Mesh Primitive", "primitive"], ["Object Geometry", "input"], ["Transform Geometry", "transform"], ["Subdivide Mesh", "subdivide"],
			["Set Position (Noise)", "noise"], ["Array", "array"], ["Join Geometry", "join"], ["Group Output", "output"]]


func build_toolbar(bar: HFlowContainer) -> void:
	_enabled = UI.check(bar, "Modifier on", true, _on_toggle)
	UI.btn(bar, "Apply (bake into mesh)", _apply)
	UI.btn(bar, "Reset Nodes", _reset)


func setup() -> void:
	super.setup()
	# The node editor and the spreadsheet share the bottom area.
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remove_child(graph)
	split.add_child(graph)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(250, 0)
	split.add_child(right)
	_info = UI.lbl(right, "Spreadsheet")
	_sheet = Tree.new()
	_sheet.columns = 4
	_sheet.column_titles_visible = true
	_sheet.hide_root = true
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for c in 4:
		_sheet.set_column_title(c, ["#", "x", "y", "z"][c])
	right.add_child(_sheet)
	add_child(split)
	host.set("gn_eval", Callable(self, "_eval_for"))


func enter() -> void:
	_load_for_selected()
	host.ws_say("Geometry Nodes: build a graph ending in Group Output. Nothing changes in the mesh until you press Apply.")


func leave() -> void:
	_store()


func on_select() -> void:
	_store()
	_load_for_selected()


func _store() -> void:
	if _have_obj:
		_cur_obj["gn"] = to_data() if not nodes.is_empty() else {}


func _load_for_selected() -> void:
	var i: int = host.ws_selected()
	_have_obj = false
	if i < 0 or i >= host.ws_count() or String(host.ws_obj(i)["kind"]) != "mesh":
		clear_graph()
		_refresh_sheet(null)
		return
	_cur_obj = host.ws_obj(i)
	_have_obj = true
	if _cur_obj.has("gn") and not (_cur_obj["gn"] as Dictionary).is_empty():
		from_data(_cur_obj["gn"])
	else:
		_default_graph()
	graph_changed()


func _default_graph() -> void:
	clear_graph()
	var a := add_node("input", Vector2(30, 40))
	var o := add_node("output", Vector2(300, 40))
	graph.connect_node(a, 0, o, 0)
	sync_widgets()


func _reset() -> void:
	if _have_obj:
		_default_graph()
		graph_changed()


func _on_toggle(_on: bool) -> void:
	graph_changed()


func graph_changed() -> void:
	if not _have_obj:
		return
	_store()
	var i: int = host.ws_selected()
	if i < 0 or not is_same(host.ws_obj(i), _cur_obj):
		return
	_last = null
	host.ws_commit(i)
	_refresh_sheet(_last if _last != null else host.ws_mesh_of(i))


## Called by the viewport for the object that is being shown: returns the evaluated mesh, or null to show the original.
func _eval_for(i: int, bm: Variant) -> Variant:
	if _enabled == null or not _enabled.button_pressed or not _have_obj or nodes.is_empty():
		return null
	if not is_same(host.ws_obj(i), _cur_obj):
		return null
	var out_id := find_type("output")
	if out_id == "":
		return null
	_input_mesh = bm
	var r: Variant = eval_input(out_id, "Geometry")
	_input_mesh = null
	if r == null:
		return null
	_last = r
	return r


func _apply() -> void:
	if not _have_obj:
		return
	var i: int = host.ws_selected()
	var bm: Variant = host.ws_mesh_of(i)
	if bm == null:
		return
	var enabled := _enabled.button_pressed
	_enabled.button_pressed = true
	_last = null
	var shown: Variant = _eval_for(i, bm)
	_enabled.button_pressed = enabled
	if shown == null:
		host.ws_say("Connect something to Group Output first.")
		return
	bm.copy_from(shown)
	_cur_obj["gn"] = {}
	_default_graph()
	host.ws_commit(i)
	_refresh_sheet(bm)
	host.ws_say("Applied: the mesh now has %d triangles." % bm.tri_count())


func _refresh_sheet(m: Variant) -> void:
	if _sheet == null:
		return
	_sheet.clear()
	var root := _sheet.create_item()
	if m == null:
		_info.text = "Spreadsheet (no mesh)"
		return
	var n: int = m.group_count()
	_info.text = "Spreadsheet: %d points, %d faces" % [n, m.tri_count()]
	for g in mini(n, 300):
		var it := _sheet.create_item(root)
		var p: Vector3 = m.group_pos(g)
		it.set_text(0, str(g))
		it.set_text(1, "%.3f" % p.x)
		it.set_text(2, "%.3f" % p.y)
		it.set_text(3, "%.3f" % p.z)


# --- evaluating nodes ---------------------------------------------------------------------------------

func _geo(id: String, in_name: String) -> Variant:
	var v: Variant = eval_input(id, in_name)
	if v is Object and (v as Object).has_method("tri_count"):
		return v
	return null


func _copy_of(m: Variant) -> Variant:
	var c: Variant = host.ws_new_mesh()
	c.copy_from(m)
	return c


func eval_output(id: String, _out_name: String) -> Variant:
	var rec: Dictionary = nodes.get(id, {})
	if rec.is_empty():
		return null
	var t := String(rec["type"])
	if t == "input":
		return _copy_of(_input_mesh) if _input_mesh != null else null
	if t == "primitive":
		return _primitive(String(widget_value(id, "Shape")), float(eval_input(id, "Size")), int(eval_input(id, "Detail")))
	var g: Variant = null
	if t == "join":
		var a: Variant = _geo(id, "A")
		var b: Variant = _geo(id, "B")
		if a == null:
			return b
		if b == null:
			return a
		return _join(a, b)
	g = _geo(id, "Mesh" if t == "subdivide" else "Geometry")
	if g == null:
		return null
	if t == "transform":
		return _transform(g, _vec(eval_input(id, "Translation")), _vec(eval_input(id, "Rotation")), _vec(eval_input(id, "Scale")))
	if t == "subdivide":
		var out: Variant = _copy_of(g)
		for k in clampi(int(eval_input(id, "Level")), 0, 5):
			if out.tri_count() * 4 > MAX_TRIS:
				break
			out.subdivide()
		return out
	if t == "noise":
		return _noise(g, float(eval_input(id, "Strength")), float(eval_input(id, "Scale")), String(widget_value(id, "Direction")))
	if t == "array":
		return _array(g, clampi(int(eval_input(id, "Count")), 1, 60), _vec(eval_input(id, "Offset")))
	return null


func _vec(v: Variant) -> Vector3:
	if v is Vector3:
		return v as Vector3
	if v is float or v is int:
		return Vector3.ONE * float(v)
	if v is Color:
		return Vector3((v as Color).r, (v as Color).g, (v as Color).b)
	return Vector3.ZERO


func _primitive(shape: String, size_value: float, detail: int) -> Variant:
	var m: Variant = host.ws_new_mesh()
	detail = clampi(detail, 3, 64)
	if shape == "UV Sphere":
		m.make_sphere(size_value * 0.5, detail, maxi(detail / 2, 2))
	elif shape == "Cylinder":
		m.make_cylinder(size_value * 0.5, size_value, detail)
	elif shape == "Grid":
		m.make_grid(Vector2(size_value, size_value), mini(detail, 40), mini(detail, 40))
	else:
		m.make_box(Vector3.ONE * size_value)
	return m


func _transform(g: Variant, move: Vector3, rot_deg: Vector3, scl: Vector3) -> Variant:
	var out: Variant = _copy_of(g)
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	b = b.scaled(scl)
	for i in out.verts.size():
		out.set_vert(i, b * out.verts[i] + move)
	out.changed_topology()
	return out


func _noise(g: Variant, strength: float, scale_value: float, direction: String) -> Variant:
	var out: Variant = _copy_of(g)
	var n := FastNoiseLite.new()
	n.frequency = 1.0
	var normals: PackedVector3Array = out.group_normals()
	for gi in out.group_count():
		var p: Vector3 = out.group_pos(gi)
		var amount := n.get_noise_3dv(p * scale_value) * strength
		var dir: Vector3 = normals[gi] if direction == "Normal" else Vector3.UP
		out.set_group_pos(gi, p + dir * amount)
	return out


func _array(g: Variant, count: int, offset: Vector3) -> Variant:
	var out: Variant = host.ws_new_mesh()
	for k in count:
		if out.tri_count() + g.tri_count() > MAX_TRIS:
			break
		for i in g.verts.size():
			out.verts.append(g.verts[i] + offset * float(k))
			out.uvs.append(g.uvs[i])
	out.smooth = g.smooth
	out.changed_topology()
	return out


func _join(a: Variant, b: Variant) -> Variant:
	var out: Variant = _copy_of(a)
	for i in b.verts.size():
		out.verts.append(b.verts[i])
		out.uvs.append(b.uvs[i])
	out.changed_topology()
	return out
