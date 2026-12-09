@tool
extends RefCounted
## EffectCraft's document: project items (compositions, folders, footage), layers, animatable properties.
## No UI in here. Everything is plain Dictionaries / Arrays so it can be saved as JSON and snapshotted for undo.
##
## Property:  {"v": value, "k": [ {"t": seconds, "v": value, "e": "lin" | "hold" | "ease" | "ein" | "eout"} ]}
##            "k" empty = not animated (the stopwatch is off). "e" is how the value travels from that key to the next one.
## Layer:     {id, name, type, label, visible, solo, locked, fx, parent, start, in, out, blend, expanded, open,
##             props:{name: property}, effects:[{id, type, enabled, props}], ...type specific fields}
## Layer types: solid, text, shape, null, comp (a nested composition), image, audio.

const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")

const FORMAT := 2

## AE-style label colours: [name, colour]
const LABELS: Array = [
	["None", Color("#7a7a7a")], ["Red", Color("#b3342e")], ["Yellow", Color("#c8a533")], ["Aqua", Color("#5fb0ad")],
	["Pink", Color("#d98fa9")], ["Lavender", Color("#7c7ed1")], ["Peach", Color("#e0a37a")], ["Sea Foam", Color("#7fc2a0")],
	["Blue", Color("#4d7fd6")], ["Green", Color("#4ea563")], ["Purple", Color("#9a5cc4")], ["Orange", Color("#d9812f")],
	["Brown", Color("#8c5a3a")], ["Fuchsia", Color("#c5409a")], ["Cyan", Color("#3fb9d6")], ["Sandstone", Color("#a89570")],
	["Dark Green", Color("#2f6d44")],
]
const DEFAULT_LABEL := {"solid": 1, "text": 1, "null": 1, "shape": 5, "comp": 15, "image": 7, "audio": 9}

const BLEND_IDS: Array[String] = ["normal", "add", "multiply", "subtract"]
const BLEND_NAMES: Array[String] = ["Normal", "Add", "Multiply", "Subtract"]

const SHAPE_KINDS: Array[String] = ["rect", "ellipse", "polygon", "star", "line", "ticks", "path"]
const SHAPE_NAMES := {"rect": "Rectangle", "ellipse": "Ellipse", "polygon": "Polygon", "star": "Star", "line": "Line", "ticks": "Radial Ticks", "path": "Path"}

const TRANSFORM: Array[String] = ["anchor", "position", "scale", "rotation", "opacity"]

## How every animatable property looks in the panels. kind: float, vec2, angle, color
const PMETA := {
	"anchor": {"label": "Anchor Point", "kind": "vec2", "step": 0.1},
	"position": {"label": "Position", "kind": "vec2", "step": 0.1},
	"scale": {"label": "Scale", "kind": "vec2", "step": 0.1, "suffix": "%", "link": true},
	"rotation": {"label": "Rotation", "kind": "angle", "step": 0.1},
	"opacity": {"label": "Opacity", "kind": "float", "step": 0.1, "suffix": "%", "min": 0.0, "max": 100.0},
	"color": {"label": "Color", "kind": "color"},
	"size": {"label": "Size", "kind": "vec2", "step": 0.1, "min": 0.0},
	"roundness": {"label": "Roundness", "kind": "float", "step": 0.1, "min": 0.0, "suffix": " px"},
	"points": {"label": "Points", "kind": "float", "step": 1.0, "min": 3.0, "max": 720.0},
	"inner": {"label": "Inner Radius", "kind": "float", "step": 0.1, "min": 0.0, "max": 100.0, "suffix": "%"},
	"fill": {"label": "Fill Color", "kind": "color"},
	"stroke": {"label": "Stroke Color", "kind": "color"},
	"stroke_w": {"label": "Stroke Width", "kind": "float", "step": 0.1, "min": 0.0, "suffix": " px"},
	"dash": {"label": "Dash", "kind": "float", "step": 0.1, "min": 0.0, "suffix": " px"},
	"gap": {"label": "Gap", "kind": "float", "step": 0.1, "min": 0.0, "suffix": " px"},
	"trim_start": {"label": "Trim Start", "kind": "float", "step": 0.1, "min": 0.0, "max": 100.0, "suffix": "%"},
	"trim_end": {"label": "Trim End", "kind": "float", "step": 0.1, "min": 0.0, "max": 100.0, "suffix": "%"},
	"trim_offset": {"label": "Trim Offset", "kind": "angle", "step": 0.1},
	"level": {"label": "Audio Level", "kind": "float", "step": 0.1, "min": -60.0, "max": 24.0, "suffix": " dB"},
	# text animator
	"start": {"label": "Start", "kind": "float", "step": 0.1, "suffix": "%"},
	"end": {"label": "End", "kind": "float", "step": 0.1, "suffix": "%"},
	"offset": {"label": "Offset", "kind": "float", "step": 0.1, "suffix": "%"},
	"a_position": {"label": "Position", "kind": "vec2", "step": 0.1},
	"a_scale": {"label": "Scale", "kind": "vec2", "step": 0.1, "suffix": "%", "link": true},
	"a_rotation": {"label": "Rotation", "kind": "angle", "step": 0.1},
	"a_opacity": {"label": "Opacity", "kind": "float", "step": 0.1, "suffix": "%"},
	"a_tracking": {"label": "Tracking Amount", "kind": "float", "step": 0.1},
	"a_fill": {"label": "Fill Color", "kind": "color"},
}
const ANIM_PROPS: Array[String] = ["a_position", "a_scale", "a_rotation", "a_opacity", "a_tracking", "a_fill"]
const ANIM_DEFAULTS := {
	"a_position": Vector2(0, 60), "a_scale": Vector2(0, 0), "a_rotation": 45.0, "a_opacity": 0.0, "a_tracking": 40.0, "a_fill": Color(1.0, 0.35, 0.35),
}

