@tool
extends RefCounted
## File > Open for PhotoCraft: layered files (Photoshop .psd, Krita .kra, OpenRaster .ora) and animated .gif.
## Plain images (png, jpg, webp, bmp, tga) are opened by the editor itself.
##
## read(path) returns a Dictionary:
##   {"ok": true, "w": int, "h": int, "layers": Array, "note": String}        or   {"ok": false, "msg": String}
## Each layer: {"name", "img" (RGBA8, canvas size), "opacity" 0..1, "visible", "blend" (PhotoCraft id)}
## A GIF also returns "fps" and "length", and each layer has "in" and "out" (the frames it is shown), so the
## animation plays on the timeline.

const Exporter := preload("res://addons/zetra_blue/photocraft/photocraft_export.gd")
const MAX_PIXELS := 36000000
const MAX_GIF_FRAMES := 200

const KRA_EXTRA := {
	"soft_light_svg": "soft_light", "soft_light_pegtop_delphi": "soft_light", "soft_light_ifs_illusions": "soft_light",
	"hard_mix_photoshop": "hard_mix", "hard_mix_softer_photoshop": "hard_mix", "difference": "difference",
	"luminosity": "luminosity", "color_burn": "color_burn", "color_dodge": "color_dodge",
}


static func read(path: String) -> Dictionary:
	match path.get_extension().to_lower():
		"psd":
			return read_psd(path)
		"kra":
			return read_kra(path)
		"ora":
			return read_ora(path)
		"gif":
			return read_gif(path)
	return _fail("PhotoCraft cannot open .%s files." % path.get_extension())


static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "msg": msg}


static func _reverse(map: Dictionary) -> Dictionary:
	var out := {}
	for k in map:
		out[String(map[k])] = String(k)
	return out


