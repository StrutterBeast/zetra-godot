@tool
extends RefCounted
## Custom text effects for PhotoCraft's Styles popup. They are the effect types Photoshop's Layer Style
## uses, so a style made in Photoshop (.asl) maps onto them:
##   Drop Shadow, Inner Shadow, Outer Glow, Inner Glow, Bevel and Emboss, Satin, Color Overlay,
##   Gradient Overlay, Stroke.
##
## A custom effect is a list of parts, each {"type": id, "p": {settings}}. Settings follow SCHEMA below.
## Notes on blend modes: an effect that sits inside the letters (overlays, inner shadow and glow, satin,
## bevel) mixes with the text colour using its blend mode. Effects outside the letters (drop shadow, outer
## glow, stroke outside) are drawn normally, because the layer below the text is not part of this picture.

const TextFx := preload("res://addons/zetra_blue/photocraft/photocraft_textfx.gd")

const TYPES: Array[String] = ["dshadow", "ishadow", "oglow", "iglow", "bevel", "satin", "coloroverlay", "gradoverlay", "stroke"]
const TYPE_NAMES := {
	"dshadow": "Drop Shadow", "ishadow": "Inner Shadow", "oglow": "Outer Glow", "iglow": "Inner Glow",
	"bevel": "Bevel and Emboss", "satin": "Satin", "coloroverlay": "Color Overlay",
	"gradoverlay": "Gradient Overlay", "stroke": "Stroke",
}
## Drawing order, bottom to top (the text itself sits between "oglow" and "coloroverlay").
const RANK := {"dshadow": 0, "oglow": 1, "coloroverlay": 2, "gradoverlay": 3, "satin": 4, "iglow": 5, "ishadow": 6, "bevel": 7, "stroke": 8}

const BLENDS: Array[String] = ["normal", "multiply", "screen", "overlay", "darken", "lighten", "color_dodge", "color_burn", "linear_dodge", "linear_burn", "soft_light", "hard_light", "difference", "exclusion"]
const BLEND_NAMES: Array[String] = ["Normal", "Multiply", "Screen", "Overlay", "Darken", "Lighten", "Color Dodge", "Color Burn", "Linear Dodge (Add)", "Linear Burn", "Soft Light", "Hard Light", "Difference", "Exclusion"]

