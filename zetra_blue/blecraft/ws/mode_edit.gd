extends HFlowContainer
## Edit Mode (Modeling and UV Editing tabs): select vertices or faces, move / rotate / scale them with the tool
## column, extrude, subdivide, delete and flip faces. Works on the selected mesh object.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")

var host
var _select_mode: OptionButton
var _amount: SpinBox
var _sel_groups := {}
var _sel_tris := {}
var _overlay: Control
var _down := false


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.lbl(self, "Select")
	_select_mode = UI.opt(self, ["Vertex", "Face"], _on_select_mode)
	UI.btn(self, "All", _select_all)
	UI.btn(self, "None", _clear_selection)
	UI.lbl(self, "Distance")
	_amount = UI.spin(self, 0.5, -20.0, 20.0, 0.1)
	UI.btn(self, "Extrude Faces", _extrude)
	UI.btn(self, "Subdivide", _subdivide)
	UI.btn(self, "Delete Faces", _delete_faces)
	UI.btn(self, "Flip Normals", _flip)


func enter() -> void:
	if _overlay == null:
		_overlay = Control.new()
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_meta("bc_overlay", true)
		_overlay.draw.connect(_on_draw)
	if _overlay.get_parent() == null:
		host.ws_holder().add_child(_overlay)
	_overlay.queue_redraw()
	host.ws_say("Edit Mode: click to select, drag with Move / Rotate / Scale (tool column) to edit the selection.")


func leave() -> void:
	if _overlay != null and _overlay.get_parent() != null:
		_overlay.get_parent().remove_child(_overlay)


func on_select() -> void:
	_sel_groups = {}
	_sel_tris = {}
	if _overlay != null:
		_overlay.queue_redraw()


func _on_select_mode(_i: int) -> void:
	_clear_selection()


func _face_mode() -> bool:
	return _select_mode.selected == 1


func _mesh() -> Variant:
	return host.ws_mesh_of(host.ws_selected())


func _select_all() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	_sel_groups = {}
	_sel_tris = {}
	if _face_mode():
		for t in bm.tri_count():
			_sel_tris[t] = true
	else:
		for g in bm.group_count():
			_sel_groups[g] = true
	_overlay.queue_redraw()


func _clear_selection() -> void:
	_sel_groups = {}
	_sel_tris = {}
	if _overlay != null:
		_overlay.queue_redraw()


func _groups_selected(bm: Variant) -> Array:
	if not _face_mode():
		return _sel_groups.keys()
	var seen := {}
	for t in _sel_tris:
		for k in 3:
			seen[int(bm.group_of(int(t) * 3 + k))] = true
	return seen.keys()


func _tris_selected(bm: Variant) -> Array:
	if _face_mode():
		return _sel_tris.keys()
	var out: Array = []
	for t in bm.tri_count():
		if _sel_groups.has(int(bm.group_of(t * 3))) and _sel_groups.has(int(bm.group_of(t * 3 + 1))) and _sel_groups.has(int(bm.group_of(t * 3 + 2))):
			out.append(t)
	return out


func _extrude() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	var tris := _tris_selected(bm)
	if tris.is_empty():
		host.ws_say("Select some faces first (Face mode), or vertices that make up whole faces.")
		return
	bm.extrude(tris, _amount.value)
	host.ws_commit(host.ws_selected())


func _subdivide() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	bm.subdivide()
	_clear_selection()
	host.ws_commit(host.ws_selected())
	host.ws_say("Subdivided: %d triangles." % bm.tri_count())


func _delete_faces() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	var tris := _tris_selected(bm)
	if tris.is_empty():
		host.ws_say("Nothing selected to delete.")
		return
	bm.delete_tris(tris)
	_clear_selection()
	host.ws_commit(host.ws_selected())


func _flip() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	bm.flip(_tris_selected(bm))
	host.ws_commit(host.ws_selected())