static func _blank(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


## Puts a picture on a transparent canvas at (x, y).
static func _on_canvas(src: Image, w: int, h: int, x: int, y: int) -> Image:
	var c := _blank(w, h)
	if src != null and not src.is_empty():
		var s := src.duplicate() as Image
		s.convert(Image.FORMAT_RGBA8)
		c.blend_rect(s, Rect2i(0, 0, s.get_width(), s.get_height()), Vector2i(x, y))
	return c


# --- PackBits (Photoshop RLE) -----------------------------------------------------------------

static func _unpack_row(s: StreamPeerBuffer, count: int, out_len: int) -> PackedByteArray:
	var end := s.get_position() + count
	var line := PackedByteArray()
	while s.get_position() < end and line.size() < out_len:
		var c := s.get_8()
		if c >= 0:
			var n := c + 1
			if s.get_position() + n > end:
				break
			line.append_array(s.get_data(n)[1])
		elif c != -128:
			var v := s.get_u8()
			for k in range(1 - c):
				line.append(v)
	s.seek(end)
	line.resize(out_len)
	return line


# --- PSD --------------------------------------------------------------------------------------

static func read_psd(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 40:
		return _fail("Could not read %s." % path.get_file())
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	s.data_array = bytes
	if s.get_string(4) != "8BPS":
		return _fail("%s is not a Photoshop file." % path.get_file())
	if s.get_u16() != 1:
		return _fail("Large Photoshop files (.psb) cannot be opened yet.")
	s.seek(12)
	var channels := s.get_u16()
	var h := s.get_u32()
	var w := s.get_u32()
	var depth := s.get_u16()
	var mode := s.get_u16()
	if (depth != 8 and depth != 16) or mode != 3:
		return _fail("Only RGB Photoshop files in 8 or 16 bits can be opened (this one is %d-bit, colour mode %d). In Photoshop, use Image > Mode > RGB Color and 16 Bits/Channel, then save again." % [depth, mode])
	var bpp := depth / 8
	if w <= 0 or h <= 0 or w * h > MAX_PIXELS:
		return _fail("This picture is too large to open (%d x %d)." % [w, h])
	s.seek(s.get_position() + s.get_u32())     # colour mode data
	s.seek(s.get_position() + s.get_u32())     # image resources
	var lm_len := s.get_u32()
	var lm_end := s.get_position() + lm_len
	var layers: Array = []
	var skipped := 0
	var blend_back := _reverse(Exporter.PSD_BLEND)
	if lm_len > 0:
		var li_len := s.get_u32()
		if li_len > 0:
			var count := absi(s.get_16())
			var recs: Array = []
			for i in range(count):
				if s.get_position() >= bytes.size():
					break
				recs.append(_psd_record(s))
			for r in recs:
				var rec: Dictionary = r
				var lw: int = int(rec["right"]) - int(rec["left"])
				var lh: int = int(rec["bottom"]) - int(rec["top"])
				var planes := {}
				var ok := true
				for ch in (rec["chans"] as Array):
					var start := s.get_position()
					var ln: int = ch[1]
					if ln >= 2 and lw > 0 and lh > 0:
						var comp := s.get_u16()
						var plane := _psd_plane(s, comp, lw, lh, ln - 2, bpp)
						if plane.is_empty():
							ok = false
						else:
							planes[int(ch[0])] = plane
					s.seek(start + ln)
				if lw <= 0 or lh <= 0:
					continue                                   # folders, adjustment layers: no pixels
				if not ok or not planes.has(0) or not planes.has(1) or not planes.has(2) or lw * lh > MAX_PIXELS:
					skipped += 1
					continue
				var n := lw * lh
				var rgba := PackedByteArray()
				rgba.resize(n * 4)
				if bpp == 2:
					var full := _psd16_full(planes)
					for id in planes.keys():
						planes[id] = _to8(planes[id] as PackedByteArray, n, full)
				var pr: PackedByteArray = planes[0]
				var pg: PackedByteArray = planes[1]
				var pb: PackedByteArray = planes[2]
				var pa: PackedByteArray = planes.get(-1, PackedByteArray())
				var has_a := not pa.is_empty()
				for i in range(n):
					var q := i * 4
					rgba[q] = pr[i]
					rgba[q + 1] = pg[i]
					rgba[q + 2] = pb[i]
					rgba[q + 3] = pa[i] if has_a else 255
				var piece := Image.create_from_data(lw, lh, false, Image.FORMAT_RGBA8, rgba)
				layers.append({
					"name": String(rec["name"]),
					"img": _on_canvas(piece, w, h, int(rec["left"]), int(rec["top"])),
					"opacity": float(rec["opacity"]) / 255.0,
					"visible": (int(rec["flags"]) & 2) == 0,
					"blend": String(blend_back.get(String(rec["key"]), "normal")),
				})
	if layers.is_empty():
		s.seek(lm_end)
		var merged := _psd_merged(s, bytes.size(), w, h, channels, bpp)
		if merged == null:
			return _fail("No layers could be read from %s." % path.get_file())
		layers.append({"name": "Background", "img": merged, "opacity": 1.0, "visible": true, "blend": "normal"})
		return {"ok": true, "w": w, "h": h, "layers": layers, "note": "Opened the flattened picture (the file has no readable layers)."}
	var note := ""
	if skipped > 0:
		note = "%d layer%s could not be read and %s left out." % [skipped, "" if skipped == 1 else "s", "was" if skipped == 1 else "were"]
	if bpp == 2:
		note = (note + "  " if note != "" else "") + "16-bit file: opened in 8-bit (PhotoCraft edits in 8-bit)."
	return {"ok": true, "w": w, "h": h, "layers": layers, "note": note}


## Photoshop 16-bit channels run 0..32768; files from some other programs use the full 0..65535.
## If any value is above 32768 the file must be the second kind.
static func _psd16_full(planes: Dictionary) -> int:
	var top := 0
	for id in planes:
		var pl: PackedByteArray = planes[id]
		var i := 0
		while i + 1 < pl.size():
			var v := (int(pl[i]) << 8) | int(pl[i + 1])
			if v > top:
				top = v
			i += 2
	return 32768 if top <= 32768 else 65535


## 16-bit big-endian samples to 8-bit.
static func _to8(plane: PackedByteArray, n: int, full: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n)
	for i in range(n):
		var v := (int(plane[i * 2]) << 8) | int(plane[i * 2 + 1])
		out[i] = mini(255, (v * 255 + full / 2) / full)
	return out


static func _psd_record(s: StreamPeerBuffer) -> Dictionary:
	var r := {}
	r["top"] = s.get_32()
	r["left"] = s.get_32()
	r["bottom"] = s.get_32()
	r["right"] = s.get_32()
	var nch := s.get_u16()
	var chans: Array = []
	for i in range(nch):
		var id := s.get_16()
		var ln := s.get_u32()
		chans.append([id, ln])
	r["chans"] = chans
	s.get_string(4)                                  # "8BIM"
	r["key"] = s.get_string(4)
	r["opacity"] = s.get_u8()
	s.get_u8()                                       # clipping
	r["flags"] = s.get_u8()
	s.get_u8()
	var extra_len := s.get_u32()
	var extra_end := s.get_position() + extra_len
	s.seek(s.get_position() + s.get_u32())           # layer mask
	s.seek(s.get_position() + s.get_u32())           # blending ranges
	var nl := s.get_u8()
	var nm := ""
	if nl > 0:
		nm = (s.get_data(nl)[1] as PackedByteArray).get_string_from_utf8()
	var used := 1 + nl
	s.seek(s.get_position() + ((4 - used % 4) % 4))
	while s.get_position() + 12 <= extra_end:
		var sig := s.get_string(4)
		var tag := s.get_string(4)
		var ln2 := s.get_u32()
		var data_end := s.get_position() + ln2
		if sig != "8BIM" and sig != "8B64":
			break
		if tag == "luni" and ln2 >= 4:
			var cnt := s.get_u32()
			if cnt > 0 and cnt * 2 + 4 <= ln2:
				var be: PackedByteArray = s.get_data(cnt * 2)[1]
				var le := PackedByteArray()
				var k := 0
				while k + 1 < be.size():
					le.append(be[k + 1])
					le.append(be[k])
					k += 2
				nm = le.get_string_from_utf16()
		s.seek(data_end + (ln2 & 1))
	s.seek(extra_end)
	r["name"] = nm if nm != "" else "Layer"
	return r


## One channel of a layer, lw * lh bytes. Empty when the compression is not supported (zip).
static func _psd_plane(s: StreamPeerBuffer, comp: int, lw: int, lh: int, avail: int, bpp: int = 1) -> PackedByteArray:
	if comp == 0:
		if avail < lw * lh * bpp:
			return PackedByteArray()
		return s.get_data(lw * lh * bpp)[1]
	if comp == 1:
		var counts: Array[int] = []
		for i in range(lh):
			counts.append(s.get_u16())
		var out := PackedByteArray()
		for i in range(lh):
			out.append_array(_unpack_row(s, counts[i], lw * bpp))
		return out
	return PackedByteArray()


## The flattened picture at the end of the file, for files whose layers cannot be read.
static func _psd_merged(s: StreamPeerBuffer, total: int, w: int, h: int, channels: int, bpp: int = 1) -> Image:
	if s.get_position() + 2 > total or channels < 3:
		return null
	var comp := s.get_u16()
	var n := w * h
	var planes: Array = []
	if comp == 0:
		for c in range(channels):
			if s.get_position() + n * bpp > total:
				return null
			planes.append(s.get_data(n * bpp)[1])
	elif comp == 1:
		var counts: Array[int] = []
		for i in range(h * channels):
			counts.append(s.get_u16())
		for c in range(channels):
			var pl := PackedByteArray()
			for y in range(h):
				pl.append_array(_unpack_row(s, counts[c * h + y], w * bpp))
			planes.append(pl)
	else:
		return null
	if bpp == 2:
		var as_dict := {}
		for c in range(planes.size()):
			as_dict[c] = planes[c]
		var full := _psd16_full(as_dict)
		for c in range(planes.size()):
			planes[c] = _to8(planes[c] as PackedByteArray, n, full)
	var rgba := PackedByteArray()
	rgba.resize(n * 4)
	for i in range(n):
		var q := i * 4
		rgba[q] = (planes[0] as PackedByteArray)[i]
		rgba[q + 1] = (planes[1] as PackedByteArray)[i]
		rgba[q + 2] = (planes[2] as PackedByteArray)[i]
		rgba[q + 3] = (planes[3] as PackedByteArray)[i] if channels >= 4 else 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)


# --- OpenRaster (.ora) ------------------------------------------------------------------------

static func read_ora(path: String) -> Dictionary:
	var zr := ZIPReader.new()
	if zr.open(path) != OK:
		return _fail("Could not open %s." % path.get_file())
	if not zr.file_exists("stack.xml"):
		zr.close()
		return _fail("%s is not an OpenRaster file (no stack.xml)." % path.get_file())
	var p := XMLParser.new()
	p.open_buffer(zr.read_file("stack.xml"))
	var w := 0
	var h := 0
	var found: Array = []
	while p.read() == OK:
		if p.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var nm := p.get_node_name()
		if nm == "image":
			w = int(p.get_named_attribute_value_safe("w"))
			h = int(p.get_named_attribute_value_safe("h"))
		elif nm == "layer":
			found.append({
				"src": p.get_named_attribute_value_safe("src"), "name": p.get_named_attribute_value_safe("name"),
				"x": int(p.get_named_attribute_value_safe("x")), "y": int(p.get_named_attribute_value_safe("y")),
				"opacity": p.get_named_attribute_value_safe("opacity"), "vis": p.get_named_attribute_value_safe("visibility"),
				"op": p.get_named_attribute_value_safe("composite-op")})
	if w <= 0 or h <= 0:
		if zr.file_exists("mergedimage.png"):
			var m := Image.new()
			if m.load_png_from_buffer(zr.read_file("mergedimage.png")) == OK:
				w = m.get_width()
				h = m.get_height()
	if w <= 0 or h <= 0 or w * h > MAX_PIXELS:
		zr.close()
		return _fail("%s has no usable image size." % path.get_file())
	var blend_back := _reverse(Exporter.ORA_BLEND)
	var layers: Array = []
	var skipped := 0
	for i in range(found.size() - 1, -1, -1):          # the file lists the top layer first
		var f: Dictionary = found[i]
		var src := String(f["src"])
		if src == "" or not zr.file_exists(src):
			skipped += 1
			continue
		var img := _decode_picture(zr.read_file(src))
		if img == null:
			skipped += 1
			continue
		var op := String(f["opacity"])
		layers.append({
			"name": String(f["name"]) if String(f["name"]) != "" else "Layer %d" % (layers.size() + 1),
			"img": _on_canvas(img, w, h, int(f["x"]), int(f["y"])),
			"opacity": clampf(float(op) if op != "" else 1.0, 0.0, 1.0),
			"visible": String(f["vis"]) != "hidden",
			"blend": String(blend_back.get(String(f["op"]), "normal")),
		})
	if layers.is_empty() and zr.file_exists("mergedimage.png"):
		var mi := _decode_picture(zr.read_file("mergedimage.png"))
		if mi != null:
			layers.append({"name": "Background", "img": _on_canvas(mi, w, h, 0, 0), "opacity": 1.0, "visible": true, "blend": "normal"})
	zr.close()
	if layers.is_empty():
		return _fail("No layers could be read from %s." % path.get_file())
	var note := "" if skipped == 0 else "%d layer%s could not be read." % [skipped, "" if skipped == 1 else "s"]
	return {"ok": true, "w": w, "h": h, "layers": layers, "note": note}


static func _decode_picture(bytes: PackedByteArray) -> Image:
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) == OK:
		return img
	if img.load_jpg_from_buffer(bytes) == OK:
		return img
	if img.load_webp_from_buffer(bytes) == OK:
		return img
	return null


