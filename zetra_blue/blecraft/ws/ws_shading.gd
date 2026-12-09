extends "res://addons/zetra_blue/blecraft/ws/bc_graph.gd"
## Shading tab: a node editor for the selected object's material (like Blender's Shader Editor, with a
## small set of nodes). The result is built into a Godot StandardMaterial3D and shown in the 3D view.

var _cur_obj: Dictionary = {}
var _have_obj := false


func node_types() -> Dictionary:
	return {
		"output": {"title": "Material Output", "inputs": [["Surface", "color", null]], "outputs": []},
		"principled": {"title": "Principled BSDF", "outputs": [["BSDF", "color"]], "inputs": [
			["Base Color", "color", "#cccccc"], ["Metallic", "float", 0.0], ["Roughness", "float", 0.5],
			["Emission", "color", "#000000"], ["Emission Strength", "float", 1.0], ["Alpha", "float", 1.0]]},
		"rgb": {"title": "RGB", "outputs": [["Color", "color"]], "inputs": [["Color", "color", "#e0603a"]]},
		"value": {"title": "Value", "outputs": [["Value", "float"]], "inputs": [["Value", "float", 0.5]]},
		"checker": {"title": "Checker Texture", "outputs": [["Color", "color"]], "inputs": [
			["Color1", "color", "#f0f0f0"], ["Color2", "color", "#303040"], ["Scale", "float", 8.0]]},
		"noise": {"title": "Noise Texture", "outputs": [["Color", "color"]], "inputs": [["Scale", "float", 6.0], ["Seed", "int", 1]]},
		"image": {"title": "Image Texture", "outputs": [["Color", "color"]], "inputs": [["Path", "text", ""]]},
		"mix": {"title": "Mix", "outputs": [["Result", "color"]], "inputs": [
			["Fac", "float", 0.5], ["A", "color", "#ffffff"], ["B", "color", "#000000"]]},
	}


func palette() -> Array:
	return [["Principled BSDF", "principled"], ["RGB", "rgb"], ["Value", "value"], ["Checker Texture", "checker"],
			["Noise Texture", "noise"], ["Image Texture", "image"], ["Mix", "mix"], ["Material Output", "output"]]


func build_toolbar(bar: HFlowContainer) -> void:
	UI.btn(bar, "Reset Material", _reset)
	UI.lbl(bar, "Shows on the selected object in the 3D view.")


func enter() -> void:
	_load_for_selected()
	host.ws_say("Shading: connect nodes into Material Output. Colours, Value, Checker, Noise and Image textures, Mix.")


func leave() -> void:
	_store()


func on_select() -> void:
	_store()
	_load_for_selected()


func _store() -> void:
	if _have_obj and not nodes.is_empty():
		_cur_obj["shade"] = to_data()


func _load_for_selected() -> void:
	var i: int = host.ws_selected()
	_have_obj = false
	if i < 0 or i >= host.ws_count() or String(host.ws_obj(i)["kind"]) != "mesh":
		clear_graph()
		return
	_cur_obj = host.ws_obj(i)
	_have_obj = true
	if _cur_obj.has("shade"):
		from_data(_cur_obj["shade"])
	else:
		_default_graph()


func _default_graph() -> void:
	clear_graph()
	var p := add_node("principled", Vector2(40, 30))
	var o := add_node("output", Vector2(330, 30))
	graph.connect_node(p, 0, o, 0)
	sync_widgets()


func _reset() -> void:
	if not _have_obj:
		return
	_default_graph()
	graph_changed()


