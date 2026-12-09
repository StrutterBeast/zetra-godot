@tool
extends RefCounted
## Retouching tools for PhotoCraft, ported from the PhotoCraft desktop app (crates/algo/src/retouch.rs):
## Dodge, Burn, Sponge, Blur and Sharpen. The editor's brush decides where and how strongly each dab
## applies (`eff`, 0..1, never compounding inside one stroke); the functions here decide what happens
## to the pixel.

const TOOLS: Array[String] = ["dodge", "burn", "sponge", "blur_t", "sharpen", "clone", "heal", "smudge"]
const RANGES: Array[String] = ["midtones", "shadows", "highlights"]


static func is_retouch_tool(id: String) -> bool:
	return TOOLS.has(id)


static func luma(c: Vector3) -> float:
	return 0.299 * c.x + 0.587 * c.y + 0.114 * c.z


## The dodge / burn transfer for one value v (0..1) with strength e (0..1).
static func tone_curve(v: float, e: float, range_id: String, burn: bool) -> float:
	v = maxf(v, 0.0)
	e = clampf(e, 0.0, 1.0)
	var vc := minf(v, 1.0)
	match range_id:
		"shadows":
			if burn:
				return v - e * pow(1.0 - vc, 2.0) * v
			return v + e * pow(1.0 - vc, 2.0) * (1.0 - vc)
		"highlights":
			if burn:
				return v - e * pow(vc, 2.0) * v
			return v + e * pow(vc, 2.0) * (1.0 - vc)
	# midtones: a gamma bend weighted to peak at mid-grey; 0 and 1 stay put
	var w := clampf(4.0 * v * (1.0 - v), 0.0, 1.0)
	if burn:
		return v + w * (pow(vc, 1.0 + e) - v)
	return v + w * (pow(vc, 1.0 / (1.0 + e)) - v)


## Pulls an RGB triple back into 0..1 towards its luma instead of clipping each channel.
static func compress_gamut(c: Vector3, l: float) -> Vector3:
	l = clampf(l, 0.0, 1.0)
	var lo := minf(c.x, minf(c.y, c.z))
	var hi := maxf(c.x, maxf(c.y, c.z))
	var t := 1.0
	if hi > 1.0 and hi - l > 1e-9:
		t = minf(t, (1.0 - l) / (hi - l))
	if lo < 0.0 and l - lo > 1e-9:
		t = minf(t, l / (l - lo))
	var g := Vector3(l, l, l)
	return g + (c - g) * t


## Dodge or burn one colour; the curve runs on luma and the colour is scaled to it (Protect Tones).
static func dodge_burn(c: Vector3, e: float, range_id: String, burn: bool) -> Vector3:
	if e <= 0.0:
		return c
	var l := luma(c)
	var nl := tone_curve(l, e, range_id, burn)
	var out := Vector3(nl, nl, nl)
	if l > 1e-6:
		out = c * (nl / l)
	return compress_gamut(out, nl)


static func saturation(c: Vector3) -> float:
	var lo := minf(c.x, minf(c.y, c.z))
	var hi := maxf(c.x, maxf(c.y, c.z))
	if hi <= 1e-6:
		return 0.0
	return clampf((hi - lo) / hi, 0.0, 1.0)


## Moves a colour away from (saturate) or towards its luma grey; the change is damped where it would clip.
static func sponge(c: Vector3, amount: float, saturate: bool) -> Vector3:
	var a := clampf(amount, 0.0, 1.0)
	if a <= 0.0:
		return c
	var s := saturation(c)
	a *= (1.0 - s) if saturate else (0.25 + 0.75 * s)
	var l := luma(c)
	var k := 1.0 + a if saturate else 1.0 - a
	var g := Vector3(l, l, l)
	return compress_gamut(g + (c - g) * k, l)


## 3 x 3 weighted blur (1 2 1 / 2 4 2 / 1 2 1) around x, y of `src`, colour weighted by alpha, edges clamped.
static func blur3(src: Image, x: int, y: int) -> Color:
	var w := src.get_width()
	var h := src.get_height()
	var sum := Vector3.ZERO
	var sa := 0.0
	var wsum := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var wt := float((2 - absi(dx)) * (2 - absi(dy)))
			var p := src.get_pixel(clampi(x + dx, 0, w - 1), clampi(y + dy, 0, h - 1))
			sum += Vector3(p.r, p.g, p.b) * (p.a * wt)
			sa += p.a * wt
			wsum += wt
	if sa <= 1e-6:
		return src.get_pixel(x, y)
	return Color(sum.x / sa, sum.y / sa, sum.z / sa, sa / wsum)