# --- Krita (.kra) -----------------------------------------------------------------------------

static func read_kra(path: String) -> Dictionary:
	var zr := ZIPReader.new()
	if zr.open(path) != OK:
		return _fail("Could not open %s." % path.get_file())
	if not zr.file_exists("maindoc.xml"):
		zr.close()
		return _fail("%s is not a Krita file (no maindoc.xml)." % path.get_file())
	var p := XMLParser.new()
	p.open_buffer(zr.read_file("maindoc.xml"))
	var w := 0
	var h := 0
	var iname := ""
	var profile := ""
	var found: Array = []
	while p.read() == OK:
		if p.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var nm := p.get_node_name()
		if nm == "IMAGE":
			w = int(p.get_named_attribute_value_safe("width"))
			h = int(p.get_named_attribute_value_safe("height"))
			iname = p.get_named_attribute_value_safe("name")
			profile = p.get_named_attribute_value_safe("profile").to_lower()
		elif nm == "layer":
			found.append({
				"type": p.get_named_attribute_value_safe("nodetype"), "name": p.get_named_attribute_value_safe("name"),
				"file": p.get_named_attribute_value_safe("filename"), "cs": p.get_named_attribute_value_safe("colorspacename"),
				"x": int(p.get_named_attribute_value_safe("x")), "y": int(p.get_named_attribute_value_safe("y")),
				"opacity": p.get_named_attribute_value_safe("opacity"), "vis": p.get_named_attribute_value_safe("visible"),
				"op": p.get_named_attribute_value_safe("compositeop")})
	if w <= 0 or h <= 0 or w * h > MAX_PIXELS:
		zr.close()
		return _fail("%s has no usable image size." % path.get_file())
	var blend_back := _reverse(Exporter.KRA_BLEND)
	for k in KRA_EXTRA:
		blend_back[String(k)] = String(KRA_EXTRA[k])
	var layers: Array = []
	var skipped := 0
	var sixteen := false
	var linear := profile.contains("g10") or profile.contains("linear")   # a linear-light profile needs gamma applied
	for i in range(found.size() - 1, -1, -1):          # Krita lists the top layer first
		var f: Dictionary = found[i]
		if String(f["type"]) == "grouplayer":
			continue
		if String(f["type"]) != "paintlayer":
			skipped += 1
			continue
		var file := "%s/layers/%s" % [iname, String(f["file"])]
		var cs := String(f["cs"])
		if (cs != "RGBA" and cs != "RGBA16") or not zr.file_exists(file):
			skipped += 1                               # CMYK, grayscale, float and similar are not supported
			continue
		if cs == "RGBA16":
			sixteen = true
		var img := _kra_layer(zr.read_file(file), w, h, int(f["x"]), int(f["y"]), linear)
		if img == null:
			skipped += 1
			continue
		var op := String(f["opacity"])
		layers.append({
			"name": String(f["name"]) if String(f["name"]) != "" else "Layer %d" % (layers.size() + 1),
			"img": img,
			"opacity": clampf(float(op) / 255.0 if op != "" else 1.0, 0.0, 1.0),
			"visible": String(f["vis"]) != "0",
			"blend": String(blend_back.get(String(f["op"]), "normal")),
		})
	var note := ""
	if layers.is_empty() and zr.file_exists("mergedimage.png"):
		var mi := _decode_picture(zr.read_file("mergedimage.png"))
		if mi != null:
			layers.append({"name": "Background", "img": _on_canvas(mi, w, h, 0, 0), "opacity": 1.0, "visible": true, "blend": "normal"})
			note = "Opened the flattened picture (no layers could be read; they may use a colour mode PhotoCraft does not support)."
	zr.close()
	if layers.is_empty():
		return _fail("No layers could be read from %s." % path.get_file())
	if note == "" and skipped > 0:
		note = "%d layer%s could not be read (only RGB paint layers in 8 or 16 bits are supported)." % [skipped, "" if skipped == 1 else "s"]
	if sixteen and not layers.is_empty():
		note = (note + "  " if note != "" else "") + "16-bit file: opened in 8-bit (PhotoCraft edits in 8-bit)."
	return {"ok": true, "w": w, "h": h, "layers": layers, "note": note}


