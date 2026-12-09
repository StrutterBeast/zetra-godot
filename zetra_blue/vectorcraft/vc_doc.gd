@tool
extends RefCounted
## VectorCraft document model: documents, layers and nodes are plain Dictionaries / Arrays so they
## save as JSON and undo as snapshots.
##
## document: {format, units, artboards, layers, guides, persp, next_id}
## layer:    {id, name, vis, lock, col, items: [node, ...]}  (items run back to front)
## node:     {id, type, name, vis, lock, op, fx, ...} with type one of
##           path, rect, ellipse, text, group, blend, mesh, dim, image
##
## Points live in document space (1 unit = 1 pt). There are no node transforms: moving, scaling or
## rotating bakes the change into the points (see apply_xf).

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")

const FORMAT := 2
const PT_PER := {"pt": 1.0, "px": 1.0, "mm": 2.834645669, "cm": 28.34645669, "in": 72.0}
const UNIT_NAMES := {"pt": "Points", "px": "Pixels", "mm": "Millimeters", "cm": "Centimeters", "in": "Inches"}
const UNIT_ORDER: Array[String] = ["pt", "px", "mm", "cm", "in"]
const LAYER_COLORS: Array[String] = ["#4f80ff", "#ff4f4f", "#4fd16a", "#ffb02e", "#b25cff", "#2ec7d6", "#ff5cc0", "#9aa0a6"]


# --- creation -----------------------------------------------------------------------------------

static func new_id(doc: Dictionary) -> int:
	var id: int = int(doc.get("next_id", 1))
	doc["next_id"] = id + 1
	return id


static func new_doc(w: float = 800.0, h: float = 600.0, units: String = "pt") -> Dictionary:
	var doc := {
		"format": FORMAT, "units": units, "next_id": 1, "w": w, "h": h,
		"artboards": [{"name": "Artboard 1", "x": 0.0, "y": 0.0, "w": w, "h": h}],
		"layers": [], "guides": [], "persp": {}, "swatches": [],
	}
	add_layer(doc, "Layer 1")
	return doc


static func add_layer(doc: Dictionary, name: String, at: int = -1) -> Dictionary:
	var layers: Array = doc["layers"]
	var layer := {"id": new_id(doc), "name": name, "vis": true, "lock": false,
		"col": LAYER_COLORS[layers.size() % LAYER_COLORS.size()], "items": []}
	if at < 0 or at >= layers.size():
		layers.append(layer)
	else:
		layers.insert(at, layer)
	return layer


static func base_node(doc: Dictionary, type: String, name: String = "") -> Dictionary:
	return {"id": new_id(doc), "type": type, "name": name, "vis": true, "lock": false, "op": 1.0, "fx": []}


static func solid(c: Variant) -> Dictionary:
	return {"k": "solid", "c": (M.hexs(c) if c is Color else String(c))}


static func no_fill() -> Dictionary:
	return {"k": "none"}


static func stroke_def(c: Variant, w: float = 1.0) -> Dictionary:
	if c == null or (c is String and String(c) == ""):
		return {"k": "none", "c": "#000000", "w": w, "cap": "butt", "join": "miter", "dash": [], "doff": 0.0}
	return {"k": "solid", "c": (M.hexs(c) if c is Color else String(c)), "w": w, "cap": "butt", "join": "miter", "dash": [], "doff": 0.0}


static func make_path(doc: Dictionary, subs: Array, fill: Dictionary, stroke: Dictionary, name: String = "Path") -> Dictionary:
	var n := base_node(doc, "path", name)
	n["subs"] = subs
	n["fill"] = fill
	n["stroke"] = stroke
	return n


static func make_rect(doc: Dictionary, x: float, y: float, w: float, h: float, fill: Dictionary, stroke: Dictionary, r: float = 0.0) -> Dictionary:
	var n := base_node(doc, "rect", "Rectangle")
	n["x"] = minf(x, x + w)
	n["y"] = minf(y, y + h)
	n["w"] = absf(w)
	n["h"] = absf(h)
	n["r"] = r
	n["fill"] = fill
	n["stroke"] = stroke
	return n


static func make_ellipse(doc: Dictionary, cx: float, cy: float, rx: float, ry: float, fill: Dictionary, stroke: Dictionary) -> Dictionary:
	var n := base_node(doc, "ellipse", "Ellipse")
	n["cx"] = cx
	n["cy"] = cy
	n["rx"] = absf(rx)
	n["ry"] = absf(ry)
	n["fill"] = fill
	n["stroke"] = stroke
	return n