func vp_input(event: InputEvent) -> bool:
	var i: int = host.ws_selected()
	var bm: Variant = host.ws_mesh_of(i)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		if bm == null:
			if mb.pressed:
				host.ws_say("Edit Mode needs a mesh object: pick one in the Outliner.")
			return true
		_down = mb.pressed
		if mb.pressed and String(host.get("_tool")) == "select":
			_pick(i, bm, mb.position, mb.shift_pressed)
		return true
	if event is InputEventMouseMotion and _down and bm != null:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_transform(i, bm, mm.relative)
			return true
	return false


func _pick(i: int, bm: Variant, pos: Vector2, add: bool) -> void:
	if _face_mode():
		var r: Array = host.ws_ray(i, pos)
		var hit: Dictionary = bm.ray(r[0], r[1])
		if hit.is_empty():
			if not add:
				_sel_tris = {}
		else:
			var t: int = int(hit["tri"])
			if add and _sel_tris.has(t):
				_sel_tris.erase(t)
			else:
				if not add:
					_sel_tris = {}
				_sel_tris[t] = true
	else:
		var best := -1
		var best_d := 16.0
		for g in bm.group_count():
			var sp: Vector2 = host.ws_project(i, bm.group_pos(g))
			var d := sp.distance_to(pos)
			if d < best_d:
				best_d = d
				best = g
		if best < 0:
			if not add:
				_sel_groups = {}
		elif add and _sel_groups.has(best):
			_sel_groups.erase(best)
		else:
			if not add:
				_sel_groups = {}
			_sel_groups[best] = true
	_overlay.queue_redraw()


func _transform(i: int, bm: Variant, rel: Vector2) -> void:
	var groups := _groups_selected(bm)
	var tname := String(host.get("_tool"))
	if groups.is_empty() or tname == "select":
		return
	var node: Node3D = host.ws_node(i)
	var cam: Camera3D = host.ws_cam()
	var inv := node.global_transform.affine_inverse()
	if tname == "move":
		var dist := cam.global_position.distance_to(node.global_position)
		var wd := (cam.global_transform.basis.x * rel.x - cam.global_transform.basis.y * rel.y) * dist * 0.0018
		var ld: Vector3 = inv.basis * wd
		for g in groups:
			bm.move_group(int(g), ld)
	else:
		var c := Vector3.ZERO
		for g in groups:
			c += bm.group_pos(int(g))
		c /= float(groups.size())
		if tname == "scale":
			var f := 1.0 - rel.y * 0.005
			for g in groups:
				bm.set_group_pos(int(g), c + (bm.group_pos(int(g)) - c) * f)
		elif tname == "rotate":
			var axis: Vector3 = (inv.basis * cam.global_transform.basis.z).normalized()
			var rot := Basis(axis, rel.x * 0.01)
			for g in groups:
				bm.set_group_pos(int(g), c + rot * (bm.group_pos(int(g)) - c))
	host.ws_commit(i)


func _on_draw() -> void:
	var i: int = host.ws_selected()
	var bm: Variant = host.ws_mesh_of(i)
	if bm == null:
		return
	var n_groups: int = bm.group_count()
	var n_tris: int = bm.tri_count()
	if n_groups > 6000:
		return
	var proj := PackedVector2Array()
	proj.resize(n_groups)
	for g in n_groups:
		proj[g] = host.ws_project(i, bm.group_pos(g))
	var face_mode := _face_mode()
	if n_tris <= 4000:
		for t in n_tris:
			var pa := proj[bm.group_of(t * 3)]
			var pb := proj[bm.group_of(t * 3 + 1)]
			var pc := proj[bm.group_of(t * 3 + 2)]
			if face_mode and _sel_tris.has(t):
				_overlay.draw_colored_polygon(PackedVector2Array([pa, pb, pc]), Color(1.0, 0.6, 0.1, 0.4))
			var col := Color(0, 0, 0, 0.45)
			_overlay.draw_line(pa, pb, col)
			_overlay.draw_line(pb, pc, col)
			_overlay.draw_line(pc, pa, col)
	if not face_mode:
		for g in n_groups:
			var chosen := _sel_groups.has(g)
			_overlay.draw_circle(proj[g], 5.0 if chosen else 3.0, Color(1.0, 0.6, 0.1) if chosen else Color(0.95, 0.95, 0.95))