## Krita's layer format: a text header, then 64x64 tiles, each stored plane by plane (B, G, R, A), raw or LZF.
static func _kra_layer(data: PackedByteArray, w: int, h: int, ox: int, oy: int, linear: bool = false) -> Image:
	var pos := 0
	var tw := 64
	var th := 64
	var psize := 4
	var ntiles := 0
	while pos < data.size():
		var e := pos
		while e < data.size() and data[e] != 10:
			e += 1
		var line := data.slice(pos, e).get_string_from_ascii()
		pos = e + 1
		var parts := line.split(" ")
		if parts.size() < 2:
			continue
		match parts[0]:
			"TILEWIDTH":
				tw = int(parts[1])
			"TILEHEIGHT":
				th = int(parts[1])
			"PIXELSIZE":
				psize = int(parts[1])
			"DATA":
				ntiles = int(parts[1])
		if parts[0] == "DATA":
			break
	if (psize != 4 and psize != 8) or tw <= 0 or th <= 0 or tw > 512 or th > 512:
		return null
	var lut := PackedByteArray()
	if linear:
		lut.resize(4096)                                   # linear light to sRGB, for 12-bit steps
		for i in range(4096):
			var lv := float(i) / 4095.0
			var sv := lv * 12.92 if lv <= 0.0031308 else 1.055 * pow(lv, 1.0 / 2.4) - 0.055
			lut[i] = clampi(int(round(sv * 255.0)), 0, 255)
	var px := PackedByteArray()
	px.resize(w * h * 4)
	px.fill(0)
	var n := tw * th
	for t in range(ntiles):
		var e2 := pos
		while e2 < data.size() and data[e2] != 10:
			e2 += 1
		if e2 >= data.size():
			break
		var head := data.slice(pos, e2).get_string_from_ascii().split(",")
		pos = e2 + 1
		if head.size() < 4:
			break
		var tx := int(head[0]) + ox
		var ty := int(head[1]) + oy
		var size := int(head[3])
		if size < 1 or pos + size > data.size():
			break
		var flag := data[pos]
		var raw: PackedByteArray
		if flag == 0:
			raw = data.slice(pos + 1, pos + size)
		else:
			raw = _lzf(data, pos + 1, size - 1, n * psize)
		pos += size
		if raw.size() < n * psize:
			continue
		for j in range(th):
			var y := ty + j
			if y < 0 or y >= h:
				continue
			for i in range(tw):
				var x := tx + i
				if x < 0 or x >= w:
					continue
				var k := j * tw + i
				var q := (y * w + x) * 4
				if psize == 4:
					px[q] = raw[2 * n + k] if not linear else lut[int(raw[2 * n + k]) * 16]
					px[q + 1] = raw[n + k] if not linear else lut[int(raw[n + k]) * 16]
					px[q + 2] = raw[k] if not linear else lut[int(raw[k]) * 16]
					px[q + 3] = raw[3 * n + k]
				else:
					# 16-bit: each pixel is B, G, R, A as little-endian 16-bit values; the tile holds one plane per byte.
					var rv := (int(raw[5 * n + k]) << 8) | int(raw[4 * n + k])
					var gv := (int(raw[3 * n + k]) << 8) | int(raw[2 * n + k])
					var bv := (int(raw[1 * n + k]) << 8) | int(raw[k])
					var av := (int(raw[7 * n + k]) << 8) | int(raw[6 * n + k])
					if linear:
						px[q] = lut[rv >> 4]
						px[q + 1] = lut[gv >> 4]
						px[q + 2] = lut[bv >> 4]
					else:
						px[q] = (rv * 255 + 32767) / 65535
						px[q + 1] = (gv * 255 + 32767) / 65535
						px[q + 2] = (bv * 255 + 32767) / 65535
					px[q + 3] = (av * 255 + 32767) / 65535
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, px)


