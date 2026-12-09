@tool
extends RefCounted
## Filters for PhotoCraft, ported from the PhotoCraft desktop app (crates/algo: Gaussian blur,
## Unsharp Mask, Add Noise, Mosaic, Emboss, Find Edges). They work on one layer image inside `rect`,
## 8-bit RGBA, and read neighbours with edge clamping. Alpha is kept except by Gaussian blur and Mosaic,
## which average colour premultiplied by alpha.

## key, label, min, max, default, step   (type "bool" is a check box)
const PARAMS := {
	"gaussian": [["sigma", "Radius (px)", 0.1, 100, 2.0, 0.1]],
	"unsharp": [
		["amount", "Amount (%)", 1, 500, 100, 1],
		["sigma", "Radius (px)", 0.1, 100, 1.0, 0.1],
		["threshold", "Threshold (levels)", 0, 255, 0, 1],
	],
	"noise": [
		["amount", "Amount (%)", 0.1, 400, 10.0, 0.1],
		["mono", "Monochromatic", false, true, false, 1],
	],
	"mosaic": [["cell", "Cell size (px)", 2, 200, 8, 1]],
	"emboss": [
		["angle", "Angle (degrees)", -180, 180, 135, 1],
		["height", "Height (px)", 1, 10, 3, 1],
		["amount", "Amount (%)", 1, 500, 100, 1],
	],
	"edges": [],
	"feather": [["sigma", "Feather radius (px)", 0.5, 100, 5.0, 0.5]],
}

const TITLES := {
	"gaussian": "Gaussian Blur", "unsharp": "Unsharp Mask", "noise": "Add Noise",
	"mosaic": "Mosaic", "emboss": "Emboss", "edges": "Find Edges", "feather": "Feather Selection",
}


static func has_filter(kind: String) -> bool:
	return PARAMS.has(kind)


static func params(kind: String) -> Array:
	return PARAMS.get(kind, [])


static func title(kind: String) -> String:
	return String(TITLES.get(kind, kind.capitalize()))


static func apply(kind: String, img: Image, rect: Rect2i, p: Dictionary) -> void:
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var r := rect.intersection(Rect2i(0, 0, w, h))
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var data := img.get_data()
	match kind:
		"gaussian":
			_gaussian(data, w, h, r, float(p.get("sigma", 2.0)))
		"unsharp":
			_unsharp(data, w, h, r, float(p.get("amount", 100)) / 100.0, float(p.get("sigma", 1.0)), int(p.get("threshold", 0)))
		"noise":
			_noise(data, w, r, float(p.get("amount", 10.0)) / 100.0, bool(p.get("mono", false)))
		"mosaic":
			_mosaic(data, w, r, int(p.get("cell", 8)))
		"emboss":
			_emboss(data, w, h, r, float(p.get("angle", 135)), float(p.get("height", 3)), float(p.get("amount", 100)) / 100.0)
		"edges":
			_find_edges(data, w, h, r)
		_:
			return
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)


# --- Gaussian blur (three box passes, premultiplied) ------------------------------------------------

## One box blur along a line: n samples starting at `base`, `es` floats apart, radius r, edges clamped.
static func _box_line(src: PackedFloat32Array, dst: PackedFloat32Array, base: int, n: int, es: int, r: int) -> void:
	var iarr := 1.0 / float(r + r + 1)
	var fv := src[base]
	var lv := src[base + (n - 1) * es]
	var val := float(r + 1) * fv
	for j in r:
		val += src[base + j * es]
	var ti := 0
	var li := 0
	var ri := r
	for j in range(r + 1):
		val += src[base + ri * es] - fv
		ri += 1
		dst[base + ti * es] = val * iarr
		ti += 1
	for j in range(r + 1, n - r):
		val += src[base + ri * es] - src[base + li * es]
		ri += 1
		li += 1
		dst[base + ti * es] = val * iarr
		ti += 1
	for j in range(n - r, n):
		val += lv - src[base + li * es]
		li += 1
		dst[base + ti * es] = val * iarr
		ti += 1


## Box sizes whose three passes approximate a Gaussian of `sigma`.
static func _box_sizes(sigma: float) -> Array[int]:
	var ideal := sqrt(12.0 * sigma * sigma / 3.0 + 1.0)
	var wl := int(floor(ideal))
	if wl % 2 == 0:
		wl -= 1
	wl = maxi(wl, 1)
	var wu := wl + 2
	var m := int(roundf((12.0 * sigma * sigma - 3.0 * wl * wl - 12.0 * wl - 9.0) / (-4.0 * wl - 4.0)))
	var out: Array[int] = []
	for i in 3:
		out.append(wl if i < m else wu)
	return out


