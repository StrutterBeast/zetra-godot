extends "res://addons/zetra_blue/blecraft/ws/bc_graph.gd"
## Compositing tab: post-process a picture with nodes (Render Layers = your last render or the live 3D view,
## Image, Brightness/Contrast, Hue/Saturation, Invert, Blur, Mix) and see it in the Viewer on the right.
## Pictures are worked on at up to 480 x 270 pixels so the preview stays quick.

const WORK_W := 480
const WORK_H := 270

var _viewer: TextureRect
var _status: Label
var _auto: CheckBox
var _result: Image


func node_types() -> Dictionary:
	return {
		"render": {"title": "Render Layers", "outputs": [["Image", "image"]], "inputs": []},
		"file": {"title": "Image", "outputs": [["Image", "image"]], "inputs": [["Path", "text", ""]]},
		"bright": {"title": "Brightness / Contrast", "outputs": [["Image", "image"]], "inputs": [
			["Image", "image", null], ["Bright", "float", 0.0], ["Contrast", "float", 0.0]]},
		"hsv": {"title": "Hue / Saturation / Value", "outputs": [["Image", "image"]], "inputs": [
			["Image", "image", null], ["Hue", "float", 0.0], ["Saturation", "float", 1.0], ["Value", "float", 1.0]]},
		"invert": {"title": "Invert Color", "outputs": [["Image", "image"]], "inputs": [["Image", "image", null], ["Fac", "float", 1.0]]},
		"blur": {"title": "Blur", "outputs": [["Image", "image"]], "inputs": [["Image", "image", null], ["Size", "int", 6]]},
		"mix": {"title": "Mix", "outputs": [["Image", "image"]], "inputs": [
			["Blend", "enum:Mix,Multiply,Add,Screen", "Mix"], ["Fac", "float", 0.5], ["A", "image", null], ["B", "image", null]]},
		"composite": {"title": "Composite", "outputs": [], "inputs": [["Image", "image", null]]},
		"viewer": {"title": "Viewer", "outputs": [], "inputs": [["Image", "image", null]]},
	}


func palette() -> Array:
	return [["Render Layers", "render"], ["Image", "file"], ["Brightness / Contrast", "bright"], ["Hue / Saturation / Value", "hsv"],
			["Invert Color", "invert"], ["Blur", "blur"], ["Mix", "mix"], ["Composite", "composite"], ["Viewer", "viewer"]]


func build_toolbar(bar: HFlowContainer) -> void:
	_auto = UI.check(bar, "Auto update", true)
	UI.btn(bar, "Update", _update)
	UI.btn(bar, "Save PNG", _save)
	UI.btn(bar, "Reset Nodes", _default_graph)


func setup() -> void:
	super.setup()
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remove_child(graph)
	graph.custom_minimum_size = Vector2(420, 260)
	split.add_child(graph)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(340, 0)
	split.add_child(right)
	_status = UI.lbl(right, "Viewer")
	_viewer = TextureRect.new()
	_viewer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_viewer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewer.custom_minimum_size = Vector2(320, 180)
	right.add_child(_viewer)
	add_child(split)
	_default_graph()


func enter() -> void:
	host.ws_say("Compositing: Render Layers uses your last render (Rendering tab) or the live 3D view. Connect nodes to Composite.")
	_update()


func _default_graph() -> void:
	clear_graph()
	var r := add_node("render", Vector2(30, 40))
	var b := add_node("bright", Vector2(240, 40))
	var c := add_node("composite", Vector2(500, 40))
	graph.connect_node(r, 0, b, 0)
	graph.connect_node(b, 0, c, 0)
	sync_widgets()
	if is_inside_tree():
		_update()


func graph_changed() -> void:
	if _auto != null and _auto.button_pressed:
		_update()


func _update() -> void:
	var end_id := find_type("composite")
	if end_id == "":
		end_id = find_type("viewer")
	if end_id == "":
		_status.text = "Add a Composite or Viewer node."
		return
	var v: Variant = eval_input(end_id, "Image")
	if v is Image:
		_result = v as Image
		_viewer.texture = ImageTexture.create_from_image(_result)
		_status.text = "Viewer %d x %d" % [_result.get_width(), _result.get_height()]
	else:
		_result = null
		_viewer.texture = null
		_status.text = "Nothing connected to the end node."


func _save() -> void:
	if _result == null:
		host.ws_say("Nothing to save yet.")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://blecraft_renders"))
	var path := "res://blecraft_renders/composite.png"
	if _result.save_png(ProjectSettings.globalize_path(path)) == OK:
		EditorInterface.get_resource_filesystem().scan()
		host.ws_say("Saved %s" % path)
	else:
		host.ws_say("Could not save the PNG.")


# --- evaluating ---------------------------------------------------------------------------------------

