extends HFlowContainer
## Sculpt Mode (Sculpting tab): Draw, Smooth, Inflate, Pinch and Grab brushes. Sculpting needs plenty of
## triangles: use Add > High-res Sphere, or Subdivide a mesh in Edit Mode first.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")
const BRUSHES := ["Draw", "Smooth", "Inflate", "Pinch", "Grab"]

var host
var _brush: OptionButton
var _radius: SpinBox
var _strength: SpinBox
var _invert: CheckBox
var _overlay: Control
var _stroke := false
var _mouse := Vector2(-1000, -1000)
var _grab_groups: Array = []
var _grab_weights: Array = []


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.lbl(self, "Brush")
	_brush = UI.opt(self, BRUSHES)
	UI.lbl(self, "Radius")
	_radius = UI.spin(self, 0.7, 0.05, 5.0, 0.05)
	UI.lbl(self, "Strength")
	_strength = UI.spin(self, 0.5, 0.02, 1.0, 0.02)
	_invert = UI.check(self, "Subtract (Ctrl)", false)
	UI.btn(self, "Smooth All", _smooth_all)
	_radius.value_changed.connect(_redraw)


func _redraw(_v: float) -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func enter() -> void:
	if _overlay == null:
		_overlay = Control.new()
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_meta("bc_overlay", true)
		_overlay.draw.connect(_on_draw)
	if _overlay.get_parent() == null:
		host.ws_holder().add_child(_overlay)
	host.ws_say("Sculpt Mode: drag on the mesh. Needs many triangles (Add > High-res Sphere).")


func leave() -> void:
	if _overlay != null and _overlay.get_parent() != null:
		_overlay.get_parent().remove_child(_overlay)


func on_select() -> void:
	_stroke = false


func _world_scale(i: int) -> float:
	var s: Vector3 = (host.ws_node(i) as Node3D).global_transform.basis.get_scale()
	return maxf((s.x + s.y + s.z) / 3.0, 0.0001)


func vp_input(event: InputEvent) -> bool:
	var i: int = host.ws_selected()
	var bm: Variant = host.ws_mesh_of(i)
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		if _overlay != null:
			_overlay.queue_redraw()
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		if bm == null:
			if mb.pressed:
				host.ws_say("Sculpt Mode needs a mesh object: pick one in the Outliner.")
			return true
		if mb.pressed:
			_stroke = true
			_begin(i, bm, mb.position)
			_dab(i, bm, mb.position, Vector2.ZERO, mb.ctrl_pressed)
		else:
			_stroke = false
		return true
	if event is InputEventMouseMotion and _stroke and bm != null:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_dab(i, bm, mm.position, mm.relative, mm.ctrl_pressed)
			return true
	return false


func _hit(i: int, bm: Variant, pos: Vector2) -> Dictionary:
	var r: Array = host.ws_ray(i, pos)
	return bm.ray(r[0], r[1])


func _begin(i: int, bm: Variant, pos: Vector2) -> void:
	_grab_groups = []
	_grab_weights = []
	if _brush.selected != 4:
		return
	var hit := _hit(i, bm, pos)
	if hit.is_empty():
		return
	var center: Vector3 = hit["point"]
	var rad := _radius.value / _world_scale(i)
	for g in bm.group_count():
		var d: float = bm.group_pos(g).distance_to(center)
		if d < rad:
			_grab_groups.append(g)
			var q := 1.0 - (d / rad) * (d / rad)
			_grab_weights.append(q * q)


func _dab(i: int, bm: Variant, pos: Vector2, rel: Vector2, ctrl: bool) -> void:
	var kind := _brush.selected
	var sign_k := -1.0 if (_invert.button_pressed != ctrl) else 1.0
	var strength := _strength.value
	if kind == 4:
		if _grab_groups.is_empty():
			return
		var node: Node3D = host.ws_node(i)
		var cam: Camera3D = host.ws_cam()
		var inv := node.global_transform.affine_inverse()
		var dist := cam.global_position.distance_to(node.global_position)
		var wd := (cam.global_transform.basis.x * rel.x - cam.global_transform.basis.y * rel.y) * dist * 0.0018
		var ld: Vector3 = inv.basis * wd
		for k in _grab_groups.size():
			bm.move_group(int(_grab_groups[k]), ld * float(_grab_weights[k]))
		host.ws_commit(i)
		return
	var hit := _hit(i, bm, pos)
	if hit.is_empty():
		return
	var center: Vector3 = hit["point"]
	var rad := _radius.value / _world_scale(i)
	var normals: PackedVector3Array = bm.group_normals()
	var inside: Array = []
	var weights: Array = []
	var area_n := Vector3.ZERO
	for g in bm.group_count():
		var d: float = bm.group_pos(g).distance_to(center)
		if d < rad:
			var q := 1.0 - (d / rad) * (d / rad)
			inside.append(g)
			weights.append(q * q)
			area_n += normals[g] * q * q
	if inside.is_empty():
		return
	area_n = area_n.normalized()
	if kind == 1:
		var targets: Array = []
		for k in inside.size():
			var g2 := int(inside[k])
			var nb: Array = bm.neighbours(g2)
			var avg := Vector3.ZERO
			for n in nb:
				avg += bm.group_pos(int(n))
			if nb.size() > 0:
				avg /= float(nb.size())
			else:
				avg = bm.group_pos(g2)
			targets.append(bm.group_pos(g2).lerp(avg, clampf(strength * float(weights[k]), 0.0, 1.0)))
		for k in inside.size():
			bm.set_group_pos(int(inside[k]), targets[k])
	else:
		var amount := strength * rad * 0.12 * sign_k
		for k in inside.size():
			var g3 := int(inside[k])
			var p: Vector3 = bm.group_pos(g3)
			var w := float(weights[k])
			if kind == 0:
				p += area_n * amount * w
			elif kind == 2:
				p += normals[g3] * amount * w
			elif kind == 3:
				p += (center - p) * clampf(strength * w * 0.25 * -sign_k, -0.9, 0.9)
			bm.set_group_pos(g3, p)
	host.ws_commit(i)


func _smooth_all() -> void:
	var i: int = host.ws_selected()
	var bm: Variant = host.ws_mesh_of(i)
	if bm == null:
		return
	var targets: Array = []
	for g in bm.group_count():
		var nb: Array = bm.neighbours(g)
		var avg := Vector3.ZERO
		for n in nb:
			avg += bm.group_pos(int(n))
		if nb.size() > 0:
			avg /= float(nb.size())
		else:
			avg = bm.group_pos(g)
		targets.append(bm.group_pos(g).lerp(avg, 0.5))
	for g in targets.size():
		bm.set_group_pos(g, targets[g])
	host.ws_commit(i)


func _on_draw() -> void:
	var i: int = host.ws_selected()
	if i < 0 or host.ws_count() == 0:
		return
	var cam: Camera3D = host.ws_cam()
	var holder: Control = host.ws_holder()
	var node: Node3D = host.ws_node(i)
	var dist := maxf(cam.global_position.distance_to(node.global_position), 0.01)
	var px := _radius.value * (holder.size.y * 0.5) / (dist * tan(deg_to_rad(cam.fov) * 0.5))
	_overlay.draw_arc(_mouse, maxf(px, 4.0), 0.0, TAU, 48, Color(1, 1, 1, 0.8), 1.5)