## [key, label, kind, ...]  slider: min, max, step, default, suffix | color: default html |
## enum: ids, names, default | bool: default | gradient: (none)
const SCHEMA := {
	"dshadow": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "multiply"],
		["color", "Colour", "color", "000000"],
		["opacity", "Opacity", "slider", 0, 100, 1, 75, "%"],
		["angle", "Angle", "slider", -180, 180, 1, 120, "°"],
		["distance", "Distance", "slider", 0, 200, 1, 5, " px"],
		["spread", "Spread", "slider", 0, 100, 1, 0, "%"],
		["size", "Size", "slider", 0, 150, 1, 5, " px"],
	],
	"ishadow": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "multiply"],
		["color", "Colour", "color", "000000"],
		["opacity", "Opacity", "slider", 0, 100, 1, 75, "%"],
		["angle", "Angle", "slider", -180, 180, 1, 120, "°"],
		["distance", "Distance", "slider", 0, 200, 1, 5, " px"],
		["spread", "Choke", "slider", 0, 100, 1, 0, "%"],
		["size", "Size", "slider", 0, 150, 1, 5, " px"],
	],
	"oglow": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "screen"],
		["color", "Colour", "color", "ffffbe"],
		["opacity", "Opacity", "slider", 0, 100, 1, 75, "%"],
		["spread", "Spread", "slider", 0, 100, 1, 0, "%"],
		["size", "Size", "slider", 0, 150, 1, 5, " px"],
	],
	"iglow": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "screen"],
		["color", "Colour", "color", "ffffbe"],
		["opacity", "Opacity", "slider", 0, 100, 1, 75, "%"],
		["source", "Source", "enum", ["edge", "center"], ["Edge", "Center"], "edge"],
		["spread", "Choke", "slider", 0, 100, 1, 0, "%"],
		["size", "Size", "slider", 0, 150, 1, 5, " px"],
	],
	"bevel": [
		["style", "Style", "enum", ["inner", "outer", "emboss", "pillow"], ["Inner Bevel", "Outer Bevel", "Emboss", "Pillow Emboss"], "inner"],
		["direction", "Direction", "enum", ["up", "down"], ["Up", "Down"], "up"],
		["depth", "Depth", "slider", 1, 1000, 1, 100, "%"],
		["size", "Size", "slider", 0, 150, 1, 5, " px"],
		["soften", "Soften", "slider", 0, 16, 1, 0, " px"],
		["angle", "Angle", "slider", -180, 180, 1, 120, "°"],
		["altitude", "Altitude", "slider", 0, 90, 1, 30, "°"],
		["hi_color", "Highlight colour", "color", "ffffff"],
		["hi_opacity", "Highlight opacity", "slider", 0, 100, 1, 75, "%"],
		["sh_color", "Shadow colour", "color", "000000"],
		["sh_opacity", "Shadow opacity", "slider", 0, 100, 1, 75, "%"],
	],
	"satin": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "multiply"],
		["color", "Colour", "color", "000000"],
		["opacity", "Opacity", "slider", 0, 100, 1, 50, "%"],
		["angle", "Angle", "slider", -180, 180, 1, 19, "°"],
		["distance", "Distance", "slider", 1, 150, 1, 11, " px"],
		["size", "Size", "slider", 0, 150, 1, 14, " px"],
		["invert", "Invert", "bool", true],
	],
	"coloroverlay": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "normal"],
		["color", "Colour", "color", "ff0000"],
		["opacity", "Opacity", "slider", 0, 100, 1, 100, "%"],
	],
	"gradoverlay": [
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "normal"],
		["opacity", "Opacity", "slider", 0, 100, 1, 100, "%"],
		["stops", "Gradient", "gradient"],
		["style", "Style", "enum", ["linear", "radial", "angle", "reflected", "diamond"], ["Linear", "Radial", "Angle", "Reflected", "Diamond"], "linear"],
		["angle", "Angle", "slider", -180, 180, 1, 90, "°"],
		["scale", "Scale", "slider", 10, 150, 1, 100, "%"],
		["reverse", "Reverse", "bool", false],
	],
	"stroke": [
		["position", "Position", "enum", ["outside", "inside", "center"], ["Outside", "Inside", "Center"], "outside"],
		["blend", "Blend mode", "enum", BLENDS, BLEND_NAMES, "normal"],
		["color", "Colour", "color", "000000"],
		["opacity", "Opacity", "slider", 0, 100, 1, 100, "%"],
		["size", "Size", "slider", 1, 150, 1, 3, " px"],
	],
}


## A new part of a type, with Photoshop's default settings.
static func new_part(type: String) -> Dictionary:
	var p := {}
	for d in (SCHEMA[type] as Array):
		var e: Array = d
		match String(e[2]):
			"slider":
				p[String(e[0])] = float(e[6])
			"color":
				p[String(e[0])] = Color(String(e[3]))
			"enum":
				p[String(e[0])] = String(e[5])
			"bool":
				p[String(e[0])] = bool(e[3])
			"gradient":
				p["stops"] = [[0.0, Color.BLACK], [1.0, Color.WHITE]]
	return {"type": type, "p": p}


# --- saving to JSON data ----------------------------------------------------------------------

static func part_to_json(part: Dictionary) -> Dictionary:
	var out := {}
	for k in (part["p"] as Dictionary):
		var v: Variant = (part["p"] as Dictionary)[k]
		if v is Color:
			out[k] = (v as Color).to_html(false)
		elif k == "stops":
			var arr: Array = []
			for st in (v as Array):
				arr.append([float(st[0]), (st[1] as Color).to_html(false)])
			out[k] = arr
		else:
			out[k] = v
	return {"type": String(part["type"]), "p": out}