## One pixel of a retouch dab. `base` is the pixel before the stroke, `eff` the stroke's coverage at it
## (0..1), `strength` the Exposure / Strength option (0..1). Returns the new colour.
static func apply_px(tool_id: String, base: Color, eff: float, strength: float, range_id: String, saturate: bool, base_img: Image, x: int, y: int) -> Color:
	if base.a <= 0.0 and tool_id != "blur_t":
		return base
	var c := Vector3(base.r, base.g, base.b)
	match tool_id:
		"dodge":
			var d := dodge_burn(c, strength * eff, range_id, false)
			return Color(clampf(d.x, 0.0, 1.0), clampf(d.y, 0.0, 1.0), clampf(d.z, 0.0, 1.0), base.a)
		"burn":
			var b := dodge_burn(c, strength * eff, range_id, true)
			return Color(clampf(b.x, 0.0, 1.0), clampf(b.y, 0.0, 1.0), clampf(b.z, 0.0, 1.0), base.a)
		"sponge":
			var s := sponge(c, strength * eff, saturate)
			return Color(clampf(s.x, 0.0, 1.0), clampf(s.y, 0.0, 1.0), clampf(s.z, 0.0, 1.0), base.a)
		"blur_t":
			return base.lerp(blur3(base_img, x, y), clampf(strength * 2.0 * eff, 0.0, 1.0))
		"sharpen":
			var bl := blur3(base_img, x, y)
			var amt := strength * 2.0 * eff
			return Color(clampf(base.r + amt * (base.r - bl.r), 0.0, 1.0), clampf(base.g + amt * (base.g - bl.g), 0.0, 1.0),
				clampf(base.b + amt * (base.b - bl.b), 0.0, 1.0), base.a)
	return base


## Bilinear sample of a down-scaled copy of an image (the low frequencies Healing keeps), at canvas pixel x, y.
static func low_at(small: Image, scale: float, x: int, y: int) -> Color:
	var u := (float(x) + 0.5) / scale - 0.5
	var v := (float(y) + 0.5) / scale - 0.5
	var x0 := int(floor(u))
	var y0 := int(floor(v))
	var fx := u - float(x0)
	var fy := v - float(y0)
	var w := small.get_width()
	var h := small.get_height()
	var c00 := small.get_pixel(clampi(x0, 0, w - 1), clampi(y0, 0, h - 1))
	var c10 := small.get_pixel(clampi(x0 + 1, 0, w - 1), clampi(y0, 0, h - 1))
	var c01 := small.get_pixel(clampi(x0, 0, w - 1), clampi(y0 + 1, 0, h - 1))
	var c11 := small.get_pixel(clampi(x0 + 1, 0, w - 1), clampi(y0 + 1, 0, h - 1))
	return c00.lerp(c10, fx).lerp(c01.lerp(c11, fx), fy)


## Healing: the source's fine detail (source minus its low frequencies) on the destination's low
## frequencies, so texture is copied while colour and light match the surroundings.
static func heal_px(src: Color, src_low: Color, dst_low: Color) -> Color:
	return Color(clampf(src.r - src_low.r + dst_low.r, 0.0, 1.0), clampf(src.g - src_low.g + dst_low.g, 0.0, 1.0),
		clampf(src.b - src_low.b + dst_low.b, 0.0, 1.0), src.a)


## Straight-alpha lerp that weights colour by alpha, so a clear pixel does not tint its neighbour.
static func lerp_px(a: Color, b: Color, t: float) -> Color:
	var out_a := lerpf(a.a, b.a, t)
	if out_a <= 1e-6:
		return Color(0, 0, 0, 0)
	var wa := a.a * (1.0 - t)
	var wb := b.a * t
	return Color((a.r * wa + b.r * wb) / out_a, (a.g * wa + b.g * wb) / out_a, (a.b * wa + b.b * wb) / out_a, out_a)


## One Smudge dab: pixels under the brush take the colour from one step back along the stroke
## (`c - prev`), so colour is dragged forward. `sel` (L8 selection mask or null) limits it.
static func smudge_dab(img: Image, c: Vector2, prev: Vector2, radius: float, hardness: float, strength: float, bounds: Rect2i, sel: Image) -> void:
	var d := c - prev
	if d.length_squared() < 0.0001:
		return
	var rect := Rect2i(int(floor(c.x - radius)) - 1, int(floor(c.y - radius)) - 1, int(ceil(2.0 * radius)) + 3, int(ceil(2.0 * radius)) + 3)
	var work := rect.intersection(bounds)
	if work.size.x <= 0 or work.size.y <= 0:
		return
	var read := work.grow(int(ceil(d.length())) + 2).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	var snap := img.get_region(read)
	var edge := radius * (1.0 - hardness)
	for y in range(work.position.y, work.end.y):
		for x in range(work.position.x, work.end.x):
			var dist := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if dist > radius:
				continue
			var a := 1.0
			if edge > 0.0 and dist > radius - edge:
				a = clampf((radius - dist) / edge, 0.0, 1.0)
			a *= strength
			if sel != null:
				a *= sel.get_pixel(x, y).r
			if a <= 0.0:
				continue
			var sx := clampi(int(roundf(x - d.x)), read.position.x, read.end.x - 1) - read.position.x
			var sy := clampi(int(roundf(y - d.y)), read.position.y, read.end.y - 1) - read.position.y
			var cur := snap.get_pixel(x - read.position.x, y - read.position.y)
			img.set_pixel(x, y, lerp_px(cur, snap.get_pixel(sx, sy), a))