## LZF decompression (the compression Krita uses for its tiles).
static func _lzf(src: PackedByteArray, start: int, len: int, out_len: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(out_len)
	var ip := start
	var ie := start + len
	var op := 0
	while ip < ie and op < out_len:
		var ctrl := int(src[ip])
		ip += 1
		if ctrl < 32:
			var n := ctrl + 1
			if ip + n > ie or op + n > out_len:
				break
			for k in range(n):
				out[op] = src[ip + k]
				op += 1
			ip += n
		else:
			var n2 := ctrl >> 5
			var back := ((ctrl & 0x1f) << 8) + 1
			if n2 == 7:
				if ip >= ie:
					break
				n2 += int(src[ip])
				ip += 1
			if ip >= ie:
				break
			back += int(src[ip])
			ip += 1
			n2 += 2
			var ref := op - back
			if ref < 0 or op + n2 > out_len:
				break
			for k in range(n2):
				out[op] = out[ref + k]
				op += 1
	return out


# --- GIF --------------------------------------------------------------------------------------

static func read_gif(path: String) -> Dictionary:
	var d := FileAccess.get_file_as_bytes(path)
	if d.size() < 14 or d.slice(0, 3).get_string_from_ascii() != "GIF":
		return _fail("%s is not a GIF file." % path.get_file())
	var w := int(d[6]) | (int(d[7]) << 8)
	var h := int(d[8]) | (int(d[9]) << 8)
	if w <= 0 or h <= 0 or w * h > MAX_PIXELS:
		return _fail("This GIF is too large to open (%d x %d)." % [w, h])
	var flags := int(d[10])
	var pos := 13
	var gtable := PackedByteArray()
	if flags & 0x80:
		var tsize := 3 * (1 << ((flags & 7) + 1))
		gtable = d.slice(pos, pos + tsize)
		pos += tsize
	var canvas := PackedByteArray()
	canvas.resize(w * h * 4)
	canvas.fill(0)
	var frames: Array = []
	var delays: Array[int] = []
	var delay := 10
	var transp := -1
	var disposal := 0
	var dropped := 0
	while pos < d.size():
		var b := int(d[pos])
		pos += 1
		if b == 0x3B:
			break
		if b == 0x21:
			var label := int(d[pos])
			pos += 1
			if label == 0xF9 and pos + 5 < d.size():
				var pk := int(d[pos + 1])
				disposal = (pk >> 2) & 7
				delay = int(d[pos + 2]) | (int(d[pos + 3]) << 8)
				transp = int(d[pos + 4]) if (pk & 1) != 0 else -1
			while pos < d.size():                          # skip the extension's sub-blocks
				var bl := int(d[pos])
				pos += 1
				if bl == 0:
					break
				pos += bl
			continue
		if b != 0x2C or pos + 9 > d.size():
			break
		var fx := int(d[pos]) | (int(d[pos + 1]) << 8)
		var fy := int(d[pos + 2]) | (int(d[pos + 3]) << 8)
		var fw := int(d[pos + 4]) | (int(d[pos + 5]) << 8)
		var fh := int(d[pos + 6]) | (int(d[pos + 7]) << 8)
		var fl := int(d[pos + 8])
		pos += 9
		var table := gtable
		if fl & 0x80:
			var ts := 3 * (1 << ((fl & 7) + 1))
			table = d.slice(pos, pos + ts)
			pos += ts
		var min_code := int(d[pos])
		pos += 1
		var lzw := PackedByteArray()
		while pos < d.size():
			var bl2 := int(d[pos])
			pos += 1
			if bl2 == 0:
				break
			lzw.append_array(d.slice(pos, pos + bl2))
			pos += bl2
		if frames.size() >= MAX_GIF_FRAMES:
			dropped += 1
			continue
		var idx := _gif_lzw(lzw, min_code, fw * fh)
		if idx.size() < fw * fh:
			idx.resize(fw * fh)
		var before := canvas.duplicate() if disposal == 3 else PackedByteArray()
		var rows: Array[int] = []
		if fl & 0x40:
			for r in range(0, fh, 8):
				rows.append(r)
			for r in range(4, fh, 8):
				rows.append(r)
			for r in range(2, fh, 4):
				rows.append(r)
			for r in range(1, fh, 2):
				rows.append(r)
		else:
			for r in range(fh):
				rows.append(r)
		for ri in range(fh):
			var y := fy + rows[ri]
			if y < 0 or y >= h:
				continue
			for x in range(fw):
				var cx := fx + x
				if cx < 0 or cx >= w:
					continue
				var ci := int(idx[ri * fw + x])
				if ci == transp or ci * 3 + 2 >= table.size():
					continue
				var q := (y * w + cx) * 4
				canvas[q] = table[ci * 3]
				canvas[q + 1] = table[ci * 3 + 1]
				canvas[q + 2] = table[ci * 3 + 2]
				canvas[q + 3] = 255
		frames.append(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, canvas.duplicate()))
		delays.append(delay if delay > 0 else 10)
		if disposal == 2:
			for y in range(maxi(0, fy), mini(h, fy + fh)):
				for x in range(maxi(0, fx), mini(w, fx + fw)):
					var q2 := (y * w + x) * 4
					canvas[q2] = 0
					canvas[q2 + 1] = 0
					canvas[q2 + 2] = 0
					canvas[q2 + 3] = 0
		elif disposal == 3 and not before.is_empty():
			canvas = before
		transp = -1
		disposal = 0
	if frames.is_empty():
		return _fail("No pictures could be read from %s." % path.get_file())
	# Frame rate: the most common delay. Each picture is then shown for as many frames as its delay needs.
	var counts := {}
	var common := 10
	var best := 0
	for dl in delays:
		counts[dl] = int(counts.get(dl, 0)) + 1
		if int(counts[dl]) > best:
			best = int(counts[dl])
			common = dl
	var fps := clampi(int(round(100.0 / float(common))), 1, 60)
	var layers: Array = []
	var cum := 0
	for i in range(frames.size()):
		var dur := maxi(1, int(round(float(delays[i]) * float(fps) / 100.0)))
		layers.append({"name": "Frame %d" % (i + 1), "img": frames[i], "opacity": 1.0, "visible": true, "blend": "normal",
			"in": cum, "out": cum + dur - 1})
		cum += dur
	var note := "GIF opened as %d layers (one per picture) on the timeline at %d fps." % [frames.size(), fps]
	if dropped > 0:
		note += "  Only the first %d pictures were read." % MAX_GIF_FRAMES
	return {"ok": true, "w": w, "h": h, "layers": layers, "fps": fps, "length": cum - 1, "note": note}


