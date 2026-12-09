@tool
extends RefCounted
## PaintCraft brush stamps (original code). Pixels are straight-alpha RGBA8; painting is "over" blending,
## erasing lowers alpha. Coordinates are texel positions in the layer image.


## Soft round stamp. hardness 1 = hard edge, 0 = fully soft. Returns the touched rectangle.
static func stamp(img: Image, cx: float, cy: float, radius: float, hardness: float, opacity: float, col: Color, erase: bool) -> Rect2i:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var r: float = maxf(radius, 0.5)
	var x0: int = maxi(int(floor(cx - r)), 0)
	var y0: int = maxi(int(floor(cy - r)), 0)
	var x1: int = mini(int(ceil(cx + r)), w - 1)
	var y1: int = mini(int(ceil(cy + r)), h - 1)
	if x1 < x0 or y1 < y0:
		return Rect2i()
	for y in range(y0, y1 + 1):
		var dy: float = (float(y) + 0.5 - cy)
		for x in range(x0, x1 + 1):
			var dx: float = (float(x) + 0.5 - cx)
			var d: float = sqrt(dx * dx + dy * dy) / r
			if d >= 1.0:
				continue
			var a: float = opacity * falloff(d, hardness)
			if a <= 0.0:
				continue
			var dst: Color = img.get_pixel(x, y)
			if erase:
				dst.a = dst.a * (1.0 - a)
				img.set_pixel(x, y, dst)
			else:
				var out_a: float = a + dst.a * (1.0 - a)
				if out_a <= 0.0:
					continue
				var k: float = dst.a * (1.0 - a)
				img.set_pixel(x, y, Color(
					(col.r * a + dst.r * k) / out_a,
					(col.g * a + dst.g * k) / out_a,
					(col.b * a + dst.b * k) / out_a,
					out_a))
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## 1 inside the hard core, smooth fall-off to 0 at the rim. d is distance / radius (0..1).
static func falloff(d: float, hardness: float) -> float:
	if hardness >= 0.999 or d <= hardness:
		return 1.0
	var t: float = (d - hardness) / (1.0 - hardness)
	return 1.0 - t * t * (3.0 - 2.0 * t)