## Rebuilds a part from saved data; missing or odd values fall back to the defaults.
static func part_from_json(data: Dictionary) -> Dictionary:
	var type := String(data.get("type", ""))
	if not SCHEMA.has(type):
		return {}
	var part := new_part(type)
	var p: Dictionary = part["p"]
	var src: Dictionary = data.get("p", {})
	for d in (SCHEMA[type] as Array):
		var e: Array = d
		var k := String(e[0])
		if String(e[2]) == "gradient":
			var st: Variant = src.get("stops")
			if st is Array and (st as Array).size() >= 2:
				var arr: Array = []
				for s in (st as Array):
					arr.append([float(s[0]), Color(String(s[1]))])
				p["stops"] = arr
			continue
		if not src.has(k):
			continue
		match String(e[2]):
			"slider":
				p[k] = float(src[k])
			"color":
				p[k] = Color(String(src[k]))
			"enum":
				if (e[3] as Array).has(String(src[k])):
					p[k] = String(src[k])
			"bool":
				p[k] = bool(src[k])
	return part


# --- rendering --------------------------------------------------------------------------------

## Extra room (pixels) the effects need around the text.
static func pad_for(parts: Array) -> int:
	var m := 0
	for part in parts:
		var p: Dictionary = part["p"]
		var size := float(p.get("size", 0.0))
		match String(part["type"]):
			"dshadow":
				m = maxi(m, int(ceil(float(p["distance"]) + size * 1.6 + size * float(p["spread"]) / 100.0)) + 3)
			"oglow":
				m = maxi(m, int(ceil(size * 1.6 + size * float(p["spread"]) / 100.0)) + 3)
			"stroke":
				m = maxi(m, int(ceil(size)) + 3)
			"bevel":
				if String(p["style"]) != "inner":
					m = maxi(m, int(ceil(size)) + 3)
	return m


## Draws the parts. `a` is the text's shape (0..1 per pixel, w x h); the result is composited onto `out`.
static func compose(out: Image, parts: Array, a: PackedFloat32Array, w: int, h: int, color: Color) -> void:
	var ordered: Array = parts.duplicate()
	ordered.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(RANK[x["type"]]) < int(RANK[y["type"]]))
	var n := w * h
	var ctx := {
		"w": w, "h": h, "a": a,
		"tex": PackedByteArray(), "under": PackedByteArray(), "over": PackedByteArray(),
		"din": PackedFloat32Array(), "dout": PackedFloat32Array(),
	}
	var tex := PackedByteArray()
	tex.resize(n * 4)
	var r := int(round(color.r * 255.0))
	var g := int(round(color.g * 255.0))
	var b := int(round(color.b * 255.0))
	for i in range(n):
		tex[i * 4] = r
		tex[i * 4 + 1] = g
		tex[i * 4 + 2] = b
		tex[i * 4 + 3] = clampi(int(round(a[i] * 255.0)), 0, 255)
	var under := PackedByteArray()
	under.resize(n * 4)
	under.fill(0)
	var over := under.duplicate()
	ctx["tex"] = tex
	ctx["under"] = under
	ctx["over"] = over
	for part in ordered:
		_run(part as Dictionary, ctx)
	var full := Rect2i(0, 0, w, h)
	out.blend_rect(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, ctx["under"] as PackedByteArray), full, Vector2i.ZERO)
	out.blend_rect(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, ctx["tex"] as PackedByteArray), full, Vector2i.ZERO)
	out.blend_rect(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, ctx["over"] as PackedByteArray), full, Vector2i.ZERO)


