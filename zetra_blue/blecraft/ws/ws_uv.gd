extends VBoxContainer
## UV Editor (UV Editing tab): shows the selected mesh's UV layout in the 0..1 square. Unwrap with a method,
## then click corners (shift adds, drag a box to select) and drag to move them. Edit Mode is on in the 3D view too.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")
const KINDS := [["Box (cube) project", "box"], ["Planar (top)", "planar"], ["Sphere project", "sphere"], ["Cylinder project", "cylinder"], ["Lightmap pack (no overlap)", "lightmap"]]

var host
var _kind: OptionButton
var _canvas: Control
var _checker: CheckBox
var _sel := {}                      # corner index -> true
var _drag_mode := ""                # "", "move" or "box"
var _drag_start := Vector2.ZERO
var _drag_now := Vector2.ZERO


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := UI.flow(self)
	var names: Array = []
	for k in KINDS:
		names.append(String(k[0]))
	_kind = UI.opt(row, names)
	UI.btn(row, "Unwrap", _unwrap)
	UI.btn(row, "Select All", _select_all)
	UI.btn(row, "Fit to 0-1", _fit)
	UI.btn(row, "Scale -", _scale_down)
	UI.btn(row, "Scale +", _scale_up)
	UI.btn(row, "Flip U", _flip_u)
	UI.btn(row, "Flip V", _flip_v)
	_checker = UI.check(row, "Checker preview", false, _on_checker)
	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(320, 320)
	_canvas.clip_contents = true
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_input)
	_canvas.set_meta("bc_overlay_uv", true)
	add_child(_canvas)


func enter() -> void:
	_sel = {}
	_canvas.queue_redraw()
	host.ws_say("UV Editing: pick an unwrap method and press Unwrap, then move corners here.")


func leave() -> void:
	if _checker.button_pressed:
		_checker.button_pressed = false


func on_select() -> void:
	_sel = {}
	_canvas.queue_redraw()


func on_frame() -> void:
	pass


func _mesh() -> Variant:
	return host.ws_mesh_of(host.ws_selected())


