extends HFlowContainer
## Texture Paint (Texture Paint tab): paint on the selected mesh with a round brush. The picture is shown on the
## mesh through its UVs (unwrap it in UV Editing first if it is not set up). Save writes a PNG.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")

var host
var _tool: OptionButton
var _color: ColorPickerButton
var _radius: SpinBox
var _strength: SpinBox
var _size: OptionButton
var _stroke := false
var _last_px := Vector2(-1, -1)


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.lbl(self, "Tool")
	_tool = UI.opt(self, ["Draw", "Erase", "Soften", "Fill"])
	_color = UI.color(self, Color(0.9, 0.25, 0.2))
	UI.lbl(self, "Radius")
	_radius = UI.spin(self, 16.0, 1.0, 200.0, 1.0)
	UI.lbl(self, "Strength")
	_strength = UI.spin(self, 0.8, 0.05, 1.0, 0.05)
	UI.lbl(self, "Image")
	_size = UI.opt(self, ["256", "512", "1024"])
	_size.select(1)
	UI.btn(self, "New Image", _new_image)
	UI.btn(self, "Save PNG", _save_png)


func enter() -> void:
	host.ws_say("Texture Paint: drag on the mesh to paint. The mesh needs UVs (UV Editing tab).")
	_ensure(host.ws_selected())


func leave() -> void:
	_stroke = false


func on_select() -> void:
	_stroke = false
	_ensure(host.ws_selected())


func _paint_data(i: int) -> Dictionary:
	if i < 0 or i >= host.ws_count():
		return {}
	var o: Dictionary = host.ws_obj(i)
	if String(o["kind"]) != "mesh":
		return {}
	if not o.has("paint"):
		return {}
	return o["paint"]


func _ensure(i: int) -> Dictionary:
	if i < 0 or i >= host.ws_count():
		return {}
	var o: Dictionary = host.ws_obj(i)
	if String(o["kind"]) != "mesh":
		return {}
	if not o.has("paint"):
		_make_image(o, int(_size.get_item_text(_size.selected)))
	return o["paint"]


func _make_image(o: Dictionary, px: int) -> void:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.85, 0.85, 0.85, 1.0))
	var tex := ImageTexture.create_from_image(img)
	o["paint"] = {"img": img, "tex": tex}
	var mat := o["mat"] as StandardMaterial3D
	mat.albedo_texture = tex


func _new_image() -> void:
	var i: int = host.ws_selected()
	if i < 0 or String(host.ws_obj(i)["kind"]) != "mesh":
		host.ws_say("Select a mesh object first.")
		return
	_make_image(host.ws_obj(i), int(_size.get_item_text(_size.selected)))
	_refresh_view()
	host.ws_say("New image.")


func _save_png() -> void:
	var i: int = host.ws_selected()
	var pd := _paint_data(i)
	if pd.is_empty():
		host.ws_say("Nothing painted yet.")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://blecraft_textures"))
	var obj_name := String(host.ws_obj(i)["name"]).to_snake_case()
	var path := "res://blecraft_textures/%s.png" % obj_name
	var err := (pd["img"] as Image).save_png(ProjectSettings.globalize_path(path))
	if err == OK:
		EditorInterface.get_resource_filesystem().scan()
		host.ws_say("Saved %s" % path)
	else:
		host.ws_say("Could not save the PNG (error %d)." % err)


func _refresh_view() -> void:
	var view: Control = host.ws_panel("ws_paintview")
	if view != null and view.has_method("refresh"):
		view.call("refresh")


func vp_input(event: InputEvent) -> bool:
	var i: int = host.ws_selected()
	var bm: Variant = host.ws_mesh_of(i)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		if bm == null:
			if mb.pressed:
				host.ws_say("Texture Paint needs a mesh object: pick one in the Outliner.")
			return true
		_stroke = mb.pressed
		_last_px = Vector2(-1, -1)
		if mb.pressed:
			_paint_at_mouse(i, bm, mb.position)
		return true
	if event is InputEventMouseMotion and _stroke and bm != null:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_paint_at_mouse(i, bm, mm.position)
			return true
	return false


func _paint_at_mouse(i: int, bm: Variant, pos: Vector2) -> void:
	var r: Array = host.ws_ray(i, pos)
	var hit: Dictionary = bm.ray(r[0], r[1])
	if hit.is_empty():
		_last_px = Vector2(-1, -1)
		return
	var uv: Vector2 = bm.uv_at(int(hit["tri"]), hit["point"])
	paint_uv(uv)


## Paints at a UV position (0..1) on the selected object's image. Used by the 3D view and the image view.
func paint_uv(uv: Vector2) -> void:
	var i: int = host.ws_selected()
	var pd := _ensure(i)
	if pd.is_empty():
		return
	var img := pd["img"] as Image
	var w := img.get_width()
	var h := img.get_height()
	var p := Vector2(uv.x * w, uv.y * h)
	var tname := _tool.selected
	if tname == 3:
		img.fill(_color.color)
	else:
		var spacing := maxf(1.0, _radius.value * 0.3)
		if _last_px.x >= 0.0 and _last_px.distance_to(p) > spacing and _last_px.distance_to(p) < w * 0.25:
			var steps := int(_last_px.distance_to(p) / spacing)
			for s in steps:
				_stamp(img, _last_px.lerp(p, float(s + 1) / float(steps + 1)), tname)
		_stamp(img, p, tname)
	_last_px = p
	(pd["tex"] as ImageTexture).update(img)
	_refresh_view()


func _stamp(img: Image, center: Vector2, tname: int) -> void:
	var rad := _radius.value
	var w := img.get_width()
	var h := img.get_height()
	var x0 := maxi(0, int(center.x - rad))
	var x1 := mini(w - 1, int(center.x + rad))
	var y0 := maxi(0, int(center.y - rad))
	var y1 := mini(h - 1, int(center.y + rad))
	var col := _color.color
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x, y).distance_to(center)
			if d > rad:
				continue
			var q := 1.0 - d / rad
			var a := clampf(_strength.value * q * q * 1.6, 0.0, 1.0)
			var old := img.get_pixel(x, y)
			var out := old
			if tname == 0:
				out = old.lerp(col, a)
			elif tname == 1:
				out = old.lerp(Color(0.85, 0.85, 0.85, 1.0), a)
			elif tname == 2:
				var sum := Color(0, 0, 0, 0)
				for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var o: Vector2i = off
					sum += img.get_pixel(clampi(x + o.x, 0, w - 1), clampi(y + o.y, 0, h - 1))
				out = old.lerp(sum / 4.0, a)
			img.set_pixel(x, y, out)