static func _run(part: Dictionary, ctx: Dictionary) -> void:
	var p: Dictionary = part["p"]
	var w: int = ctx["w"]
	var h: int = ctx["h"]
	var a: PackedFloat32Array = ctx["a"]
	match String(part["type"]):
		"dshadow":
			var size := float(p["size"])
			var cov := _dilate_out(ctx, a, size * float(p["spread"]) / 100.0)
			var off := _offset(float(p["angle"]), float(p["distance"]))
			cov = TextFx._shift(cov, w, h, int(round(off.x)), int(round(off.y)))
			cov = _soft(cov, w, h, size)
			_paint(ctx, cov, p["color"] as Color, float(p["opacity"]), "normal", "under")
		"oglow":
			var size2 := float(p["size"])
			var cov2 := _dilate_out(ctx, a, size2 * float(p["spread"]) / 100.0)
			cov2 = _soft(cov2, w, h, size2)
			_paint(ctx, cov2, p["color"] as Color, float(p["opacity"]), "normal", "under")
		"ishadow":
			var size3 := float(p["size"])
			var inv := _dilate_in(ctx, size3 * float(p["spread"]) / 100.0)
			var off2 := _offset(float(p["angle"]), float(p["distance"]))
			inv = TextFx._shift(inv, w, h, int(round(off2.x)), int(round(off2.y)))
			var cov3 := _soft(inv, w, h, size3)
			for i in range(w * h):
				cov3[i] *= a[i]
			_paint(ctx, cov3, p["color"] as Color, float(p["opacity"]), String(p["blend"]), "inside")
		"iglow":
			var size4 := float(p["size"])
			var inv2 := _dilate_in(ctx, size4 * float(p["spread"]) / 100.0)
			var cov4 := _soft(inv2, w, h, size4)
			for i in range(w * h):
				cov4[i] = (cov4[i] if String(p["source"]) == "edge" else 1.0 - cov4[i]) * a[i]
			_paint(ctx, cov4, p["color"] as Color, float(p["opacity"]), String(p["blend"]), "inside")
		"satin":
			var off3 := _offset(float(p["angle"]), float(p["distance"]))
			var s1 := TextFx._shift(a, w, h, int(round(off3.x)), int(round(off3.y)))
			var s2 := TextFx._shift(a, w, h, -int(round(off3.x)), -int(round(off3.y)))
			var cov5 := PackedFloat32Array()
			cov5.resize(w * h)
			for i in range(w * h):
				cov5[i] = absf(s1[i] - s2[i])
			cov5 = _soft(cov5, w, h, float(p["size"]))
			for i in range(w * h):
				var v := cov5[i]
				cov5[i] = (1.0 - v if bool(p["invert"]) else v) * a[i]
			_paint(ctx, cov5, p["color"] as Color, float(p["opacity"]), String(p["blend"]), "inside")
		"coloroverlay":
			_paint(ctx, a, p["color"] as Color, float(p["opacity"]), String(p["blend"]), "inside")
		"gradoverlay":
			_gradient(ctx, p)
		"stroke":
			_stroke(ctx, p)
		"bevel":
			_bevel(ctx, p)


# --- geometry helpers -------------------------------------------------------------------------

## Direction a light at `angle` casts a shadow: angle 120 gives down and to the right, like Photoshop.
static func _offset(angle: float, dist: float) -> Vector2:
	var r := deg_to_rad(angle)
	return Vector2(-cos(r) * dist, sin(r) * dist)


static func _soft(a: PackedFloat32Array, w: int, h: int, size: float) -> PackedFloat32Array:
	var r := int(round(size * 0.5))
	return TextFx._blur(a, w, h, r) if r >= 1 else a


## Squared-distance transform: distance (in pixels) from every pixel to the nearest pixel where `zero_where` is true.
static func _dist(zero: PackedByteArray, w: int, h: int) -> PackedFloat32Array:
	var inf := 1.0e10
	var f := PackedFloat32Array()
	f.resize(w * h)
	for i in range(w * h):
		f[i] = 0.0 if zero[i] != 0 else inf
	var col := PackedFloat32Array()
	col.resize(h)
	for x in range(w):
		for y in range(h):
			col[y] = f[y * w + x]
		var d := TextFx._edt1d(col, h)
		for y in range(h):
			f[y * w + x] = d[y]
	var row := PackedFloat32Array()
	row.resize(w)
	for y in range(h):
		for x in range(w):
			row[x] = f[y * w + x]
		var d2 := TextFx._edt1d(row, w)
		for x in range(w):
			f[y * w + x] = sqrt(d2[x])
	return f


## Distance from each pixel to the letters (0 inside them).
static func _d_out(ctx: Dictionary) -> PackedFloat32Array:
	if (ctx["dout"] as PackedFloat32Array).is_empty():
		var a: PackedFloat32Array = ctx["a"]
		var z := PackedByteArray()
		z.resize(a.size())
		for i in range(a.size()):
			z[i] = 1 if a[i] >= 0.5 else 0
		ctx["dout"] = _dist(z, ctx["w"], ctx["h"])
	return ctx["dout"]


