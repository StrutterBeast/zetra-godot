@tool
extends RefCounted
## Type tool effects for PhotoCraft: Curve, Warp, Background, Outline and Shadow (the Styles popup),
## plus the text formatting values (line space, letter space, justify, case, underline).
##
##   var fx := TextFx.defaults()                       # the settings; the Format and Styles popups edit this
##   var r := TextFx.apply(text_image, fx, text_colour)
##   r["img"]     the finished picture (bigger than the text when an effect needs room)
##   r["origin"]  where the original text's top-left corner sits inside it, so the editor can keep the text in place
##
## Everything works on the text's alpha (its shape) and composites bottom to top:
## background, shadow, outline, text.


static func defaults() -> Dictionary:
	return {
		# Format
		"line": 0.0, "letter": 0.0, "justify": false, "upper": false, "underline": false,
		# Styles
		"curve_on": false, "curve": 40.0,
		"warp_on": false, "warp_bend": 30.0, "warp_h": 0.0, "warp_v": 0.0,
		"bg_on": false, "bg_col": Color(1, 1, 1), "bg_opacity": 100.0, "bg_round": 30.0, "bg_spread": 12.0,
		"out_on": false, "out_col": Color(1, 1, 1), "out_thick": 4.0, "out_opacity": 100.0,
		"sh_on": false, "sh_col": Color(0, 0, 0), "sh_off": 6.0, "sh_dir": 45.0, "sh_blur": 8.0, "sh_opacity": 60.0,
		# the parts of the custom effects that are switched on (see photocraft_texteffects.gd)
		"custom": [],
	}


static func any_style(fx: Dictionary) -> bool:
	return bool(fx["curve_on"]) or bool(fx["warp_on"]) or bool(fx["bg_on"]) or bool(fx["out_on"]) or bool(fx["sh_on"]) or not (fx.get("custom", []) as Array).is_empty()


static func apply(src: Image, fx: Dictionary, color: Color) -> Dictionary:
	if not any_style(fx):
		return {"img": src, "origin": Vector2i.ZERO}
	var dims := Vector2i(src.get_width(), src.get_height())
	var a := _alpha(src)
	var org := Vector2i.ZERO
	if bool(fx["curve_on"]) and absf(float(fx["curve"])) > 0.5:
		var r := _curve(a, dims, float(fx["curve"]))
		a = r["a"]
		org += r["org"] as Vector2i
		dims = r["dims"] as Vector2i
	if bool(fx["warp_on"]):
		var r2 := _warp(a, dims, float(fx["warp_bend"]), float(fx["warp_h"]), float(fx["warp_v"]))
		a = r2["a"]
		org += r2["org"] as Vector2i
		dims = r2["dims"] as Vector2i

	# loaded when needed: that file uses this one, so it cannot be preloaded here
	var parts: Array = fx.get("custom", [])
	var effects: Variant = load("res://addons/zetra_blue/photocraft/photocraft_texteffects.gd") if not parts.is_empty() else null
	var pad := 2
	if effects != null:
		pad = maxi(pad, int(effects.pad_for(parts)))
	if bool(fx["out_on"]):
		pad = maxi(pad, int(ceil(float(fx["out_thick"]))) + 3)
	if bool(fx["sh_on"]):
		pad = maxi(pad, int(ceil(float(fx["sh_off"]))) + int(ceil(float(fx["sh_blur"]) * 0.3)) * 3 + 4)
	if bool(fx["bg_on"]):
		pad = maxi(pad, int(ceil(float(fx["bg_spread"]))) + 3)
	var w := dims.x + 2 * pad
	var h := dims.y + 2 * pad
	var big := PackedFloat32Array()
	big.resize(w * h)
	big.fill(0.0)
	for y in range(dims.y):
		for x in range(dims.x):
			big[(y + pad) * w + x + pad] = a[y * dims.x + x]
	org += Vector2i(pad, pad)

	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var full := Rect2i(0, 0, w, h)

	if bool(fx["bg_on"]):
		out.blend_rect(_background(big, w, h, fx), full, Vector2i.ZERO)

	var outline := PackedFloat32Array()
	if bool(fx["out_on"]):
		outline = _outline(big, w, h, float(fx["out_thick"]))
	if bool(fx["sh_on"]):
		var union := big.duplicate()
		if not outline.is_empty():
			for i in range(union.size()):
				union[i] = maxf(union[i], outline[i])
		var ang := deg_to_rad(float(fx["sh_dir"]))
		var off := float(fx["sh_off"])
		var sh := _shift(union, w, h, int(round(cos(ang) * off)), int(round(sin(ang) * off)))
		var blur := float(fx["sh_blur"]) * 0.3
		if blur >= 0.5:
			sh = _blur(sh, w, h, int(round(blur)))
		out.blend_rect(_colored(sh, w, h, fx["sh_col"] as Color, float(fx["sh_opacity"]) / 100.0), full, Vector2i.ZERO)
	if not outline.is_empty():
		out.blend_rect(_colored(outline, w, h, fx["out_col"] as Color, float(fx["out_opacity"]) / 100.0), full, Vector2i.ZERO)
	if effects != null:
		effects.compose(out, parts, big, w, h, color)
	else:
		out.blend_rect(_colored(big, w, h, color, 1.0), full, Vector2i.ZERO)
	return {"img": out, "origin": org}