static func make_group(doc: Dictionary, kids: Array, name: String = "Group") -> Dictionary:
	var n := base_node(doc, "group", name)
	n["kids"] = kids
	n["clip"] = false
	return n


static func make_text(doc: Dictionary, x: float, y: float, text: String, size: float, fill: Dictionary) -> Dictionary:
	var n := base_node(doc, "text", "Text")
	n["x"] = x
	n["y"] = y
	n["text"] = text
	n["size"] = size
	n["font"] = "default"
	n["bold"] = false
	n["italic"] = false
	n["align"] = "left"
	n["ang"] = 0.0
	n["fill"] = fill
	n["stroke"] = stroke_def(null, 1.0)
	return n


static func has_style(node: Dictionary) -> bool:
	return node.has("fill") or node.has("stroke")


static func is_container(node: Dictionary) -> bool:
	var t: String = String(node.get("type", ""))
	return t == "group" or t == "blend"


static func kids_of(node: Dictionary) -> Array:
	return node.get("kids", []) as Array


static func nid(node: Dictionary) -> int:
	return int(node.get("id", -1))


static func fx_of(node: Dictionary, type: String) -> Dictionary:
	for f in node.get("fx", []):
		if String(f.get("type", "")) == type:
			return f
	return {}


static func set_fx(node: Dictionary, fx: Dictionary) -> void:
	var list: Array = node.get("fx", [])
	for i in list.size():
		if String(list[i].get("type", "")) == String(fx.get("type", "")):
			list[i] = fx
			node["fx"] = list
			return
	list.append(fx)
	node["fx"] = list


static func remove_fx(node: Dictionary, type: String) -> void:
	var list: Array = node.get("fx", [])
	for i in range(list.size() - 1, -1, -1):
		if String(list[i].get("type", "")) == type:
			list.remove_at(i)


# --- traversal ----------------------------------------------------------------------------------------

## id -> {"node": Dictionary, "arr": Array (the list holding it), "layer": int, "parent": int (-1 = layer)}
static func build_index(doc: Dictionary) -> Dictionary:
	var idx := {}
	var layers: Array = doc["layers"]
	for li in layers.size():
		_index_list((layers[li] as Dictionary)["items"], li, -1, idx)
	return idx


static func _index_list(arr: Array, layer: int, parent: int, idx: Dictionary) -> void:
	for n in arr:
		var node: Dictionary = n
		idx[nid(node)] = {"node": node, "arr": arr, "layer": layer, "parent": parent}
		if node.has("kids"):
			_index_list(node["kids"], layer, nid(node), idx)


static func index_in(arr: Array, id: int) -> int:
	for i in arr.size():
		if nid(arr[i]) == id:
			return i
	return -1


static func walk(arr: Array, fn: Callable) -> void:
	for n in arr:
		fn.call(n)
		if (n as Dictionary).has("kids"):
			walk((n as Dictionary)["kids"], fn)


static func all_nodes(doc: Dictionary) -> Array:
	var out: Array = []
	for layer in doc["layers"]:
		walk((layer as Dictionary)["items"], func(n: Dictionary) -> void: out.append(n))
	return out


static func count_nodes(doc: Dictionary) -> int:
	return all_nodes(doc).size()


static func fresh_ids(doc: Dictionary, node: Dictionary) -> void:
	node["id"] = new_id(doc)
	for k in node.get("kids", []):
		fresh_ids(doc, k)
	if node.has("spine") and node["spine"] is Dictionary:
		fresh_ids(doc, node["spine"])


static func clone(doc: Dictionary, node: Dictionary) -> Dictionary:
	var c: Dictionary = node.duplicate(true)
	fresh_ids(doc, c)
	return c


# --- migration from format 1 ---------------------------------------------------------------------------------