## Blurs one float plane (w x h) in place with a Gaussian of `sigma`.
static func _blur_plane(plane: PackedFloat32Array, w: int, h: int, sigma: float) -> PackedFloat32Array:
	var a := plane
	var b := plane.duplicate()
	for size in _box_sizes(sigma):
		var r := mini((size - 1) / 2, (mini(w, h) - 1) / 2)
		if r < 1:
			continue
		for y in h:
			_box_line(a, b, y * w, w, 1, r)
		for x in w:
			_box_line(b, a, x, h, w, r)
	return a


## The window as four premultiplied float planes (R, G, B, A), padded by `pad` px of the image around it.
static func _gaussian_planes(data: PackedByteArray, w: int, h: int, win: Rect2i, sigma: float) -> Array:
	var pad := int(ceil(sigma * 3.0)) + 1
	var area := win.grow(pad).intersection(Rect2i(0, 0, w, h))
	var aw := area.size.x
	var ah := area.size.y
	var pr := PackedFloat32Array()
	var pg := PackedFloat32Array()
	var pb := PackedFloat32Array()
	var pa := PackedFloat32Array()
	for pl in [pr, pg, pb, pa]:
		(pl as PackedFloat32Array).resize(aw * ah)
	for y in ah:
		var si := ((area.position.y + y) * w + area.position.x) * 4
		for x in aw:
			var a := data[si + 3] / 255.0
			var k := y * aw + x
			pr[k] = data[si] / 255.0 * a
			pg[k] = data[si + 1] / 255.0 * a
			pb[k] = data[si + 2] / 255.0 * a
			pa[k] = a
			si += 4
	var planes: Array = [pr, pg, pb, pa]
	for c in 4:
		planes[c] = _blur_plane(planes[c], aw, ah, sigma)
	return [planes, area]


static func _gaussian(data: PackedByteArray, w: int, h: int, r: Rect2i, sigma: float) -> void:
	var res := _gaussian_planes(data, w, h, r, maxf(sigma, 0.1))
	var planes: Array = res[0]
	var area: Rect2i = res[1]
	var aw := area.size.x
	for y in range(r.position.y, r.end.y):
		var di := (y * w + r.position.x) * 4
		for x in range(r.position.x, r.end.x):
			var k := (y - area.position.y) * aw + (x - area.position.x)
			var a: float = planes[3][k]
			if a > 1e-6:
				data[di] = clampi(int(roundf(planes[0][k] / a * 255.0)), 0, 255)
				data[di + 1] = clampi(int(roundf(planes[1][k] / a * 255.0)), 0, 255)
				data[di + 2] = clampi(int(roundf(planes[2][k] / a * 255.0)), 0, 255)
			data[di + 3] = clampi(int(roundf(a * 255.0)), 0, 255)
			di += 4


## v + amount * (v - blur(v)); a change smaller than `threshold` levels is left alone. Alpha unchanged.
static func _unsharp(data: PackedByteArray, w: int, h: int, r: Rect2i, amount: float, sigma: float, threshold: int) -> void:
	var res := _gaussian_planes(data, w, h, r, maxf(sigma, 0.1))
	var planes: Array = res[0]
	var area: Rect2i = res[1]
	var aw := area.size.x
	for y in range(r.position.y, r.end.y):
		var di := (y * w + r.position.x) * 4
		for x in range(r.position.x, r.end.x):
			var k := (y - area.position.y) * aw + (x - area.position.x)
			var a: float = planes[3][k]
			for c in 3:
				var v := data[di + c] / 255.0
				var blurred := v
				if a > 1e-6:
					blurred = planes[c][k] / a
				var diff := v - blurred
				if absf(diff) * 255.0 >= float(threshold):
					data[di + c] = clampi(int(roundf((v + amount * diff) * 255.0)), 0, 255)
			di += 4