# --- helpers ----------------------------------------------------------------------------------

static func _alpha(img: Image) -> PackedFloat32Array:
	var d := img.get_data()
	var n := img.get_width() * img.get_height()
	var a := PackedFloat32Array()
	a.resize(n)
	for i in range(n):
		a[i] = float(d[i * 4 + 3]) / 255.0
	return a


## A flat-colour picture whose alpha is the given coverage times opacity.
static func _colored(a: PackedFloat32Array, w: int, h: int, c: Color, opacity: float) -> Image:
	var d := PackedByteArray()
	d.resize(w * h * 4)
	var r := int(round(c.r * 255.0))
	var g := int(round(c.g * 255.0))
	var b := int(round(c.b * 255.0))
	for i in range(w * h):
		var q := i * 4
		d[q] = r
		d[q + 1] = g
		d[q + 2] = b
		d[q + 3] = clampi(int(round(a[i] * opacity * 255.0)), 0, 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, d)


static func _sample(a: PackedFloat32Array, w: int, h: int, x: float, y: float) -> float:
	if x <= -1.0 or y <= -1.0 or x >= float(w) or y >= float(h):
		return 0.0
	var x0 := int(floor(x))
	var y0 := int(floor(y))
	var fx := x - float(x0)
	var fy := y - float(y0)
	var v00 := a[y0 * w + x0] if x0 >= 0 and y0 >= 0 else 0.0
	var v10 := a[y0 * w + x0 + 1] if x0 + 1 < w and y0 >= 0 else 0.0
	var v01 := a[(y0 + 1) * w + x0] if x0 >= 0 and y0 + 1 < h else 0.0
	var v11 := a[(y0 + 1) * w + x0 + 1] if x0 + 1 < w and y0 + 1 < h else 0.0
	return lerpf(lerpf(v00, v10, fx), lerpf(v01, v11, fx), fy)


