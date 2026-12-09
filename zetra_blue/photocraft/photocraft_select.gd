@tool
extends RefCounted
## Selection masks for PhotoCraft: freehand / path polygons, magic wand, combine, invert, feather and
## the outline the editor draws. A mask is an L8 image the size of the canvas; 255 is fully selected.

const Filters := preload("res://addons/zetra_blue/photocraft/photocraft_filters.gd")


static func empty(w: int, h: int) -> Image:
	var data := PackedByteArray()
	data.resize(w * h)
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, data)


static func rect(r: Rect2i, w: int, h: int) -> Image:
	var m := empty(w, h)
	var c := r.intersection(Rect2i(0, 0, w, h))
	if c.size.x > 0 and c.size.y > 0:
		m.fill_rect(c, Color.WHITE)
	return m


## Even-odd scanline fill of a closed polygon (pixel centres inside are selected).
static func polygon(pts: PackedVector2Array, w: int, h: int) -> Image:
	var data := PackedByteArray()
	data.resize(w * h)
	var n := pts.size()
	if n >= 3:
		var min_y := pts[0].y
		var max_y := pts[0].y
		for p in pts:
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		for y in range(maxi(0, int(floor(min_y))), mini(h - 1, int(ceil(max_y))) + 1):
			var yc := float(y) + 0.5
			var xs: Array[float] = []
			for i in n:
				var a := pts[i]
				var b := pts[(i + 1) % n]
				if (a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc):
					xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
			xs.sort()
			var k := 0
			while k + 1 < xs.size():
				var x0 := clampi(int(ceil(xs[k] - 0.5)), 0, w)
				var x1 := clampi(int(ceil(xs[k + 1] - 0.5)), 0, w)
				for x in range(x0, x1):
					data[y * w + x] = 255
				k += 2
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, data)


## Magic wand: pixels of `img` within `tol` (0..1, every channel incl. alpha) of the colour at `start`,
## connected to it (4-way) or anywhere on the layer.
static func wand(img: Image, start: Vector2i, tol: float, contiguous: bool) -> Image:
	var src := img
	if src.get_format() != Image.FORMAT_RGBA8:
		src = img.duplicate()
		src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	var data := src.get_data()
	var out := PackedByteArray()
	out.resize(w * h)
	var s := (start.y * w + start.x) * 4
	var tr := int(data[s])
	var tg := int(data[s + 1])
	var tb := int(data[s + 2])
	var ta := int(data[s + 3])
	var t := int(roundf(clampf(tol, 0.0, 1.0) * 255.0))
	if not contiguous:
		for i in w * h:
			var k := i * 4
			if absi(data[k] - tr) <= t and absi(data[k + 1] - tg) <= t and absi(data[k + 2] - tb) <= t and absi(data[k + 3] - ta) <= t:
				out[i] = 255
		return Image.create_from_data(w, h, false, Image.FORMAT_L8, out)
	var stack := PackedInt32Array()
	var first := start.y * w + start.x
	out[first] = 255
	stack.append(first)
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var x := i % w
		var y := i / w
		for dir in 4:
			var nx := x
			var ny := y
			match dir:
				0:
					nx = x - 1
				1:
					nx = x + 1
				2:
					ny = y - 1
				_:
					ny = y + 1
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var j := ny * w + nx
			if out[j] != 0:
				continue
			var k := j * 4
			if absi(data[k] - tr) <= t and absi(data[k + 1] - tg) <= t and absi(data[k + 2] - tb) <= t and absi(data[k + 3] - ta) <= t:
				out[j] = 255
				stack.append(j)
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, out)


## mode: "replace", "add", "sub" or "intersect". `a` is the current mask (null for none).
static func combine(a: Image, b: Image, mode: String) -> Image:
	var w := b.get_width()
	var h := b.get_height()
	var db := b.get_data()
	if mode == "replace" or a == null:
		if mode == "sub" or mode == "intersect":
			return empty(w, h)
		return b
	var da := a.get_data()
	var out := PackedByteArray()
	out.resize(w * h)
	for i in w * h:
		match mode:
			"add":
				out[i] = maxi(da[i], db[i])
			"sub":
				out[i] = da[i] * (255 - db[i]) / 255
			_:
				out[i] = mini(da[i], db[i])
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, out)


static func invert(m: Image) -> Image:
	var data := m.get_data()
	for i in data.size():
		data[i] = 255 - data[i]
	return Image.create_from_data(m.get_width(), m.get_height(), false, Image.FORMAT_L8, data)


## Bounding box of the selected (non-zero) pixels; an empty Rect2i when nothing is selected.
static func bounds(m: Image) -> Rect2i:
	var w := m.get_width()
	var h := m.get_height()
	var data := m.get_data()
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in h:
		var row := y * w
		for x in w:
			if data[row + x] != 0:
				if x < x0:
					x0 = x
				if x > x1:
					x1 = x
				if y < y0:
					y0 = y
				y1 = y
	if x1 < 0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


static func _in(data: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= w or y >= h:
		return false
	return data[y * w + x] > 127


## Outline segments (pairs of canvas points) of the selection, on a grid of `step` px cells so a huge
## selection stays cheap to outline.
static func edges(m: Image, b: Rect2i, step: int) -> PackedVector2Array:
	var w := m.get_width()
	var h := m.get_height()
	var data := m.get_data()
	var out := PackedVector2Array()
	var s := maxi(step, 1)
	var cols := int(ceil(float(b.size.x) / float(s)))
	var rows := int(ceil(float(b.size.y) / float(s)))
	for cy in range(-1, rows + 1):
		for cx in range(-1, cols + 1):
			var ox := b.position.x + cx * s
			var oy := b.position.y + cy * s
			if not _in(data, w, h, ox + s / 2, oy + s / 2):
				continue
			var x0 := float(ox)
			var y0 := float(oy)
			var x1 := float(ox + s)
			var y1 := float(oy + s)
			if not _in(data, w, h, ox - s + s / 2, oy + s / 2):
				out.append(Vector2(x0, y0))
				out.append(Vector2(x0, y1))
			if not _in(data, w, h, ox + s + s / 2, oy + s / 2):
				out.append(Vector2(x1, y0))
				out.append(Vector2(x1, y1))
			if not _in(data, w, h, ox + s / 2, oy - s + s / 2):
				out.append(Vector2(x0, y0))
				out.append(Vector2(x1, y0))
			if not _in(data, w, h, ox + s / 2, oy + s + s / 2):
				out.append(Vector2(x0, y1))
				out.append(Vector2(x1, y1))
	return out


## Soft edge: Gaussian blur of the mask.
static func feather(m: Image, sigma: float) -> Image:
	var w := m.get_width()
	var h := m.get_height()
	var md := m.get_data()
	var rgba := PackedByteArray()
	rgba.resize(w * h * 4)
	for i in w * h:
		rgba[i * 4 + 3] = md[i]
	var tmp := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
	Filters.apply("gaussian", tmp, Rect2i(0, 0, w, h), {"sigma": sigma})
	var td := tmp.get_data()
	var out := PackedByteArray()
	out.resize(w * h)
	for i in w * h:
		out[i] = td[i * 4 + 3]
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, out)