static func migrate(data: Dictionary) -> Dictionary:
	var fmt: int = int(data.get("format", 1))
	if fmt >= 2:
		var d: Dictionary = data.duplicate(true)
		if not d.has("persp"):
			d["persp"] = {}
		if not d.has("guides"):
			d["guides"] = []
		if not d.has("swatches"):
			d["swatches"] = []
		if (d["artboards"] as Array).is_empty():
			d["artboards"] = [{"name": "Artboard 1", "x": 0.0, "y": 0.0, "w": 800.0, "h": 600.0}]
		return d
	var w: float = float(data.get("width", 800))
	var h: float = float(data.get("height", 600))
	var doc: Dictionary = new_doc(w, h, "px")
	var layer: Dictionary = (doc["layers"] as Array)[0]
	for entry in data.get("shapes", []):
		var pts: Array = []
		for q in entry.get("pts", []):
			pts.append(Vector2(float(q[0]), float(q[1])))
		var fill_s: String = String(entry.get("fill", ""))
		var stroke_s: String = String(entry.get("stroke", ""))
		var fill: Dictionary = solid(fill_s) if fill_s != "" else no_fill()
		var stroke: Dictionary = stroke_def(stroke_s if stroke_s != "" else null, float(entry.get("width", 1.0)))
		var t: String = String(entry.get("type", "path"))
		var node: Dictionary = {}
		if t == "rect" and pts.size() >= 2:
			var a: Vector2 = pts[0]
			var b: Vector2 = pts[1]
			node = make_rect(doc, a.x, a.y, b.x - a.x, b.y - a.y, fill, stroke)
		elif t == "ellipse" and pts.size() >= 2:
			var a2: Vector2 = pts[0]
			var b2: Vector2 = pts[1]
			var c: Vector2 = (a2 + b2) * 0.5
			var rr: Vector2 = ((b2 - a2) * 0.5).abs()
			node = make_ellipse(doc, c.x, c.y, rr.x, rr.y, fill, stroke)
		else:
			var closed: bool = bool(entry.get("closed", false))
			node = make_path(doc, [M.sub_from_poly(PackedVector2Array(pts), closed)], fill, stroke, "Line" if t == "line" else "Path")
		(layer["items"] as Array).append(node)
	return doc


# --- transforms -----------------------------------------------------------------------------------------------------

static func _is_axis_scale(xf: Transform2D) -> bool:
	return absf(xf.x.y) < 0.00001 and absf(xf.y.x) < 0.00001


## Bakes a transform into a node and everything under it.
static func apply_xf(node: Dictionary, xf: Transform2D, scale_strokes: bool = false) -> void:
	var t: String = String(node.get("type", ""))
	var sk: float = sqrt(absf(xf.determinant()))
	match t:
		"path":
			var subs: Array = []
			for s in node["subs"]:
				subs.append(M.xform_sub(s, xf))
			node["subs"] = subs
		"rect":
			if _is_axis_scale(xf):
				var a: Vector2 = xf * Vector2(float(node["x"]), float(node["y"]))
				var b: Vector2 = xf * Vector2(float(node["x"]) + float(node["w"]), float(node["y"]) + float(node["h"]))
				node["x"] = minf(a.x, b.x)
				node["y"] = minf(a.y, b.y)
				node["w"] = absf(b.x - a.x)
				node["h"] = absf(b.y - a.y)
				node["r"] = float(node.get("r", 0.0)) * minf(absf(xf.x.x), absf(xf.y.y))
			else:
				to_path(node)
				apply_xf(node, xf, scale_strokes)
				return
		"ellipse":
			if _is_axis_scale(xf):
				var c: Vector2 = xf * Vector2(float(node["cx"]), float(node["cy"]))
				node["cx"] = c.x
				node["cy"] = c.y
				node["rx"] = float(node["rx"]) * absf(xf.x.x)
				node["ry"] = float(node["ry"]) * absf(xf.y.y)
			else:
				to_path(node)
				apply_xf(node, xf, scale_strokes)
				return
		"text":
			var p: Vector2 = xf * Vector2(float(node["x"]), float(node["y"]))
			node["x"] = p.x
			node["y"] = p.y
			node["size"] = float(node["size"]) * sqrt(absf(xf.x.length() * xf.y.length()))
			node["ang"] = float(node.get("ang", 0.0)) + rad_to_deg(xf.get_rotation())
		"image":
			var a3: Vector2 = xf * Vector2(float(node["x"]), float(node["y"]))
			var b3: Vector2 = xf * Vector2(float(node["x"]) + float(node["w"]), float(node["y"]) + float(node["h"]))
			node["x"] = minf(a3.x, b3.x)
			node["y"] = minf(a3.y, b3.y)
			node["w"] = absf(b3.x - a3.x)
			node["h"] = absf(b3.y - a3.y)
		"group", "blend":
			for k in node.get("kids", []):
				apply_xf(k, xf, scale_strokes)
			if node.has("spine") and node["spine"] is Dictionary:
				apply_xf(node["spine"], xf, scale_strokes)
			var rep: Dictionary = node.get("rep", {})
			if not rep.is_empty():
				var rc: Vector2 = xf * Vector2(float(rep.get("cx", 0.0)), float(rep.get("cy", 0.0)))
				rep["cx"] = rc.x
				rep["cy"] = rc.y
				var dv: Vector2 = xf.basis_xform(Vector2(float(rep.get("dx", 0.0)), float(rep.get("dy", 0.0))))
				rep["dx"] = dv.x
				rep["dy"] = dv.y
				rep["r"] = float(rep.get("r", 0.0)) * sk
		"mesh":
			var mp: Array = []
			for q in node["pts"]:
				var np: Vector2 = xf * Vector2(float(q[0]), float(q[1]))
				mp.append([np.x, np.y, q[2]])
			node["pts"] = mp
			var outline: Array = []
			for poly in node.get("outline", []):
				var np2: Array = []
				for q2 in poly:
					var v: Vector2 = xf * Vector2(float(q2[0]), float(q2[1]))
					np2.append([v.x, v.y])
				outline.append(np2)
			node["outline"] = outline
		"dim":
			for key in ["a", "b", "o", "p"]:
				if node.has(key):
					var v2: Vector2 = xf * Vector2(float((node[key] as Array)[0]), float((node[key] as Array)[1]))
					node[key] = [v2.x, v2.y]
	# effects that carry positions
	for f in node.get("fx", []):
		var fx: Dictionary = f
		match String(fx.get("type", "")):
			"envmesh":
				var box: Array = fx.get("box", [0, 0, 1, 1])
				var r: Rect2 = Rect2(float(box[0]), float(box[1]), float(box[2]), float(box[3]))
				var p0: Vector2 = xf * r.position
				var p1: Vector2 = xf * r.end
				var nb := Rect2(p0, Vector2.ZERO).expand(p1)
				fx["box"] = [nb.position.x, nb.position.y, nb.size.x, nb.size.y]
				var disp: Array = []
				for d in fx.get("disp", []):
					var dv2: Vector2 = xf.basis_xform(Vector2(float(d[0]), float(d[1])))
					disp.append([dv2.x, dv2.y])
				fx["disp"] = disp
			"shadow":
				var sv: Vector2 = xf.basis_xform(Vector2(float(fx.get("dx", 0.0)), float(fx.get("dy", 0.0))))
				fx["dx"] = sv.x
				fx["dy"] = sv.y
			"revolve":
				fx["off"] = float(fx.get("off", 0.0)) * absf(xf.x.x)
	if node.has("stroke") and scale_strokes:
		(node["stroke"] as Dictionary)["w"] = float((node["stroke"] as Dictionary).get("w", 1.0)) * sk