var items: Array = []      # project items, in creation order (the panel sorts them)
var next_id := 1
var version := 0           # bumped on every change; caches compare against it
var path := ""             # file this project was saved to ("" = never saved)
var _tex_cache: Dictionary = {}


# --- ids and items -----------------------------------------------------------------------------

func new_id() -> int:
	var i := next_id
	next_id += 1
	return i


func touch() -> void:
	version += 1


func item(id: int) -> Dictionary:
	for it in items:
		if int(it["id"]) == id:
			return it
	return {}


func comps() -> Array:
	var out: Array = []
	for it in items:
		if String(it["type"]) == "comp":
			out.append(it)
	return out


func add_comp(cname: String, w: int, h: int, fps: float, dur: float, bg: Color, parent: int = 0) -> int:
	var c := {"id": new_id(), "type": "comp", "name": cname, "parent": parent, "label": 15, "w": w, "h": h, "fps": fps, "dur": dur,
		"bg": bg, "layers": [], "work_in": 0.0, "work_out": dur, "next_n": 1}
	items.append(c)
	touch()
	return int(c["id"])


func add_folder(fname: String, parent: int = 0) -> int:
	var f := {"id": new_id(), "type": "folder", "name": fname, "parent": parent, "label": 14}
	items.append(f)
	touch()
	return int(f["id"])


func add_footage(file_path: String, parent: int = 0) -> int:
	for it in items:
		if String(it["type"]) == "footage" and String(it["path"]) == file_path:
			return int(it["id"])
	var ext := file_path.get_extension().to_lower()
	var kind := "audio" if ext in ["wav", "ogg", "mp3"] else "image"
	var f := {"id": new_id(), "type": "footage", "name": file_path.get_file(), "parent": parent, "label": 7, "path": file_path, "kind": kind}
	items.append(f)
	touch()
	return int(f["id"])


## Removes an item and everything inside it. Layers that used a removed comp / footage are removed too.
func remove_item(id: int) -> void:
	var gone: Dictionary = {}
	_collect_children(id, gone)
	var kept: Array = []
	for it in items:
		if not gone.has(int(it["id"])):
			kept.append(it)
	items = kept
	for it in items:
		if String(it["type"]) == "comp":
			var layers: Array = it["layers"]
			var left: Array = []
			for l in layers:
				if (String(l["type"]) in ["comp", "image", "audio"]) and gone.has(int(l["source"])):
					continue
				left.append(l)
			it["layers"] = left
	touch()


func _collect_children(id: int, out: Dictionary) -> void:
	out[id] = true
	for it in items:
		if int(it["parent"]) == id and not out.has(int(it["id"])):
			_collect_children(int(it["id"]), out)


func is_inside(id: int, folder: int) -> bool:
	var cur := item(id)
	var guard := 0
	while not cur.is_empty() and guard < 64:
		if int(cur["id"]) == folder:
			return true
		cur = item(int(cur["parent"]))
		guard += 1
	return false