## Distance from each pixel to the outside of the letters (0 outside them).
static func _d_in(ctx: Dictionary) -> PackedFloat32Array:
	if (ctx["din"] as PackedFloat32Array).is_empty():
		var a: PackedFloat32Array = ctx["a"]
		var z := PackedByteArray()
		z.resize(a.size())
		for i in range(a.size()):
			z[i] = 1 if a[i] < 0.5 else 0
		ctx["din"] = _dist(z, ctx["w"], ctx["h"])
	return ctx["din"]


## The letters grown outward by r pixels.
static func _dilate_out(ctx: Dictionary, a: PackedFloat32Array, r: float) -> PackedFloat32Array:
	if r < 0.5:
		return a
	var d := _d_out(ctx)
	var o := PackedFloat32Array()
	o.resize(a.size())
	for i in range(a.size()):
		o[i] = maxf(a[i], clampf(r + 0.5 - d[i], 0.0, 1.0))
	return o


## The area outside the letters, grown inward by r pixels (what an inner shadow or glow is cast from).
static func _dilate_in(ctx: Dictionary, r: float) -> PackedFloat32Array:
	var a: PackedFloat32Array = ctx["a"]
	var o := PackedFloat32Array()
	o.resize(a.size())
	if r < 0.5:
		for i in range(a.size()):
			o[i] = 1.0 - a[i]
		return o
	var d := _d_in(ctx)
	for i in range(a.size()):
		o[i] = maxf(1.0 - a[i], clampf(r + 0.5 - d[i], 0.0, 1.0))
	return o


# --- painting ---------------------------------------------------------------------------------

static func _bc(mode: String, b: float, s: float) -> float:
	match mode:
		"multiply":
			return b * s
		"screen":
			return 1.0 - (1.0 - b) * (1.0 - s)
		"overlay":
			return 2.0 * b * s if b < 0.5 else 1.0 - 2.0 * (1.0 - b) * (1.0 - s)
		"darken":
			return minf(b, s)
		"lighten":
			return maxf(b, s)
		"color_dodge":
			return 1.0 if s >= 1.0 else minf(1.0, b / (1.0 - s))
		"color_burn":
			return 0.0 if s <= 0.0 else 1.0 - minf(1.0, (1.0 - b) / s)
		"linear_dodge":
			return minf(1.0, b + s)
		"linear_burn":
			return maxf(0.0, b + s - 1.0)
		"soft_light":
			return b - (1.0 - 2.0 * s) * b * (1.0 - b) if s < 0.5 else b + (2.0 * s - 1.0) * (sqrt(b) - b)
		"hard_light":
			return 2.0 * b * s if s < 0.5 else 1.0 - 2.0 * (1.0 - b) * (1.0 - s)
		"difference":
			return absf(b - s)
		"exclusion":
			return b + s - 2.0 * b * s
	return s