func eval_output(id: String, _out_name: String) -> Variant:
	var rec: Dictionary = nodes.get(id, {})
	if rec.is_empty():
		return null
	var t := String(rec["type"])
	if t == "render":
		return _source()
	if t == "file":
		return _from_file(String(widget_value(id, "Path")))
	if t == "mix":
		var a: Variant = eval_input(id, "A")
		var b: Variant = eval_input(id, "B")
		if not (a is Image) or not (b is Image):
			return a if a is Image else b
		return _mix(a as Image, b as Image, float(eval_input(id, "Fac")), String(widget_value(id, "Blend")))
	var src: Variant = eval_input(id, "Image")
	if not (src is Image):
		return null
	var img: Image = (src as Image).duplicate()
	if t == "bright":
		_bright(img, float(eval_input(id, "Bright")), float(eval_input(id, "Contrast")))
	elif t == "hsv":
		_hsv(img, float(eval_input(id, "Hue")), float(eval_input(id, "Saturation")), float(eval_input(id, "Value")))
	elif t == "invert":
		_invert(img, float(eval_input(id, "Fac")))
	elif t == "blur":
		var k := maxi(1, int(eval_input(id, "Size")))
		var sz := img.get_size()
		img.resize(maxi(2, sz.x / k), maxi(2, sz.y / k), Image.INTERPOLATE_BILINEAR)
		img.resize(sz.x, sz.y, Image.INTERPOLATE_BILINEAR)
	return img


func _fit(img: Image) -> Image:
	var out: Image = img.duplicate()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	out.resize(WORK_W, WORK_H, Image.INTERPOLATE_BILINEAR)
	return out


func _source() -> Variant:
	var render_panel: Control = host.ws_panel("ws_rendering")
	if render_panel != null and render_panel.has_method("result_image"):
		var r: Variant = render_panel.call("result_image")
		if r is Image:
			return _fit(r as Image)
	var tex: ViewportTexture = host.ws_vp().get_texture()
	if tex == null:
		return null
	return _fit(tex.get_image())


func _from_file(path: String) -> Variant:
	if path.strip_edges() == "" or not ResourceLoader.exists(path):
		return null
	var res: Variant = load(path)
	if res is Texture2D:
		return _fit((res as Texture2D).get_image())
	return null


func _bright(img: Image, bright: float, contrast: float) -> void:
	var d: PackedByteArray = img.get_data()
	var k := 1.0 + contrast
	var i := 0
	var n := d.size()
	while i < n:
		for c in 3:
			var v := float(d[i + c]) / 255.0
			v = (v - 0.5) * k + 0.5 + bright
			d[i + c] = int(clampf(v, 0.0, 1.0) * 255.0)
		i += 4
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)


func _hsv(img: Image, hue: float, sat: float, val: float) -> void:
	var d: PackedByteArray = img.get_data()
	var i := 0
	var n := d.size()
	while i < n:
		var c := Color(float(d[i]) / 255.0, float(d[i + 1]) / 255.0, float(d[i + 2]) / 255.0)
		var h := fposmod(c.h + hue, 1.0)
		var o := Color.from_hsv(h, clampf(c.s * sat, 0.0, 1.0), clampf(c.v * val, 0.0, 1.0))
		d[i] = int(o.r * 255.0)
		d[i + 1] = int(o.g * 255.0)
		d[i + 2] = int(o.b * 255.0)
		i += 4
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)


func _invert(img: Image, fac: float) -> void:
	var d: PackedByteArray = img.get_data()
	var f := clampf(fac, 0.0, 1.0)
	var i := 0
	var n := d.size()
	while i < n:
		for c in 3:
			var v := float(d[i + c]) / 255.0
			d[i + c] = int(lerpf(v, 1.0 - v, f) * 255.0)
		i += 4
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)


func _mix(a: Image, b: Image, fac: float, blend: String) -> Image:
	var out: Image = a.duplicate()
	var pb: Image = b.duplicate()
	if pb.get_size() != out.get_size():
		pb.resize(out.get_width(), out.get_height(), Image.INTERPOLATE_BILINEAR)
	var da: PackedByteArray = out.get_data()
	var db: PackedByteArray = pb.get_data()
	var f := clampf(fac, 0.0, 1.0)
	var i := 0
	var n := mini(da.size(), db.size())
	while i < n:
		for c in 3:
			var x := float(da[i + c]) / 255.0
			var y := float(db[i + c]) / 255.0
			var r := y
			if blend == "Multiply":
				r = x * y
			elif blend == "Add":
				r = x + y
			elif blend == "Screen":
				r = 1.0 - (1.0 - x) * (1.0 - y)
			da[i + c] = int(clampf(lerpf(x, r, f), 0.0, 1.0) * 255.0)
		i += 4
	out.set_data(out.get_width(), out.get_height(), false, Image.FORMAT_RGBA8, da)
	return out