func _area() -> Rect2:
	var side := maxf(minf(_canvas.size.x, _canvas.size.y) - 24.0, 10.0)
	return Rect2((_canvas.size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _to_screen(uv: Vector2) -> Vector2:
	var a := _area()
	return a.position + uv * a.size


func _to_uv(p: Vector2) -> Vector2:
	var a := _area()
	return (p - a.position) / a.size


func _changed() -> void:
	host.ws_commit(host.ws_selected())
	_canvas.queue_redraw()


func _unwrap() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		host.ws_say("Select a mesh object first.")
		return
	bm.unwrap(String(KINDS[_kind.selected][1]))
	_sel = {}
	_changed()
	host.ws_say("Unwrapped (%s)." % String(KINDS[_kind.selected][0]))


func _select_all() -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	_sel = {}
	for c in bm.verts.size():
		_sel[c] = true
	_canvas.queue_redraw()


func _targets(bm: Variant) -> Array:
	if _sel.is_empty():
		var all: Array = []
		for c in bm.verts.size():
			all.append(c)
		return all
	return _sel.keys()


func _transform_uvs(fn: Callable) -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	var list := _targets(bm)
	var center := Vector2.ZERO
	for c in list:
		center += bm.uvs[int(c)]
	center /= float(maxi(list.size(), 1))
	for c in list:
		bm.set_uv(int(c), fn.call(bm.uvs[int(c)], center))
	_changed()


func _scale_up() -> void:
	_transform_uvs(_op_scale_up)


func _scale_down() -> void:
	_transform_uvs(_op_scale_down)


func _flip_u() -> void:
	_transform_uvs(_op_flip_u)


func _flip_v() -> void:
	_transform_uvs(_op_flip_v)


func _op_scale_up(uv: Vector2, center: Vector2) -> Vector2:
	return center + (uv - center) * 1.1


func _op_scale_down(uv: Vector2, center: Vector2) -> Vector2:
	return center + (uv - center) * 0.9


func _op_flip_u(uv: Vector2, center: Vector2) -> Vector2:
	return Vector2(2.0 * center.x - uv.x, uv.y)


func _op_flip_v(uv: Vector2, center: Vector2) -> Vector2:
	return Vector2(uv.x, 2.0 * center.y - uv.y)


func _fit() -> void:
	var bm: Variant = _mesh()
	if bm == null or bm.uvs.is_empty():
		return
	var list := _targets(bm)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in list:
		var uv: Vector2 = bm.uvs[int(c)]
		lo = lo.min(uv)
		hi = hi.max(uv)
	var span := Vector2(maxf(hi.x - lo.x, 0.0001), maxf(hi.y - lo.y, 0.0001))
	var s := minf(1.0 / span.x, 1.0 / span.y)
	for c in list:
		bm.set_uv(int(c), (bm.uvs[int(c)] - lo) * s)
	_changed()


func _on_checker(on: bool) -> void:
	var i: int = host.ws_selected()
	if i < 0 or i >= host.ws_count():
		return
	var o: Dictionary = host.ws_obj(i)
	if String(o["kind"]) != "mesh":
		return
	var mat := o["mat"] as StandardMaterial3D
	if on:
		if not o.has("uv_backup"):
			o["uv_backup"] = mat.albedo_texture
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				var dark := ((x / 32) + (y / 32)) % 2 == 0
				img.set_pixel(x, y, Color(0.25, 0.3, 0.55) if dark else Color(0.9, 0.9, 0.9))
		mat.albedo_texture = ImageTexture.create_from_image(img)
	elif o.has("uv_backup"):
		mat.albedo_texture = o["uv_backup"] as Texture2D
		o.erase("uv_backup")


func _on_input(event: InputEvent) -> void:
	var bm: Variant = _mesh()
	if bm == null:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var hit := _nearest(bm, mb.position)
			if hit >= 0:
				if not _sel.has(hit) and not mb.shift_pressed:
					_sel = {}
				_select_with_twins(bm, hit)
				_drag_mode = "move"
			else:
				if not mb.shift_pressed:
					_sel = {}
				_drag_mode = "box"
			_drag_start = mb.position
			_drag_now = mb.position
		else:
			if _drag_mode == "box":
				_box_select(bm)
			_drag_mode = ""
		_canvas.queue_redraw()
	elif event is InputEventMouseMotion and _drag_mode != "":
		var mm := event as InputEventMouseMotion
		_drag_now = mm.position
		if _drag_mode == "move":
			var d := mm.relative / _area().size
			for c in _sel:
				bm.set_uv(int(c), bm.uvs[int(c)] + d)
			host.ws_commit(host.ws_selected())
		_canvas.queue_redraw()


func _nearest(bm: Variant, pos: Vector2) -> int:
	var best := -1
	var best_d := 9.0
	for c in bm.verts.size():
		var d := _to_screen(bm.uvs[c]).distance_to(pos)
		if d < best_d:
			best_d = d
			best = c
	return best


func _select_with_twins(bm: Variant, c: int) -> void:
	var g: int = bm.group_of(c)
	var uv: Vector2 = bm.uvs[c]
	for k in bm.verts.size():
		if bm.group_of(k) == g and (bm.uvs[k] as Vector2).distance_to(uv) < 0.0001:
			_sel[k] = true


func _box_select(bm: Variant) -> void:
	var r := Rect2(_drag_start, _drag_now - _drag_start).abs()
	for c in bm.verts.size():
		if r.has_point(_to_screen(bm.uvs[c])):
			_sel[c] = true


func _on_draw() -> void:
	var a := _area()
	_canvas.draw_rect(a, Color(0.12, 0.12, 0.14), true)
	for k in range(1, 8):
		var f := float(k) / 8.0
		_canvas.draw_line(a.position + Vector2(a.size.x * f, 0), a.position + Vector2(a.size.x * f, a.size.y), Color(1, 1, 1, 0.06))
		_canvas.draw_line(a.position + Vector2(0, a.size.y * f), a.position + Vector2(a.size.x, a.size.y * f), Color(1, 1, 1, 0.06))
	_canvas.draw_rect(a, Color(1, 1, 1, 0.5), false, 1.5)
	var bm: Variant = _mesh()
	if bm == null:
		_canvas.draw_string(ThemeDB.fallback_font, a.position + Vector2(10, 22), "Select a mesh object", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.7))
		return
	var n: int = bm.tri_count()
	var step := 1 if n <= 3000 else int(ceil(float(n) / 3000.0))
	var t := 0
	while t < n:
		var p0 := _to_screen(bm.uvs[t * 3])
		var p1 := _to_screen(bm.uvs[t * 3 + 1])
		var p2 := _to_screen(bm.uvs[t * 3 + 2])
		var col := Color(0.9, 0.9, 0.9, 0.55)
		_canvas.draw_line(p0, p1, col)
		_canvas.draw_line(p1, p2, col)
		_canvas.draw_line(p2, p0, col)
		t += step
	for c in _sel:
		_canvas.draw_circle(_to_screen(bm.uvs[int(c)]), 3.5, Color(1.0, 0.6, 0.1))
	if _drag_mode == "box":
		var r := Rect2(_drag_start, _drag_now - _drag_start).abs()
		_canvas.draw_rect(r, Color(1, 0.6, 0.1, 0.15), true)
		_canvas.draw_rect(r, Color(1, 0.6, 0.1, 0.8), false, 1.0)
