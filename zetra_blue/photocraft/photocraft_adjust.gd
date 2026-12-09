@tool
extends RefCounted
## Image adjustments for PhotoCraft, ported from the PhotoCraft desktop app (8-bit RGBA path of
## crates/compose/src/adjust: Levels, Hue/Saturation, Posterize, Threshold, Contrast).
## Every function works on one layer image, inside `rect`, and leaves alpha alone.

## key, label, min, max, default, step   (type "bool" is a check box)
const PARAMS := {
	"levels": [
		["in_black", "Input black", 0, 253, 0, 1],
		["gamma", "Midtone gamma", 0.1, 9.99, 1.0, 0.01],
		["in_white", "Input white", 2, 255, 255, 1],
		["out_black", "Output black", 0, 255, 0, 1],
		["out_white", "Output white", 0, 255, 255, 1],
	],
	"huesat": [
		["hue", "Hue (degrees)", -180, 180, 0, 1],
		["sat", "Saturation (%)", -100, 100, 0, 1],
		["light", "Lightness (%)", -100, 100, 0, 1],
		["colorize", "Colorize", false, true, false, 1],
	],
	"contrast": [
		["contrast", "Contrast", -50, 100, 0, 1],
	],
	"posterize": [
		["levels", "Levels", 2, 255, 4, 1],
	],
	"threshold": [
		["level", "Threshold level", 1, 255, 128, 1],
	],
}

const TITLES := {
	"levels": "Levels", "huesat": "Hue/Saturation", "contrast": "Contrast",
	"posterize": "Posterize", "threshold": "Threshold",
}


static func params(kind: String) -> Array:
	return PARAMS.get(kind, [])


static func title(kind: String) -> String:
	return String(TITLES.get(kind, kind.capitalize()))


## Runs one adjustment. `p` maps the keys of PARAMS[kind] to values.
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
		"levels":
			_lut(data, w, r, _levels_lut(float(p.get("in_black", 0)), float(p.get("in_white", 255)),
				float(p.get("gamma", 1.0)), float(p.get("out_black", 0)), float(p.get("out_white", 255))))
		"contrast":
			_lut(data, w, r, _contrast_lut(float(p.get("contrast", 0))))
		"posterize":
			_lut(data, w, r, _posterize_lut(int(p.get("levels", 4))))
		"threshold":
			_threshold(data, w, r, int(p.get("level", 128)))
		"huesat":
			_hue_sat(data, w, r, float(p.get("hue", 0)), float(p.get("sat", 0)) / 100.0,
				float(p.get("light", 0)) / 100.0, bool(p.get("colorize", false)))
		_:
			return
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)


# --- lookup-table adjustments -------------------------------------------------------------------

static func _lut(data: PackedByteArray, w: int, r: Rect2i, lut: PackedByteArray) -> void:
	for y in range(r.position.y, r.end.y):
		var i := (y * w + r.position.x) * 4
		for x in r.size.x:
			data[i] = lut[data[i]]
			data[i + 1] = lut[data[i + 1]]
			data[i + 2] = lut[data[i + 2]]
			i += 4


## Levels' midtone gamma on u in 0..1: u^(1/g), with Photoshop's shadow toe above gamma 1.
static func levels_gamma(u: float, g: float) -> float:
	var c := 1.0 / g
	if g <= 1.0:
		return pow(u, c)
	var a := pow(2.0, g)
	var q := 2.2
	var u1 := pow((1.0 - c / q) / (a * (1.0 - 1.0 / q)), 1.0 / (1.0 - c))
	if u >= u1 or u1 <= 0.0:
		return pow(u, c)
	var b := (a * u1 - pow(u1, c)) / pow(u1, q)
	if is_inf(b) or is_nan(b):
		return pow(u, c)
	return a * u - b * pow(u, q)


static func _whole(x: float) -> float:
	return floorf(x * 255.0 + 0.5) / 255.0


static func _levels_lut(in_black: float, in_white: float, gamma: float, out_black: float, out_white: float) -> PackedByteArray:
	var lut := PackedByteArray()
	lut.resize(256)
	var ib := in_black / 255.0
	var iw := in_white / 255.0
	var ob := out_black / 255.0
	var ow := out_white / 255.0
	var rng := maxf(iw - ib, 1e-6)
	for i in 256:
		var v := float(i) / 255.0
		var u := floorf(clampf((v - ib) / rng, 0.0, 1.0) * 255.0 + 0.5 + 1e-3) / 255.0
		var t := _whole(levels_gamma(u, maxf(gamma, 0.01)))
		lut[i] = clampi(int(roundf(_whole(ob + t * (ow - ob)) * 255.0)), 0, 255)
	return lut


## Modern Contrast: a cubic Hermite S-curve pivoting at 0.5 (end slope 1 - c/128, centre 1 + c/128).
static func _contrast_curve(v: float, contrast: float) -> float:
	if contrast == 0.0:
		return v
	var k := contrast / 128.0
	var end := 1.0 - k
	var mid := 1.0 + k
	v = clampf(v, 0.0, 1.0)
	if v <= 0.5:
		return _hermite_half(v / 0.5, end, mid)
	return 1.0 - _hermite_half((1.0 - v) / 0.5, end, mid)