## Rectangles and ellipses become plain paths when a point-level edit needs them to.
static func to_path(node: Dictionary) -> void:
	var t: String = String(node.get("type", ""))
	if t == "rect":
		node["subs"] = [M.sub_rect(float(node["x"]), float(node["y"]), float(node["w"]), float(node["h"]), float(node.get("r", 0.0)))]
		for k in ["x", "y", "w", "h", "r"]:
			node.erase(k)
	elif t == "ellipse":
		node["subs"] = [M.sub_ellipse(float(node["cx"]), float(node["cy"]), float(node["rx"]), float(node["ry"]))]
		for k in ["cx", "cy", "rx", "ry"]:
			node.erase(k)
	else:
		return
	node["type"] = "path"
	if String(node.get("name", "")) in ["Rectangle", "Ellipse"]:
		node["name"] = "Path"


# --- gradients -----------------------------------------------------------------------------------------------------------

static func default_stops(c0: String = "#ffffff", c1: String = "#000000") -> Array:
	return [[0.0, c0], [1.0, c1]]


static func make_gradient(kind: String, stops: Array, angle: float = 0.0) -> Dictionary:
	var g := {"k": kind, "stops": stops}
	set_gradient_angle(g, angle)
	if kind == "rad":
		g["g"] = [0.5, 0.5, 1.0, 0.5]
	return g


static func set_gradient_angle(g: Dictionary, deg: float) -> void:
	var a: float = deg_to_rad(deg)
	var d := Vector2(cos(a), sin(a)) * 0.5
	g["ang"] = deg
	g["g"] = [0.5 - d.x, 0.5 - d.y, 0.5 + d.x, 0.5 + d.y]


## First colour of a fill, used for swatches and for objects that cannot show a gradient.
static func fill_color(fill: Dictionary) -> Color:
	var k: String = String(fill.get("k", "none"))
	if k == "solid":
		return M.col(fill.get("c", "#000000"))
	if (k == "lin" or k == "rad") and not (fill.get("stops", []) as Array).is_empty():
		return M.col((fill["stops"] as Array)[0][1])
	return Color(0, 0, 0, 0)


static func fill_color_at(fill: Dictionary, t: float) -> Color:
	var k: String = String(fill.get("k", "none"))
	if k == "solid":
		return M.col(fill.get("c", "#000000"))
	if k == "lin" or k == "rad":
		return M.ramp_color(fill.get("stops", []), t)
	return Color(0, 0, 0, 0)