## Paints a colour with a coverage map. where: "under" (outside the letters, drawn beneath the text),
## "inside" (mixed into the text), "both" (inside mixed in, outside drawn over the text).
static func _paint(ctx: Dictionary, cov: PackedFloat32Array, col: Color, opacity: float, mode: String, where: String) -> void:
	var a: PackedFloat32Array = ctx["a"]
	var tex: PackedByteArray = ctx["tex"]
	var buf: PackedByteArray = ctx["under"] if where == "under" else ctx["over"]
	var op := opacity / 100.0
	for i in range(a.size()):
		var c := cov[i] * op
		if c <= 0.003:
			continue
		var q := i * 4
		if where != "under" and a[i] > 0.02:
			var wgt := c * minf(1.0, a[i] * 2.0)
			tex[q] = clampi(int(round(lerpf(float(tex[q]) / 255.0, _bc(mode, float(tex[q]) / 255.0, col.r), wgt) * 255.0)), 0, 255)
			tex[q + 1] = clampi(int(round(lerpf(float(tex[q + 1]) / 255.0, _bc(mode, float(tex[q + 1]) / 255.0, col.g), wgt) * 255.0)), 0, 255)
			tex[q + 2] = clampi(int(round(lerpf(float(tex[q + 2]) / 255.0, _bc(mode, float(tex[q + 2]) / 255.0, col.b), wgt) * 255.0)), 0, 255)
		if where == "inside":
			continue
		var alpha := c * (1.0 - a[i])
		if alpha <= 0.003:
			continue
		# "over" compositing of the colour onto the buffer (straight alpha)
		var ba := float(buf[q + 3]) / 255.0
		var oa := alpha + ba * (1.0 - alpha)
		buf[q] = clampi(int(round((col.r * alpha + float(buf[q]) / 255.0 * ba * (1.0 - alpha)) / oa * 255.0)), 0, 255)
		buf[q + 1] = clampi(int(round((col.g * alpha + float(buf[q + 1]) / 255.0 * ba * (1.0 - alpha)) / oa * 255.0)), 0, 255)
		buf[q + 2] = clampi(int(round((col.b * alpha + float(buf[q + 2]) / 255.0 * ba * (1.0 - alpha)) / oa * 255.0)), 0, 255)
		buf[q + 3] = clampi(int(round(oa * 255.0)), 0, 255)
	ctx["tex"] = tex
	if where == "under":
		ctx["under"] = buf
	else:
		ctx["over"] = buf


# --- stroke, gradient, bevel ------------------------------------------------------------------

static func _stroke(ctx: Dictionary, p: Dictionary) -> void:
	var a: PackedFloat32Array = ctx["a"]
	var size := float(p["size"])
	var pos := String(p["position"])
	var cov := PackedFloat32Array()
	cov.resize(a.size())
	var dout := _d_out(ctx)
	var din := _d_in(ctx)
	var out_r := size if pos == "outside" else (size * 0.5 if pos == "center" else 0.0)
	var in_r := size if pos == "inside" else (size * 0.5 if pos == "center" else 0.0)
	for i in range(a.size()):
		var v := 0.0
		if a[i] < 0.5 and out_r > 0.0:
			v = clampf(out_r + 0.5 - dout[i], 0.0, 1.0)
		elif a[i] >= 0.5 and in_r > 0.0:
			v = clampf(in_r + 0.5 - din[i], 0.0, 1.0)
		cov[i] = v
	_paint(ctx, cov, p["color"] as Color, float(p["opacity"]), String(p["blend"]), "both")


static func _grad_color(stops: Array, t: float) -> Color:
	var s: Array = stops
	if t <= float(s[0][0]):
		return s[0][1] as Color
	for i in range(s.size() - 1):
		var t0 := float(s[i][0])
		var t1 := float(s[i + 1][0])
		if t <= t1:
			var k := 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			return (s[i][1] as Color).lerp(s[i + 1][1] as Color, k)
	return s[s.size() - 1][1] as Color