static func _hermite_half(t: float, end: float, mid: float) -> float:
	return end * 0.5 * (t * t * t - 2.0 * t * t + t) + (-2.0 * t * t * t + 3.0 * t * t) * 0.5 + mid * 0.5 * (t * t * t - t * t)


static func _contrast_lut(contrast: float) -> PackedByteArray:
	var lut := PackedByteArray()
	lut.resize(256)
	for i in 256:
		lut[i] = clampi(int(roundf(clampf(_contrast_curve(float(i) / 255.0, contrast), 0.0, 1.0) * 255.0)), 0, 255)
	return lut


## Photoshop posterize: n equal input bins over 0..255, output levels floor(k * 255 / (n - 1)).
static func _posterize_lut(levels: int) -> PackedByteArray:
	var lut := PackedByteArray()
	lut.resize(256)
	var n := float(clampi(levels, 2, 255))
	for i in 256:
		var bin := minf(floorf(float(i) * n / 256.0), n - 1.0)
		lut[i] = clampi(int(floorf(bin * 255.0 / (n - 1.0))), 0, 255)
	return lut


# --- threshold -----------------------------------------------------------------------------------

## White when 30 R + 59 G + 11 B exceeds 100 t - 50 (Photoshop's 8-bit rule).
static func _threshold(data: PackedByteArray, w: int, r: Rect2i, level: int) -> void:
	var limit := 100 * clampi(level, 1, 255) - 50
	for y in range(r.position.y, r.end.y):
		var i := (y * w + r.position.x) * 4
		for x in r.size.x:
			var v := 255 if 30 * data[i] + 59 * data[i + 1] + 11 * data[i + 2] > limit else 0
			data[i] = v
			data[i + 1] = v
			data[i + 2] = v
			i += 4


# --- hue / saturation ----------------------------------------------------------------------------

static func rgb_to_hsl(c: Vector3) -> Vector3:
	var mx := maxf(c.x, maxf(c.y, c.z))
	var mn := minf(c.x, minf(c.y, c.z))
	var l := (mx + mn) / 2.0
	if absf(mx - mn) < 1e-7:
		return Vector3(0.0, 0.0, l)
	var d := mx - mn
	var s := d / (2.0 - mx - mn) if l > 0.5 else d / (mx + mn)
	var h: float
	if mx == c.x:
		h = fposmod((c.y - c.z) / d, 6.0)
	elif mx == c.y:
		h = (c.z - c.x) / d + 2.0
	else:
		h = (c.x - c.y) / d + 4.0
	return Vector3(h / 6.0, s, l)


static func _hue_channel(t: float, p: float, q: float) -> float:
	t = fposmod(t, 1.0)
	if t < 1.0 / 6.0:
		return p + (q - p) * 6.0 * t
	if t < 0.5:
		return q
	if t < 2.0 / 3.0:
		return p + (q - p) * (2.0 / 3.0 - t) * 6.0
	return p


static func hsl_to_rgb(h: float, s: float, l: float) -> Vector3:
	if s <= 0.0:
		return Vector3(l, l, l)
	var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
	var p := 2.0 * l - q
	return Vector3(_hue_channel(h + 1.0 / 3.0, p, q), _hue_channel(h, p, q), _hue_channel(h - 1.0 / 3.0, p, q))


static func _lighten(v: float, l: float) -> float:
	return v + (1.0 - v) * l if l > 0.0 else v * (1.0 + l)


## hue in degrees, s and l in -1..1. Lightness is applied first, then the hue turns and the
## saturation scales (raising divides by 1 - s, lowering multiplies by 1 + s). Colorize sets the
## hue and saturation instead.
static func _hue_sat(data: PackedByteArray, w: int, r: Rect2i, hue: float, s: float, l: float, colorize: bool) -> void:
	for y in range(r.position.y, r.end.y):
		var i := (y * w + r.position.x) * 4
		for x in r.size.x:
			var c := Vector3(data[i], data[i + 1], data[i + 2]) / 255.0
			var out: Vector3
			if colorize:
				var hsl0 := rgb_to_hsl(c)
				out = hsl_to_rgb(fposmod(hue, 360.0) / 360.0, minf(absf(s), 1.0), _lighten(hsl0.z, l))
			else:
				var lc := Vector3(_lighten(c.x, l), _lighten(c.y, l), _lighten(c.z, l))
				var hsl := rgb_to_hsl(lc)
				var hh := fposmod(hsl.x + hue / 360.0, 1.0)
				var ss := hsl.y / maxf(1.0 - s, 1.0 / 512.0) if s > 0.0 else hsl.y * (1.0 + s)
				out = hsl_to_rgb(hh, clampf(ss, 0.0, 1.0), hsl.z)
			data[i] = clampi(int(roundf(out.x * 255.0)), 0, 255)
			data[i + 1] = clampi(int(roundf(out.y * 255.0)), 0, 255)
			data[i + 2] = clampi(int(roundf(out.z * 255.0)), 0, 255)
			i += 4