func unique_name(base: String) -> String:
	var names: Dictionary = {}
	for it in items:
		names[String(it["name"])] = true
	if not names.has(base):
		return base
	var n := 2
	while names.has("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


func texture_for(file_path: String) -> Texture2D:
	if _tex_cache.has(file_path):
		return _tex_cache[file_path]
	var tex: Texture2D = null
	var img := Image.load_from_file(file_path)
	if img != null and not img.is_empty():
		tex = ImageTexture.create_from_image(img)
	_tex_cache[file_path] = tex
	return tex


func forget_texture(file_path: String) -> void:
	_tex_cache.erase(file_path)


# --- layers ---------------------------------------------------------------------------------------

func find_layer(comp: Dictionary, layer_id: int) -> Dictionary:
	if comp.is_empty():
		return {}
	for l in comp["layers"]:
		if int(l["id"]) == layer_id:
			return l
	return {}


func layer_index(comp: Dictionary, layer_id: int) -> int:
	var layers: Array = comp["layers"]
	for i in layers.size():
		if int(layers[i]["id"]) == layer_id:
			return i
	return -1


static func P(v) -> Dictionary:
	return {"v": v, "k": []}


func default_name(type: String, comp: Dictionary) -> String:
	var base := {"solid": "Solid", "text": "Text", "shape": "Shape Layer", "null": "Null", "comp": "Comp", "image": "Image", "audio": "Audio"}.get(type, "Layer") as String
	var n: int = int(comp.get("next_n", 1))
	comp["next_n"] = n + 1
	return "%s %d" % [base, n]


## Builds a layer (not yet added to the comp). opts: name, position, color, w, h, text, source, kind, label, start, in, out.
func make_layer(type: String, comp: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var cw := float(comp["w"])
	var ch := float(comp["h"])
	var dur := float(comp["dur"])
	var l := {
		"id": new_id(), "name": String(opts.get("name", default_name(type, comp))), "type": type,
		"label": int(opts.get("label", DEFAULT_LABEL.get(type, 0))),
		"visible": true, "solo": false, "locked": false, "fx": true, "parent": 0,
		"start": float(opts.get("start", 0.0)), "in": float(opts.get("in", 0.0)), "out": float(opts.get("out", dur)),
		"blend": "normal", "expanded": false, "open": {}, "props": {}, "effects": [], "next_fx": 1,
	}
	var pr: Dictionary = l["props"]
	var anchor := Vector2.ZERO
	match type:
		"solid":
			var sz := Vector2(float(opts.get("w", cw)), float(opts.get("h", ch)))
			l["w"] = int(sz.x)
			l["h"] = int(sz.y)
			pr["color"] = P(opts.get("color", Color("#4a6cd4")))
			anchor = sz * 0.5
		"null":
			l["w"] = 100
			l["h"] = 100
			anchor = Vector2(50, 50)
		"comp":
			l["source"] = int(opts.get("source", 0))
			var sc := item(int(l["source"]))
			if not sc.is_empty():
				anchor = Vector2(float(sc["w"]), float(sc["h"])) * 0.5
				l["out"] = float(opts.get("out", minf(dur, float(sc["dur"]) + float(l["start"]))))
		"image":
			l["source"] = int(opts.get("source", 0))
			var fi := item(int(l["source"]))
			if not fi.is_empty():
				var tex := texture_for(String(fi["path"]))
				if tex != null:
					anchor = tex.get_size() * 0.5
		"audio":
			l["source"] = int(opts.get("source", 0))
			pr["level"] = P(0.0)
		"text":
			l["text"] = {"text": String(opts.get("text", "Text")), "font": "Inter", "style": "Regular", "size": 72.0, "tracking": 0.0,
				"leading": 0.0, "justify": "center", "fill_on": true, "fill": Color.WHITE, "stroke_on": false, "stroke": Color.BLACK, "stroke_w": 2.0}
			l["animators"] = []
			l["next_anim"] = 1
		"shape":
			var kind := String(opts.get("kind", "rect"))
			var sh := {"kind": kind, "fill_on": true, "stroke_on": false, "pts": [], "closed": true}
			l["shape"] = sh
			var size := Vector2(200, 200)
			pr["roundness"] = P(0.0)
			pr["points"] = P(5.0)
			pr["inner"] = P(50.0)
			pr["fill"] = P(opts.get("color", Color("#4a8cff")))
			pr["stroke"] = P(Color.WHITE)
			pr["stroke_w"] = P(4.0)
			pr["dash"] = P(0.0)
			pr["gap"] = P(12.0)
			pr["trim_start"] = P(0.0)
			pr["trim_end"] = P(100.0)
			pr["trim_offset"] = P(0.0)
			match kind:
				"line":
					size = Vector2(400, 0)
					sh["fill_on"] = false
					sh["stroke_on"] = true
				"ticks":
					size = Vector2(400, 400)
					pr["points"] = P(60.0)
					pr["inner"] = P(90.0)
					pr["stroke_w"] = P(3.0)
					sh["fill_on"] = false
					sh["stroke_on"] = true
				"path":
					sh["fill_on"] = false
					sh["stroke_on"] = true
					size = Vector2.ZERO
				"polygon":
					pr["points"] = P(6.0)
			if opts.has("size"):
				size = opts["size"]
			pr["size"] = P(size)
			if opts.has("pts"):
				sh["pts"] = opts["pts"]
				sh["closed"] = bool(opts.get("closed", true))
	var pos: Vector2 = opts.get("position", Vector2(cw, ch) * 0.5)
	pr["anchor"] = P(anchor)
	pr["position"] = P(pos)
	pr["scale"] = P(Vector2(100, 100))
	pr["rotation"] = P(0.0)
	pr["opacity"] = P(100.0)
	return l


func add_layer(comp: Dictionary, layer: Dictionary, at: int = 0) -> void:
	var layers: Array = comp["layers"]
	at = clampi(at, 0, layers.size())
	layers.insert(at, layer)
	touch()


func make_effect(layer: Dictionary, type: String) -> Dictionary:
	var reg: Dictionary = Fx.REG[type]
	var e := {"id": int(layer["next_fx"]), "type": type, "enabled": true, "props": {}}
	layer["next_fx"] = int(layer["next_fx"]) + 1
	for p in reg["params"]:
		e["props"][String(p["name"])] = P(p["default"])
	return e


func make_animator(layer: Dictionary, prop_name: String) -> Dictionary:
	var n: int = int(layer["next_anim"])
	layer["next_anim"] = n + 1
	var a := {"id": n, "name": "Animator %d" % n, "props": {"start": P(0.0), "end": P(100.0), "offset": P(0.0)}}
	a["props"][prop_name] = P(ANIM_DEFAULTS[prop_name])
	return a


# --- properties -----------------------------------------------------------------------------------

static func is_animated(p: Dictionary) -> bool:
	return not (p["k"] as Array).is_empty()


static func ease_f(kind: String, f: float) -> float:
	match kind:
		"ease":
			return f * f * (3.0 - 2.0 * f)
		"ein":
			return f * f
		"eout":
			return 1.0 - (1.0 - f) * (1.0 - f)
	return f


static func mix_values(a, b, f: float):
	if (a is float or a is int) and (b is float or b is int):
		return lerpf(float(a), float(b), f)
	if a is Vector2 and b is Vector2:
		return (a as Vector2).lerp(b, f)
	if a is Color and b is Color:
		return (a as Color).lerp(b, f)
	return a


static func value_at(p: Dictionary, t: float):
	var k: Array = p["k"]
	if k.is_empty():
		return p["v"]
	if t <= float(k[0]["t"]):
		return k[0]["v"]
	var last := k.size() - 1
	if t >= float(k[last]["t"]):
		return k[last]["v"]
	for i in last:
		var a: Dictionary = k[i]
		var b: Dictionary = k[i + 1]
		if t >= float(a["t"]) and t <= float(b["t"]):
			var kind := String(a.get("e", "lin"))
			if kind == "hold":
				return a["v"]
			var span := float(b["t"]) - float(a["t"])
			var f := 0.0 if span <= 0.0 else (t - float(a["t"])) / span
			return mix_values(a["v"], b["v"], ease_f(kind, f))
	return k[0]["v"]


## Index of the key at time t (within half a frame), or -1.
static func key_at(p: Dictionary, t: float, fps: float) -> int:
	var k: Array = p["k"]
	for i in k.size():
		if absf(float(k[i]["t"]) - t) < 0.5 / fps:
			return i
	return -1


static func add_key(p: Dictionary, t: float, v, fps: float) -> void:
	var k: Array = p["k"]
	var i := key_at(p, t, fps)
	if i >= 0:
		k[i]["v"] = v
		return
	var e := "lin"
	for j in k.size():
		if float(k[j]["t"]) < t:
			e = String(k[j].get("e", "lin"))
	k.append({"t": t, "v": v, "e": e})
	k.sort_custom(func(a, b) -> bool: return float(a["t"]) < float(b["t"]))


## Sets the value at time t. An animated property gets a key at t (created if missing), like After Effects.
static func set_value(p: Dictionary, t: float, v, fps: float) -> void:
	p["v"] = v
	if is_animated(p):
		add_key(p, t, v, fps)


## The stopwatch: turns animation on (key at t) or off (keys removed, value stays what it is at t).
static func toggle_stopwatch(p: Dictionary, t: float, fps: float) -> void:
	if is_animated(p):
		p["v"] = value_at(p, t)
		p["k"] = []
	else:
		p["k"] = []
		add_key(p, t, p["v"], fps)


## Every property of a layer (transform and content) as {name: property}.
static func layer_props(layer: Dictionary) -> Dictionary:
	return layer["props"]


## Resolves a property path: "position", "fx3.radius", "an2.a_opacity". Returns {} when missing.
static func resolve(layer: Dictionary, path: String) -> Dictionary:
	if path.find(".") < 0:
		return layer["props"].get(path, {})
	var parts := path.split(".")
	var head := parts[0]
	var pname := parts[1]
	if head.begins_with("fx"):
		var id := int(head.substr(2))
		for e in layer["effects"]:
			if int(e["id"]) == id:
				return e["props"].get(pname, {})
	elif head.begins_with("an"):
		var aid := int(head.substr(2))
		for a in layer.get("animators", []):
			if int(a["id"]) == aid:
				return a["props"].get(pname, {})
	return {}


## All property paths that are animated, in display order.
func animated_paths(layer: Dictionary) -> Array:
	var out: Array = []
	for pth in all_paths(layer):
		var p := resolve(layer, String(pth))
		if not p.is_empty() and is_animated(p):
			out.append(pth)
	return out


## Every property path of a layer in the order the timeline shows them: content, animators, effects, transform.
func all_paths(layer: Dictionary) -> Array:
	var out: Array = []
	for n in content_props(layer):
		out.append(n)
	for a in layer.get("animators", []):
		for n in (a["props"] as Dictionary).keys():
			out.append("an%d.%s" % [int(a["id"]), n])
	for e in layer["effects"]:
		for p in Fx.REG[String(e["type"])]["params"]:
			out.append("fx%d.%s" % [int(e["id"]), String(p["name"])])
	for n in TRANSFORM:
		out.append(n)
	if String(layer["type"]) == "audio":
		out.append("level")
	return out


## Names of the content properties of a layer (everything that is not Transform).
func content_props(layer: Dictionary) -> Array:
	match String(layer["type"]):
		"solid":
			return ["color"]
		"shape":
			var sh: Dictionary = layer["shape"]
			var kind := String(sh["kind"])
			var out: Array = []
			if kind != "path" and kind != "line":
				out.append("size")
			elif kind == "line":
				out.append("size")
			if kind == "rect":
				out.append("roundness")
			if kind == "polygon" or kind == "star" or kind == "ticks":
				out.append("points")
			if kind == "star" or kind == "ticks":
				out.append("inner")
			if bool(sh["fill_on"]) and kind != "line" and kind != "ticks":
				out.append("fill")
			if bool(sh["stroke_on"]) or kind == "line" or kind == "ticks":
				out.append_array(["stroke", "stroke_w"])
				if kind == "ticks":
					out.append_array(["trim_start", "trim_end"])
				else:
					out.append_array(["dash", "gap", "trim_start", "trim_end", "trim_offset"])
			return out
	return []


## All values of a layer at time t as {path: value}.
func eval_layer(layer: Dictionary, t: float) -> Dictionary:
	var ev: Dictionary = {}
	var props: Dictionary = layer["props"]
	for n in props.keys():
		ev[n] = value_at(props[n], t)
	return ev


func eval_props(props: Dictionary, t: float) -> Dictionary:
	var ev: Dictionary = {}
	for n in props.keys():
		ev[n] = value_at(props[n], t)
	return ev


# --- time helpers ----------------------------------------------------------------------------------------

static func snap_time(t: float, fps: float) -> float:
	return roundf(t * fps) / fps


static func frame_of(t: float, fps: float) -> int:
	return int(roundf(t * fps))


## h:mm:ss:ff, using the nearest whole frame rate for the frame part (29.97 counts 30 frames a second).
static func timecode(t: float, fps: float) -> String:
	var base := maxi(1, int(roundf(fps)))
	var total := maxi(0, frame_of(t, fps))
	var ff := total % base
	var secs := total / base
	return "%d:%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60, ff]


## Parses "0:00:03:00", "3:00" (seconds:frames), or a plain frame number. Returns -1.0 when it cannot be read.
static func parse_timecode(text: String, fps: float) -> float:
	var s := text.strip_edges()
	if s == "":
		return -1.0
	var base := maxi(1, int(roundf(fps)))
	if s.find(":") < 0 and s.find(";") < 0:
		if s.is_valid_int():
			return float(s.to_int()) / fps
		return -1.0
	var parts := s.replace(";", ":").split(":")
	var nums: Array[int] = []
	for p in parts:
		if not p.strip_edges().is_valid_int():
			return -1.0
		nums.append(p.strip_edges().to_int())
	var weights: Array[int] = [1, base, base * 60, base * 3600]
	var frames := 0
	for i in nums.size():
		var wi := nums.size() - 1 - i
		if wi >= weights.size():
			return -1.0
		frames += nums[i] * weights[wi]
	return float(frames) / fps


# --- saving and loading -------------------------------------------------------------------------------

static func _enc(v):
	if v is Vector2:
		return {"v2": [(v as Vector2).x, (v as Vector2).y]}
	if v is Color:
		return {"c": "#" + (v as Color).to_html(true)}
	if v is Array:
		var a: Array = []
		for x in (v as Array):
			a.append(_enc(x))
		return a
	if v is Dictionary:
		var d: Dictionary = {}
		for k in (v as Dictionary).keys():
			d[String(k)] = _enc(v[k])
		return d
	return v


static func _dec(v):
	if v is Array:
		var a: Array = []
		for x in (v as Array):
			a.append(_dec(x))
		return a
	if v is Dictionary:
		var d: Dictionary = v
		if d.size() == 1 and d.has("v2") and d["v2"] is Array and (d["v2"] as Array).size() == 2:
			return Vector2(float(d["v2"][0]), float(d["v2"][1]))
		if d.size() == 1 and d.has("c"):
			return Color(String(d["c"]))
		var out: Dictionary = {}
		for k in d.keys():
			out[k] = _dec(d[k])
		return out
	return v


func to_dict() -> Dictionary:
	return {"format": FORMAT, "next_id": next_id, "items": _enc(items)}


func to_json() -> String:
	return JSON.stringify(to_dict())


func from_dict(data: Dictionary) -> bool:
	if not data.has("items") or not (data["items"] is Array):
		return false
	items = _dec(data["items"])
	next_id = int(data.get("next_id", 1))
	for it in items:
		next_id = maxi(next_id, int(it["id"]) + 1)
		if String(it["type"]) == "comp":
			if not it.has("work_in"):
				it["work_in"] = 0.0
			if not it.has("work_out"):
				it["work_out"] = float(it["dur"])
			for l in it["layers"]:
				next_id = maxi(next_id, int(l["id"]) + 1)
				_repair_layer(l)
	touch()
	return true


func from_json(text: String) -> bool:
	var d = JSON.parse_string(text)
	if not (d is Dictionary):
		return false
	return from_dict(d)


func _repair_layer(l: Dictionary) -> void:
	for key in ["effects", "open", "props"]:
		if not l.has(key):
			l[key] = [] if key == "effects" else {}
	if not l.has("next_fx"):
		l["next_fx"] = 1
	if String(l["type"]) == "text" and not l.has("animators"):
		l["animators"] = []
		l["next_anim"] = 1
	# Effects that this version does not know are dropped instead of crashing the renderer.
	var ok: Array = []
	for e in l["effects"]:
		if Fx.REG.has(String(e["type"])):
			ok.append(e)
	l["effects"] = ok
	for pname in (l["props"] as Dictionary).keys():
		var p: Dictionary = l["props"][pname]
		if not p.has("k"):
			p["k"] = []


func save_to(file_path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	path = file_path
	return true


func load_from(file_path: String) -> String:
	if not FileAccess.file_exists(file_path):
		return "File not found: %s" % file_path
	var d = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not (d is Dictionary):
		return "%s is not an EffectCraft project." % file_path
	if int(d.get("format", 0)) < 2 or not d.has("items"):
		return "legacy"
	if not from_dict(d):
		return "%s could not be read." % file_path
	path = file_path
	return ""
