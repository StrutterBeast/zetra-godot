@tool
extends RefCounted
## Layer styles for PhotoCraft: Drop Shadow, Outer Glow, Stroke (outside) and Color Overlay. They are
## drawn from the layer's alpha when the layer is shown, exported or merged; the layer's pixels are
## not changed.

const Filters := preload("res://addons/zetra_blue/photocraft/photocraft_filters.gd")

## effect key, title, fields: [key, label, type, min, max, default, step]  (colour: [key, label, "color", default])
const SCHEMA := [
	["drop_shadow", "Drop Shadow", [
		["color", "Color", "color", Color(0, 0, 0)],
		["opacity", "Opacity (%)", "num", 0, 100, 75, 1],
		["dx", "Offset X (px)", "num", -300, 300, 6, 1],
		["dy", "Offset Y (px)", "num", -300, 300, 6, 1],
		["blur", "Blur (px)", "num", 0, 100, 6, 0.5],
	]],
	["outer_glow", "Outer Glow", [
		["color", "Color", "color", Color(1.0, 0.95, 0.55)],
		["opacity", "Opacity (%)", "num", 0, 100, 75, 1],
		["size", "Size (px)", "num", 1, 100, 8, 0.5],
		["spread", "Spread (%)", "num", 0, 100, 20, 1],
	]],
	["stroke", "Stroke (outside)", [
		["color", "Color", "color", Color(0, 0, 0)],
		["opacity", "Opacity (%)", "num", 0, 100, 100, 1],
		["size", "Size (px)", "num", 1, 100, 3, 1],
	]],
	["overlay", "Color Overlay", [
		["color", "Color", "color", Color(1.0, 0.2, 0.2)],
		["opacity", "Opacity (%)", "num", 0, 100, 100, 1],
	]],
]


static func defaults(effect: String) -> Dictionary:
	for e in SCHEMA:
		if String(e[0]) == effect:
			var d := {"enabled": false}
			for f in e[2]:
				d[String(f[0])] = f[3] if String(f[2]) == "color" else f[5]
			return d
	return {}


static func is_on(styles: Dictionary, effect: String) -> bool:
	return styles.has(effect) and bool((styles[effect] as Dictionary).get("enabled", false))


static func active(styles: Dictionary) -> bool:
	for e in SCHEMA:
		if is_on(styles, String(e[0])):
			return true
	return false


# --- project file -------------------------------------------------------------------------------

static func to_json(styles: Dictionary) -> Dictionary:
	var out := {}
	for e in SCHEMA:
		var k := String(e[0])
		if not styles.has(k):
			continue
		var d := {}
		for key in (styles[k] as Dictionary):
			var v = (styles[k] as Dictionary)[key]
			d[key] = v.to_html(false) if v is Color else v
		out[k] = d
	return out


static func from_json(data) -> Dictionary:
	var out := {}
	if not (data is Dictionary):
		return out
	for e in SCHEMA:
		var k := String(e[0])
		if not (data.get(k) is Dictionary):
			continue
		var d := defaults(k)
		for key in d:
			if (data[k] as Dictionary).has(key):
				var v = (data[k] as Dictionary)[key]
				d[key] = Color(String(v)) if d[key] is Color else (bool(v) if key == "enabled" else float(v))
		out[k] = d
	return out


# --- drawing ------------------------------------------------------------------------------------

## Colour `c` with alpha `plane * op` as an image, laid under the layer.
static func _put(result: Image, plane: PackedFloat32Array, w: int, h: int, c: Color, op: float) -> void:
	var bytes := PackedByteArray()
	bytes.resize(w * h * 4)
	var r := int(roundf(c.r * 255.0))
	var g := int(roundf(c.g * 255.0))
	var b := int(roundf(c.b * 255.0))
	for i in w * h:
		var a := clampf(plane[i] * op, 0.0, 1.0)
		if a <= 0.0:
			continue
		bytes[i * 4] = r
		bytes[i * 4 + 1] = g
		bytes[i * 4 + 2] = b
		bytes[i * 4 + 3] = int(roundf(a * 255.0))
	var layer := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	result.blend_rect(layer, Rect2i(0, 0, w, h), Vector2i.ZERO)