static func _flip_v(a: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(w * h)
	for y in range(h):
		for x in range(w):
			o[(h - 1 - y) * w + x] = a[y * w + x]
	return o


# --- Curve: the text follows an arc -----------------------------------------------------------

static func _curve(a: PackedFloat32Array, dims: Vector2i, amount: float) -> Dictionary:
	var w := dims.x
	var h := dims.y
	var down := amount < 0.0
	if down:
		a = _flip_v(a, w, h)
	var theta := clampf(absf(amount) / 100.0, 0.02, 1.0) * PI * 0.9
	var rad := float(w) / theta
	# Where the corners and edges of the text land, to size the new picture.
	var minx := 1.0e9
	var maxx := -1.0e9
	var miny := 1.0e9
	var maxy := -1.0e9
	for k in range(65):
		var phi := (float(k) / 64.0 - 0.5) * theta
		for rr in [rad + float(h) * 0.5, rad - float(h) * 0.5]:
			var px := float(rr) * sin(phi)
			var py := -float(rr) * cos(phi)
			minx = minf(minx, px)
			maxx = maxf(maxx, px)
			miny = minf(miny, py)
			maxy = maxf(maxy, py)
	var ow := int(ceil(maxx - minx)) + 4
	var oh := int(ceil(maxy - miny)) + 4
	if ow * oh > 24000000:
		return {"a": a, "dims": dims, "org": Vector2i.ZERO}
	var cx := -minx + 2.0
	var cy := -miny + 2.0
	var o := PackedFloat32Array()
	o.resize(ow * oh)
	o.fill(0.0)
	var half := theta * 0.5 + 0.001
	for y in range(oh):
		for x in range(ow):
			var dx := float(x) + 0.5 - cx
			var dy := float(y) + 0.5 - cy
			var r := sqrt(dx * dx + dy * dy)
			if r < 0.001:
				continue
			var phi2 := atan2(dx, -dy)
			if absf(phi2) > half:
				continue
			var sx := float(w) * 0.5 + phi2 * rad
			var sy := float(h) * 0.5 + rad - r
			if sy < -1.0 or sy > float(h):
				continue
			o[y * ow + x] = _sample(a, w, h, sx - 0.5, sy - 0.5)
	if down:
		o = _flip_v(o, ow, oh)
	return {"a": o, "dims": Vector2i(ow, oh), "org": Vector2i((ow - w) / 2, (oh - h) / 2)}


# --- Warp: bend, horizontal and vertical distortion -------------------------------------------

static func _warp(a: PackedFloat32Array, dims: Vector2i, bend: float, hd: float, vd: float) -> Dictionary:
	var w := dims.x
	var h := dims.y
	var kh := absf(hd) / 100.0 * 0.6
	var kv := absf(vd) / 100.0 * 0.6
	var bend_px := bend / 100.0 * 0.6 * float(h)
	var pad_x := int(ceil(float(w) * kv * 0.25)) + 2
	var pad_y := int(ceil(float(h) * kh * 0.25)) + int(ceil(absf(bend_px))) + 2
	var ow := w + 2 * pad_x
	var oh := h + 2 * pad_y
	if ow * oh > 24000000:
		return {"a": a, "dims": dims, "org": Vector2i.ZERO}
	var o := PackedFloat32Array()
	o.resize(ow * oh)
	o.fill(0.0)
	for yo in range(oh):
		for xo in range(ow):
			var xs := float(xo - pad_x) + 0.5
			var ys := float(yo - pad_y) + 0.5
			var u := clampf(xs / float(w), 0.0, 1.0)
			var y1 := ys + bend_px * (1.0 - (2.0 * u - 1.0) * (2.0 * u - 1.0))
			var sx := 1.0 + (hd / 100.0) * 0.6 * (0.5 - u)
			var y2 := (y1 - float(h) * 0.5) / sx + float(h) * 0.5
			var v := clampf(y1 / float(h), 0.0, 1.0)
			var sy := 1.0 + (vd / 100.0) * 0.6 * (0.5 - v)
			var x2 := (xs - float(w) * 0.5) / sy + float(w) * 0.5
			o[yo * ow + xo] = _sample(a, w, h, x2 - 0.5, y2 - 0.5)
	return {"a": o, "dims": Vector2i(ow, oh), "org": Vector2i(pad_x, pad_y)}


# --- Background: a rounded box behind the text ------------------------------------------------

static func _background(a: PackedFloat32Array, w: int, h: int, fx: Dictionary) -> Image:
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
	var cov := PackedFloat32Array()
	cov.resize(w * h)
	cov.fill(0.0)
	if x1 >= 0:
		var spread := float(fx["bg_spread"])
		var left := float(x0) - spread
		var top := float(y0) - spread
		var right := float(x1 + 1) + spread
		var bottom := float(y1 + 1) + spread
		var hw := (right - left) * 0.5
		var hh := (bottom - top) * 0.5
		var r := clampf(float(fx["bg_round"]) / 100.0, 0.0, 1.0) * minf(hw, hh)
		var cx := (left + right) * 0.5
		var cy := (top + bottom) * 0.5
		for y in range(maxi(0, int(top) - 1), mini(h, int(bottom) + 2)):
			for x in range(maxi(0, int(left) - 1), mini(w, int(right) + 2)):
				var qx := absf(float(x) + 0.5 - cx) - (hw - r)
				var qy := absf(float(y) + 0.5 - cy) - (hh - r)
				var d := sqrt(maxf(qx, 0.0) * maxf(qx, 0.0) + maxf(qy, 0.0) * maxf(qy, 0.0)) + minf(maxf(qx, qy), 0.0) - r
				cov[y * w + x] = clampf(0.5 - d, 0.0, 1.0)
	return _colored(cov, w, h, fx["bg_col"] as Color, float(fx["bg_opacity"]) / 100.0)


# --- Outline: distance from the letters ---------------------------------------------------------

static func _outline(a: PackedFloat32Array, w: int, h: int, thick: float) -> PackedFloat32Array:
	var inf := 1.0e10
	var f := PackedFloat32Array()
	f.resize(w * h)
	for i in range(w * h):
		f[i] = 0.0 if a[i] >= 0.5 else inf
	# squared distance to the nearest letter pixel: columns, then rows
	var col := PackedFloat32Array()
	col.resize(h)
	for x in range(w):
		for y in range(h):
			col[y] = f[y * w + x]
		var d := _edt1d(col, h)
		for y in range(h):
			f[y * w + x] = d[y]
	var row := PackedFloat32Array()
	row.resize(w)
	for y in range(h):
		for x in range(w):
			row[x] = f[y * w + x]
		var d2 := _edt1d(row, w)
		for x in range(w):
			f[y * w + x] = d2[x]
	var o := PackedFloat32Array()
	o.resize(w * h)
	for i in range(w * h):
		o[i] = clampf(thick + 0.5 - sqrt(f[i]), 0.0, 1.0)
	return o


## Felzenszwalb and Huttenlocher's 1-D squared distance transform.
static func _edt1d(f: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(n)
	var v := PackedInt32Array()
	v.resize(n)
	var z := PackedFloat32Array()
	z.resize(n + 1)
	var k := 0
	v[0] = 0
	z[0] = -1.0e20
	z[1] = 1.0e20
	for q in range(1, n):
		var s := ((f[q] + float(q * q)) - (f[v[k]] + float(v[k] * v[k]))) / float(2 * q - 2 * v[k])
		while s <= z[k]:
			k -= 1
			s = ((f[q] + float(q * q)) - (f[v[k]] + float(v[k] * v[k]))) / float(2 * q - 2 * v[k])
		k += 1
		v[k] = q
		z[k] = s
		z[k + 1] = 1.0e20
	k = 0
	for q in range(n):
		while z[k + 1] < float(q):
			k += 1
		var dq := q - v[k]
		d[q] = float(dq * dq) + f[v[k]]
	return d


# --- Shadow: shift and blur -------------------------------------------------------------------

static func _shift(a: PackedFloat32Array, w: int, h: int, dx: int, dy: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(w * h)
	o.fill(0.0)
	for y in range(h):
		var ty := y + dy
		if ty < 0 or ty >= h:
			continue
		for x in range(w):
			var tx := x + dx
			if tx >= 0 and tx < w:
				o[ty * w + tx] = a[y * w + x]
	return o


## A soft blur: three box blurs, which is close to a Gaussian.
static func _blur(a: PackedFloat32Array, w: int, h: int, radius: int) -> PackedFloat32Array:
	var cur := a
	for pass_i in range(3):
		cur = _box_h(cur, w, h, radius)
		cur = _box_v(cur, w, h, radius)
	return cur


static func _box_h(a: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(w * h)
	var inv := 1.0 / float(2 * r + 1)
	for y in range(h):
		var base := y * w
		var acc := 0.0
		for x in range(-r, r + 1):
			if x >= 0 and x < w:
				acc += a[base + x]
		for x in range(w):
			o[base + x] = acc * inv
			var add := x + r + 1
			var sub := x - r
			if add < w:
				acc += a[base + add]
			if sub >= 0:
				acc -= a[base + sub]
	return o


static func _box_v(a: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(w * h)
	var inv := 1.0 / float(2 * r + 1)
	for x in range(w):
		var acc := 0.0
		for y in range(-r, r + 1):
			if y >= 0 and y < h:
				acc += a[y * w + x]
		for y in range(h):
			o[y * w + x] = acc * inv
			var add := y + r + 1
			var sub := y - r
			if add < h:
				acc += a[add * w + x]
			if sub >= 0:
				acc -= a[sub * w + x]
	return o