## GIF LZW decoder: returns palette indices.
static func _gif_lzw(data: PackedByteArray, min_code: int, npix: int) -> PackedByteArray:
	var out := PackedByteArray()
	if min_code < 2 or min_code > 8:
		return out
	var clear := 1 << min_code
	var eoi := clear + 1
	var prefix := PackedInt32Array()
	prefix.resize(4096)
	var suffix := PackedByteArray()
	suffix.resize(4096)
	for i in range(clear):
		suffix[i] = i
	var next := eoi + 1
	var size := min_code + 1
	var prev := -1
	var buf := 0
	var nbits := 0
	var pos := 0
	while out.size() < npix:
		while nbits < size and pos < data.size():
			buf |= int(data[pos]) << nbits
			nbits += 8
			pos += 1
		if nbits < size:
			break
		var code := buf & ((1 << size) - 1)
		buf >>= size
		nbits -= size
		if code == clear:
			size = min_code + 1
			next = eoi + 1
			prev = -1
			continue
		if code == eoi:
			break
		if prev == -1:
			out.append(code)
			prev = code
			continue
		var c := code if code < next else prev
		var chain := PackedByteArray()
		while c >= clear:
			chain.append(suffix[c])
			c = prefix[c]
		chain.append(c)
		var first := c
		chain.reverse()
		if code >= next:
			chain.append(first)
		out.append_array(chain)
		if next < 4096:
			prefix[next] = prev
			suffix[next] = first
			next += 1
			if next == (1 << size) and size < 12:
				size += 1
		prev = code
	return out
