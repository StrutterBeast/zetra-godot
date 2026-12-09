@tool
extends RefCounted
## Brush tip helpers for PhotoCraft: turns an image into a brush tip, and reads Photoshop .abr files.
##
## A tip is an RGBA8 image whose ALPHA is the brush shape (255 = paint, 0 = nothing), cropped to the
## shape and at most MAX_TIP pixels wide or tall. Images with transparency use their alpha; images
## without (a JPG, a flat PNG) use brightness, so a black shape on white paints and white is empty.

const MAX_TIP := 256


## Returns the tip for an image, or null when the image has no visible shape.
static func tip_from_image(src: Image) -> Image:
	if src == null or src.is_empty():
		return null
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var n := w * h
	var use_alpha := false
	for i in range(n):
		if data[i * 4 + 3] < 250:
			use_alpha = true
			break
	var mask := PackedByteArray()
	mask.resize(n)
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for i in range(n):
		var p := i * 4
		var v: int
		if use_alpha:
			v = data[p + 3]
		else:
			v = int(255.0 * (1.0 - (0.299 * float(data[p]) + 0.587 * float(data[p + 1]) + 0.114 * float(data[p + 2])) / 255.0))
		mask[i] = v
		if v > 8:
			var x := i % w
			var y := i / w
			x0 = mini(x0, x)
			x1 = maxi(x1, x)
			y0 = mini(y0, y)
			y1 = maxi(y1, y)
	if x1 < 0:
		return null
	var cw := x1 - x0 + 1
	var ch := y1 - y0 + 1
	var out := PackedByteArray()
	out.resize(cw * ch * 4)
	out.fill(0)
	for y in range(ch):
		for x in range(cw):
			out[(y * cw + x) * 4 + 3] = mask[(y0 + y) * w + (x0 + x)]
	var tip := Image.create_from_data(cw, ch, false, Image.FORMAT_RGBA8, out)
	var m := maxi(cw, ch)
	if m > MAX_TIP:
		var k := float(MAX_TIP) / float(m)
		tip.resize(maxi(1, int(round(float(cw) * k))), maxi(1, int(round(float(ch) * k))), Image.INTERPOLATE_LANCZOS)
	return tip


## Brush tip images from a Photoshop .abr file (version 6 and newer, sampled brushes only).
## Returns an empty array when nothing could be read; it never throws on a bad file.
static func read_abr(path: String) -> Array:
	var out: Array = []
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 12:
		return out
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	s.data_array = bytes
	var ver := s.get_u16()
	var sub := s.get_u16()
	if ver < 6:
		return out
	while s.get_position() + 12 <= bytes.size():
		var sig := s.get_string(4)
		var tag := s.get_string(4)
		var length := s.get_u32()
		var end := s.get_position() + length
		if sig != "8BIM" or end > bytes.size():
			break
		if tag == "samp":
			_read_samples(s, end, sub, bytes.size(), out)
		s.seek(end)
	return out


static func _read_samples(s: StreamPeerBuffer, end: int, sub: int, total: int, out: Array) -> void:
	while s.get_position() + 8 < end:
		var size := s.get_u32()
		if size == 0:
			break
		var brush_end := s.get_position() + ((size + 3) & ~3)
		if brush_end > total:
			break
		var name_len := s.get_u8()
		s.seek(s.get_position() + name_len)
		s.seek(s.get_position() + (10 if sub == 1 else 264))
		var top := s.get_32()
		var left := s.get_32()
		var bottom := s.get_32()
		var right := s.get_32()
		var depth := s.get_u16()
		var comp := s.get_u8()
		var w := right - left
		var h := bottom - top
		if w > 0 and h > 0 and w <= 4096 and h <= 4096 and (depth == 8 or depth == 16) and s.get_position() < brush_end:
			var img := _read_pixels(s, w, h, depth / 8, comp, brush_end)
			if img != null:
				var tip := tip_from_image(img)
				if tip != null:
					out.append(tip)
		s.seek(brush_end)


static func _read_pixels(s: StreamPeerBuffer, w: int, h: int, bpp: int, comp: int, limit: int) -> Image:
	var row := w * bpp
	var raw := PackedByteArray()
	if comp == 0:
		if s.get_position() + row * h > limit:
			return null
		raw = s.get_data(row * h)[1]
	else:
		var lens: Array[int] = []
		for i in range(h):
			lens.append(s.get_u16())
		for i in range(h):
			var line_end := s.get_position() + lens[i]
			if line_end > limit:
				return null
			var line := PackedByteArray()
			while s.get_position() < line_end and line.size() < row:
				var c := s.get_8()
				if c >= 0:
					var cnt := c + 1
					if s.get_position() + cnt > line_end:
						break
					line.append_array(s.get_data(cnt)[1])
				elif c != -128:
					var v := s.get_u8()
					for k in range(1 - c):
						line.append(v)
			line.resize(row)
			raw.append_array(line)
	var px := PackedByteArray()
	px.resize(w * h)
	var edge := 0.0
	var edge_n := 0
	for i in range(w * h):
		var v: int = raw[i * bpp]
		px[i] = v
		var x := i % w
		var y := i / w
		if x == 0 or y == 0 or x == w - 1 or y == h - 1:
			edge += float(v)
			edge_n += 1
	# Brush tips are normally empty (0) at the border. If the border is bright the data is inverted.
	var invert := edge_n > 0 and edge / float(edge_n) > 128.0
	var rgba := PackedByteArray()
	rgba.resize(w * h * 4)
	rgba.fill(0)
	for i in range(w * h):
		rgba[i * 4 + 3] = 255 - px[i] if invert else px[i]
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