static func _noise(data: PackedByteArray, w: int, r: Rect2i, amount: float, mono: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for y in range(r.position.y, r.end.y):
		var i := (y * w + r.position.x) * 4
		for x in r.size.x:
			if data[i + 3] > 0:
				var n0 := rng.randf_range(-amount, amount) * 255.0
				for c in 3:
					var n := n0 if mono else rng.randf_range(-amount, amount) * 255.0
					data[i + c] = clampi(int(roundf(data[i + c] + n)), 0, 255)
			i += 4


## Cells anchored at the window's corner; each becomes its average, colour weighted by alpha.
static func _mosaic(data: PackedByteArray, w: int, r: Rect2i, cell: int) -> void:
	var cs := maxi(cell, 1)
	var y0 := r.position.y
	while y0 < r.end.y:
		var y1 := mini(y0 + cs, r.end.y)
		var x0 := r.position.x
		while x0 < r.end.x:
			var x1 := mini(x0 + cs, r.end.x)
			var sum := Vector3.ZERO
			var sa := 0.0
			var cnt := 0
			for y in range(y0, y1):
				var i := (y * w + x0) * 4
				for x in range(x0, x1):
					var a := data[i + 3] / 255.0
					sum += Vector3(data[i], data[i + 1], data[i + 2]) * a
					sa += a
					cnt += 1
					i += 4
			var avg_a := sa / float(maxi(cnt, 1))
			var rgb := Vector3.ZERO
			if sa > 0.0:
				rgb = sum / sa
			for y in range(y0, y1):
				var j := (y * w + x0) * 4
				for x in range(x0, x1):
					data[j] = clampi(int(roundf(rgb.x)), 0, 255)
					data[j + 1] = clampi(int(roundf(rgb.y)), 0, 255)
					data[j + 2] = clampi(int(roundf(rgb.z)), 0, 255)
					data[j + 3] = clampi(int(roundf(avg_a * 255.0)), 0, 255)
					j += 4
			x0 = x1
		y0 = y1


# --- 3x3 relief filters ---------------------------------------------------------------------------------

static func _luma_at(src: PackedByteArray, w: int, h: int, x: int, y: int) -> float:
	var i := (clampi(y, 0, h - 1) * w + clampi(x, 0, w - 1)) * 4
	return (0.299 * src[i] + 0.587 * src[i + 1] + 0.114 * src[i + 2]) / 255.0


## Grey relief from luminance differences along the light angle: 0.5 + k * (L(p + d) - L(p - d)).
static func _emboss(data: PackedByteArray, w: int, h: int, r: Rect2i, angle: float, height: float, k: float) -> void:
	var src := data.duplicate()
	var rad := deg_to_rad(angle)
	var ht := maxf(height, 1.0)
	var dx := int(roundf(cos(rad) * ht))
	var dy := int(roundf(-sin(rad) * ht))
	for y in range(r.position.y, r.end.y):
		var di := (y * w + r.position.x) * 4
		for x in range(r.position.x, r.end.x):
			var g := clampf(0.5 + k * (_luma_at(src, w, h, x + dx, y + dy) - _luma_at(src, w, h, x - dx, y - dy)), 0.0, 1.0)
			var v := clampi(int(roundf(g * 255.0)), 0, 255)
			data[di] = v
			data[di + 1] = v
			data[di + 2] = v
			di += 4


static func _chan_at(src: PackedByteArray, w: int, h: int, x: int, y: int, c: int) -> float:
	return src[(clampi(y, 0, h - 1) * w + clampi(x, 0, w - 1)) * 4 + c] / 255.0


## Sobel magnitude per colour channel, dark edges on white.
static func _find_edges(data: PackedByteArray, w: int, h: int, r: Rect2i) -> void:
	var src := data.duplicate()
	for y in range(r.position.y, r.end.y):
		var di := (y * w + r.position.x) * 4
		for x in range(r.position.x, r.end.x):
			for c in 3:
				var gx := (_chan_at(src, w, h, x + 1, y - 1, c) + 2.0 * _chan_at(src, w, h, x + 1, y, c) + _chan_at(src, w, h, x + 1, y + 1, c)) \
					- (_chan_at(src, w, h, x - 1, y - 1, c) + 2.0 * _chan_at(src, w, h, x - 1, y, c) + _chan_at(src, w, h, x - 1, y + 1, c))
				var gy := (_chan_at(src, w, h, x - 1, y + 1, c) + 2.0 * _chan_at(src, w, h, x, y + 1, c) + _chan_at(src, w, h, x + 1, y + 1, c)) \
					- (_chan_at(src, w, h, x - 1, y - 1, c) + 2.0 * _chan_at(src, w, h, x, y - 1, c) + _chan_at(src, w, h, x + 1, y - 1, c))
				var e := clampf(sqrt(gx * gx + gy * gy), 0.0, 1.0)
				data[di + c] = clampi(int(roundf((1.0 - e) * 255.0)), 0, 255)
			di += 4