func graph_changed() -> void:
	if not _have_obj:
		return
	var out_id := find_type("output")
	var mat := _cur_obj["mat"] as StandardMaterial3D
	if out_id == "":
		return
	var d: Variant = eval_input(out_id, "Surface")
	if not (d is Dictionary):
		return
	var sd: Dictionary = d
	var base: Variant = sd["base"]
	var alpha := clampf(float(sd["alpha"]), 0.0, 1.0)
	if base is Image:
		mat.albedo_texture = ImageTexture.create_from_image(base as Image)
		mat.albedo_color = Color(1, 1, 1, alpha)
	else:
		mat.albedo_texture = null
		var bc: Color = base as Color if base is Color else Color.WHITE
		mat.albedo_color = Color(bc.r, bc.g, bc.b, alpha)
	mat.metallic = clampf(float(sd["metallic"]), 0.0, 1.0)
	mat.roughness = clampf(float(sd["roughness"]), 0.0, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
	var em: Variant = sd["emission"]
	var strength := float(sd["strength"])
	if em is Color and (em as Color).get_luminance() > 0.001 and strength > 0.0:
		mat.emission_enabled = true
		mat.emission = em as Color
		mat.emission_energy_multiplier = strength
	else:
		mat.emission_enabled = false
	_store()


func eval_output(id: String, _out_name: String) -> Variant:
	var rec: Dictionary = nodes.get(id, {})
	if rec.is_empty():
		return null
	var t := String(rec["type"])
	if t == "principled":
		return {"base": _color_or_image(eval_input(id, "Base Color")), "metallic": _num(eval_input(id, "Metallic")),
				"roughness": _num(eval_input(id, "Roughness")), "emission": _color_or_image(eval_input(id, "Emission")),
				"strength": _num(eval_input(id, "Emission Strength")), "alpha": _num(eval_input(id, "Alpha"))}
	if t == "rgb":
		return widget_value(id, "Color")
	if t == "value":
		return widget_value(id, "Value")
	if t == "checker":
		return _checker(_as_color(eval_input(id, "Color1")), _as_color(eval_input(id, "Color2")), int(_num(eval_input(id, "Scale"))))
	if t == "noise":
		return _noise(_num(eval_input(id, "Scale")), int(_num(eval_input(id, "Seed"))))
	if t == "image":
		return _load_image(String(widget_value(id, "Path")))
	if t == "mix":
		return _mix(_num(eval_input(id, "Fac")), eval_input(id, "A"), eval_input(id, "B"))
	return null


func _num(v: Variant) -> float:
	if v is float or v is int:
		return float(v)
	if v is Color:
		return (v as Color).get_luminance()
	return 0.0


func _as_color(v: Variant) -> Color:
	if v is Color:
		return v as Color
	if v is float or v is int:
		return Color(float(v), float(v), float(v))
	if v is Image:
		return (v as Image).get_pixel(0, 0)
	return Color.WHITE


func _color_or_image(v: Variant) -> Variant:
	if v is Image or v is Color:
		return v
	return _as_color(v)


func _checker(a: Color, b: Color, scale_count: int) -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var cell := maxi(1, 256 / maxi(scale_count, 1))
	for y in 256:
		for x in 256:
			img.set_pixel(x, y, a if ((x / cell) + (y / cell)) % 2 == 0 else b)
	return img


func _noise(scale_value: float, seed_value: int) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = maxf(scale_value, 0.01) / 256.0
	var img: Image = n.get_image(256, 256)
	img.convert(Image.FORMAT_RGBA8)
	return img


func _load_image(path: String) -> Variant:
	if path.strip_edges() == "" or not ResourceLoader.exists(path):
		return Color(1, 0, 1)
	var res: Variant = load(path)
	if res is Texture2D:
		var img: Image = (res as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		return img
	return Color(1, 0, 1)


func _to_image(v: Variant, size_px: Vector2i) -> Image:
	if v is Image:
		var img: Image = (v as Image).duplicate()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_size() != size_px:
			img.resize(size_px.x, size_px.y)
		return img
	var out := Image.create(size_px.x, size_px.y, false, Image.FORMAT_RGBA8)
	out.fill(_as_color(v))
	return out


func _mix(fac: float, a: Variant, b: Variant) -> Variant:
	fac = clampf(fac, 0.0, 1.0)
	if not (a is Image) and not (b is Image):
		return _as_color(a).lerp(_as_color(b), fac)
	var sz := Vector2i(256, 256)
	if a is Image:
		sz = (a as Image).get_size()
	var ia := _to_image(a, sz)
	var ib := _to_image(b, sz)
	for y in sz.y:
		for x in sz.x:
			ia.set_pixel(x, y, ia.get_pixel(x, y).lerp(ib.get_pixel(x, y), fac))
	return ia