## Distance (px, 8-neighbour chamfer) from each pixel to the nearest pixel with alpha >= 0.5.
static func _distance(alpha: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(w * h)
	for i in w * h:
		d[i] = 0.0 if alpha[i] >= 0.5 else 1.0e9
	var diag := 1.4142
	for y in h:
		for x in w:
			var i := y * w + x
			var v := d[i]
			if x > 0:
				v = minf(v, d[i - 1] + 1.0)
			if y > 0:
				v = minf(v, d[i - w] + 1.0)
				if x > 0:
					v = minf(v, d[i - w - 1] + diag)
				if x + 1 < w:
					v = minf(v, d[i - w + 1] + diag)
			d[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := d[i]
			if x + 1 < w:
				v = minf(v, d[i + 1] + 1.0)
			if y + 1 < h:
				v = minf(v, d[i + w] + 1.0)
				if x + 1 < w:
					v = minf(v, d[i + w + 1] + diag)
				if x > 0:
					v = minf(v, d[i + w - 1] + diag)
			d[i] = v
	return d


## The layer with its styles drawn in.
static func render(img: Image, styles: Dictionary) -> Image:
	var src := img
	if src.get_format() != Image.FORMAT_RGBA8:
		src = img.duplicate()
		src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	var data := src.get_data()
	var alpha := PackedFloat32Array()
	alpha.resize(w * h)
	for i in w * h:
		alpha[i] = data[i * 4 + 3] / 255.0
	var result := Image.create(w, h, false, Image.FORMAT_RGBA8)

	if is_on(styles, "drop_shadow"):
		var s: Dictionary = styles["drop_shadow"]
		var dx := int(s.get("dx", 6))
		var dy := int(s.get("dy", 6))
		var shifted := PackedFloat32Array()
		shifted.resize(w * h)
		for y in h:
			var sy := y - dy
			if sy < 0 or sy >= h:
				continue
			for x in w:
				var sx := x - dx
				if sx >= 0 and sx < w:
					shifted[y * w + x] = alpha[sy * w + sx]
		var blur := float(s.get("blur", 6.0))
		if blur > 0.05:
			shifted = Filters._blur_plane(shifted, w, h, blur * 0.5)
		_put(result, shifted, w, h, s.get("color", Color.BLACK), float(s.get("opacity", 75)) / 100.0)

	if is_on(styles, "outer_glow"):
		var g: Dictionary = styles["outer_glow"]
		var glow := Filters._blur_plane(alpha.duplicate(), w, h, maxf(0.3, float(g.get("size", 8.0)) * 0.5))
		var boost := 1.0 + float(g.get("spread", 20)) / 25.0
		for i in w * h:
			glow[i] = clampf(glow[i] * boost, 0.0, 1.0)
		_put(result, glow, w, h, g.get("color", Color.WHITE), float(g.get("opacity", 75)) / 100.0)

	if is_on(styles, "stroke"):
		var st: Dictionary = styles["stroke"]
		var size := float(st.get("size", 3))
		var dist := _distance(alpha, w, h)
		var ring := PackedFloat32Array()
		ring.resize(w * h)
		for i in w * h:
			ring[i] = clampf(size + 0.5 - dist[i], 0.0, 1.0)
		_put(result, ring, w, h, st.get("color", Color.BLACK), float(st.get("opacity", 100)) / 100.0)

	var top := src
	if is_on(styles, "overlay"):
		var o: Dictionary = styles["overlay"]
		var c: Color = o.get("color", Color.RED)
		var op := float(o.get("opacity", 100)) / 100.0
		var od := data.duplicate()
		for i in w * h:
			if od[i * 4 + 3] == 0:
				continue
			od[i * 4] = int(roundf(lerpf(float(od[i * 4]), c.r * 255.0, op)))
			od[i * 4 + 1] = int(roundf(lerpf(float(od[i * 4 + 1]), c.g * 255.0, op)))
			od[i * 4 + 2] = int(roundf(lerpf(float(od[i * 4 + 2]), c.b * 255.0, op)))
		top = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, od)
	result.blend_rect(top, Rect2i(0, 0, w, h), Vector2i.ZERO)
	return result
