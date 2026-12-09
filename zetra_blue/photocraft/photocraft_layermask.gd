@tool
extends RefCounted
## Layer masks for PhotoCraft. A mask is an opaque RGBA8 grey image the size of the canvas, so the brush,
## gradient and fills can paint on it like any layer: white shows the layer, black hides it.


static func create(w: int, h: int, value: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var v := clampf(float(value) / 255.0, 0.0, 1.0)
	img.fill(Color(v, v, v, 1.0))
	return img


## A mask that shows what a selection mask (L8, or null for "everything") covers.
static func from_selection(sel: Image, rect: Rect2i, w: int, h: int) -> Image:
	var out := create(w, h, 0)
	var data := out.get_data()
	var sd: PackedByteArray = sel.get_data() if sel != null else PackedByteArray()
	var r := rect.intersection(Rect2i(0, 0, w, h))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var v := int(sd[y * w + x]) if sel != null else 255
			var i := (y * w + x) * 4
			data[i] = v
			data[i + 1] = v
			data[i + 2] = v
	out.set_data(w, h, false, Image.FORMAT_RGBA8, data)
	return out


## The layer image with its alpha multiplied by the mask.
static func bake(img: Image, mask: Image) -> Image:
	var out := img.duplicate() as Image
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	if mask == null or mask.get_size() != out.get_size() or mask.get_format() != Image.FORMAT_RGBA8:
		return out
	var data := out.get_data()
	var md := mask.get_data()
	for i in range(0, data.size(), 4):
		data[i + 3] = data[i + 3] * md[i] / 255
	out.set_data(out.get_width(), out.get_height(), false, Image.FORMAT_RGBA8, data)
	return out


static func invert(mask: Image) -> void:
	var data := mask.get_data()
	for i in range(0, data.size(), 4):
		data[i] = 255 - data[i]
		data[i + 1] = 255 - data[i + 1]
		data[i + 2] = 255 - data[i + 2]
	mask.set_data(mask.get_width(), mask.get_height(), false, Image.FORMAT_RGBA8, data)


static func encode(mask: Image) -> String:
	return Marshalls.raw_to_base64(mask.save_png_to_buffer())


static func decode(text: String, w: int, h: int) -> Image:
	var img := Image.new()
	if img.load_png_from_buffer(Marshalls.base64_to_raw(text)) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != w or img.get_height() != h:
		return null
	return img