static func _gradient(ctx: Dictionary, p: Dictionary) -> void:
	var a: PackedFloat32Array = ctx["a"]
	var w: int = ctx["w"]
	var h: int = ctx["h"]
	var tex: PackedByteArray = ctx["tex"]
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in range(h):
		for x in range(w):
			if a[y * w + x] > 0.1:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	if x1 < 0:
		return
	var bw := float(x1 - x0 + 1)
	var bh := float(y1 - y0 + 1)
	var cx := float(x0) + bw * 0.5
	var cy := float(y0) + bh * 0.5
	var ang := deg_to_rad(float(p["angle"]))
	var dir := Vector2(cos(ang), -sin(ang))
	var scale := maxf(0.1, float(p["scale"]) / 100.0)
	var ext := (absf(bw * dir.x) + absf(bh * dir.y)) * scale
	var style := String(p["style"])
	var stops: Array = p["stops"]
	var mode := String(p["blend"])
	var op := float(p["opacity"]) / 100.0
	var rev := bool(p["reverse"])
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var i := y * w + x
			if a[i] <= 0.02:
				continue
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy)
			var t := 0.5 + d.dot(dir) / maxf(ext, 1.0)
			match style:
				"radial":
					t = d.length() / maxf(0.5 * maxf(bw, bh) * scale, 1.0)
				"reflected":
					t = absf(t - 0.5) * 2.0
				"diamond":
					t = (absf(d.x) + absf(d.y)) / maxf(0.5 * (bw + bh) * 0.5 * scale * 2.0, 1.0)
				"angle":
					t = fposmod(atan2(d.y, d.x) - (-ang) + PI, TAU) / TAU
			t = clampf(1.0 - t if rev else t, 0.0, 1.0)
			var c := _grad_color(stops, t)
			var wgt := op * minf(1.0, a[i] * 2.0)
			var q := i * 4
			tex[q] = clampi(int(round(lerpf(float(tex[q]) / 255.0, _bc(mode, float(tex[q]) / 255.0, c.r), wgt) * 255.0)), 0, 255)
			tex[q + 1] = clampi(int(round(lerpf(float(tex[q + 1]) / 255.0, _bc(mode, float(tex[q + 1]) / 255.0, c.g), wgt) * 255.0)), 0, 255)
			tex[q + 2] = clampi(int(round(lerpf(float(tex[q + 2]) / 255.0, _bc(mode, float(tex[q + 2]) / 255.0, c.b), wgt) * 255.0)), 0, 255)
	ctx["tex"] = tex


## Bevel and Emboss: a height map from the distance to the edge, lit from an angle and altitude.
static func _bevel(ctx: Dictionary, p: Dictionary) -> void:
	var a: PackedFloat32Array = ctx["a"]
	var w: int = ctx["w"]
	var h: int = ctx["h"]
	var size := maxf(1.0, float(p["size"]))
	var style := String(p["style"])
	var din := _d_in(ctx)
	var dout := _d_out(ctx)
	var ht := PackedFloat32Array()
	ht.resize(w * h)
	for i in range(w * h):
		var sd := din[i] - dout[i]            # positive inside the letters, negative outside
		var v := 0.0
		match style:
			"inner":
				v = clampf(din[i] / size, 0.0, 1.0) if a[i] >= 0.5 else 0.0
			"outer":
				v = 1.0 if a[i] >= 0.5 else clampf(1.0 - dout[i] / size, 0.0, 1.0)
			"emboss":
				v = clampf(0.5 + sd / (2.0 * size), 0.0, 1.0)
			"pillow":
				v = 1.0 - clampf(absf(sd) / size, 0.0, 1.0)
		ht[i] = v * v * (3.0 - 2.0 * v)       # smooth the ramp
	var soften := int(round(float(p["soften"])))
	if soften >= 1:
		ht = TextFx._blur(ht, w, h, soften)
	if String(p["direction"]) == "down":
		for i in range(w * h):
			ht[i] = 1.0 - ht[i]
	var hz := size * float(p["depth"]) / 100.0
	var az := deg_to_rad(float(p["angle"]))
	var alt := deg_to_rad(float(p["altitude"]))
	var light := Vector3(cos(az) * cos(alt), -sin(az) * cos(alt), sin(alt))
	var flat := sin(alt)
	var hi := PackedFloat32Array()
	var sh := PackedFloat32Array()
	hi.resize(w * h)
	sh.resize(w * h)
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var i := y * w + x
			var gx := (ht[i + 1] - ht[i - 1]) * 0.5
			var gy := (ht[i + w] - ht[i - w]) * 0.5
			if gx == 0.0 and gy == 0.0:
				continue
			var n := Vector3(-gx * hz, -gy * hz, 1.0).normalized()
			var diff := n.dot(light) - flat
			if diff > 0.0:
				hi[i] = clampf(diff * 2.5, 0.0, 1.0)
			else:
				sh[i] = clampf(-diff * 2.5, 0.0, 1.0)
	var where := "inside" if style == "inner" else "both"
	_paint(ctx, hi, p["hi_color"] as Color, float(p["hi_opacity"]), "screen", where)
	_paint(ctx, sh, p["sh_color"] as Color, float(p["sh_opacity"]), "multiply", where)
