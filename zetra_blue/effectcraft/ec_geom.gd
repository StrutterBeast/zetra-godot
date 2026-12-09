@tool
extends RefCounted
## Layer transforms and rectangles, shared by the renderer and the viewer.

const Txt := preload("res://addons/zetra_blue/effectcraft/ec_text.gd")
const Shp := preload("res://addons/zetra_blue/effectcraft/ec_shapes.gd")


## The layer's own transform from evaluated properties: position + rotation + scale around the anchor point.
static func local_xf(ev: Dictionary) -> Transform2D:
	var s: Vector2 = (ev["scale"] as Vector2) / 100.0
	var pos: Vector2 = ev["position"]
	var a: Vector2 = ev["anchor"]
	return Transform2D(deg_to_rad(float(ev["rotation"])), s, 0.0, pos).translated_local(-a)


## Layer space -> composition space, including the chain of parents.
static func world_xf(doc, comp: Dictionary, layer: Dictionary, t: float, depth: int = 0) -> Transform2D:
	var xf := local_xf(doc.eval_layer(layer, t))
	var pid := int(layer["parent"])
	if pid != 0 and depth < 32:
		var par: Dictionary = doc.find_layer(comp, pid)
		if not par.is_empty():
			xf = world_xf(doc, comp, par, t, depth + 1) * xf
	return xf


static func layer_active(layer: Dictionary, t: float, solo_mode: bool) -> bool:
	if not bool(layer["visible"]):
		return false
	if solo_mode and not bool(layer["solo"]):
		return false
	return t >= float(layer["in"]) - 0.00001 and t < float(layer["out"]) - 0.00001


static func any_solo(comp: Dictionary) -> bool:
	for l in comp["layers"]:
		if bool(l["solo"]) and String(l["type"]) != "audio":
			return true
	return false


## The layer's own rectangle in layer space (before the layer's transform).
static func layer_rect(doc, layer: Dictionary, ev: Dictionary) -> Rect2:
	match String(layer["type"]):
		"solid":
			return Rect2(0, 0, float(layer["w"]), float(layer["h"]))
		"null":
			return Rect2(0, 0, float(layer["w"]), float(layer["h"]))
		"text":
			return Txt.bounds(layer)
		"shape":
			return Shp.bounds(layer["shape"], ev)
		"comp":
			var c: Dictionary = doc.item(int(layer["source"]))
			if not c.is_empty():
				return Rect2(0, 0, float(c["w"]), float(c["h"]))
		"image":
			var f: Dictionary = doc.item(int(layer["source"]))
			if not f.is_empty():
				var tex: Texture2D = doc.texture_for(String(f["path"]))
				if tex != null:
					return Rect2(Vector2.ZERO, tex.get_size())
	return Rect2()
